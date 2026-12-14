import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:mgov_apps/core/auth/user_session.dart';
import 'package:mgov_apps/core/theme/brand_colors.dart';
import 'package:mgov_apps/features/gov_connect/core/api_service.dart';

class NotificationService {
  static FirebaseMessaging get _messaging => FirebaseMessaging.instance;
  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  /// Changes whenever notifications arrive or are read, so screens can reload.
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  static void notifyChanged() => changes.value++;

  /// Remove this app's banners from the phone's notification shade. This also
  /// clears the dot on the app icon.
  static Future<void> clearShownNotifications() async {
    try {
      await _localNotifications.cancelAll();
    } catch (e) {
      if (kDebugMode) print("❌ Could not clear notifications: $e");
    }
  }

  /// Ask for permission, set up notification display, and keep the backend's
  /// copy of this phone's token up to date. [onTap] runs when the user taps a
  /// notification.
  static Future<void> initialize({required VoidCallback onTap}) async {
    // 1. Ask the user for permission (shows the system prompt on Android 13+ and iOS).
    final settings = await _messaging.requestPermission();
    if (kDebugMode) print("🔔 Notification permission: ${settings.authorizationStatus}");

    // Android 13+: the local-notification plugin has its own permission request.
    await _localNotifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();

    // 2. Configure local notifications (used to show messages while the app is open)
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@drawable/ic_notification');
    const InitializationSettings initSettings = InitializationSettings(
        android: androidSettings, iOS: DarwinInitializationSettings());
    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (_) => onTap(),
    );
    // Create the channel now, so pushes arriving in the background use it too.
    await _localNotifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(const AndroidNotificationChannel(
          'default_channel',
          'General Notifications',
          importance: Importance.max,
        ));

    // 3. Foreground message handler
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      if (kDebugMode) print("📩 Foreground message: ${message.notification?.title}");

      final notification = message.notification;
      if (notification != null) {
        _localNotifications.show(
          notification.hashCode,
          notification.title,
          notification.body,
          const NotificationDetails(
            android: AndroidNotificationDetails(
              'default_channel',
              'General Notifications',
              importance: Importance.max,
              priority: Priority.high,
              color: BrandColors.primary,
            ),
          ),
        );
      }
      notifyChanged();
    });

    // Tapped while the app was in the background, or while it was closed.
    FirebaseMessaging.onMessageOpenedApp.listen((_) => onTap());
    if (await _messaging.getInitialMessage() != null) onTap();

    // 4. Background handler
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    // 5. Google can change the token at any time; keep the backend in sync.
    _messaging.onTokenRefresh.listen((_) => registerTokenWithBackend());
  }

  @pragma('vm:entry-point')
  static Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
    await Firebase.initializeApp();
    if (kDebugMode) print("💬 Background message: ${message.messageId}");
  }

  static Future<String?> getDeviceToken() async {
    return await _messaging.getToken();
  }

  /// Save this phone's push token on the backend for the logged-in user.
  ///
  /// Does nothing for guests, when Firebase is not ready, or when the user has
  /// not allowed notifications. Safe to call repeatedly: the backend updates the
  /// existing record for the same token.
  static Future<void> registerTokenWithBackend() async {
    try {
      final accessToken = await UserSession.accessToken();
      if (accessToken == null) return; // guest / logged out
      if (Firebase.apps.isEmpty) return;

      final settings = await _messaging.getNotificationSettings();
      final allowed = settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
      if (!allowed) {
        if (kDebugMode) print("🔕 Notifications not allowed; token not saved on backend.");
        return;
      }

      final token = await _messaging.getToken();
      if (token == null) return;

      String deviceType = 'android';
      String? deviceName;
      String? deviceId;
      final info = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final a = await info.androidInfo;
        deviceName = '${a.manufacturer} ${a.model}';
        deviceId = a.id;
      } else if (Platform.isIOS) {
        final i = await info.iosInfo;
        deviceType = 'ios';
        deviceName = i.name;
        deviceId = i.identifierForVendor;
      }

      final response = await ApiService().registerDeviceToken(
        token: token,
        deviceType: deviceType,
        accessToken: accessToken,
        deviceName: deviceName,
        deviceId: deviceId,
      );
      if (kDebugMode) {
        print(response.success
            ? "✅ Device token saved on backend"
            : "❌ Device token not saved: ${response.message}");
      }
    } catch (e) {
      if (kDebugMode) print("❌ registerTokenWithBackend failed: $e");
    }
  }

  /// Call before logging out, so this phone stops getting that user's pushes.
  /// Never blocks logout for long, even without a connection.
  static Future<void> unregisterTokenFromBackend() async {
    try {
      await clearShownNotifications();
      final accessToken = await UserSession.accessToken();
      if (accessToken == null || Firebase.apps.isEmpty) return;
      final token = await _messaging.getToken();
      if (token == null) return;
      await ApiService()
          .unregisterDeviceToken(token: token, accessToken: accessToken)
          .timeout(const Duration(seconds: 5));
    } catch (e) {
      if (kDebugMode) print("❌ unregisterTokenFromBackend failed: $e");
    }
  }
}
