import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lamsa_app/core/errors/api_error.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/features/auth/data/auth_api.dart';
import 'package:lamsa_app/features/auth/data/auth_errors.dart';
import 'package:lamsa_app/features/auth/data/auth_validation.dart';

const _keep = Object();

/// Where the phone verification stands.
enum OtpStage {
  /// Asking for the phone (nothing sent, or the user went back to change it).
  phone,

  /// A code was sent over WhatsApp; waiting for it to be typed.
  code,

  /// The code was accepted: [OtpState.token] is ready for the final call.
  verified,
}

final class OtpState extends Equatable {
  const OtpState({
    this.stage = OtpStage.phone,
    this.busy = false,
    this.phone = '',
    this.challengeId,
    this.resendSeconds = 0,
    this.phoneError,
    this.phoneTaken = false,
    this.codeError,
    this.attemptsLeft,
    this.codeDead = false,
    this.formError,
    this.token,
    this.paused = false,
    this.pausedMessage,
  });

  final OtpStage stage;

  /// A request (send / verify) is in flight.
  final bool busy;

  /// The (combined) phone the last code went to. Its resend cooldown is
  /// [resendSeconds]; another phone is not limited by it.
  final String phone;
  final String? challengeId;

  /// Seconds before a new code can be requested for [phone]; 0 means now.
  final int resendSeconds;

  /// Error under the phone field (PHONE_TAKEN, PHONE_NOT_ON_WHATSAPP, ...).
  final String? phoneError;

  /// [phoneError] is PHONE_TAKEN: the screen offers "log in instead".
  final bool phoneTaken;

  /// Error under the code field (OTP_INVALID, OTP_EXPIRED, ...).
  final String? codeError;

  /// From `details.attempts_left` of OTP_INVALID, when the backend sends it.
  final int? attemptsLeft;

  /// The code can no longer be tried (expired or too many wrong attempts): the
  /// user must request a new one.
  final bool codeDead;

  /// A message under the form (OTP_UNAVAILABLE, network, resend too soon...).
  final FormError? formError;
  final String? token;

  /// The WhatsApp channel is down: registration is paused.
  final bool paused;
  final String? pausedMessage;

  bool get canResend => resendSeconds == 0 && !busy;

  OtpState copyWith({
    OtpStage? stage,
    bool? busy,
    String? phone,
    Object? challengeId = _keep,
    int? resendSeconds,
    Object? phoneError = _keep,
    bool? phoneTaken,
    Object? codeError = _keep,
    Object? attemptsLeft = _keep,
    bool? codeDead,
    Object? formError = _keep,
    Object? token = _keep,
    bool? paused,
    Object? pausedMessage = _keep,
  }) => OtpState(
    stage: stage ?? this.stage,
    busy: busy ?? this.busy,
    phone: phone ?? this.phone,
    challengeId: identical(challengeId, _keep)
        ? this.challengeId
        : challengeId as String?,
    resendSeconds: resendSeconds ?? this.resendSeconds,
    phoneError: identical(phoneError, _keep)
        ? this.phoneError
        : phoneError as String?,
    phoneTaken: phoneTaken ?? this.phoneTaken,
    codeError: identical(codeError, _keep)
        ? this.codeError
        : codeError as String?,
    attemptsLeft: identical(attemptsLeft, _keep)
        ? this.attemptsLeft
        : attemptsLeft as int?,
    codeDead: codeDead ?? this.codeDead,
    formError: identical(formError, _keep)
        ? this.formError
        : formError as FormError?,
    token: identical(token, _keep) ? this.token : token as String?,
    paused: paused ?? this.paused,
    pausedMessage: identical(pausedMessage, _keep)
        ? this.pausedMessage
        : pausedMessage as String?,
  );

  @override
  List<Object?> get props => [
    stage,
    busy,
    phone,
    challengeId,
    resendSeconds,
    phoneError,
    phoneTaken,
    codeError,
    attemptsLeft,
    codeDead,
    formError,
    token,
    paused,
    pausedMessage,
  ];
}

