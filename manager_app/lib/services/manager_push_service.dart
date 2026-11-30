import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'manager_api_service.dart';
import 'manager_reminder_service.dart';

@pragma('vm:entry-point')
Future<void> managerFcmBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
    if (message.notification == null) {
      final title = message.data['title']?.toString().trim().isNotEmpty == true
          ? message.data['title'].toString().trim()
          : 'Watillo Gérant';
      final body = (message.data['body'] ?? message.data['message'] ?? '').toString().trim();
      if (body.isNotEmpty) {
        await ManagerReminderService().showInstantAlert(title: title, body: body);
      }
    }
  } catch (_) {}
}

class ManagerPushService {
  static final ManagerPushService _instance = ManagerPushService._internal();
  factory ManagerPushService() => _instance;
  ManagerPushService._internal();

  bool _initialized = false;
  String? _subscribedTopic;

  final _eventStreamController = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get foregroundEventStream => _eventStreamController.stream;

  String getManagerTopic(String orgId) {
    final clean = orgId.trim().replaceAll(RegExp(r'[^a-zA-Z0-9\-_.~%]'), '_');
    return 'watillo_manager_$clean';
  }

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(managerFcmBackgroundHandler);

      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      FirebaseMessaging.onMessage.listen((msg) {
        _handleRemoteMessage(msg, openedFromBackground: false);
      });

      FirebaseMessaging.onMessageOpenedApp.listen((msg) {
        _handleRemoteMessage(msg, openedFromBackground: true);
      });

      final initialMsg = await messaging.getInitialMessage();
      if (initialMsg != null) {
        Future.delayed(const Duration(milliseconds: 600), () {
          _handleRemoteMessage(initialMsg, openedFromBackground: true);
        });
      }

      _initialized = true;
    } catch (e) {
      debugPrint('Avertissement ManagerPushService init: $e');
    }
  }

  void _handleRemoteMessage(RemoteMessage msg, {required bool openedFromBackground}) {
    final title = msg.notification?.title ?? msg.data['title']?.toString() ?? 'Watillo Gérant';
    final body = msg.notification?.body ?? msg.data['body']?.toString() ?? '';
    final type = msg.data['type']?.toString() ?? '';

    if (!openedFromBackground && body.trim().isNotEmpty) {
      ManagerReminderService().showInstantAlert(title: title, body: body);
    }

    _eventStreamController.add({
      'type': type,
      'opened': openedFromBackground,
      'title': title,
      'body': body,
      ...msg.data,
    });
  }

  Future<void> _ensureBatteryExemptionPromptedOnce() async {
    try {
      final api = ManagerApiService();
      final prompted = await api.getMeta('battery_opt_prompted');
      if (prompted == '1') return;
      await api.setMeta('battery_opt_prompted', '1');
      if (await Permission.ignoreBatteryOptimizations.isDenied) {
        await Permission.ignoreBatteryOptimizations.request();
      }
    } catch (_) {}
  }

  Future<void> syncManagerSubscription(String orgId) async {
    if (orgId.trim().isEmpty) return;
    await initialize();
    if (!_initialized) return;

    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.setAutoInitEnabled(true);
      final topic = getManagerTopic(orgId);
      if (_subscribedTopic != null && _subscribedTopic != topic) {
        await messaging.unsubscribeFromTopic(_subscribedTopic!);
      }
      await messaging.subscribeToTopic(topic);
      _subscribedTopic = topic;
      await messaging.register();
      unawaited(_ensureBatteryExemptionPromptedOnce());
    } catch (e) {
      debugPrint('Avertissement abonnement FCM gérant: $e');
    }
  }
}
