import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'manager_api_service.dart';

class ManagerReminderService {
  static final ManagerReminderService _instance = ManagerReminderService._internal();
  factory ManagerReminderService() => _instance;
  ManagerReminderService._internal();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  final Set<String> _notifiedJustifIds = {};
  final Set<String> _notifiedAuditIds = {};
  bool _initialBaselineCaptured = false;

  static const _summaryChannel = AndroidNotificationDetails(
    'watillo_manager_summary',
    'Bilan Matinal Direction',
    channelDescription: 'Synthèse quotidienne des présences et non-pointés',
    importance: Importance.high,
    priority: Priority.high,
    visibility: NotificationVisibility.public,
  );

  static const _alertChannel = AndroidNotificationDetails(
    'pointagepro_urgent_alerts',
    'Alertes Direction & Arbitrages',
    channelDescription: 'Notifications push prioritaires pour le Gérant Watillo',
    importance: Importance.max,
    priority: Priority.max,
    visibility: NotificationVisibility.public,
    category: AndroidNotificationCategory.alarm,
    playSound: true,
    enableVibration: true,
    enableLights: true,
  );

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      tz_data.initializeTimeZones();
      final offset = DateTime.now().timeZoneOffset;
      tz.Location? matched;
      for (final loc in tz.timeZoneDatabase.locations.values) {
        if (loc.currentTimeZone.offset == offset) {
          matched = loc;
          break;
        }
      }
      tz.setLocalLocation(matched ?? tz.UTC);

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const settings = InitializationSettings(android: androidInit);
      await _plugin.initialize(settings: settings);

      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          'pointagepro_urgent_alerts',
          'Alertes Direction & Arbitrages',
          description: 'Notifications push prioritaires pour le Gérant Watillo',
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
        ),
      );

      _initialized = true;
    } catch (e) {
      debugPrint('Avertissement ManagerReminderService init: $e');
    }
  }

  Future<void> showInstantAlert({
    required String title,
    required String body,
  }) async {
    if (!_initialized) await initialize();
    try {
      await _plugin.show(
        id: DateTime.now().millisecondsSinceEpoch & 0x7fffffff,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(android: _alertChannel),
      );
    } catch (_) {}
  }

  int _parseMin(String? hhmm, int fallback) {
    if (hhmm == null || hhmm.trim().isEmpty) return fallback;
    final parts = hhmm.trim().split(':');
    final h = int.tryParse(parts.first);
    final m = parts.length > 1 ? int.tryParse(parts[1]) : 0;
    if (h == null || m == null) return fallback;
    return h * 60 + m;
  }

  /// Planifie le bilan matinal Direction (morningStart + tolérance + 5 min) pour les 7 prochains jours ouvrés.
  Future<void> scheduleDailyMorningSummary({
    required List<Map<String, dynamic>> schedules,
    required List<Map<String, dynamic>> employees,
    required List<Map<String, dynamic>> logs,
  }) async {
    if (!_initialized) await initialize();
    if (schedules.isEmpty) return;

    // Prendre le couloir principal ayant la prise de poste la plus matinale (hors Départ seul)
    Map<String, dynamic>? primary;
    int earliestStart = 24 * 60;
    for (final s in schedules) {
      if (s['category'] == 'Départ seul') continue;
      final st = _parseMin(s['morning_start']?.toString(), 8 * 60);
      if (st < earliestStart) {
        earliestStart = st;
        primary = s;
      }
    }
    if (primary == null) return;

    final tol = (primary['tolerance_minutes'] as num?)?.toInt() ?? 15;
    final targetMin = earliestStart + tol + 5;
    final h = (targetMin ~/ 60).clamp(0, 23);
    final m = targetMin % 60;
    final workDays = (primary['working_days'] as List<dynamic>? ?? [1, 2, 3, 4, 5])
        .map((e) => (e as num).toInt())
        .toSet();

    final now = DateTime.now();
    for (int offset = 0; offset < 7; offset++) {
      final day = DateTime(now.year, now.month, now.day).add(Duration(days: offset));
      if (!workDays.contains(day.weekday)) continue;
      final scheduledLocal = DateTime(day.year, day.month, day.day, h, m);
      if (!scheduledLocal.isAfter(now)) continue;

      final notifId = 9000 + offset;
      final bodyText = offset == 0
          ? 'Consultez le Cockpit pour le point complet Présents / Retards / Non pointés (${employees.length} collaborateurs).'
          : 'La fenêtre d\'arrivée est close (+5 min après tolérance). Vérifiez les absents et retards dans le Cockpit.';
      try {
        await _plugin.zonedSchedule(
          id: notifId,
          scheduledDate: tz.TZDateTime.from(scheduledLocal, tz.local),
          notificationDetails: const NotificationDetails(android: _summaryChannel),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: 'Bilan Matinal Watillo Gérant',
          body: bodyText,
        );
      } catch (e) {
        debugPrint('Erreur planification bilan gérant #$notifId: $e');
      }
    }
  }

  /// Alerte locale immédiate lorsqu'une nouvelle demande d'arbitrage ou anomalie est détectée.
  Future<void> checkLiveUpdates({
    required List<Map<String, dynamic>> justifications,
    required List<Map<String, dynamic>> auditLogs,
  }) async {
    if (!_initialized) await initialize();

    if (!_initialBaselineCaptured) {
      for (final j in justifications) {
        if (j['id'] != null) _notifiedJustifIds.add(j['id'].toString());
      }
      for (final a in auditLogs) {
        if (a['id'] != null) _notifiedAuditIds.add(a['id'].toString());
      }
      _initialBaselineCaptured = true;
      return;
    }

    for (final j in justifications) {
      final id = j['id']?.toString();
      if (id == null || _notifiedJustifIds.contains(id)) continue;
      _notifiedJustifIds.add(id);
      if (j['status'] == 'PENDING') {
        final emp = j['pointage_employees'] as Map<String, dynamic>?;
        final empName = emp?['full_name']?.toString() ?? 'Un collaborateur';
        final reason = j['reason_text']?.toString() ?? 'Nouveau justificatif envoyé';
        await _plugin.show(
          id: id.hashCode & 0x7fffffff,
          title: 'Arbitrage RH : $empName',
          body: reason,
          notificationDetails: const NotificationDetails(android: _alertChannel),
        );
      }
    }

    for (final a in auditLogs) {
      final id = a['id']?.toString();
      if (id == null || _notifiedAuditIds.contains(id)) continue;
      _notifiedAuditIds.add(id);
      if (a['event_type'] == 'FRAUD_SUSPICION') {
        final details = a['details'] is Map ? a['details'] as Map : {};
        final name = details['employee_name']?.toString() ?? a['actor_name']?.toString() ?? 'Agent';
        final label = ManagerApiService.translateFraudReason(
          details['reason_code']?.toString(),
          details['reason_label']?.toString(),
        );
        await _plugin.show(
          id: (id.hashCode ^ 0x1357) & 0x7fffffff,
          title: 'Alerte Anti-Fraude — $name',
          body: label,
          notificationDetails: const NotificationDetails(android: _alertChannel),
        );
      }
    }
  }
}
