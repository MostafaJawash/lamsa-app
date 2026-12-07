import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lamsa_app/core/router/routes.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/theme/spacing.dart';
import 'package:lamsa_app/core/widgets/app_messenger.dart';
import 'package:lamsa_app/features/auth/cubit/auth_form_cubits.dart';
import 'package:lamsa_app/features/auth/cubit/auth_form_state.dart';
import 'package:lamsa_app/features/auth/cubit/otp_cubit.dart';
import 'package:lamsa_app/features/auth/cubit/session_cubit.dart';
import 'package:lamsa_app/features/auth/data/auth_api.dart';
import 'package:lamsa_app/features/auth/data/auth_errors.dart';
import 'package:lamsa_app/features/auth/data/auth_validation.dart';
import 'package:lamsa_app/features/auth/data/google_auth_service.dart';
import 'package:lamsa_app/features/auth/data/models/google_auth_result.dart';
import 'package:lamsa_app/features/auth/presentation/auth_widgets.dart';
import 'package:lamsa_app/features/auth/presentation/otp_widgets.dart';

/// After a successful sign-in, leave the auth flow for [from] (or home). The
/// router's own redirect covers a screen reached by `go`; a login screen
/// *pushed* over a tab (from a gated tab) needs this explicit navigation.
class _LeaveOnSuccess<C extends AuthFormCubit> extends StatelessWidget {
  const _LeaveOnSuccess({required this.from, required this.child});

  final String? from;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return BlocListener<C, AuthFormState>(
      listenWhen: (a, b) => !a.done && b.done,
      listener: (context, _) => context.go(safeReturnPath(from)),
      child: child,
    );
  }
}

/// Google button (and the "أو" divider) under the login/register forms.
/// Real Google, the dev-only fake, or nothing, depending on the service.
class GoogleSignInSection extends StatelessWidget {
  const GoogleSignInSection({this.from, super.key});

  final String? from;

  @override
  Widget build(BuildContext context) {
    final google = context.read<GoogleAuthService>();
    if (google.kind == GoogleAuthKind.none) return const SizedBox.shrink();
    return BlocProvider(
      create: (context) => GoogleSignInCubit(
        context.read<AuthApi>(),
        google,
        context.read<SessionCubit>(),
      ),
      child: Builder(
        builder: (context) {
          return _LeaveOnSuccess<GoogleSignInCubit>(
            from: from,
            child: BlocBuilder<GoogleSignInCubit, AuthFormState>(
              builder: (context, state) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: Spacing.lg),
                    child: Center(child: Text(Strings.authOr)),
                  ),
                  FormErrorBanner(error: state.formError),
                  GoogleButton(
                    onPressed: state.submitting
                        ? null
                        : () async {
                            final router = GoRouter.of(context);
                            final next = await context
                                .read<GoogleSignInCubit>()
                                .signIn();
                            switch (next) {
                              case GoogleNeedsProfile():
                                _pushGoogleStep(
                                  router,
                                  Routes.completeProfile,
                                  next,
                                  from,
                                );
                              case GoogleNeedsLink():
                                _pushGoogleStep(
                                  router,
                                  Routes.linkGoogle,
                                  next,
                                  from,
                                );
                              case GoogleRegistered() || null:
                                break;
                            }
                          },
                    label: state.submitting
                        ? Strings.authPending
                        : google.kind == GoogleAuthKind.dev
                        ? Strings
                              .googleDev // DEV-ONLY scaffolding
                        : Strings.googleContinue,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Next Google step (name + phone for a new user, password for a user whose
/// email matches a phone account), carrying its token in the route.
void _pushGoogleStep(
  GoRouter router,
  String route,
  GoogleAuthResult step,
  String? from,
) {
  unawaited(router.push<void>(Routes.withFrom(route, from), extra: step));
}

class LoginScreen extends StatelessWidget {
  const LoginScreen({this.from, this.expired = false, super.key});

  final String? from;

  /// A stored session died: show the "انتهت الجلسة" notice.
  final bool expired;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) =>
          LoginCubit(context.read<AuthApi>(), context.read<SessionCubit>()),
      child: _LoginView(from: from, expired: expired),
    );
  }
}

class _LoginView extends StatefulWidget {
  const _LoginView({required this.from, required this.expired});

  final String? from;
  final bool expired;

  @override
  State<_LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<_LoginView> {
  final _phone = TextEditingController();
  final _password = TextEditingController();
  String _country = defaultCountryCode;

  @override
  void initState() {
    super.initState();
    // The router sent us here because the session ended; we now show why,
    // so mark it handled (guests may then browse without being bounced back).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<SessionCubit>().acknowledgeEnd();
    });
  }

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() => context.read<LoginCubit>().submit(
    countryCode: _country,
    phone: _phone.text,
    password: _password.text,
  );

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<LoginCubit>();
    return _LeaveOnSuccess<LoginCubit>(
      from: widget.from,
      child: AuthScaffold(
        title: Strings.login,
        lead: Strings.loginLead,
        children: [
          if (widget.expired) const AuthNotice(Strings.sessionExpired),
          BlocBuilder<LoginCubit, AuthFormState>(
            builder: (context, state) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PhoneInput(
                  countryCode: _country,
                  onCountryChanged: (v) => setState(() => _country = v),
                  controller: _phone,
                  error: state.fieldErrors[AuthField.phone],
                  onChanged: (_) => cubit.clearField(AuthField.phone),
                ),
                PasswordInput(
                  label: Strings.fieldPassword,
                  controller: _password,
                  error: state.fieldErrors[AuthField.password],
                  onChanged: (_) => cubit.clearField(AuthField.password),
                  onSubmitted: _submit,
                ),
                FormErrorBanner(
                  error: state.formError,
                  lockSeconds: state.lockSeconds,
                ),
                AuthSubmitButton(
                  label: Strings.loginSubmit,
                  submitting: state.submitting,
                  locked: state.locked,
                  onPressed: _submit,
                ),
              ],
            ),
          ),
          GoogleSignInSection(from: widget.from),
          const SizedBox(height: Spacing.lg),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(Strings.loginNoAccount),
                  TextButton(
                    onPressed: () => context.go(
                      Routes.withFrom(Routes.register, widget.from),
                    ),
                    child: const Text(Strings.loginRegister),
                  ),
                ],
              ),
              TextButton(
                onPressed: () => showForgotPasswordDialog(context),
                child: const Text(Strings.loginForgot),
              ),
            ],
          ),
          TextButton(
            onPressed: () => context.go(Routes.home),
            child: const Text(Strings.loginContinueAsGuest),
          ),
        ],
      ),
    );
  }
}

