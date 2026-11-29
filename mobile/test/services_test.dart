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
