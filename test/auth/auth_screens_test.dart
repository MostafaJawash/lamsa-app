import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lamsa_app/core/errors/api_error.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/theme/app_theme.dart';
import 'package:lamsa_app/features/auth/cubit/session_cubit.dart';
import 'package:lamsa_app/features/auth/data/auth_api.dart';
import 'package:lamsa_app/features/auth/data/google_auth_service.dart';
import 'package:lamsa_app/features/auth/data/models/google_auth_result.dart';
import 'package:lamsa_app/features/auth/data/models/otp_models.dart';
import 'package:lamsa_app/features/auth/presentation/auth_screens.dart';

import 'auth_fakes.dart';

late FakeAuthApi fake;
late SessionCubit session;
late MemoryTokenStorage storage;

/// Mounts [screen] at "/" in a tiny router; other routes are text markers.
Future<void> pumpAuth(
  WidgetTester tester,
  Widget screen, {
  FakeGoogle? google,
}) async {
  tester.view.physicalSize = const Size(420, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => screen),
      GoRoute(
        path: '/register',
        builder: (_, _) => const Text('MARK-register'),
      ),
      GoRoute(path: '/login', builder: (_, _) => const Text('MARK-login')),
      GoRoute(
        path: '/complete-profile',
        builder: (_, state) => Text(
          'MARK-complete:${(state.extra! as GoogleNeedsProfile).signupToken}',
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<AuthApi>.value(value: fake),
        RepositoryProvider<GoogleAuthService>.value(
          value: google ?? FakeGoogle(),
        ),
      ],
      child: BlocProvider<SessionCubit>.value(
        value: session,
        child: MaterialApp.router(
          routerConfig: router,
          theme: AppTheme.light,
          locale: const Locale('ar'),
          builder: (context, c) =>
              Directionality(textDirection: TextDirection.rtl, child: c!),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder field(String label) => find.widgetWithText(TextField, label);

Future<void> type(WidgetTester tester, String label, String text) async {
  await tester.enterText(field(label), text);
  await tester.pump();
}

Future<void> tapText(WidgetTester tester, String text) async {
  // Prefer the button when the text is also a screen title.
  final button = find.widgetWithText(FilledButton, text);
  final f = button.evaluate().isNotEmpty ? button : find.text(text);
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

ApiError apiError(String code, {int status = 400, Duration? retryAfter}) =>
    ApiError(
      code: code,
      backendMessage: 'خادم: $code',
      status: status,
      retryAfter: retryAfter,
    );

/// The icon rows of the live password rules, as met flags in rule order.
List<bool> ruleStates(WidgetTester tester) {
  bool met(String label) {
    final row = find
        .ancestor(of: find.text(label), matching: find.byType(Row))
        .first;
    return find
        .descendant(of: row, matching: find.byIcon(Icons.check_circle))
        .evaluate()
        .isNotEmpty;
  }

  return [
    met(Strings.ruleLength),
    met(Strings.ruleNotDigits),
    met(Strings.ruleNotPhone),
  ];
}

void main() {
  setUp(() {
    fake = FakeAuthApi();
    storage = MemoryTokenStorage();
    session = makeSession(api: fake, storage: storage);
  });

  tearDown(() => session.close());

  group('login screen', () {
    testWidgets('empty submit shows field errors and never calls the backend', (
      tester,
    ) async {
      await pumpAuth(tester, const LoginScreen());
      await tapText(tester, Strings.loginSubmit);
      expect(find.text(Strings.errPhoneRequired), findsOneWidget);
      expect(find.text(Strings.errPasswordRequired), findsOneWidget);
      expect(fake.calls, isEmpty);
    });

    testWidgets('an invalid phone is explained', (tester) async {
      await pumpAuth(tester, const LoginScreen());
      await type(tester, Strings.fieldPhone, '12');
      await type(tester, Strings.fieldPassword, 'whatever1');
      await tapText(tester, Strings.loginSubmit);
      expect(find.text(Strings.errPhoneInvalid), findsOneWidget);
      expect(fake.calls, isEmpty);
    });

    testWidgets('editing a field clears its error', (tester) async {
      await pumpAuth(tester, const LoginScreen());
      await tapText(tester, Strings.loginSubmit);
      expect(find.text(Strings.errPhoneRequired), findsOneWidget);
      await type(tester, Strings.fieldPhone, '0');
      expect(find.text(Strings.errPhoneRequired), findsNothing);
    });

    testWidgets('submits the E.164 phone and signs the session in', (
      tester,
    ) async {
      await pumpAuth(tester, const LoginScreen());
      await type(tester, Strings.fieldPhone, '0933 123 456');
      await type(tester, Strings.fieldPassword, 'secret123');
      await tapText(tester, Strings.loginSubmit);
      expect(fake.bodies['login'], {
        'phone': '+963933123456',
        'password': 'secret123',
      });
      expect(session.state.isAuthenticated, isTrue);
      expect(storage.tokens, isNotNull);
    });

    testWidgets('wrong credentials show the backend message', (tester) async {
      fake.onLogin = () async =>
          throw apiError('INVALID_CREDENTIALS', status: 401);
      await pumpAuth(tester, const LoginScreen());
      await type(tester, Strings.fieldPhone, '0933123456');
      await type(tester, Strings.fieldPassword, 'wrong-pass');
      await tapText(tester, Strings.loginSubmit);
      expect(find.text('خادم: INVALID_CREDENTIALS'), findsOneWidget);
      expect(session.state.isAuthenticated, isFalse);
    });

    testWidgets('network failure shows the Arabic connection message', (
      tester,
    ) async {
      fake.onLogin = () async => throw const ApiError(
        code: ApiError.networkCode,
        backendMessage: null,
      );
      await pumpAuth(tester, const LoginScreen());
      await type(tester, Strings.fieldPhone, '0933123456');
      await type(tester, Strings.fieldPassword, 'secret123');
      await tapText(tester, Strings.loginSubmit);
      expect(find.text(Strings.errorNetwork), findsOneWidget);
    });

    testWidgets('too many attempts disables submit and counts down', (
      tester,
    ) async {
      fake.onLogin = () async => throw apiError(
        'TOO_MANY_ATTEMPTS',
        status: 429,
        retryAfter: const Duration(seconds: 5),
      );
      await pumpAuth(tester, const LoginScreen());
      await type(tester, Strings.fieldPhone, '0933123456');
      await type(tester, Strings.fieldPassword, 'secret123');
      await tapText(tester, Strings.loginSubmit);

      expect(find.text(Strings.authRetryIn(5)), findsOneWidget);
      FilledButton submit() =>
          tester.widget<FilledButton>(find.byType(FilledButton));
      expect(submit().onPressed, isNull);

      await tester.pump(const Duration(seconds: 2));
      expect(find.text(Strings.authRetryIn(3)), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text(Strings.authRetryIn(3)), findsNothing);
      expect(submit().onPressed, isNotNull);
    });

    testWidgets('the password can be shown and hidden', (tester) async {
      await pumpAuth(tester, const LoginScreen());
      bool obscured() =>
          tester.widget<TextField>(field(Strings.fieldPassword)).obscureText;
      expect(obscured(), isTrue);
      await tester.tap(find.byTooltip(Strings.showPassword));
      await tester.pump();
      expect(obscured(), isFalse);
      await tester.tap(find.byTooltip(Strings.hidePassword));
      await tester.pump();
      expect(obscured(), isTrue);
    });

    testWidgets('shows the session-expired notice only when asked', (
      tester,
    ) async {
      await pumpAuth(tester, const LoginScreen(expired: true));
      expect(find.text(Strings.sessionExpired), findsOneWidget);
    });

    testWidgets('no notice on a normal visit; guests can leave and register', (
      tester,
    ) async {
      await pumpAuth(tester, const LoginScreen());
      expect(find.text(Strings.sessionExpired), findsNothing);
      expect(find.text(Strings.loginContinueAsGuest), findsOneWidget);
      await tapText(tester, Strings.loginRegister);
      expect(find.text('MARK-register'), findsOneWidget);
    });

    testWidgets('forgot password explains the store phone flow', (
      tester,
    ) async {
      await pumpAuth(tester, const LoginScreen());
      await tapText(tester, Strings.loginForgot);
      expect(find.text(Strings.forgotBody), findsOneWidget);
      // No SUPPORT_* configured in tests: no contact buttons.
      expect(find.text(Strings.forgotCall), findsNothing);
      expect(find.text(Strings.forgotWhatsapp), findsNothing);
      await tapText(tester, Strings.close);
      expect(find.text(Strings.forgotBody), findsNothing);
    });
  });

  group('google button (dev scaffolding)', () {
    testWidgets('dev service shows the dev-labelled button', (tester) async {
      await pumpAuth(tester, const LoginScreen(), google: FakeGoogle());
      expect(find.text(Strings.googleDev), findsOneWidget);
      expect(find.text(Strings.authOr), findsOneWidget);
    });

    testWidgets('real service shows the normal label', (tester) async {
      await pumpAuth(
        tester,
        const LoginScreen(),
        google: FakeGoogle(kind: GoogleAuthKind.real),
      );
      expect(find.text(Strings.googleContinue), findsOneWidget);
      expect(find.text(Strings.googleDev), findsNothing);
    });

    testWidgets('no Google at all when it is not offered', (tester) async {
      await pumpAuth(
        tester,
        const LoginScreen(),
        google: FakeGoogle(kind: GoogleAuthKind.none),
      );
      expect(find.text(Strings.googleDev), findsNothing);
      expect(find.text(Strings.googleContinue), findsNothing);
      expect(find.text(Strings.authOr), findsNothing);
    });

    testWidgets('a known Google account signs in', (tester) async {
      final g = FakeGoogle(token: 'dev-google|abc|e@x.test|n');
      await pumpAuth(tester, const LoginScreen(), google: g);
      await tapText(tester, Strings.googleDev);
      expect(fake.bodies['google'], {'id_token': 'dev-google|abc|e@x.test|n'});
      expect(session.state.isAuthenticated, isTrue);
    });

    testWidgets(
      'a new Google account goes to complete-profile with its signup token',
      (tester) async {
        fake.onGoogle = () async =>
            const GoogleNeedsProfile(signupToken: 'tok-9', name: 'سارة');
        await pumpAuth(tester, const LoginScreen());
        await tapText(tester, Strings.googleDev);
        expect(find.text('MARK-complete:tok-9'), findsOneWidget);
        expect(session.state.isAuthenticated, isFalse);
      },
    );

    testWidgets('a rejected Google token shows the backend message', (
      tester,
    ) async {
      fake.onGoogle = () async =>
          throw apiError('GOOGLE_TOKEN_INVALID', status: 401);
      await pumpAuth(tester, const LoginScreen());
      await tapText(tester, Strings.googleDev);
      expect(find.text('خادم: GOOGLE_TOKEN_INVALID'), findsOneWidget);
    });
  });

  /// Phone step -> code step -> (register) name + password step.
  Future<void> sendCode(WidgetTester tester, {String phone = '0933123456'}) async {
    await type(tester, Strings.fieldWhatsapp, phone);
    await tapText(tester, Strings.otpSend);
  }

  Future<void> enterCode(WidgetTester tester, String code) async {
    await tester.enterText(field(Strings.otpCodeLabel), code);
    await tester.pumpAndSettle();
  }

  Future<void> reachDetails(WidgetTester tester) async {
    await pumpAuth(tester, const RegisterScreen());
    await sendCode(tester);
    await enterCode(tester, '123456');
  }

  group('register screen: phone step', () {
    testWidgets('starts with the phone only and asks if the channel is up', (
      tester,
    ) async {
      await pumpAuth(tester, const RegisterScreen());
      expect(fake.calls, ['otpStatus']);
      expect(find.text(Strings.otpRegisterPhoneLead), findsOneWidget);
      expect(field(Strings.fieldWhatsapp), findsOneWidget);
      expect(field(Strings.fieldName), findsNothing);
      expect(find.text(Strings.fieldPassword), findsNothing);
      expect(find.widgetWithText(FilledButton, Strings.otpSend), findsOneWidget);
    });

    testWidgets('an invalid phone shows the error and sends nothing', (
      tester,
    ) async {
      await pumpAuth(tester, const RegisterScreen());
      await sendCode(tester, phone: '12');
      expect(find.text(Strings.errPhoneInvalid), findsOneWidget);
      expect(fake.count('requestOtp'), 0);
    });

    testWidgets('sending goes to the code step with the phone and a countdown', (
      tester,
    ) async {
      await pumpAuth(tester, const RegisterScreen());
      await sendCode(tester);
      expect(fake.bodies['requestOtp'], {
        'phone': '+963933123456',
        'signup_token': null,
      });
      expect(find.text(Strings.otpSentTo('+963933123456')), findsOneWidget);
      expect(field(Strings.otpCodeLabel), findsOneWidget);
      expect(find.text(Strings.otpResendIn(60)), findsOneWidget);
    });

    testWidgets('a paused channel shows the notice instead of the phone step', (
      tester,
    ) async {
      fake.onOtpStatus = () async =>
          const OtpStatus(available: false, message: 'التسجيل متوقف الآن');
      await pumpAuth(tester, const RegisterScreen());
      expect(find.text(Strings.otpPausedTitle), findsOneWidget);
      expect(find.text('التسجيل متوقف الآن'), findsOneWidget);
      expect(field(Strings.fieldWhatsapp), findsNothing);
      expect(find.text(Strings.otpSend), findsNothing);
    });

    testWidgets('a phone of another account offers to log in', (tester) async {
      fake.onRequestOtp = () async => throw apiError('PHONE_TAKEN', status: 409);
      await pumpAuth(tester, const RegisterScreen());
      await sendCode(tester);
      expect(find.text('خادم: PHONE_TAKEN'), findsOneWidget);
      expect(field(Strings.otpCodeLabel), findsNothing);
      // The link under the phone and the footer share one label.
      expect(find.text(Strings.loginInstead), findsNWidgets(2));
      await tester.tap(find.text(Strings.loginInstead).first);
      await tester.pumpAndSettle();
      expect(find.text('MARK-login'), findsOneWidget);
    });

    testWidgets('a number without WhatsApp is explained', (tester) async {
      fake.onRequestOtp = () async => throw apiError('PHONE_NOT_ON_WHATSAPP');
      await pumpAuth(tester, const RegisterScreen());
      await sendCode(tester);
      expect(find.text('خادم: PHONE_NOT_ON_WHATSAPP'), findsOneWidget);
      expect(find.text(Strings.otpSend), findsOneWidget);
    });

    testWidgets('OTP_UNAVAILABLE shows its message on the phone step', (
      tester,
    ) async {
      fake.onRequestOtp = () async =>
          throw apiError('OTP_UNAVAILABLE', status: 503);
      await pumpAuth(tester, const RegisterScreen());
      await sendCode(tester);
      expect(find.text('خادم: OTP_UNAVAILABLE'), findsOneWidget);
      expect(field(Strings.otpCodeLabel), findsNothing);
    });

    testWidgets('requesting again too soon shows a countdown on the button', (
      tester,
    ) async {
      fake.onRequestOtp = () async => throw apiError(
        'OTP_RESEND_TOO_SOON',
        status: 429,
        retryAfter: const Duration(seconds: 30),
      );
      await pumpAuth(tester, const RegisterScreen());
      await sendCode(tester);
      expect(find.text('خادم: OTP_RESEND_TOO_SOON'), findsOneWidget);
      expect(find.text(Strings.otpResendIn(30)), findsOneWidget);
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, Strings.otpResendIn(30)),
      );
      expect(button.onPressed, isNull);
      expect(fake.count('requestOtp'), 1);
    });
  });

  group('register screen: code step', () {
    testWidgets('a wrong code is explained, the field is cleared, retry works', (
      tester,
    ) async {
      fake.onVerifyOtp = () async => throw apiError('OTP_INVALID');
      await pumpAuth(tester, const RegisterScreen());
      await sendCode(tester);
      await enterCode(tester, '000000');
      expect(find.text('خادم: OTP_INVALID'), findsOneWidget);
      expect(
        tester.widget<TextField>(field(Strings.otpCodeLabel)).controller!.text,
        isEmpty,
      );
      expect(field(Strings.fieldName), findsNothing);

      fake.onVerifyOtp = () async =>
          const OtpVerified(token: 'vt-2', expiresIn: 600);
      await enterCode(tester, '123456');
      expect(field(Strings.fieldName), findsOneWidget);
    });

    testWidgets('an expired code asks for a new one', (tester) async {
      fake.onRequestOtp = () async => testChallenge(resendAfter: 0);
      fake.onVerifyOtp = () async => throw apiError('OTP_EXPIRED');
      await pumpAuth(tester, const RegisterScreen());
      await sendCode(tester);
      await enterCode(tester, '123456');
      expect(find.text('خادم: OTP_EXPIRED'), findsOneWidget);
      expect(find.text(Strings.otpVerify), findsNothing);

      await tapText(tester, Strings.otpResendNew);
      expect(fake.count('requestOtp'), 2);
      expect(find.text('خادم: OTP_EXPIRED'), findsNothing);
      expect(find.text(Strings.otpVerify), findsOneWidget);
    });

    testWidgets('too many wrong attempts lock the code until a new one', (
      tester,
    ) async {
      fake.onRequestOtp = () async => testChallenge(resendAfter: 0);
      fake.onVerifyOtp = () async =>
          throw apiError('OTP_TOO_MANY_ATTEMPTS', status: 429);
      await pumpAuth(tester, const RegisterScreen());
      await sendCode(tester);
      await enterCode(tester, '123456');
      expect(find.text('خادم: OTP_TOO_MANY_ATTEMPTS'), findsOneWidget);
      expect(
        tester.widget<TextField>(field(Strings.otpCodeLabel)).enabled,
        isFalse,
      );
      expect(find.text(Strings.otpResendNew), findsOneWidget);
    });

    testWidgets('resending too soon starts the countdown the backend asked for', (
      tester,
    ) async {
      fake.onRequestOtp = () async => testChallenge(resendAfter: 0);
      await pumpAuth(tester, const RegisterScreen());
      await sendCode(tester);
      fake.onRequestOtp = () async => throw apiError(
        'OTP_RESEND_TOO_SOON',
        status: 429,
        retryAfter: const Duration(seconds: 30),
      );
      await tapText(tester, Strings.otpResend);
      expect(find.text('خادم: OTP_RESEND_TOO_SOON'), findsOneWidget);
      expect(find.text(Strings.otpResendIn(30)), findsOneWidget);
    });

    testWidgets('the number can be changed from the code step', (tester) async {
      await pumpAuth(tester, const RegisterScreen());
      await sendCode(tester);
      await tapText(tester, Strings.otpChangeNumber);
      expect(field(Strings.fieldWhatsapp), findsOneWidget);
      expect(field(Strings.otpCodeLabel), findsNothing);
      // The same phone is still cooling down; the button says so.
      expect(find.text(Strings.otpResendIn(60)), findsOneWidget);
    });
  });

  group('register screen: name and password step', () {
    testWidgets('only appears after the code, and shows the verified phone', (
      tester,
    ) async {
      await reachDetails(tester);
      expect(find.text(Strings.registerStepDetailsLead), findsOneWidget);
      expect(find.text('+963933123456'), findsOneWidget);
      expect(field(Strings.fieldName), findsOneWidget);
      expect(field(Strings.fieldWhatsapp), findsNothing);
      expect(fake.bodies['verifyOtp'], {
        'challenge_id': 'ch-1',
        'code': '123456',
      });
    });

    testWidgets('live hints follow the backend password rules', (tester) async {
      await reachDetails(tester);
      expect(ruleStates(tester), [false, false, false]);

      await type(tester, Strings.fieldPassword, 'abc');
      expect(ruleStates(tester), [
        false,
        true,
        true,
      ]); // short, but not digits, not phone

      await type(tester, Strings.fieldPassword, '12345678');
      expect(ruleStates(tester), [
        true,
        false,
        true,
      ]); // long enough, digits only

      await type(tester, Strings.fieldPassword, 'abcd1234');
      expect(ruleStates(tester), [true, true, true]);
    });

    testWidgets('the "not your phone" rule uses the verified phone', (
      tester,
    ) async {
      await reachDetails(tester);
      await type(tester, Strings.fieldPassword, '0933123456');
      expect(ruleStates(tester)[2], isFalse);
      await type(tester, Strings.fieldPassword, '0933123456x');
      expect(ruleStates(tester)[2], isTrue);
    });

    testWidgets(
      'invalid input shows the field errors and does not call the backend',
      (tester) async {
        await reachDetails(tester);
        await type(tester, Strings.fieldPassword, '12345678');
        await tapText(tester, Strings.registerSubmit);
        expect(find.text(Strings.errNameRequired), findsOneWidget);
        expect(find.text(Strings.errPasswordDigits), findsOneWidget);
        expect(fake.count('register'), 0);
      },
    );

    testWidgets('registers with the verification token and signs in', (
      tester,
    ) async {
      await reachDetails(tester);
      await type(tester, Strings.fieldName, 'ليلى أحمد');
      await type(tester, Strings.fieldPassword, 'secret123');
      await tapText(tester, Strings.registerSubmit);
      expect(fake.bodies['register'], {
        'name': 'ليلى أحمد',
        'phone': '+963933123456',
        'password': 'secret123',
        'phone_verification_token': 'vt-1',
      });
      expect(session.state.isAuthenticated, isTrue);
    });

    testWidgets('a backend weak-password rejection is shown under the password', (
      tester,
    ) async {
      fake.onRegister = () async => throw apiError('WEAK_PASSWORD', status: 422);
      await reachDetails(tester);
      await type(tester, Strings.fieldName, 'ليلى');
      await type(tester, Strings.fieldPassword, 'secret123');
      await tapText(tester, Strings.registerSubmit);
      expect(find.text('خادم: WEAK_PASSWORD'), findsOneWidget);
      expect(field(Strings.fieldPassword), findsOneWidget); // still on the step
    });

    testWidgets('a refused token (PHONE_NOT_VERIFIED) goes back to the phone step', (
      tester,
    ) async {
      fake.onRegister = () async =>
          throw apiError('PHONE_NOT_VERIFIED', status: 422);
      await reachDetails(tester);
      await type(tester, Strings.fieldName, 'ليلى');
      await type(tester, Strings.fieldPassword, 'secret123');
      await tapText(tester, Strings.registerSubmit);
      expect(field(Strings.fieldWhatsapp), findsOneWidget);
      expect(find.text('خادم: PHONE_NOT_VERIFIED'), findsOneWidget);
      expect(session.state.isAuthenticated, isFalse);
    });

    testWidgets('a phone taken in the meantime goes back to the phone step', (
      tester,
    ) async {
      fake.onRegister = () async => throw apiError('PHONE_TAKEN', status: 409);
      await reachDetails(tester);
      await type(tester, Strings.fieldName, 'ليلى');
      await type(tester, Strings.fieldPassword, 'secret123');
      await tapText(tester, Strings.registerSubmit);
      expect(field(Strings.fieldWhatsapp), findsOneWidget);
      expect(find.text('خادم: PHONE_TAKEN'), findsOneWidget);
    });

    testWidgets('an existing Google account offers to log in instead', (
      tester,
    ) async {
      fake.onRegister = () async =>
          throw apiError('ALREADY_REGISTERED', status: 409);
      await reachDetails(tester);
      await type(tester, Strings.fieldName, 'ليلى');
      await type(tester, Strings.fieldPassword, 'secret123');
      await tapText(tester, Strings.registerSubmit);
      expect(find.text('خادم: ALREADY_REGISTERED'), findsOneWidget);
      expect(find.text(Strings.loginInstead), findsOneWidget);
    });
  });

  group('complete profile', () {
    const profile = GoogleNeedsProfile(
      signupToken: 'signup-1',
      name: 'سارة',
      email: 's@x.test',
    );

    testWidgets('is prefilled from Google and shows the account', (
      tester,
    ) async {
      await pumpAuth(tester, const CompleteProfileScreen(profile: profile));
      expect(
        tester.widget<TextField>(field(Strings.fieldName)).controller!.text,
        'سارة',
      );
      expect(find.textContaining('s@x.test'), findsOneWidget);
    });

    testWidgets('needs a name and a phone before any code is sent', (
      tester,
    ) async {
      await pumpAuth(tester, const CompleteProfileScreen(profile: profile));
      await tapText(tester, Strings.otpSend);
      expect(find.text(Strings.errPhoneRequired), findsOneWidget);

      await tester.enterText(field(Strings.fieldName), ' ');
      await type(tester, Strings.fieldWhatsapp, '0933123456');
      await tapText(tester, Strings.otpSend);
      expect(find.text(Strings.errNameRequired), findsOneWidget);
      expect(fake.count('requestOtp'), 0);
    });

    testWidgets('verifies the phone, then completes with both tokens', (
      tester,
    ) async {
      await pumpAuth(tester, const CompleteProfileScreen(profile: profile));
      await sendCode(tester);
      // The signup token travels with the code request.
      expect(fake.bodies['requestOtp'], {
        'phone': '+963933123456',
        'signup_token': 'signup-1',
      });
      expect(fake.count('complete'), 0);

      await enterCode(tester, '123456');
      expect(fake.bodies['complete'], {
        'signup_token': 'signup-1',
        'name': 'سارة',
        'phone': '+963933123456',
        'phone_verification_token': 'vt-1',
      });
      expect(session.state.isAuthenticated, isTrue);
    });

    testWidgets('an expired signup token on the code request asks to start again', (
      tester,
    ) async {
      fake.onRequestOtp = () async => throw apiError('TOKEN_EXPIRED', status: 401);
      await pumpAuth(tester, const CompleteProfileScreen(profile: profile));
      await sendCode(tester);
      expect(find.text(Strings.completeRestart), findsOneWidget);
      await tapText(tester, Strings.completeRestart);
      expect(find.text('MARK-login'), findsOneWidget);
    });

    testWidgets('an expired signup token on the last call asks to start again', (
      tester,
    ) async {
      fake.onComplete = () async =>
          throw apiError('TOKEN_EXPIRED', status: 401);
      await pumpAuth(tester, const CompleteProfileScreen(profile: profile));
      await sendCode(tester);
      await enterCode(tester, '123456');
      expect(find.text(Strings.completeRestart), findsOneWidget);
      await tapText(tester, Strings.completeRestart);
      expect(find.text('MARK-login'), findsOneWidget);
    });

    testWidgets('a refused token goes back to the phone step with the reason', (
      tester,
    ) async {
      fake.onComplete = () async =>
          throw apiError('PHONE_NOT_VERIFIED', status: 422);
      await pumpAuth(tester, const CompleteProfileScreen(profile: profile));
      await sendCode(tester);
      await enterCode(tester, '123456');
      expect(field(Strings.fieldWhatsapp), findsOneWidget);
      expect(find.text('خادم: PHONE_NOT_VERIFIED'), findsOneWidget);
    });

    testWidgets('a wrong code keeps the user on the code step', (tester) async {
      fake.onVerifyOtp = () async => throw apiError('OTP_INVALID');
      await pumpAuth(tester, const CompleteProfileScreen(profile: profile));
      await sendCode(tester);
      await enterCode(tester, '000000');
      expect(find.text('خادم: OTP_INVALID'), findsOneWidget);
      expect(fake.count('complete'), 0);
    });
  });

  group('link google screen', () {
    const link = GoogleNeedsLink(
      linkToken: 'link-1',
      name: 'سارة',
      email: 's@x.test',
    );

    testWidgets('explains, shows the account and needs a password', (
      tester,
    ) async {
      await pumpAuth(tester, const LinkGoogleScreen(link: link));
      expect(find.text(Strings.linkLead), findsOneWidget);
      expect(find.textContaining('s@x.test'), findsOneWidget);
      await tapText(tester, Strings.linkSubmit);
      expect(find.text(Strings.errPasswordRequired), findsOneWidget);
      expect(fake.calls, isEmpty);
    });

    testWidgets('confirming the password links and signs in', (tester) async {
      await pumpAuth(tester, const LinkGoogleScreen(link: link));
      await type(tester, Strings.fieldPassword, 'secret123');
      await tapText(tester, Strings.linkSubmit);
      expect(fake.bodies['link'], {
        'link_token': 'link-1',
        'password': 'secret123',
      });
      expect(session.state.isAuthenticated, isTrue);
    });

    testWidgets('a wrong password shows under the field and stays', (
      tester,
    ) async {
      fake.onLink = () async =>
          throw apiError('GOOGLE_LINK_PASSWORD_INCORRECT', status: 401);
      await pumpAuth(tester, const LinkGoogleScreen(link: link));
      await type(tester, Strings.fieldPassword, 'wrong-pass');
      await tapText(tester, Strings.linkSubmit);
      expect(find.text('خادم: GOOGLE_LINK_PASSWORD_INCORRECT'), findsOneWidget);
      expect(session.state.isAuthenticated, isFalse);
    });

    testWidgets('an expired link token asks to start again', (tester) async {
      fake.onLink = () async => throw apiError('TOKEN_EXPIRED', status: 401);
      await pumpAuth(tester, const LinkGoogleScreen(link: link));
      await type(tester, Strings.fieldPassword, 'secret123');
      await tapText(tester, Strings.linkSubmit);
      await tapText(tester, Strings.completeRestart);
      expect(find.text('MARK-login'), findsOneWidget);
    });
  });

  group('change password screen', () {
    testWidgets('forced: explains, has no back button, offers logout', (
      tester,
    ) async {
      await session.signIn(testPair(user: testUser(mustChange: true)));
      await pumpAuth(tester, const ChangePasswordScreen());
      expect(find.text(Strings.changeForcedNote), findsOneWidget);
      expect(find.text(Strings.fieldTemporaryPassword), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
      await tapText(tester, Strings.logout);
      expect(session.state.isAuthenticated, isFalse);
    });

    testWidgets('validates strength, confirmation and difference', (
      tester,
    ) async {
      await session.signIn(testPair(user: testUser(mustChange: true)));
      await pumpAuth(tester, const ChangePasswordScreen());
      await type(tester, Strings.fieldTemporaryPassword, 'temp-pass1');
      await type(tester, Strings.fieldNewPassword, 'abc');
      await type(tester, Strings.fieldConfirmPassword, 'abd');
      await tapText(tester, Strings.changeSubmit);
      expect(find.text(Strings.errPasswordShort), findsOneWidget);
      expect(find.text(Strings.errConfirmMismatch), findsOneWidget);
      expect(fake.calls, isNot(contains('change')));
    });

    testWidgets('changes the password and clears the forced flag', (
      tester,
    ) async {
      await session.signIn(testPair(user: testUser(mustChange: true)));
      fake.onChange = () async => testPair(refresh: 'refresh-2');
      await pumpAuth(tester, const ChangePasswordScreen());
      await type(tester, Strings.fieldTemporaryPassword, 'temp-pass1');
      await type(tester, Strings.fieldNewPassword, 'brand-new-1');
      await type(tester, Strings.fieldConfirmPassword, 'brand-new-1');
      await tapText(tester, Strings.changeSubmit);
      expect(fake.bodies['change'], {
        'current_password': 'temp-pass1',
        'new_password': 'brand-new-1',
      });
      expect(session.state.mustChangePassword, isFalse);
      expect(storage.tokens!.refreshToken, 'refresh-2');
    });

    testWidgets('a wrong temporary password is shown on that field', (
      tester,
    ) async {
      await session.signIn(testPair(user: testUser(mustChange: true)));
      fake.onChange = () async =>
          throw apiError('CURRENT_PASSWORD_INCORRECT', status: 401);
      await pumpAuth(tester, const ChangePasswordScreen());
      await type(tester, Strings.fieldTemporaryPassword, 'nope-nope');
      await type(tester, Strings.fieldNewPassword, 'brand-new-1');
      await type(tester, Strings.fieldConfirmPassword, 'brand-new-1');
      await tapText(tester, Strings.changeSubmit);
      expect(find.text('خادم: CURRENT_PASSWORD_INCORRECT'), findsOneWidget);
      expect(session.state.mustChangePassword, isTrue);
    });
  });
}
