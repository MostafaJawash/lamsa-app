import 'package:lamsa_app/app.dart';
import 'package:lamsa_app/core/realtime/realtime_hub.dart';
import 'package:lamsa_app/core/storage/token_storage.dart';
import 'package:lamsa_app/features/account/data/addresses_api.dart';
import 'package:lamsa_app/features/account/data/addresses_repository.dart';
import 'package:lamsa_app/features/auth/cubit/session_cubit.dart';
import 'package:lamsa_app/features/auth/data/auth_api.dart';
import 'package:lamsa_app/features/auth/data/google_auth_service.dart';
import 'package:lamsa_app/features/auth/data/guest_data_merger.dart';
import 'package:lamsa_app/features/auth/data/models/auth_user.dart';
import 'package:lamsa_app/features/auth/data/models/google_auth_result.dart';
import 'package:lamsa_app/features/auth/data/models/otp_models.dart';
import 'package:lamsa_app/features/auth/data/models/token_pair.dart';
import 'package:lamsa_app/features/cart/cubit/cart_cubit.dart';
import 'package:lamsa_app/features/cart/data/cart_api.dart';
import 'package:lamsa_app/features/cart/data/guest_store.dart';
import 'package:lamsa_app/features/catalog/data/catalog_repository.dart';
import 'package:lamsa_app/features/favorites/cubit/favorites_cubit.dart';
import 'package:lamsa_app/features/favorites/presentation/favorites_screen.dart';
import 'package:lamsa_app/features/notifications/cubit/unread_cubit.dart';
import 'package:lamsa_app/features/notifications/data/devices_api.dart';
import 'package:lamsa_app/features/notifications/data/notifications_api.dart';
import 'package:lamsa_app/features/notifications/data/push_coordinator.dart';
import 'package:lamsa_app/features/notifications/data/push_service.dart';
import 'package:lamsa_app/features/notifications/data/push_store.dart';
import 'package:lamsa_app/features/orders/data/orders_api.dart';
import 'package:mocktail/mocktail.dart';

import '../cart/cart_fakes.dart';
import '../catalog/catalog_fakes.dart';
import '../notifications/notification_fakes.dart';

AuthUser testUser({
  bool mustChange = false,
  String provider = 'phone',
  String name = 'ليلى',
  String phone = '+963933123456',
  String? email,
}) => AuthUser(
  id: 1,
  name: name,
  phone: phone,
  email: email,
  role: 'customer',
  authProvider: provider,
  mustChangePassword: mustChange,
);

TokenPair testPair({
  AuthUser? user,
  String access = 'access-1',
  String refresh = 'refresh-1',
}) => TokenPair(
  accessToken: access,
  refreshToken: refresh,
  tokenType: 'bearer',
  expiresIn: 900,
  refreshExpiresIn: 5184000,
  user: user ?? testUser(),
);

class MemoryTokenStorage implements TokenStorage {
  MemoryTokenStorage([this.tokens]);

  StoredTokens? tokens;

  @override
  Future<StoredTokens?> read() async => tokens;

  @override
  Future<void> write(StoredTokens t) async => tokens = t;

  @override
  Future<void> clear() async => tokens = null;
}

OtpChallenge testChallenge({int resendAfter = 60}) => OtpChallenge(
  challengeId: 'ch-1',
  expiresIn: 300,
  resendAfter: resendAfter,
);

StoredTokens storedTokens() => StoredTokens(
  accessToken: 'a',
  refreshToken: 'r',
  accessExpiresAt: DateTime.now().add(const Duration(minutes: 10)),
);

/// Hand-written fake of the auth API: serves configured answers, records calls.
class FakeAuthApi implements AuthApi {
  final calls = <String>[];
  final bodies = <String, Map<String, Object?>>{};

