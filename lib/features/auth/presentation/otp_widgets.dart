import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/core/theme/spacing.dart';
import 'package:lamsa_app/features/auth/cubit/auth_form_state.dart';
import 'package:lamsa_app/features/auth/cubit/otp_cubit.dart';
import 'package:lamsa_app/features/auth/data/auth_errors.dart';
import 'package:lamsa_app/features/auth/data/auth_validation.dart';
import 'package:lamsa_app/features/auth/presentation/auth_widgets.dart';

const otpLength = 6;

/// Step 1 of every verification flow: the phone, and the button that sends
/// the WhatsApp code. [leading] holds the fields of the flow above the phone
/// (the Google flow's name). While the same phone is still cooling down the
/// button is disabled and counts down.
class OtpPhoneStep extends StatelessWidget {
  const OtpPhoneStep({
    required this.countryCode,
    required this.onCountryChanged,
    required this.controller,
    required this.onSend,
    this.leading = const [],
    this.onLogin,
    this.onRestart,
    super.key,
  });

  final String countryCode;
  final ValueChanged<String> onCountryChanged;
  final TextEditingController controller;
  final VoidCallback onSend;
  final List<Widget> leading;
  final VoidCallback? onLogin;
  final VoidCallback? onRestart;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<OtpCubit>();
    return BlocBuilder<OtpCubit, OtpState>(
      builder: (context, state) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final cooling =
              state.resendSeconds > 0 &&
              combinePhone(countryCode, controller.text) == state.phone;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...leading,
              PhoneInput(
                countryCode: countryCode,
                onCountryChanged: onCountryChanged,
                controller: controller,
                label: Strings.fieldWhatsapp,
                error: state.phoneError,
                onChanged: (_) => cubit.clearPhoneError(),
              ),
              if (state.phoneTaken && onLogin != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: onLogin,
                    child: const Text(Strings.loginInstead),
                  ),
                ),
              FormErrorBanner(error: state.formError, onRestart: onRestart),
              AuthSubmitButton(
                label: cooling
                    ? Strings.otpResendIn(state.resendSeconds)
                    : Strings.otpSend,
                submitting: state.busy,
                locked: cooling,
                onPressed: onSend,
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Step 2: the code. Six digits, sent to the backend as soon as the sixth is
/// typed. A wrong code clears the field; an expired or exhausted one asks for
/// a new code.
class OtpCodeStep extends StatefulWidget {
  const OtpCodeStep({this.onRestart, super.key});

  final VoidCallback? onRestart;

  @override
  State<OtpCodeStep> createState() => _OtpCodeStepState();
}

class _OtpCodeStepState extends State<OtpCodeStep> {
  final _code = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _verify() => context.read<OtpCubit>().verify(_code.text);

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<OtpCubit>();
    final theme = Theme.of(context);
    final muted = context.lamsa.muted;
    return BlocConsumer<OtpCubit, OtpState>(
      listenWhen: (a, b) => a.codeError != b.codeError && b.codeError != null,
      listener: (context, _) {
        _code.clear();
        _focus.requestFocus();
      },
      builder: (context, state) {
        final attempts = state.attemptsLeft;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: Spacing.lg),
              child: Text(
                Strings.otpSentTo(state.phone),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium!.copyWith(color: muted),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: Spacing.lg),
              child: TextField(
                controller: _code,
                focusNode: _focus,
                autofocus: true,
                enabled: !state.codeDead,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.center,
                maxLength: otpLength,
                autofillHints: const [AutofillHints.oneTimeCode],
                style: theme.textTheme.headlineSmall!.copyWith(
                  letterSpacing: 8,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(
                    RegExp(r'[0-9٠-٩۰-۹]'),
                  ),
                ],
                onChanged: (v) {
                  cubit.clearCodeError();
                  if (normalizeDigits(v).length == otpLength) _verify();
                },
                decoration: InputDecoration(
                  labelText: Strings.otpCodeLabel,
                  counterText: '',
                  errorText: state.codeError,
                  errorMaxLines: 3,
                  helperText: attempts != null && !state.codeDead
                      ? Strings.otpAttemptsLeft(attempts)
                      : null,
                ),
              ),
            ),
            FormErrorBanner(error: state.formError, onRestart: widget.onRestart),
            if (!state.codeDead)
              AuthSubmitButton(
                label: Strings.otpVerify,
                submitting: state.busy,
                onPressed: _verify,
              ),
            const SizedBox(height: Spacing.sm),
            _ResendButton(state: state, primary: state.codeDead),
            TextButton(
              onPressed: state.busy ? null : cubit.backToPhone,
              child: const Text(Strings.otpChangeNumber),
            ),
          ],
        );
      },
    );
  }
}

class _ResendButton extends StatelessWidget {
  const _ResendButton({required this.state, required this.primary});

  final OtpState state;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final waiting = state.resendSeconds > 0;
    final label = waiting
        ? Strings.otpResendIn(state.resendSeconds)
        : primary
        ? Strings.otpResendNew
        : Strings.otpResend;
    final onPressed = state.canResend
        ? context.read<OtpCubit>().resend
        : null;
    return primary
        ? FilledButton(onPressed: onPressed, child: Text(label))
        : TextButton(onPressed: onPressed, child: Text(label));
  }
}

/// "Registration is paused": the WhatsApp channel is down.
class OtpPausedNotice extends StatelessWidget {
  const OtpPausedNotice({this.message, super.key});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          Strings.otpPausedTitle,
          textAlign: TextAlign.center,
          style: theme.titleMedium,
        ),
        const SizedBox(height: Spacing.sm),
        AuthNotice(
          message != null && message!.trim().isNotEmpty
              ? message!
              : Strings.otpPausedBody,
        ),
      ],
    );
  }
}

/// The last call of a flow came back saying the phone verification is no
/// longer good (PHONE_NOT_VERIFIED) or the phone is now taken: go back to the
/// phone step and say why.
void backIfPhoneRejected(OtpCubit otp, AuthFormState state) {
  final e = state.formError;
  if (e != null && e.kind == FormErrorKind.phoneNotVerified) {
    otp.backToPhone(error: e);
    return;
  }
  final phoneError = state.fieldErrors[AuthField.phone];
  if (phoneError != null) {
    otp.backToPhone(error: FormError(FormErrorKind.generic, phoneError));
  }
}

/// The phone that was just verified, shown above the last step's fields.
class VerifiedPhone extends StatelessWidget {
  const VerifiedPhone({required this.phone, super.key});

  final String phone;

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.lg),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.verified_outlined, color: c.accent, size: 20),
          const SizedBox(width: Spacing.sm),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(phone),
          ),
        ],
      ),
    );
  }
}
