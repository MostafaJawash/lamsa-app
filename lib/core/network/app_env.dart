import 'dart:io' show Platform;

/// Compile-time config, supplied with `--dart-define-from-file=env/dev.json`.
abstract final class AppEnv {
  /// Server origin without `/api/v1`, e.g. `http://127.0.0.1:8000`.
  static const _apiBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Web OAuth client ID, passed as `serverClientId` so the ID token is
  /// accepted by the backend's `GOOGLE_CLIENT_IDS`. Empty until created.
  static const googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
  );

  /// Store contact shown in "forgot password" (no self-service reset).
  /// Empty hides the matching button.
  static const supportPhone = String.fromEnvironment('SUPPORT_PHONE');
  static const supportWhatsapp = String.fromEnvironment('SUPPORT_WHATSAPP');

  /// Public web origin of the store (lamsa-web), used for shared product
  /// links as `<SITE_URL>/p/<slug>`. Empty until the site has a real domain:
  /// sharing then carries only the product name and price.
  static const _siteUrl = String.fromEnvironment('SITE_URL');

  /// Placeholder links used in shared messages until the real ones exist
  /// (replace them by passing the dart-defines, or edit them here).
  static const placeholderSiteUrl = 'https://lamsa.example';
  static const placeholderAppUrl = 'https://lamsa.example/app';
  static const placeholderInstagramUrl = 'https://instagram.com/lamsa.example';
  static const placeholderFacebookUrl = 'https://facebook.com/lamsa.example';

  static String get siteUrl {
    final v = _siteUrl.trim().replaceAll(RegExp(r'/+$'), '');
    return v.isEmpty ? placeholderSiteUrl : v;
  }

  /// Where to get the mobile app (store page).
  static const _appUrl = String.fromEnvironment('APP_URL');

  static String get appUrl =>
      _appUrl.trim().isEmpty ? placeholderAppUrl : _appUrl.trim();

  /// Store social pages, added to the footer of shared products. Empty until
  /// they exist; an empty one is simply left out (lamsa-web's
  /// `NEXT_PUBLIC_INSTAGRAM_URL` / `NEXT_PUBLIC_FACEBOOK_URL`).
  static const _instagramUrl = String.fromEnvironment('INSTAGRAM_URL');
  static const _facebookUrl = String.fromEnvironment('FACEBOOK_URL');

  static String get instagramUrl => _instagramUrl.trim().isEmpty
      ? placeholderInstagramUrl
      : _instagramUrl.trim();

  static String get facebookUrl => _facebookUrl.trim().isEmpty
      ? placeholderFacebookUrl
      : _facebookUrl.trim();

  static const apiPrefix = '/api/v1';

  /// Default per dev scenario: the Android emulator reaches the host
  /// machine at 10.0.2.2, everything else at 127.0.0.1.
  static String get origin {
    if (_apiBaseUrl.isNotEmpty) {
      return _apiBaseUrl.replaceAll(RegExp(r'/+$'), '');
    }
    return Platform.isAndroid
        ? 'http://10.0.2.2:8000'
        : 'http://127.0.0.1:8000';
  }

  static String get apiBaseUrl => '$origin$apiPrefix';

  static String get healthUrl => '$origin/health';

  static bool get googleSignInConfigured => googleServerClientId.isNotEmpty;

  /// The dev backend may emit media URLs on `localhost`/`127.0.0.1` (and its
  /// own port), which an Android emulator or a phone cannot reach, or which
  /// belong to another server on this machine; point them at the configured
  /// origin (host AND port). [origin] is only for tests.
  static String resolveMediaUrl(String url, {String? origin}) {
    final uri = Uri.tryParse(url);
    final base = Uri.parse(origin ?? AppEnv.origin);
    if (uri == null || !uri.hasAuthority) return url;
    const loopback = {'localhost', '127.0.0.1'};
    if (loopback.contains(uri.host) &&
        (uri.host != base.host || uri.port != base.port)) {
      return uri.replace(host: base.host, port: base.port).toString();
    }
    return url;
  }
}
