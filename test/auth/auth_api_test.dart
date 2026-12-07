import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/network/auth_interceptor.dart';
import 'package:lamsa_app/features/auth/data/auth_api.dart';
import 'package:lamsa_app/features/auth/data/models/google_auth_result.dart';

const _user = {
  'id': 1,
  'name': 'ليلى',
  'phone': '+963933123456',
  'email': null,
  'role': 'customer',
  'auth_provider': 'phone',
  'must_change_password': false,
  'created_at': '2026-10-22T17:00:00',
};

const _pair = {
  'access_token': 'a',
  'refresh_token': 'r',
  'token_type': 'bearer',
  'expires_in': 900,
  'refresh_expires_in': 5184000,
  'user': _user,
};

class _Adapter implements HttpClientAdapter {
  _Adapter(this.body, [this.status = 200]);

  final Object body;
  final int status;
  RequestOptions? last;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    last = options;
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

AuthApi apiWith(HttpClientAdapter adapter) => AuthApi(
  Dio(BaseOptions(baseUrl: 'http://x/api/v1'))..httpClientAdapter = adapter,
  now: () => DateTime.utc(2026),
);

void main() {
  test(
    'login posts phone + password anonymously and parses the pair',
    () async {
      final adapter = _Adapter(_pair);
      final pair = await apiWith(adapter)
          .login(phone: '+963933123456', password: 'secret123');
      expect(adapter.last!.path, '/auth/login');
      expect(adapter.last!.data, {
        'phone': '+963933123456',
        'password': 'secret123',
      });
      expect(adapter.last!.extra[AuthExtra.noAuth], isTrue);
      expect(pair.user.name, 'ليلى');
      expect(pair.user.mustChangePassword, isFalse);
      expect(pair.refreshExpiresIn, 5184000);
    },
  );

  test(
    'register sends name, phone, password (and device name when given)',
    () async {
      final adapter = _Adapter(_pair, 201);
      await apiWith(adapter).register(
        name: 'ليلى',
        phone: '+963933123456',
        password: 'secret123',
        phoneVerificationToken: 'vt-1',
        deviceName: 'Pixel',
      );
      expect(adapter.last!.path, '/auth/register');
      expect(adapter.last!.data, {
        'name': 'ليلى',
        'phone': '+963933123456',
        'password': 'secret123',
        'phone_verification_token': 'vt-1',
        'device_name': 'Pixel',
      });
    },
  );

  test('google returns tokens for a known account', () async {
    final adapter = _Adapter({'registered': true, 'tokens': _pair});
    final r = await apiWith(adapter).loginWithGoogle(idToken: 'tok');
    expect(adapter.last!.path, '/auth/google');
    expect(adapter.last!.data, {'id_token': 'tok'});
    expect(r, isA<GoogleRegistered>());
  });

  test(
    'google returns a signup token + prefilled profile for a new account',
    () async {
      final adapter = _Adapter({
        'registered': false,
        'signup_token': 'signup-1',
        'profile': {'email': 'a@b.c', 'name': 'سارة'},
      });
      final r = await apiWith(adapter).loginWithGoogle(idToken: 'tok');
      expect(r, isA<GoogleNeedsProfile>());
      final need = r as GoogleNeedsProfile;
      expect(need.signupToken, 'signup-1');
      expect(need.name, 'سارة');
      expect(need.email, 'a@b.c');
    },
  );

  test('google returns a link token when a phone account has the email', () async {
    final adapter = _Adapter({
      'registered': false,
      'link_required': true,
      'link_token': 'link-1',
      'signup_token': null,
      'profile': {'email': 'a@b.c', 'name': 'سارة'},
    });
    final r = await apiWith(adapter).loginWithGoogle(idToken: 'tok');
    expect(r, isA<GoogleNeedsLink>());
    final need = r as GoogleNeedsLink;
    expect(need.linkToken, 'link-1');
    expect(need.email, 'a@b.c');
    expect(need.name, 'سارة');
  });

  test('link posts the link token and the password', () async {
    final adapter = _Adapter(_pair);
    final pair = await apiWith(adapter).linkGoogle(
      linkToken: 'link-1',
      password: 'secret123',
      deviceName: 'Pixel',
    );
    expect(adapter.last!.path, '/auth/google/link');
    expect(adapter.last!.data, {
      'link_token': 'link-1',
      'password': 'secret123',
      'device_name': 'Pixel',
    });
    expect(pair.accessToken, isNotEmpty);
  });

  test('complete posts the signup token with name and phone', () async {
    final adapter = _Adapter(_pair, 201);
    await apiWith(adapter).completeGoogleSignup(
      signupToken: 's',
      name: 'سارة',
      phone: '+963933123456',
      phoneVerificationToken: 'vt-1',
    );
    expect(adapter.last!.path, '/auth/google/complete');
    expect(adapter.last!.data, {
      'signup_token': 's',
      'name': 'سارة',
      'phone': '+963933123456',
      'phone_verification_token': 'vt-1',
    });
  });

  group('phone verification', () {
    const challenge = {
      'challenge_id': 'ch-1',
      'expires_in': 300,
      'resend_after': 60,
    };

    test('request posts the phone anonymously and parses the challenge', () async {
      final adapter = _Adapter(challenge, 202);
      final c = await apiWith(adapter).requestPhoneOtp(phone: '+963933123456');
      expect(adapter.last!.path, '/auth/phone-otp/request');
      expect(adapter.last!.data, {'phone': '+963933123456'});
      expect(adapter.last!.extra[AuthExtra.noAuth], isTrue);
      expect(c.challengeId, 'ch-1');
      expect(c.expiresIn, 300);
      expect(c.resendAfter, 60);
    });

    test('a Google signup adds its signup token to the same request', () async {
      final adapter = _Adapter(challenge, 202);
      await apiWith(adapter).requestPhoneOtp(
        phone: '+963933123456',
        signupToken: 'signup-1',
      );
      expect(adapter.last!.path, '/auth/phone-otp/request');
      expect(adapter.last!.data, {
        'phone': '+963933123456',
        'signup_token': 'signup-1',
      });
    });

    test('the phone-change request is authenticated', () async {
      final adapter = _Adapter(challenge, 202);
      await apiWith(adapter).requestPhoneChangeOtp(phone: '+963944000111');
      expect(adapter.last!.path, '/users/me/phone/otp/request');
      expect(adapter.last!.data, {'phone': '+963944000111'});
      expect(adapter.last!.extra[AuthExtra.noAuth], isNot(true));
    });

    test('verify posts challenge_id + code (not the phone) and returns the token', () async {
      final adapter = _Adapter({'verification_token': 'vt-1', 'expires_in': 600});
      final v = await apiWith(adapter)
          .verifyPhoneOtp(challengeId: 'ch-1', code: '123456');
      expect(adapter.last!.path, '/auth/phone-otp/verify');
      expect(adapter.last!.data, {'challenge_id': 'ch-1', 'code': '123456'});
      expect(adapter.last!.extra[AuthExtra.noAuth], isTrue);
      expect(v.token, 'vt-1');
      expect(v.expiresIn, 600);
    });

    test('status reads whether the channel is up', () async {
      final adapter = _Adapter({'available': false, 'message': 'متوقف'});
      final s = await apiWith(adapter).phoneOtpStatus();
      expect(adapter.last!.method, 'GET');
      expect(adapter.last!.path, '/auth/phone-otp/status');
      expect(s.available, isFalse);
      expect(s.message, 'متوقف');
    });
  });

  test(
    'change password is authenticated (no noAuth flag) and returns a new pair',
    () async {
      final adapter = _Adapter(_pair);
      final pair = await apiWith(adapter)
          .changePassword(currentPassword: 'temp', newPassword: 'new-secret1');
      expect(adapter.last!.path, '/auth/password/change');
      expect(adapter.last!.data, {
        'current_password': 'temp',
        'new_password': 'new-secret1',
      });
      expect(adapter.last!.extra[AuthExtra.noAuth], isNot(true));
      expect(pair.accessToken, 'a');
    },
  );

  test(
    'logout sends the refresh token; refresh yields storable tokens',
    () async {
      final adapter = _Adapter(_pair);
      final api = apiWith(adapter);
      final stored = await api.refresh('old-refresh');
      expect(adapter.last!.data, {'refresh_token': 'old-refresh'});
      expect(stored.refreshToken, 'r');
      expect(
        stored.accessExpiresAt,
        DateTime.utc(2026).add(const Duration(seconds: 900)),
      );
      await api.logout('r');
      expect(adapter.last!.path, '/auth/logout');
      expect(adapter.last!.data, {'refresh_token': 'r'});
    },
  );

  test('me parses must_change_password', () async {
    final adapter = _Adapter({..._user, 'must_change_password': true});
    final u = await apiWith(adapter).me();
    expect(u.mustChangePassword, isTrue);
  });
}