/// The phone verification shared by register, Google signup and the phone
/// change: request a WhatsApp code, verify it, hand out the
/// `phone_verification_token`. The flows differ only in how the code is
/// requested ([signupToken] for Google, the session token for [forPhoneChange]).
///
/// The cooldown is a deadline checked against [now] on every tick, so it stays
/// right after the app slept in the background.
class OtpCubit extends Cubit<OtpState> {
  OtpCubit(
    this._api, {
    this.signupToken,
    this.forPhoneChange = false,
    this.errorOptions = const AuthErrorOptions(),
    DateTime Function()? now,
    Future<void> Function(Duration)? delay,
  }) : _now = now ?? DateTime.now,
       _delay = delay, // ignore: prefer_initializing_formals
       super(const OtpState());

  final AuthApi _api;
  final String? signupToken;
  final bool forPhoneChange;
  final AuthErrorOptions errorOptions;
  final DateTime Function() _now;
  final Future<void> Function(Duration)? _delay;

  Timer? _ticker;
  DateTime? _resendAt;

  /// Registration: asks whether the WhatsApp channel is up. A failed check is
  /// ignored (the send itself then reports the problem).
  Future<void> loadStatus() async {
    try {
      final status = await _api.phoneOtpStatus();
      if (isClosed || status.available) return;
      emit(state.copyWith(paused: true, pausedMessage: status.message));
    } on Object {
      // Unknown: let the user try.
    }
  }

  /// Validates the typed phone and sends the code to it.
  Future<void> sendCode({
    required String countryCode,
    required String phone,
  }) async {
    if (state.busy) return;
    final invalid = validatePhone(phone);
    if (invalid != null) {
      emit(
        state.copyWith(
          phoneError: invalid,
          phoneTaken: false,
          formError: null,
        ),
      );
      return;
    }
    final combined = combinePhone(countryCode, phone);
    // Same phone still cooling down: the screen shows the countdown.
    if (combined == state.phone && state.resendSeconds > 0) return;
    await _send(combined);
  }

  /// Requests another code for the phone of the current challenge.
  Future<void> resend() async {
    if (state.stage != OtpStage.code || !state.canResend) return;
    await _send(state.phone);
  }

  Future<void> _send(String phone) async {
    emit(
      state.copyWith(
        busy: true,
        phoneError: null,
        phoneTaken: false,
        codeError: null,
        formError: null,
      ),
    );
    try {
      final challenge = await _retry(
        () => forPhoneChange
            ? _api.requestPhoneChangeOtp(phone: phone)
            : _api.requestPhoneOtp(phone: phone, signupToken: signupToken),
      );
      if (isClosed) return;
      _arm(challenge.resendAfter);
      emit(
        state.copyWith(
          stage: OtpStage.code,
          busy: false,
          phone: phone,
          challengeId: challenge.challengeId,
          resendSeconds: _secondsLeft(),
          attemptsLeft: null,
          codeDead: false,
          token: null,
        ),
      );
    } on Object catch (e) {
      if (!isClosed) _onSendError(e, phone);
    }
  }

  void _onSendError(Object e, String phone) {
    final onCode = state.stage == OtpStage.code;
    final message = messageOf(e);
    final code = e is ApiError ? e.code : null;
    switch (code) {
      case 'PHONE_TAKEN' ||
          'INVALID_PHONE' ||
          'PHONE_NOT_ON_WHATSAPP' when !onCode:
        emit(
          state.copyWith(
            busy: false,
            phoneError: message,
            phoneTaken: code == 'PHONE_TAKEN',
          ),
        );
      case 'PHONE_TAKEN' || 'INVALID_PHONE' || 'PHONE_NOT_ON_WHATSAPP':
        emit(state.copyWith(busy: false, codeError: message));
      case 'OTP_RESEND_TOO_SOON' || 'TOO_MANY_ATTEMPTS' || 'OTP_TOO_MANY_ATTEMPTS':
        // Not allowed yet: count down to when the backend lets us ask again.
        final wait = (e as ApiError).retryAfter?.inSeconds ?? 60;
        _arm(wait > 0 ? wait : 60);
        emit(
          state.copyWith(
            busy: false,
            phone: phone,
            resendSeconds: _secondsLeft(),
            formError: FormError(FormErrorKind.generic, message),
          ),
        );
      default:
        final failure = mapAuthError(e, errorOptions);
        emit(
          state.copyWith(
            busy: false,
            phoneError: failure.fieldErrors[AuthField.phone],
            formError: failure.formError,
          ),
        );
    }
  }

