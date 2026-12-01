import 'package:shared_preferences/shared_preferences.dart';

class ApiConfig {
  ApiConfig._({
    required this.origin,
    required this.apiBaseUrl,
    required this.wsNotificationsUrl,
  });

  static const String defaultBaseUrl =
      'https://die-easy-wherever-teachers.trycloudflare.com';

  static const String _prefsKey = 'travel_api_base_url';
  static const String _demoPrefsKey = 'travel_use_demo_mode';
  static const String _defineBaseUrl = String.fromEnvironment('BASE_URL');
  static const String _defineApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
  );

  final String origin;
  final String apiBaseUrl;
  final String wsNotificationsUrl;

  static String? get compileTimeRawUrl {
    final primary = _defineBaseUrl.trim();
    if (primary.isNotEmpty) return primary;
    final legacy = _defineApiBaseUrl.trim();
    if (legacy.isNotEmpty) return legacy;
    return null;
  }

  static String? loadSavedRawUrl(SharedPreferences prefs) {
    final saved = prefs.getString(_prefsKey)?.trim();
    if (saved == null || saved.isEmpty) return null;
    return saved;
  }

  static Future<void> saveRawUrl(
    SharedPreferences prefs,
    String? rawUrl,
  ) async {
    final trimmed = rawUrl?.trim() ?? '';
    if (trimmed.isEmpty) {
      await prefs.remove(_prefsKey);
      await prefs.setBool(_demoPrefsKey, true);
      return;
    }
    await prefs.setBool(_demoPrefsKey, false);
    await prefs.setString(_prefsKey, normalizeOrigin(trimmed));
  }

  static ApiConfig? resolve(SharedPreferences prefs) {
    if (prefs.getBool(_demoPrefsKey) == true) {
      return null;
    }
    final raw =
        loadSavedRawUrl(prefs) ?? compileTimeRawUrl ?? defaultBaseUrl;
    return ApiConfig.fromRawUrl(raw);
  }

  factory ApiConfig.fromRawUrl(String rawUrl) {
    final origin = normalizeOrigin(rawUrl);
    final apiBaseUrl = '$origin/api/v1';
    final wsOrigin = origin
        .replaceFirst(RegExp(r'^https://'), 'wss://')
        .replaceFirst(RegExp(r'^http://'), 'ws://');
    return ApiConfig._(
      origin: origin,
      apiBaseUrl: apiBaseUrl,
      wsNotificationsUrl: '$wsOrigin/api/v1/ws/notifications',
    );
  }

  static String normalizeOrigin(String rawUrl) {
    var value = rawUrl.trim();
    if (value.isEmpty) return '';
    if (!value.contains('://')) {
      final isLocal =
          value.startsWith('localhost') ||
          value.startsWith('127.0.0.1') ||
          value.startsWith('10.');
      value = '${isLocal ? 'http' : 'https'}://$value';
    }
    value = value.replaceFirst(RegExp(r'/+$'), '');
    value = value.replaceFirst(RegExp(r'/api/v1(?:/.*)?$'), '');
    return value.replaceFirst(RegExp(r'/+$'), '');
  }

  static String ensureApiV1(String rawUrl) {
    final origin = normalizeOrigin(rawUrl);
    if (origin.isEmpty) return '';
    return '$origin/api/v1';
  }

  String? resolveFileUrl(String? rawUrl) {
    final trimmed = rawUrl?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    if (trimmed.startsWith('/')) {
      return '$origin$trimmed';
    }
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null) return trimmed;
    final originUri = Uri.tryParse(origin);
    if (originUri != null &&
        (parsed.host == 'localhost' || parsed.host == '127.0.0.1') &&
        originUri.host != 'localhost' &&
        originUri.host != '127.0.0.1') {
      final query = parsed.hasQuery ? '?${parsed.query}' : '';
      return '$origin${parsed.path}$query';
    }
    return trimmed;
  }
}
