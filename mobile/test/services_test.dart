import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:medchain_mobile/src/shared/locale/locale_provider.dart';
import 'package:medchain_mobile/src/shared/services/ad_service.dart';

void main() {
  test('admob uses Google test unit IDs', () {
    expect(
      AdService.bannerUnitId,
      'ca-app-pub-3940256099942544/6300978111',
    );
    expect(
      AdService.interstitialUnitId,
      'ca-app-pub-3940256099942544/1033173712',
    );
  });

  test('locale switcher supports en, fr and ar', () {
    expect(LocaleNotifier.supportedCodes, ['en', 'fr', 'ar']);
  });

  test('Android Firebase config matches the app package and Dart defaults', () {
    final config = jsonDecode(
      File('android/app/google-services.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final client = (config['client'] as List).first as Map<String, dynamic>;
    final package = (client['client_info'] as Map<String, dynamic>)['android_client_info']
        as Map<String, dynamic>;
    final packageName = package['package_name'] as String;
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('applicationId = "$packageName"'));

    final options = File('lib/firebase_options.dart').readAsStringSync();
    final projectId = (config['project_info'] as Map<String, dynamic>)['project_id'];
    expect(options, contains("'$projectId'"));
  });

  test('Google Sign-In web client ID is in Android config and Dart defaults', () {
    final config = jsonDecode(
      File('android/app/google-services.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final client = (config['client'] as List).first as Map<String, dynamic>;
    final oauth = client['oauth_client'] as List;
    final web = oauth.firstWhere((item) => item['client_type'] == 3)
        as Map<String, dynamic>;
    final clientId = web['client_id'] as String;
    expect(clientId, endsWith('.apps.googleusercontent.com'));
    final source = File('lib/src/shared/services/firebase_service.dart')
        .readAsStringSync();
    expect(source, contains(clientId));
  });

  test('all ARB catalogs have the same keys and translated values', () {
    final catalogs = <String, Map<String, dynamic>>{};
    for (final code in ['en', 'fr', 'ar']) {
      final file = File('lib/l10n/app_$code.arb');
      catalogs[code] = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    }
    final englishKeys = catalogs['en']!.keys.toSet();
    expect(catalogs['fr']!.keys.toSet(), englishKeys);
    expect(catalogs['ar']!.keys.toSet(), englishKeys);
    for (final code in ['en', 'fr', 'ar']) {
      for (final key in englishKeys) {
        expect(catalogs[code]![key] as String, isNotEmpty, reason: '$code:$key');
      }
    }
  });
}
