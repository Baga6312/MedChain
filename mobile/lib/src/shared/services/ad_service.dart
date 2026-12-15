import 'package:google_mobile_ads/google_mobile_ads.dart';

// Google's public test unit IDs. Production IDs must be supplied by configuration.
class AdService {
  static const bannerUnitId =
      String.fromEnvironment('ADMOB_BANNER_ID', defaultValue: 'ca-app-pub-3940256099942544/6300978111');
  static const interstitialUnitId =
      String.fromEnvironment('ADMOB_INTERSTITIAL_ID', defaultValue: 'ca-app-pub-3940256099942544/1033173712');

  static InterstitialAd? _interstitial;

  static Future<void> initialize() async {
    await MobileAds.instance.initialize();
    // Test-device IDs prevent accidental real ads during dev/testing.
    await MobileAds.instance.updateRequestConfiguration(
      RequestConfiguration(testDeviceIds: <String>['03C4F3BE7CCDBD66A803F0D84D6FC6F1']),
    );
  }

  static Future<void> loadInterstitial() async {
    await InterstitialAd.load(
      adUnitId: interstitialUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) => _interstitial = ad,
        onAdFailedToLoad: (error) => _interstitial = null,
      ),
    );
  }

  static Future<void> showInterstitial() async {
    if (_interstitial == null) {
      await loadInterstitial();
    }
    final ad = _interstitial;
    if (ad == null) return;
    _interstitial = null;
    await ad.show();
    await loadInterstitial();
  }
}
