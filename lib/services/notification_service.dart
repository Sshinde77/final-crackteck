import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';

import '../constants/api_constants.dart';
import '../core/navigation_service.dart';
import '../core/network/api_http_client.dart';
import '../core/secure_storage_service.dart';
import '../screens/notification_center_screen.dart';

const bool _notificationsDisabledForBuild = bool.fromEnvironment(
  'DISABLE_NOTIFICATIONS',
  defaultValue: bool.fromEnvironment('FLUTTER_TEST'),
);

const AndroidNotificationChannel _defaultNotificationChannel =
    AndroidNotificationChannel(
      'srb_computer_alerts',
      'SRB Computer Alerts',
      description: 'Used for service and backend push notifications.',
      importance: Importance.max,
    );

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  debugPrint('FCM background message: ${message.messageId}');

  // The backend can send data-only FCM messages. Android does not create a
  // system notification for those automatically, so display one here from
  // the background isolate.
  final notifications = FlutterLocalNotificationsPlugin();
  const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
  const settings = InitializationSettings(
    android: androidSettings,
    iOS: DarwinInitializationSettings(),
  );
  await notifications.initialize(settings);
  await notifications
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()
      ?.createNotificationChannel(_defaultNotificationChannel);

  final title =
      message.notification?.title ??
      message.data['title']?.toString() ??
      'SRB Computer';
  final body =
      message.notification?.body ??
      message.data['body']?.toString() ??
      message.data['message']?.toString();
  if (body == null || body.isEmpty) return;

  await notifications.show(
    message.hashCode,
    title,
    body,
    NotificationDetails(
      android: AndroidNotificationDetails(
        _defaultNotificationChannel.id,
        _defaultNotificationChannel.name,
        channelDescription: _defaultNotificationChannel.description,
        importance: Importance.max,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    ),
    payload: jsonEncode(message.data),
  );
}

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();
  static ApiHttpClient get _httpClient => ApiHttpClient.instance;

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool _listenersAttached = false;

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  Future<void> initialize() async {
    if (_notificationsDisabledForBuild) {
      _initialized = true;
      return;
    }
    if (_initialized) return;

    await _ensureFirebaseReady();
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    await _initializeLocalNotifications();
    await _requestPermissions();
    await _configureForegroundPresentation();
    await _logAndPersistCurrentToken();
    _attachMessageListeners();
    await _handleInitialMessage();

    _initialized = true;
  }

  Future<void> _ensureFirebaseReady() async {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  }

  Future<void> _initializeLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const iosSettings = DarwinInitializationSettings();

    await _localNotifications.initialize(
      const InitializationSettings(android: androidSettings, iOS: iosSettings),
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload == null || payload.isEmpty) return;

        try {
          final Map<String, dynamic> data = Map<String, dynamic>.from(
            jsonDecode(payload) as Map,
          );
          _handleNotificationTapData(data);
        } catch (error) {
          debugPrint('Failed to parse local notification payload: $error');
        }
      },
    );

    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.createNotificationChannel(_defaultNotificationChannel);
  }

  Future<void> _requestPermissions() async {
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
    debugPrint(
      'FCM notification authorization: ${settings.authorizationStatus}',
    );

    if (Platform.isAndroid) {
      final status = await Permission.notification.status;
      if (!status.isGranted) {
        final result = await Permission.notification.request();
        debugPrint('Android notification permission: $result');
      }
    }
  }

  Future<void> _configureForegroundPresentation() async {
    // Foreground messages are rendered by flutter_local_notifications below.
    // Disable Firebase's automatic iOS foreground banner to avoid duplicates.
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: false,
      badge: false,
      sound: false,
    );
  }

  void _attachMessageListeners() {
    if (_listenersAttached) return;

    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      debugPrint('FCM foreground message: ${message.messageId}');
      await _showForegroundNotification(message);
    });

    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      debugPrint('FCM notification opened app: ${message.messageId}');
      _handleNotificationTapData(message.data);
    });

    _messaging.onTokenRefresh.listen((String token) async {
      await SecureStorageService.saveFcmToken(token);
      debugPrint('FCM token refreshed: $token');
      await syncTokenWithBackendIfPossible();
    });

    _listenersAttached = true;
  }

  Future<void> _handleInitialMessage() async {
    final RemoteMessage? initialMessage = await _messaging.getInitialMessage();
    if (initialMessage == null) return;

    debugPrint('FCM app launch message: ${initialMessage.messageId}');
    _handleNotificationTapData(initialMessage.data);
  }

  Future<void> _showForegroundNotification(RemoteMessage message) async {
    final RemoteNotification? notification = message.notification;
    final String? title =
        notification?.title ?? message.data['title']?.toString();
    final String? body =
        notification?.body ??
        message.data['body']?.toString() ??
        message.data['message']?.toString();

    if ((title == null || title.isEmpty) && (body == null || body.isEmpty)) {
      return;
    }

    await _localNotifications.show(
      message.hashCode,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _defaultNotificationChannel.id,
          _defaultNotificationChannel.name,
          channelDescription: _defaultNotificationChannel.description,
          importance: Importance.max,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      payload: jsonEncode(message.data),
    );
  }

  Future<void> showLocalTestNotification() async {
    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'SRB Computer Test Notification',
      'Local notification is working on this device.',
      NotificationDetails(
        android: AndroidNotificationDetails(
          _defaultNotificationChannel.id,
          _defaultNotificationChannel.name,
          channelDescription: _defaultNotificationChannel.description,
          importance: Importance.max,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: const DarwinNotificationDetails(),
      ),
      payload: jsonEncode(<String, dynamic>{'type': 'notification'}),
    );
  }

  Future<String?> _logAndPersistCurrentToken() async {
    await _ensureFirebaseReady();
    String? token;
    try {
      token = await _getMessagingTokenWithRetry();
    } catch (error, stackTrace) {
      // A token may not be available immediately, especially on iOS while
      // APNs is still registering. Keep notification listeners alive and let
      // onTokenRefresh/sync retry when the token becomes available.
      debugPrint('FCM token is not ready yet: $error');
      debugPrintStack(stackTrace: stackTrace);
      return null;
    }
    if (token == null || token.isEmpty) {
      debugPrint('FCM token is not available yet.');
      return null;
    }

    await SecureStorageService.saveFcmToken(token);
    debugPrint('FCM token: $token');
    return token;
  }

  bool _isRetryableFcmTokenError(Object error) {
    final normalized = error.toString().toUpperCase();
    return normalized.contains('SERVICE_NOT_AVAILABLE') ||
        normalized.contains('UNAVAILABLE') ||
        normalized.contains('TIMEOUT') ||
        normalized.contains('APNS TOKEN') ||
        normalized.contains('APNS_TOKEN');
  }

  Future<String?> _getMessagingTokenWithRetry({int maxAttempts = 5}) async {
    Object? lastError;

    for (int attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        if (Platform.isIOS) {
          final String? apnsToken = await _messaging.getAPNSToken();
          if (apnsToken == null || apnsToken.isEmpty) {
            debugPrint('FCM APNs token is not ready; attempt=$attempt.');
            if (attempt < maxAttempts) {
              await Future<void>.delayed(Duration(milliseconds: 800 * attempt));
              continue;
            }
            return null;
          }
        }

        final token = await _messaging.getToken();
        if (token != null && token.isNotEmpty) {
          return token;
        }

        debugPrint('FCM getToken attempt=$attempt returned an empty token.');
      } catch (error) {
        lastError = error;
        debugPrint('FCM getToken attempt=$attempt failed: $error');
        if (!_isRetryableFcmTokenError(error) || attempt == maxAttempts) {
          rethrow;
        }
      }

      if (attempt < maxAttempts) {
        final retryDelay = Duration(milliseconds: 800 * attempt);
        debugPrint(
          'Retrying FirebaseMessaging.getToken in ${retryDelay.inMilliseconds}ms.',
        );
        await Future<void>.delayed(retryDelay);
      }
    }

    if (lastError != null) {
      debugPrint('FCM getToken exhausted retries: $lastError');
    }
    return null;
  }

  Future<String?> refreshAndGetToken() async {
    return _logAndPersistCurrentToken();
  }

  Future<NotificationSettings> getPermissionSettings() async {
    return _messaging.getNotificationSettings();
  }

  Future<void> syncTokenWithBackendIfPossible({
    bool forceRefresh = false,
  }) async {
    if (_notificationsDisabledForBuild) {
      return;
    }
    try {
      final String? token = forceRefresh
          ? await _logAndPersistCurrentToken()
          : (await SecureStorageService.getFcmToken()) ??
                await _logAndPersistCurrentToken();
      if (token == null || token.isEmpty) return;

      final int? userId = await SecureStorageService.getUserId();
      final int? roleId = await SecureStorageService.getRoleId();
      final String? accessToken = await SecureStorageService.getAccessToken();
      final String deviceId = await SecureStorageService.getOrCreateDeviceId();
      final String deviceType = Platform.isIOS ? 'ios' : 'android';

      if (userId == null ||
          roleId == null ||
          accessToken == null ||
          accessToken.isEmpty) {
        debugPrint(
          'FCM token sync postponed until authenticated user context exists.',
        );
        return;
      }

      final String syncSignature = '$userId|$roleId|$deviceId|$token';
      final String? lastSynced =
          await SecureStorageService.getLastSyncedFcmToken();
      if (!forceRefresh &&
          (lastSynced == syncSignature || lastSynced == token)) {
        debugPrint('FCM token already synced with backend.');
        return;
      }

      final Uri uri = Uri.parse(ApiConstants.FCMtoken);

      final response = await _httpClient.post(
        uri,
        headers: <String, String>{
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $accessToken',
        },
        body: jsonEncode(<String, dynamic>{
          'user_id': userId,
          'role_id': roleId,
          'fcm_token': token,
          'device_type': deviceType,
          'device_id': deviceId,
        }),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        await SecureStorageService.saveLastSyncedFcmToken(syncSignature);
        debugPrint('FCM token synced to backend successfully.');
      } else {
        debugPrint(
          'FCM token sync failed: ${response.statusCode} ${response.body}',
        );
      }
    } catch (error, stackTrace) {
      debugPrint('FCM token sync error: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  /// Removes this device token from the backend before the local session is
  /// cleared. The API requires a JSON body on DELETE.
  Future<void> unregisterTokenFromBackendIfPossible() async {
    if (_notificationsDisabledForBuild) return;
    try {
      final token = await SecureStorageService.getFcmToken();
      final accessToken = await SecureStorageService.getAccessToken();
      if (token == null ||
          token.isEmpty ||
          accessToken == null ||
          accessToken.isEmpty) {
        return;
      }

      final request = http.Request('DELETE', Uri.parse(ApiConstants.FCMtoken))
        ..headers.addAll(<String, String>{
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $accessToken',
        })
        ..body = jsonEncode(<String, dynamic>{'fcm_token': token});
      final response = await _httpClient.send(request);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        debugPrint('FCM token removed from backend successfully.');
      } else {
        debugPrint('FCM token removal failed: ${response.statusCode}');
      }
    } catch (error) {
      // Logout must still continue if the notification endpoint is offline.
      debugPrint('FCM token removal error: $error');
    }
  }

  Future<void> _handleNotificationTapData(Map<String, dynamic> rawData) async {
    final navigator = NavigationService.navigatorKey.currentState;
    if (navigator == null) return;

    final Map<String, dynamic> data = Map<String, dynamic>.from(rawData);
    final String? routeName =
        data['route']?.toString() ??
        data['screen']?.toString() ??
        data['route_name']?.toString();

    if (routeName != null &&
        routeName.isNotEmpty &&
        routeName.startsWith('/')) {
      navigator.pushNamed(routeName, arguments: data);
      return;
    }

    final dynamic type = data['type'] ?? data['notification_type'];
    final String? normalizedType = type?.toString().trim().toLowerCase();
    if (normalizedType == 'notification' ||
        normalizedType == 'notifications' ||
        routeName == null ||
        routeName.isEmpty) {
      final roleId = await SecureStorageService.getRoleId() ?? 1;
      final roleName = roleId == 2
          ? 'Delivery Person'
          : roleId == 3
          ? 'Salesperson'
          : 'Field Executive';
      navigator.push(
        MaterialPageRoute(
          builder: (_) =>
              NotificationCenterScreen(roleId: roleId, roleName: roleName),
        ),
      );
    }
  }
}