  Future<TokenPair> Function()? onLogin;
  Future<TokenPair> Function()? onRegister;
  Future<GoogleAuthResult> Function()? onGoogle;
  Future<TokenPair> Function()? onComplete;
  Future<TokenPair> Function()? onLink;
  Future<TokenPair> Function()? onChange;
  Future<AuthUser> Function()? onMe;
  Future<AuthUser> Function()? onUpdateProfile;
  Future<AuthUser> Function()? onChangePhone;
  Future<OtpChallenge> Function()? onRequestOtp;
  Future<OtpChallenge> Function()? onRequestChangeOtp;
  Future<OtpVerified> Function()? onVerifyOtp;
  Future<OtpStatus> Function()? onOtpStatus;

  void _log(String name, Map<String, Object?> body) {
    calls.add(name);
    bodies[name] = body;
  }

  int count(String name) => calls.where((c) => c == name).length;

  @override
  Future<AuthUser> updateProfile({String? name, String? email}) async {
    _log('updateProfile', {'name': name, 'email': email});
    return (onUpdateProfile ?? () async => testUser())();
  }

  @override
  Future<AuthUser> changePhone({
    required String phone,
    required String phoneVerificationToken,
    String? currentPassword,
  }) async {
    _log('changePhone', {
      'phone': phone,
      'phone_verification_token': phoneVerificationToken,
      'current_password': currentPassword,
    });
    return (onChangePhone ?? () async => testUser())();
  }

  @override
  Future<OtpChallenge> requestPhoneOtp({
    required String phone,
    String? signupToken,
  }) async {
    _log('requestOtp', {'phone': phone, 'signup_token': signupToken});
    return (onRequestOtp ?? () async => testChallenge())();
  }

  @override
  Future<OtpChallenge> requestPhoneChangeOtp({required String phone}) async {
    _log('requestChangeOtp', {'phone': phone});
    return (onRequestChangeOtp ?? () async => testChallenge())();
  }

  @override
  Future<OtpVerified> verifyPhoneOtp({
    required String challengeId,
    required String code,
  }) async {
    _log('verifyOtp', {'challenge_id': challengeId, 'code': code});
    return (onVerifyOtp ??
        () async => const OtpVerified(token: 'vt-1', expiresIn: 600))();
  }

  @override
  Future<OtpStatus> phoneOtpStatus() async {
    calls.add('otpStatus');
    return (onOtpStatus ?? () async => const OtpStatus(available: true))();
  }

  @override
  Future<TokenPair> login({
    required String phone,
    required String password,
    String? deviceName,
  }) async {
    _log('login', {'phone': phone, 'password': password});
    return (onLogin ?? () async => testPair())();
  }

  @override
  Future<TokenPair> register({
    required String name,
    required String phone,
    required String password,
    required String phoneVerificationToken,
    String? deviceName,
  }) async {
    _log('register', {
      'name': name,
      'phone': phone,
      'password': password,
      'phone_verification_token': phoneVerificationToken,
    });
    return (onRegister ?? () async => testPair())();
  }

  @override
  Future<GoogleAuthResult> loginWithGoogle({
    required String idToken,
    String? deviceName,
  }) async {
    _log('google', {'id_token': idToken});
    return (onGoogle ?? () async => GoogleRegistered(testPair()))();
  }

  @override
  Future<TokenPair> completeGoogleSignup({
    required String signupToken,
    required String name,
    required String phone,
    required String phoneVerificationToken,
    String? deviceName,
  }) async {
    _log('complete', {
      'signup_token': signupToken,
      'name': name,
      'phone': phone,
      'phone_verification_token': phoneVerificationToken,
    });
    return (onComplete ?? () async => testPair())();
  }

  @override
  Future<TokenPair> linkGoogle({
    required String linkToken,
    required String password,
    String? deviceName,
  }) async {
    _log('link', {'link_token': linkToken, 'password': password});
    return (onLink ?? () async => testPair())();
  }