/// Registration in three steps on one route (the verification token and phone
/// live in memory only): phone, WhatsApp code, then name and password.
class RegisterScreen extends StatelessWidget {
  const RegisterScreen({this.from, super.key});

  final String? from;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (context) => RegisterCubit(
            context.read<AuthApi>(),
            context.read<SessionCubit>(),
          ),
        ),
        BlocProvider(
          create: (context) =>
              OtpCubit(context.read<AuthApi>())..loadStatus(),
        ),
      ],
      child: _RegisterView(from: from),
    );
  }
}

class _RegisterView extends StatefulWidget {
  const _RegisterView({required this.from});

  final String? from;

  @override
  State<_RegisterView> createState() => _RegisterViewState();
}

class _RegisterViewState extends State<_RegisterView> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  String _country = defaultCountryCode;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  void _sendCode() => context.read<OtpCubit>().sendCode(
    countryCode: _country,
    phone: _phone.text,
  );

  void _submit() {
    final token = context.read<OtpCubit>().state.token;
    if (token == null) return;
    context.read<RegisterCubit>().submit(
      name: _name.text,
      countryCode: _country,
      phone: _phone.text,
      password: _password.text,
      verificationToken: token,
    );
  }

  void _login() => context.go(Routes.withFrom(Routes.login, widget.from));

  @override
  Widget build(BuildContext context) {
    final otp = context.read<OtpCubit>();
    return _LeaveOnSuccess<RegisterCubit>(
      from: widget.from,
      child: BlocListener<RegisterCubit, AuthFormState>(
        // The token was refused or the phone got taken meanwhile: back to the
        // phone step with the reason.
        listenWhen: (a, b) => a.formError != b.formError || a.fieldErrors != b.fieldErrors,
        listener: (context, state) => backIfPhoneRejected(otp, state),
        child: BlocBuilder<OtpCubit, OtpState>(
          builder: (context, otpState) {
            final cubit = context.read<RegisterCubit>();
            return PopScope(
              canPop: otpState.stage == OtpStage.phone,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop) otp.backToPhone();
              },
              child: AuthScaffold(
                title: Strings.register,
                lead: switch (otpState.stage) {
                  _ when otpState.paused => null,
                  OtpStage.phone => Strings.otpRegisterPhoneLead,
                  OtpStage.code => null,
                  OtpStage.verified => Strings.registerStepDetailsLead,
                },
                children: [
                  if (otpState.paused && otpState.stage == OtpStage.phone)
                    OtpPausedNotice(message: otpState.pausedMessage)
                  else
                    switch (otpState.stage) {
                      OtpStage.phone => OtpPhoneStep(
                        countryCode: _country,
                        onCountryChanged: (v) => setState(() => _country = v),
                        controller: _phone,
                        onSend: _sendCode,
                        onLogin: _login,
                      ),
                      OtpStage.code => const OtpCodeStep(),
                      OtpStage.verified => BlocBuilder<RegisterCubit, AuthFormState>(
                        builder: (context, state) => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            VerifiedPhone(phone: otpState.phone),
                            AuthTextField(
                              label: Strings.fieldName,
                              hint: Strings.fieldNameHint,
                              controller: _name,
                              autofillHints: const [AutofillHints.name],
                              error: state.fieldErrors[AuthField.name],
                              onChanged: (_) => cubit.clearField(AuthField.name),
                            ),
                            PasswordInput(
                              label: Strings.fieldPassword,
                              controller: _password,
                              newPassword: true,
                              showRules: true,
                              phoneForms: phoneForms(_country, _phone.text),
                              error: state.fieldErrors[AuthField.password],
                              onChanged: (_) =>
                                  cubit.clearField(AuthField.password),
                              onSubmitted: _submit,
                            ),
                            FormErrorBanner(
                              error: state.formError,
                              lockSeconds: state.lockSeconds,
                              onLogin: _login,
                            ),
                            AuthSubmitButton(
                              label: Strings.registerSubmit,
                              submitting: state.submitting,
                              locked: state.locked,
                              onPressed: _submit,
                            ),
                          ],
                        ),
                      ),
                    },
                  if (otpState.stage == OtpStage.phone) ...[
                    GoogleSignInSection(from: widget.from),
                    const SizedBox(height: Spacing.lg),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(Strings.registerHaveAccount),
                        TextButton(
                          onPressed: _login,
                          child: const Text(Strings.registerLogin),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Google, email already used by a phone account: confirm its password once.
class LinkGoogleScreen extends StatelessWidget {
  const LinkGoogleScreen({required this.link, this.from, super.key});

  final GoogleNeedsLink link;
  final String? from;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => LinkGoogleCubit(
        context.read<AuthApi>(),
        link.linkToken,
        context.read<SessionCubit>(),
      ),
      child: _LinkGoogleView(link: link, from: from),
    );
  }
}

class _LinkGoogleView extends StatefulWidget {
  const _LinkGoogleView({required this.link, required this.from});

  final GoogleNeedsLink link;
  final String? from;

  @override
  State<_LinkGoogleView> createState() => _LinkGoogleViewState();
}

class _LinkGoogleViewState extends State<_LinkGoogleView> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _submit() =>
      context.read<LinkGoogleCubit>().submit(password: _password.text);

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<LinkGoogleCubit>();
    return _LeaveOnSuccess<LinkGoogleCubit>(
      from: widget.from,
      child: AuthScaffold(
        title: Strings.linkTitle,
        lead: Strings.linkLead,
        children: [
          if (widget.link.email != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Spacing.lg),
              child: Text(
                '${Strings.completeGoogleAccount} ${widget.link.email}',
                textAlign: TextAlign.center,
              ),
            ),
          BlocBuilder<LinkGoogleCubit, AuthFormState>(
            builder: (context, state) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PasswordInput(
                  label: Strings.fieldPassword,
                  controller: _password,
                  error: state.fieldErrors[AuthField.password],
                  onChanged: (_) => cubit.clearField(AuthField.password),
                  onSubmitted: _submit,
                ),
                FormErrorBanner(
                  error: state.formError,
                  lockSeconds: state.lockSeconds,
                  onLogin: () => context.go(Routes.login),
                  // The link token lives 10 minutes: start Google again.
                  onRestart: () => context.go(Routes.login),
                ),
                AuthSubmitButton(
                  label: Strings.linkSubmit,
                  submitting: state.submitting,
                  locked: state.locked,
                  onPressed: _submit,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Google onboarding: name (prefilled from Google) and phone, then the WhatsApp
/// code of that phone. Once it is verified the account is created with
/// everything collected, so there is no third screen.
class CompleteProfileScreen extends StatelessWidget {
  const CompleteProfileScreen({required this.profile, this.from, super.key});

  final GoogleNeedsProfile profile;
  final String? from;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (context) => CompleteProfileCubit(
            context.read<AuthApi>(),
            profile.signupToken,
            context.read<SessionCubit>(),
          ),
        ),
        BlocProvider(
          // The code request carries the signup token; an expired one means
          // "start Google again".
          create: (context) => OtpCubit(
            context.read<AuthApi>(),
            signupToken: profile.signupToken,
            errorOptions: const AuthErrorOptions(signup: true),
          ),
        ),
      ],
      child: _CompleteProfileView(profile: profile, from: from),
    );
  }
}

class _CompleteProfileView extends StatefulWidget {
  const _CompleteProfileView({required this.profile, required this.from});

  final GoogleNeedsProfile profile;
  final String? from;

  @override
  State<_CompleteProfileView> createState() => _CompleteProfileViewState();
}

class _CompleteProfileViewState extends State<_CompleteProfileView> {
  late final _name = TextEditingController(text: widget.profile.name ?? '');
  final _phone = TextEditingController();
  String _country = defaultCountryCode;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  /// Step 1: the name is checked here (its field is gone by the last call),
  /// then the code goes to the phone.
  void _sendCode() {
    final nameError = validateName(_name.text);
    if (nameError != null) {
      context.read<CompleteProfileCubit>().reject({AuthField.name: nameError});
      return;
    }
    context.read<OtpCubit>().sendCode(
      countryCode: _country,
      phone: _phone.text,
    );
  }

  void _complete() {
    final token = context.read<OtpCubit>().state.token;
    if (token == null) return;
    context.read<CompleteProfileCubit>().submit(
      name: _name.text,
      countryCode: _country,
      phone: _phone.text,
      verificationToken: token,
    );
  }

  void _restart() => context.go(Routes.login);

  @override
  Widget build(BuildContext context) {
    final otp = context.read<OtpCubit>();
    return _LeaveOnSuccess<CompleteProfileCubit>(
      from: widget.from,
      child: MultiBlocListener(
        listeners: [
          BlocListener<OtpCubit, OtpState>(
            listenWhen: (a, b) =>
                a.stage != OtpStage.verified && b.stage == OtpStage.verified,
            listener: (context, _) => _complete(),
          ),
          BlocListener<CompleteProfileCubit, AuthFormState>(
            listenWhen: (a, b) =>
                a.formError != b.formError || a.fieldErrors != b.fieldErrors,
            listener: (context, state) => backIfPhoneRejected(otp, state),
          ),
        ],
        child: BlocBuilder<OtpCubit, OtpState>(
          builder: (context, otpState) {
            final cubit = context.read<CompleteProfileCubit>();
            return PopScope(
              canPop: otpState.stage == OtpStage.phone,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop) otp.backToPhone();
              },
              child: AuthScaffold(
                title: Strings.completeProfile,
                lead: otpState.stage == OtpStage.phone
                    ? Strings.completeLead
                    : null,
                children: [
                  if (widget.profile.email != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Spacing.lg),
                      child: Text(
                        '${Strings.completeGoogleAccount} ${widget.profile.email}',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  switch (otpState.stage) {
                    OtpStage.phone => BlocBuilder<CompleteProfileCubit, AuthFormState>(
                      builder: (context, state) => OtpPhoneStep(
                        countryCode: _country,
                        onCountryChanged: (v) => setState(() => _country = v),
                        controller: _phone,
                        onSend: _sendCode,
                        onLogin: () => context.go(Routes.login),
                        onRestart: _restart,
                        leading: [
                          AuthTextField(
                            label: Strings.fieldName,
                            hint: Strings.fieldNameHint,
                            controller: _name,
                            error: state.fieldErrors[AuthField.name],
                            onChanged: (_) => cubit.clearField(AuthField.name),
                          ),
                        ],
                      ),
                    ),
                    OtpStage.code => OtpCodeStep(onRestart: _restart),
                    OtpStage.verified => BlocBuilder<CompleteProfileCubit, AuthFormState>(
                      builder: (context, state) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          VerifiedPhone(phone: otpState.phone),
                          if (state.formError == null)
                            const Center(child: Text(Strings.otpCompleting)),
                          FormErrorBanner(
                            error: state.formError,
                            onLogin: () => context.go(Routes.login),
                            onRestart: _restart,
                          ),
                          if (state.formError != null)
                            AuthSubmitButton(
                              label: Strings.otpRetryComplete,
                              submitting: state.submitting,
                              onPressed: _complete,
                            ),
                        ],
                      ),
                    ),
                  },
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Replaces a temporary password. While [SessionState.mustChangePassword] it
/// is the only reachable screen (the router guard enforces that), has no back
/// button, and offers logout so the user is never trapped.
class ChangePasswordScreen extends StatelessWidget {
  const ChangePasswordScreen({this.from, this.voluntary = false, super.key});

  final String? from;

  /// Opened from the account menu (not forced by a temporary password): on
  /// success it shows a toast and goes back instead of returning to [from].
  final bool voluntary;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => ChangePasswordCubit(
        context.read<AuthApi>(),
        context.read<SessionCubit>(),
      ),
      child: _ChangePasswordView(from: from, voluntary: voluntary),
    );
  }
}

class _ChangePasswordView extends StatefulWidget {
  const _ChangePasswordView({required this.from, required this.voluntary});

  final String? from;
  final bool voluntary;

  @override
  State<_ChangePasswordView> createState() => _ChangePasswordViewState();
}

class _ChangePasswordViewState extends State<_ChangePasswordView> {
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _submit() => context.read<ChangePasswordCubit>().submit(
    currentPassword: _current.text,
    newPassword: _new.text,
    confirmPassword: _confirm.text,
  );

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ChangePasswordCubit>();
    final forced = context.select<SessionCubit, bool>(
      (s) => s.state.mustChangePassword,
    );
    final isGoogle = context.select<SessionCubit, bool>(
      (s) => s.state.user?.authProvider == 'google',
    );
    return PopScope(
      canPop: !forced,
      child: BlocListener<ChangePasswordCubit, AuthFormState>(
        listenWhen: (a, b) => !a.done && b.done,
        listener: (context, _) {
          if (widget.voluntary) {
            showToast(Strings.toastPasswordChanged);
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(Routes.account);
            }
          } else {
            context.go(safeReturnPath(widget.from));
          }
        },
        child: AuthScaffold(
          title: Strings.changePassword,
          lead: widget.voluntary ? null : Strings.changeLead,
          showBack: !forced,
          children: [
            if (forced) const AuthNotice(Strings.changeForcedNote),
            if (widget.voluntary && isGoogle)
              const AuthNotice(Strings.passwordGoogleAccount)
            else ...[
            if (widget.voluntary) const AuthNotice(Strings.passwordHint),
            BlocBuilder<ChangePasswordCubit, AuthFormState>(
              builder: (context, state) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PasswordInput(
                    label: forced
                        ? Strings.fieldTemporaryPassword
                        : Strings.fieldCurrentPassword,
                    controller: _current,
                    action: TextInputAction.next,
                    error: state.fieldErrors[AuthField.currentPassword],
                    onChanged: (_) =>
                        cubit.clearField(AuthField.currentPassword),
                  ),
                  PasswordInput(
                    label: Strings.fieldNewPassword,
                    controller: _new,
                    newPassword: true,
                    showRules: true,
                    action: TextInputAction.next,
                    error: state.fieldErrors[AuthField.newPassword],
                    onChanged: (_) => cubit.clearField(AuthField.newPassword),
                  ),
                  PasswordInput(
                    label: Strings.fieldConfirmPassword,
                    controller: _confirm,
                    error: state.fieldErrors[AuthField.confirmPassword],
                    onChanged: (_) =>
                        cubit.clearField(AuthField.confirmPassword),
                    onSubmitted: _submit,
                  ),
                  FormErrorBanner(
                    error: state.formError,
                    lockSeconds: state.lockSeconds,
                  ),
                  AuthSubmitButton(
                    label: Strings.changeSubmit,
                    submitting: state.submitting,
                    onPressed: _submit,
                  ),
                ],
              ),
            ),
            ],
            const SizedBox(height: Spacing.lg),
            if (forced)
              TextButton(
                onPressed: () => context.read<SessionCubit>().signOut(),
                child: const Text(Strings.logout),
              ),
          ],
        ),
      ),
    );
  }
}