  /// Checks the typed code against the current challenge.
  Future<void> verify(String code) async {
    final challengeId = state.challengeId;
    if (state.busy ||
        state.stage != OtpStage.code ||
        state.codeDead ||
        challengeId == null) {
      return;
    }
    final digits = normalizeDigits(code).trim();
    if (!RegExp(r'^\d{6}$').hasMatch(digits)) {
      emit(state.copyWith(codeError: Strings.otpErrCodeRequired));
      return;
    }
    emit(state.copyWith(busy: true, codeError: null, formError: null));
    try {
      final verified = await _retry(
        () => _api.verifyPhoneOtp(challengeId: challengeId, code: digits),
      );
      if (isClosed) return;
      emit(
        state.copyWith(
          stage: OtpStage.verified,
          busy: false,
          token: verified.token,
          attemptsLeft: null,
        ),
      );
    } on Object catch (e) {
      if (!isClosed) _onVerifyError(e);
    }
  }

  void _onVerifyError(Object e) {
    final message = messageOf(e);
    switch (e is ApiError ? e.code : null) {
      case 'OTP_INVALID':
        emit(
          state.copyWith(
            busy: false,
            codeError: message,
            attemptsLeft: _attemptsLeft(e as ApiError),
          ),
        );
      case 'OTP_EXPIRED':
        emit(
          state.copyWith(
            busy: false,
            codeError: message,
            codeDead: true,
            attemptsLeft: null,
          ),
        );
      case 'OTP_TOO_MANY_ATTEMPTS':
        final wait = (e as ApiError).retryAfter?.inSeconds;
        if (wait != null && wait > 0) _arm(wait);
        emit(
          state.copyWith(
            busy: false,
            codeError: message,
            codeDead: true,
            attemptsLeft: null,
            resendSeconds: wait != null && wait > 0 ? _secondsLeft() : null,
          ),
        );
      default:
        emit(
          state.copyWith(
            busy: false,
            formError: mapAuthError(e, errorOptions).formError,
          ),
        );
    }
  }

  /// Back to the phone step: "change the number", or the backend refused the
  /// verification token (PHONE_NOT_VERIFIED) and a new code is needed. The
  /// resend cooldown of the last phone keeps running.
  void backToPhone({FormError? error}) {
    emit(
      state.copyWith(
        stage: OtpStage.phone,
        busy: false,
        challengeId: null,
        token: null,
        phoneError: null,
        phoneTaken: false,
        codeError: null,
        attemptsLeft: null,
        codeDead: false,
        formError: error,
      ),
    );
  }

  /// Drops the error shown under the phone field once the user edits it.
  void clearPhoneError() {
    if (state.phoneError == null && state.formError == null) return;
    emit(state.copyWith(phoneError: null, phoneTaken: false, formError: null));
  }

  /// Drops the error shown under the code field once the user edits it.
  void clearCodeError() {
    if (state.codeError == null) return;
    emit(state.copyWith(codeError: null));
  }

  // ---- cooldown ----

  void _arm(int seconds) {
    _ticker?.cancel();
    _resendAt = _now().add(Duration(seconds: seconds));
    if (seconds > 0) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    }
  }

  int _secondsLeft() {
    final at = _resendAt;
    if (at == null) return 0;
    final ms = at.difference(_now()).inMilliseconds;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  /// One cooldown step (called by the timer; tests call it after moving their
  /// clock).
  @visibleForTesting
  void tick() {
    final left = _secondsLeft();
    if (left == 0) _ticker?.cancel();
    if (left != state.resendSeconds && !isClosed) {
      emit(state.copyWith(resendSeconds: left));
    }
  }

  int? _attemptsLeft(ApiError e) {
    final d = e.details;
    if (d is Map<String, dynamic>) {
      final v = d['attempts_left'];
      if (v is num) return v.toInt();
    }
    return null;
  }

  Future<T> _retry<T>(Future<T> Function() call) => _delay == null
      ? retryOnceIfBusy(call)
      : retryOnceIfBusy(call, delay: _delay);

  @override
  Future<void> close() {
    _ticker?.cancel();
    return super.close();
  }
}
