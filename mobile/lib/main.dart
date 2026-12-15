import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:medchain_mobile/src/app.dart';
import 'package:medchain_mobile/src/shared/config/api_config.dart';
import 'package:medchain_mobile/src/shared/services/ad_service.dart';
import 'package:medchain_mobile/src/shared/services/firebase_service.dart';
import 'package:medchain_mobile/src/shared/services/push_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await ApiConfig.load();
  await FirebaseService.initialize();
  await AdService.initialize();
  await PushNotificationService.initialize();
  runApp(const ProviderScope(child: MedChainApp()));
}
