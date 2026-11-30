import 'dart:async';
import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'offline_sync_service.dart';

const AndroidNotificationChannel _urgentAlertsChannel = AndroidNotificationChannel(
  'pointagepro_urgent_alerts',
  'Annonces & Urgences Direction',
  description: 'Alertes push prioritaires de la direction et ordres de mission',
  importance: Importance.max,
  playSound: true,
  enableVibration: true,
  enableLights: true,
  showBadge: true,
);

Future<void> _showUrgentLocalNotification({
  required int id,
  required String title,
  required String body,
}) async {
  final plugin = FlutterLocalNotificationsPlugin();
  const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
  await plugin.initialize(settings: const InitializationSettings(android: androidInit));
  final androidPlugin = plugin.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await androidPlugin?.createNotificationChannel(_urgentAlertsChannel);
  await plugin.show(
    id: id,
    title: title,
    body: body,
    notificationDetails: const NotificationDetails(
      android: AndroidNotificationDetails(
        'pointagepro_urgent_alerts',
        'Annonces & Urgences Direction',
        channelDescription: 'Alertes push prioritaires de la direction et ordres de mission',
        importance: Importance.max,
        priority: Priority.max,
        visibility: NotificationVisibility.public,
        category: AndroidNotificationCategory.message,
        playSound: true,
        enableVibration: true,
        enableLights: true,
      ),
    ),
  );
}

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
    // Si l'envoi FCM est purement "data-only" (sans bloc notification natif),
    // on affiche immédiatement la bannière système visible même écran verrouillé/fermé.
    if (message.notification == null) {
      final body = (message.data['message'] ?? message.data['body'] ?? '').toString().trim();
      if (body.isNotEmpty) {
        final title = message.data['title']?.toString().trim().isNotEmpty == true
            ? message.data['title'].toString().trim()
            : '📢 Watillo — Annonce Direction';
        await _showUrgentLocalNotification(
          id: message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch.remainder(100000),
          title: title,
          body: body,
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
  final Set<String> _shownLocalIds = {};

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

      // Écoute des notifications reçues quand l'application est ouverte ou vient de passer en veille
      FirebaseMessaging.onMessage.listen((msg) => _handleIncomingRemoteMessage(msg, openedFromBackground: false));

      // Écoute des clics sur une notification lorsque l'app était en arrière-plan
      FirebaseMessaging.onMessageOpenedApp.listen((msg) => _handleIncomingRemoteMessage(msg, openedFromBackground: true));

      // Notification ayant lancé l'application depuis l'état fermé
      final initialMsg = await messaging.getInitialMessage();
      if (initialMsg != null) {
        Future.delayed(const Duration(milliseconds: 600), () {
          _handleIncomingRemoteMessage(initialMsg, openedFromBackground: true);
        });
      }

      _initialized = true;
    } catch (_) {
      // Ne jamais bloquer le démarrage hors-ligne ou sur simulateur sans Play Services
    }
  }

  Future<void> _handleIncomingRemoteMessage(
    RemoteMessage message, {
    bool openedFromBackground = false,
  }) async {
    final data = message.data;
    final rawTitle = message.notification?.title ?? data['title']?.toString() ?? '';
    final titleText = rawTitle.trim().isNotEmpty ? rawTitle.trim() : '📢 Watillo — Annonce Direction';
    final bodyText = message.notification?.body ?? data['message']?.toString() ?? data['body']?.toString() ?? '';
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

    // Déclencher aussi la bannière système si l'écran vient d'être verrouillé pendant que l'app est en mémoire
    if (!openedFromBackground && !_shownLocalIds.contains(broadcastId)) {
      _shownLocalIds.add(broadcastId);
      try {
        await _showUrgentLocalNotification(
          id: broadcastId.hashCode & 0x7fffffff,
          title: titleText,
          body: bodyText.trim(),
        );
      } catch (_) {}
    }

    _foregroundBroadcastController.add({
      'id': broadcastId,
      'message': bodyText.trim(),
      'sender': data['sender']?.toString() ?? 'Direction / Gérant',
      'sent_at': data['sent_at']?.toString() ?? DateTime.now().toIso8601String(),
      'urgent': true,
    });
  }

  Future<void> _ensureBatteryExemptionPromptedOnce() async {
    try {
      final sync = OfflineSyncService();
      final prompted = await sync.getMetaValue('battery_opt_prompted');
      if (prompted == '1') return;
      await sync.setMetaValue('battery_opt_prompted', '1');
      if (await Permission.ignoreBatteryOptimizations.isDenied) {
        await Permission.ignoreBatteryOptimizations.request();
      }
    } catch (_) {}
  }

  Future<void> syncOrganizationSubscription(String orgId, {String? employeeId}) async {
    if (orgId.trim().isEmpty) return;
    await initialize();
    if (!_initialized) return;

    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.setAutoInitEnabled(true);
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

      // S'assure que l'appareil est bien enregistré auprès de FCM & autorisé en veille
      await messaging.register();
      unawaited(_ensureBatteryExemptionPromptedOnce());
    } catch (_) {
      // Réessai au prochain lancement si hors-ligne
    }
  }
}
