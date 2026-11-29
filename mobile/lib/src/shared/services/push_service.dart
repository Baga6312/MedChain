import 'package:firebase_core/firebase_core.dart' show Firebase;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';

import 'package:medchain_mobile/firebase_options.dart';
import 'package:medchain_mobile/src/shared/services/firebase_service.dart';

const _channel = AndroidNotificationChannel(
  'medchain_updates',
  'MedChain updates',
  description: 'Treatment and appointment updates',
  importance: Importance.high,
);

// Top-level so the background isolate can call it. Firebase must be
// reinitialised because the background isolate has no application state.
@pragma('vm:entry-point')
Future<void> handleBackgroundMessage(RemoteMessage message) async {
  if (!FirebaseService.isAvailable) {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  }
  await PushNotificationService.showLocal(
    title: message.notification?.title ?? 'MedChain',
    body: message.notification?.body ?? '',
    screen: message.data['screen'] as String?,
  );
}

class PushNotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static final ValueNotifier<List<Map<String, dynamic>>> inbox =
      ValueNotifier<List<Map<String, dynamic>>>([]);
  static GoRouter? router;

  static Future<void> initialize() async {
    if (!FirebaseService.isAvailable) return;

    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: (response) {
        if (response.payload != null) {
          router?.go(response.payload!);
        }
      },
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_channel);

    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission(alert: true, badge: true, sound: true);
    await messaging.subscribeToTopic('medchain');

    FirebaseMessaging.onBackgroundMessage(handleBackgroundMessage);
    FirebaseMessaging.onMessage.listen((message) {
      _record(message);
      showLocal(
        title: message.notification?.title ?? 'MedChain',
        body: message.notification?.body ?? '',
        screen: message.data['screen'] as String?,
      );
    });
    FirebaseMessaging.onMessageOpenedApp.listen(_openFromMessage);
    final initial = await messaging.getInitialMessage();
    if (initial != null) {
      _openFromMessage(initial);
    }
  }

  static void _record(RemoteMessage message) {
    inbox.value = [
      {
        'title': message.notification?.title ?? 'MedChain',
        'body': message.notification?.body ?? '',
        'screen': message.data['screen'] ?? '/notifications',
      },
      ...inbox.value,
    ];
  }

  static void _openFromMessage(RemoteMessage message) {
    _record(message);
    router?.go(message.data['screen'] as String? ?? '/notifications');
  }

  static Future<void> showLocal({
    required String title,
    required String body,
    String? screen,
  }) async {
    await _plugin.show(
      id: DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      payload: screen,
    );
  }

  // Called after an in-app action so the user sees immediate confirmation.
  static Future<void> notifyAction({
    required String title,
    required String body,
    required String screen,
  }) async {
    inbox.value = [
      {'title': title, 'body': body, 'screen': screen},
      ...inbox.value,
    ];
    await showLocal(title: title, body: body, screen: screen);
  }
}
