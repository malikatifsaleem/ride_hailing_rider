import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    this.payload,
    this.ongoing = false,
    this.silent = false,
  });

  final int id;
  final String title;
  final String body;

  final String? payload;

  final bool ongoing;

  final bool silent;
}

abstract interface class NotificationService {
  Future<void> initialize();
  Future<bool> requestPermission();
  Future<void> show(AppNotification notification);
  Future<void> cancel(int id);

  Stream<String> get onTap;
}

class LocalNotificationService implements NotificationService {
  LocalNotificationService([FlutterLocalNotificationsPlugin? plugin])
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  final _taps = StreamController<String>.broadcast();
  bool _initialized = false;
  String? _launchPayload;

  static const _channel = AndroidNotificationChannel(
    'ride_updates',
    'Ride updates',
    description: 'Driver assignment, arrival and trip status updates',
    importance: Importance.high,
  );

  @override
  Stream<String> get onTap async* {
    final launch = _launchPayload;
    if (launch != null) {
      _launchPayload = null;
      yield launch;
    }
    yield* _taps.stream;
  }

  @override
  Future<void> initialize() async {
    if (_initialized || kIsWeb) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          // Permission is requested explicitly from the splash flow.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          if (payload != null) _taps.add(payload);
        },
      );
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(_channel);
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        _launchPayload = launch?.notificationResponse?.payload;
      }
      _initialized = true;
    } catch (e) {
      // Notifications are a convenience; never block the app on them.
      debugPrint('[notifications] init failed: $e');
    }
  }

  @override
  Future<bool> requestPermission() async {
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        return await android.requestNotificationsPermission() ?? false;
      }
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        return await ios.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            false;
      }
    } catch (e) {
      debugPrint('[notifications] permission request failed: $e');
    }
    return false;
  }

  @override
  Future<void> show(AppNotification n) async {
    if (!_initialized) return;
    try {
      await _plugin.show(
        id: n.id,
        title: n.title,
        body: n.body,
        payload: n.payload,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            channelDescription: _channel.description,
            importance: Importance.high,
            priority: Priority.high,
            ongoing: n.ongoing,
            autoCancel: !n.ongoing,
            onlyAlertOnce: n.silent,
            category: AndroidNotificationCategory.transport,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: !n.silent,
            presentBanner: !n.silent,
            presentList: true,
            presentSound: !n.silent,
            threadIdentifier: 'ride',
          ),
        ),
      );
    } catch (e) {
      debugPrint('[notifications] show failed: $e');
    }
  }

  @override
  Future<void> cancel(int id) async {
    if (!_initialized) return;
    try {
      await _plugin.cancel(id: id);
    } catch (_) {}
  }
}