  @override
  Future<TokenPair> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    _log('change', {
      'current_password': currentPassword,
      'new_password': newPassword,
    });
    return (onChange ?? () async => testPair())();
  }

  @override
  Future<AuthUser> me() async {
    calls.add('me');
    return (onMe ?? () async => testUser())();
  }

  @override
  Future<StoredTokens> refresh(String refreshToken) async => storedTokens();

  @override
  Future<void> logout(String refreshToken) async {
    _log('logout', {'refresh_token': refreshToken});
  }

  @override
  Future<void> logoutAll() async => calls.add('logoutAll');
}

class _MockDevicesApi extends Mock implements DevicesApi {}

class RecordingMerger implements GuestDataMerger {
  int merges = 0;

  @override
  Future<void> merge() async => merges++;
}

class FakeGoogle implements GoogleAuthService {
  FakeGoogle({this.kind = GoogleAuthKind.dev, this.token = 'dev-google|x|e|n'});

  @override
  final GoogleAuthKind kind;
  String? token;
  int signOuts = 0;
  Object? error;

  @override
  bool get isConfigured => kind != GoogleAuthKind.none;

  @override
  Future<String?> signIn() async {
    if (error != null) throw error!;
    return token;
  }

  @override
  Future<void> signOut() async => signOuts++;
}

SessionCubit makeSession({
  FakeAuthApi? api,
  TokenStorage? storage,
  GuestDataMerger? merger,
  Future<void> Function()? onSignedOut,
  PushService? push,
}) => SessionCubit(
  api: api ?? FakeAuthApi(),
  storage: storage ?? MemoryTokenStorage(),
  push: push ?? PushService(_MockDevicesApi(), store: MemoryPushStore()),
  merger: merger ?? const NoopGuestDataMerger(),
  onSignedOut: onSignedOut,
);

/// Whole-app wiring with fakes, for router-level tests. Cart and favorites
/// run over an empty fake shop unless [commerce] is given (then it must have
/// been built over the same [session]).
AppDependencies makeDeps({
  required SessionCubit session,
  required FakeAuthApi api,
  FakeCatalogApi? catalogApi,
  GoogleAuthService? google,
  CartCubit? cart,
  FavoritesCubit? favorites,
  FavoritesDeps? favoritesDeps,
  OrdersApi? ordersApi,
  AddressesRepository? addresses,
  CartApi? cartApi,
  PushService? push,
  NotificationsApi? notificationsApi,
  RealtimeHub? realtime,
}) {
  final store = MemoryGuestStore();
  final theCartApi = cartApi ?? FakeCartApi(FakeShop([]));
  final theCart = cart ?? CartCubit(api: theCartApi, store: store, session: session);
  final theFavorites = favorites ??
      FavoritesCubit(
        api: theCartApi,
        store: store,
        session: session,
        cart: theCart,
        lookup: (ids) async => const [],
        detail: (slug) async => throw StateError('no detail'),
      );
  final theNotifications = notificationsApi ?? FakeNotificationsApi();
  final unread = UnreadCubit(theNotifications, session);
  final thePush = push ?? PushService(_MockDevicesApi(), store: MemoryPushStore());
  late final AppDependencies deps;
  deps = AppDependencies(
    realtime: realtime,
    session: session,
    authApi: api,
    catalog: CatalogRepository(catalogApi ?? FakeCatalogApi()),
    devicesApi: _MockDevicesApi(),
    push: thePush,
    google: google ?? FakeGoogle(),
    cart: theCart,
    favorites: theFavorites,
    favoritesDeps: favoritesDeps ??
        FavoritesDeps(api: theCartApi, store: store, lookup: (ids) async => const []),
    cartApi: theCartApi,
    ordersApi: ordersApi ?? _MockOrdersApi(),
    addresses: addresses ?? AddressesRepository(_MockAddressesApi()),
    notificationsApi: theNotifications,
    unread: unread,
    coordinator: PushCoordinator(
      push: thePush,
      session: session,
      api: theNotifications,
      unread: unread,
      navigate: (target) => navigateToTarget(deps.router, target),
    ),
  );
  return deps;
}

class _MockOrdersApi extends Mock implements OrdersApi {}

class _MockAddressesApi extends Mock implements AddressesApi {}
