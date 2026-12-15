import 'package:shared_preferences/shared_preferences.dart';

class ApiConfig {
  const ApiConfig._();

  static const defaultBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000/api',
  );

  static String baseUrl = defaultBaseUrl;
  static const _key = 'medchain_api_base_url';

  // Loads a saved override so physical-device IP does not need rebuild.
  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_key);
    if (saved != null && saved.trim().isNotEmpty) {
      baseUrl = saved.trim();
    }
  }

  static Future<void> setBaseUrl(String value) async {
    final normalized = value.trim().replaceAll(RegExp(r'/*$'), '');
    baseUrl = normalized.isEmpty ? defaultBaseUrl : normalized;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, baseUrl);
  }
}
