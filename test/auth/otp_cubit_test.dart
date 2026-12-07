import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/errors/api_error.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/features/auth/cubit/otp_cubit.dart';
import 'package:lamsa_app/features/auth/data/auth_errors.dart';
import 'package:lamsa_app/features/auth/data/models/otp_models.dart';

import 'auth_fakes.dart';

ApiError api(
  String code, {
  int status = 422,
  Duration? retryAfter,
  Object? details,
}) => ApiError(
  code: code,
  backendMessage: 'خادم: $code',
  status: status,
  retryAfter: retryAfter,
  details: details,
);

void main() {
  late FakeAuthApi fake;
  late DateTime clock;

  setUp(() {
    fake = FakeAuthApi();
    clock = DateTime(2026, 1, 1, 12);
  });

  OtpCubit make({
    String? signupToken,
    bool forPhoneChange = false,
    AuthErrorOptions options = const AuthErrorOptions(),
  }) {
    final c = OtpCubit(
      fake,
      signupToken: signupToken,
      forPhoneChange: forPhoneChange,
      errorOptions: options,
      now: () => clock,
      delay: (_) async {},
    );
    addTearDown(c.close);
    return c;
  }

  Future<OtpCubit> sent({int resendAfter = 60}) async {
    fake.onRequestOtp = () async => testChallenge(resendAfter: resendAfter);
    final c = make();
    await c.sendCode(countryCode: '+963', phone: '0933123456');
    return c;
  }

  void advance(OtpCubit c, int seconds) {
    clock = clock.add(Duration(seconds: seconds));
    c.tick();
  }

  group('sending the code', () {
    test('sends the combined phone and waits for the code', () async {
      final c = await sent();
      expect(fake.bodies['requestOtp'], {
        'phone': '+963933123456',
        'signup_token': null,
      });
      expect(c.state.stage, OtpStage.code);
      expect(c.state.phone, '+963933123456');
      expect(c.state.challengeId, 'ch-1');
      expect(c.state.resendSeconds, 60);
      expect(c.state.busy, isFalse);
    });

    test('a Google signup carries its signup token', () async {
      final c = make(signupToken: 'signup-1');
      await c.sendCode(countryCode: '+963', phone: '0933123456');
      expect(fake.bodies['requestOtp']!['signup_token'], 'signup-1');
    });

    test('a phone change uses the session-protected endpoint', () async {
      final c = make(forPhoneChange: true);
      await c.sendCode(countryCode: '+963', phone: '0944000111');
      expect(fake.calls, ['requestChangeOtp']);
      expect(fake.bodies['requestChangeOtp'], {'phone': '+963944000111'});
      expect(c.state.stage, OtpStage.code);
    });

    test('an invalid phone is rejected before calling the backend', () async {
      final c = make();
      await c.sendCode(countryCode: '+963', phone: '12');
      expect(fake.calls, isEmpty);
      expect(c.state.phoneError, Strings.errPhoneInvalid);
      expect(c.state.stage, OtpStage.phone);
    });

    test('PHONE_TAKEN (phone linked to another account) is a phone error', () async {
      fake.onRequestOtp = () async => throw api('PHONE_TAKEN', status: 409);
      final c = make();
      await c.sendCode(countryCode: '+963', phone: '0933123456');
      expect(c.state.phoneError, 'خادم: PHONE_TAKEN');
      expect(c.state.phoneTaken, isTrue);
      expect(c.state.stage, OtpStage.phone);
      expect(c.state.busy, isFalse);
    });

    test('PHONE_NOT_ON_WHATSAPP is a phone error', () async {
      fake.onRequestOtp = () async =>
          throw api('PHONE_NOT_ON_WHATSAPP');
      final c = make();
      await c.sendCode(countryCode: '+963', phone: '0933123456');
      expect(c.state.phoneError, 'خادم: PHONE_NOT_ON_WHATSAPP');
      expect(c.state.phoneTaken, isFalse);
    });

    test('OTP_UNAVAILABLE is a message under the form', () async {
      fake.onRequestOtp = () async =>
          throw api('OTP_UNAVAILABLE', status: 503);
      final c = make();
      await c.sendCode(countryCode: '+963', phone: '0933123456');
      expect(c.state.formError!.message, 'خادم: OTP_UNAVAILABLE');
      expect(c.state.phoneError, isNull);
      expect(c.state.stage, OtpStage.phone);
    });

    test('an expired Google signup token asks to start again', () async {
      fake.onRequestOtp = () async => throw api('TOKEN_EXPIRED', status: 401);
      final c = make(
        signupToken: 'signup-1',
        options: const AuthErrorOptions(signup: true),
      );
      await c.sendCode(countryCode: '+963', phone: '0933123456');
      expect(c.state.formError!.kind, FormErrorKind.signupExpired);
    });

    test('a busy backend (503 SERVICE_BUSY) is retried once', () async {
      var calls = 0;
      fake.onRequestOtp = () async {
        calls++;
        if (calls == 1) throw api('SERVICE_BUSY', status: 503);
        return testChallenge();
      };
      final c = make();
      await c.sendCode(countryCode: '+963', phone: '0933123456');
      expect(calls, 2);
      expect(c.state.stage, OtpStage.code);
    });
  });

  group('resend cooldown', () {
    test('resend before the time does nothing', () async {
      final c = await sent();
      await c.resend();
      expect(fake.count('requestOtp'), 1);
      expect(c.state.canResend, isFalse);
    });

    test('counts down from resend_after and allows a resend at zero', () async {
      final c = await sent(resendAfter: 45);
      expect(c.state.resendSeconds, 45);
      advance(c, 10);
      expect(c.state.resendSeconds, 35);
      advance(c, 34);
      expect(c.state.resendSeconds, 1);
      expect(c.state.canResend, isFalse);
      advance(c, 1);
      expect(c.state.resendSeconds, 0);
      expect(c.state.canResend, isTrue);

      await c.resend();
      expect(fake.count('requestOtp'), 2);
      expect(fake.bodies['requestOtp']!['phone'], '+963933123456');
      expect(c.state.resendSeconds, 45); // a fresh cooldown
    });

    test('the countdown follows the clock, not the ticks', () async {
      final c = await sent();
      advance(c, 59); // the app slept: one tick covers many seconds
      expect(c.state.resendSeconds, 1);
    });

    test('OTP_RESEND_TOO_SOON starts the countdown the backend asked for', () async {
      fake.onRequestOtp = () async => throw api(
        'OTP_RESEND_TOO_SOON',
        status: 429,
        retryAfter: const Duration(seconds: 30),
      );
      final c = make();
      await c.sendCode(countryCode: '+963', phone: '0933123456');
      expect(c.state.resendSeconds, 30);
      expect(c.state.formError!.message, 'خادم: OTP_RESEND_TOO_SOON');
      expect(c.state.stage, OtpStage.phone);

      // The same phone cannot be asked again until the countdown ends...
      await c.sendCode(countryCode: '+963', phone: '0933123456');
      expect(fake.count('requestOtp'), 1);
      // ...another phone can.
      fake.onRequestOtp = () async => testChallenge();
      await c.sendCode(countryCode: '+963', phone: '0944000111');
      expect(fake.count('requestOtp'), 2);
      expect(c.state.stage, OtpStage.code);
    });

    test('resend too soon without a hint falls back to 60 seconds', () async {
      fake.onRequestOtp = () async =>
          throw api('OTP_RESEND_TOO_SOON', status: 429);
      final c = make();
      await c.sendCode(countryCode: '+963', phone: '0933123456');
      expect(c.state.resendSeconds, 60);
    });

    test('too many send attempts also count down (Retry-After)', () async {
      fake.onRequestOtp = () async => throw api(
        'TOO_MANY_ATTEMPTS',
        status: 429,
        retryAfter: const Duration(seconds: 120),
      );
      final c = make();
      await c.sendCode(countryCode: '+963', phone: '0933123456');
      expect(c.state.resendSeconds, 120);
    });

    test('changing the number keeps the old phone cooling down', () async {
      final c = await sent();
      c.backToPhone();
      expect(c.state.stage, OtpStage.phone);
      expect(c.state.challengeId, isNull);
      expect(c.state.resendSeconds, 60);
      await c.sendCode(countryCode: '+963', phone: '0933123456');
      expect(fake.count('requestOtp'), 1); // still cooling down
    });
  });

  group('verifying the code', () {
    test('a code that is not 6 digits never reaches the backend', () async {
      final c = await sent();
      await c.verify('123');
      expect(fake.count('verifyOtp'), 0);
      expect(c.state.codeError, Strings.otpErrCodeRequired);
    });

    test('a correct code verifies the phone and keeps the token', () async {
      final c = await sent();
      await c.verify('123456');
      expect(fake.bodies['verifyOtp'], {
        'challenge_id': 'ch-1',
        'code': '123456',
      });
      expect(c.state.stage, OtpStage.verified);
      expect(c.state.token, 'vt-1');
      expect(c.state.codeError, isNull);
    });

    test('Arabic digits are read as the same code', () async {
      final c = await sent();
      await c.verify('١٢٣٤٥٦');
      expect(fake.bodies['verifyOtp']!['code'], '123456');
    });

    test('OTP_INVALID shows the message and allows another try', () async {
      fake.onVerifyOtp = () async => throw api('OTP_INVALID');
      final c = await sent();
      await c.verify('000000');
      expect(c.state.codeError, 'خادم: OTP_INVALID');
      expect(c.state.stage, OtpStage.code);
      expect(c.state.codeDead, isFalse);
      expect(c.state.attemptsLeft, isNull); // the backend did not say

      fake.onVerifyOtp = () async =>
          const OtpVerified(token: 'vt-2', expiresIn: 600);
      await c.verify('123456');
      expect(c.state.token, 'vt-2');
    });

    test('OTP_INVALID reports attempts_left when the backend sends it', () async {
      fake.onVerifyOtp = () async =>
          throw api('OTP_INVALID', details: {'attempts_left': 2});
      final c = await sent();
      await c.verify('000000');
      expect(c.state.attemptsLeft, 2);
    });

    test('OTP_EXPIRED needs a new code; resend replaces the dead one', () async {
      fake.onVerifyOtp = () async => throw api('OTP_EXPIRED');
      final c = await sent();
      await c.verify('123456');
      expect(c.state.codeError, 'خادم: OTP_EXPIRED');
      expect(c.state.codeDead, isTrue);

      await c.verify('123456'); // a dead code is not tried again
      expect(fake.count('verifyOtp'), 1);

      advance(c, 60);
      await c.resend();
      expect(fake.count('requestOtp'), 2);
      expect(c.state.codeDead, isFalse);
      expect(c.state.codeError, isNull);
    });

    test('OTP_TOO_MANY_ATTEMPTS locks the code until a new one is sent', () async {
      fake.onVerifyOtp = () async =>
          throw api('OTP_TOO_MANY_ATTEMPTS', status: 429);
      final c = await sent();
      await c.verify('123456');
      expect(c.state.codeError, 'خادم: OTP_TOO_MANY_ATTEMPTS');
      expect(c.state.codeDead, isTrue);
      await c.verify('654321');
      expect(fake.count('verifyOtp'), 1);
    });

    test('a network failure while verifying shows a form message', () async {
      fake.onVerifyOtp = () async => throw ApiError(
        code: ApiError.networkCode,
        backendMessage: null,
        status: null,
      );
      final c = await sent();
      await c.verify('123456');
      expect(c.state.formError, isNotNull);
      expect(c.state.codeDead, isFalse);
      expect(c.state.busy, isFalse);
    });

    test('going back drops the token', () async {
      final c = await sent();
      await c.verify('123456');
      c.backToPhone(error: const FormError(FormErrorKind.phoneNotVerified, 'x'));
      expect(c.state.stage, OtpStage.phone);
      expect(c.state.token, isNull);
      expect(c.state.formError!.kind, FormErrorKind.phoneNotVerified);
    });
  });

  group('channel status', () {
    test('a paused channel is reported', () async {
      fake.onOtpStatus = () async =>
          const OtpStatus(available: false, message: 'متوقف');
      final c = make();
      await c.loadStatus();
      expect(c.state.paused, isTrue);
      expect(c.state.pausedMessage, 'متوقف');
    });

    test('an available channel or a failed check leaves the form usable', () async {
      final c = make();
      await c.loadStatus();
      expect(c.state.paused, isFalse);

      fake.onOtpStatus = () async => throw api('INTERNAL_ERROR', status: 500);
      await c.loadStatus();
      expect(c.state.paused, isFalse);
    });
  });
}
