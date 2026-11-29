import 'dart:async';
import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'offline_sync_service.dart';

const AndroidNotificationChannel _urgentAlertsChannel = AndroidNotificationChannel(
  'pointagepro_urgent_alerts',
  'Annonces & Urgences Direction',
  description: 'Alertes push prioritaires de la direction et ordres de mission',
  importance: Importance.max,
  playSound: true,
  enableVibration: true,
);

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
    // Si l'envoi FCM est purement "data-only" (sans bloc notification natif),
    // on affiche immédiatement la bannière système pour réveiller le téléphone fermé.
    if (message.notification == null) {
      final body = message.data['message']?.toString().trim() ?? '';
      if (body.isNotEmpty) {
        final plugin = FlutterLocalNotificationsPlugin();
        const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
        await plugin.initialize(settings: const InitializationSettings(android: androidInit));
        final androidPlugin = plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.createNotificationChannel(_urgentAlertsChannel);
        await plugin.show(
          id: message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch.remainder(100000),
          title: '📢 Watillo — Annonce Direction',
          body: body,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'pointagepro_urgent_alerts',
              'Annonces & Urgences Direction',
              channelDescription: 'Alertes push prioritaires de la direction et ordres de mission',
              importance: Importance.max,
              priority: Priority.max,
              playSound: true,
              enableVibration: true,
            ),
          ),
        );
      }
    }
  } catch (_) {}
}

class PushNotificationService {
  static final PushNotificationService _instance = PushNotificationService._internal();
  factory PushNotificationService() => _instance;
  PushNotificationService._internal();

  bool _initialized = false;
  String? _currentSubscribedTopic;
  String? _currentSubscribedEmpTopic;

  final _foregroundBroadcastController = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get foregroundBroadcastStream => _foregroundBroadcastController.stream;

  String getOrgTopic(String orgId) {
    final clean = orgId.trim().replaceAll(RegExp(r'[^a-zA-Z0-9\-_.~%]'), '_');
    return 'org_$clean';
  }

  String getEmployeeTopic(String employeeId) {
    final clean = employeeId.trim().replaceAll(RegExp(r'[^a-zA-Z0-9\-_.~%]'), '_');
    return 'emp_$clean';
  }

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      final localNotif = FlutterLocalNotificationsPlugin();
      final androidPlugin = localNotif.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(_urgentAlertsChannel);

      // Écoute des notifications reçues quand l'application est ouverte
      FirebaseMessaging.onMessage.listen(_handleIncomingRemoteMessage);

      // Écoute des clics sur une notification lorsque l'app était en arrière-plan
      FirebaseMessaging.onMessageOpenedApp.listen(_handleIncomingRemoteMessage);

      // Notification ayant lancé l'application depuis l'état fermé
      final initialMsg = await messaging.getInitialMessage();
      if (initialMsg != null) {
        Future.delayed(const Duration(milliseconds: 600), () {
          _handleIncomingRemoteMessage(initialMsg);
        });
      }

      _initialized = true;
    } catch (_) {
      // Ne jamais bloquer le démarrage hors-ligne ou sur simulateur sans Play Services
    }
  }

  Future<void> _handleIncomingRemoteMessage(RemoteMessage message) async {
    final data = message.data;
    final bodyText = message.notification?.body ?? data['message']?.toString() ?? '';
    if (bodyText.trim().isEmpty) return;

    // Filtrer si la notification est segmentée par IDs d'employés
    final rawTargets = data['target_employee_ids']?.toString().trim() ?? '';
    if (rawTargets.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawTargets);
        if (decoded is List && decoded.isNotEmpty) {
          final currentEmpId = await OfflineSyncService().getDeviceLockedEmployeeId();
          if (currentEmpId != null &&
              currentEmpId.isNotEmpty &&
              !decoded.map((e) => e.toString()).contains(currentEmpId)) {
            return;
          }
        }
      } catch (_) {}
    }

    final broadcastId = data['broadcast_id']?.toString() ?? message.messageId ?? DateTime.now().millisecondsSinceEpoch.toString();
    _foregroundBroadcastController.add({
      'id': broadcastId,
      'message': bodyText.trim(),
      'sender': data['sender']?.toString() ?? 'Direction / Gérant',
      'sent_at': data['sent_at']?.toString() ?? DateTime.now().toIso8601String(),
      'urgent': true,
    });
  }

  Future<void> syncOrganizationSubscription(String orgId, {String? employeeId}) async {
    if (orgId.trim().isEmpty) return;
    await initialize();
    if (!_initialized) return;

    try {
      final messaging = FirebaseMessaging.instance;
      final newTopic = getOrgTopic(orgId);
      final prevSavedTopic = await OfflineSyncService().getMetaValue('fcm_subscribed_topic');

      if (prevSavedTopic != null && prevSavedTopic.isNotEmpty && prevSavedTopic != newTopic) {
        await messaging.unsubscribeFromTopic(prevSavedTopic);
      }
      if (_currentSubscribedTopic != null && _currentSubscribedTopic != newTopic) {
        await messaging.unsubscribeFromTopic(_currentSubscribedTopic!);
      }

      await messaging.subscribeToTopic(newTopic);
      _currentSubscribedTopic = newTopic;
      await OfflineSyncService().setMetaValue('fcm_subscribed_topic', newTopic);

      // Abonnement au canal personnel pour recevoir les annonces segmentées & convocations de missions
      final cleanEmpId = (employeeId ?? '').trim();
      if (cleanEmpId.isNotEmpty) {
        final newEmpTopic = getEmployeeTopic(cleanEmpId);
        final prevSavedEmpTopic = await OfflineSyncService().getMetaValue('fcm_subscribed_emp_topic');
        if (prevSavedEmpTopic != null && prevSavedEmpTopic.isNotEmpty && prevSavedEmpTopic != newEmpTopic) {
          await messaging.unsubscribeFromTopic(prevSavedEmpTopic);
        }
        if (_currentSubscribedEmpTopic != null && _currentSubscribedEmpTopic != newEmpTopic) {
          await messaging.unsubscribeFromTopic(_currentSubscribedEmpTopic!);
        }
        await messaging.subscribeToTopic(newEmpTopic);
        _currentSubscribedEmpTopic = newEmpTopic;
        await OfflineSyncService().setMetaValue('fcm_subscribed_emp_topic', newEmpTopic);
      }

      // S'assure que l'appareil est bien enregistré auprès de FCM
      await messaging.register();
    } catch (_) {
      // Réessai au prochain lancement si hors-ligne
    }
  }
}
