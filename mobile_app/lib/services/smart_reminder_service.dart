import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../models/employee_session.dart';

class SmartReminderService {
  static final SmartReminderService _instance = SmartReminderService._internal();
  factory SmartReminderService() => _instance;
  SmartReminderService._internal();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const _morningPreChannel = AndroidNotificationDetails(
    'watillo_reminders_morning',
    'Rappels de Pointage Matin',
    channelDescription: 'Rappels anti-oubli pour l\'arrivée au poste',
    importance: Importance.high,
    priority: Priority.high,
    visibility: NotificationVisibility.public,
  );

  static const _proverbChannel = AndroidNotificationDetails(
    'watillo_motivation',
    'Messages de Motivation',
    channelDescription: 'Citations positives de début et fin de journée',
    importance: Importance.defaultImportance,
    priority: Priority.defaultPriority,
    visibility: NotificationVisibility.public,
  );

  static const _eveningChannel = AndroidNotificationDetails(
    'watillo_reminders_evening',
    'Rappels de Fin de Journée',
    channelDescription: 'Rappels anti-oubli pour le pointage de départ',
    importance: Importance.high,
    priority: Priority.high,
    visibility: NotificationVisibility.public,
  );

  static const List<String> _morningProverbs = [
    "Un pas régulier mène plus loin qu'une course précipitée. Excellente journée de travail !",
    "La constance transforme les petits efforts quotidiens en résultats durables. Bon courage !",
    "Chaque matin est une nouvelle occasion de bâtir quelque chose dont vous serez fier.",
    "L'excellence n'est pas un acte isolé, c'est une habitude de chaque jour. Bonne journée !",
    "Votre énergie d'aujourd'hui construit votre réussite de demain. Plein succès à vous !",
  ];

  static const List<String> _eveningProverbs = [
    "Merci pour votre engagement d'aujourd'hui. Savourez votre repos bien mérité !",
    "Chaque journée accomplie avec sérieux est une victoire. Très belle fin de journée !",
    "Le travail bien fait apporte toujours la sérénité du soir. Prenez soin de vous !",
    "Bravo pour votre contribution aujourd'hui. Profitez pleinement de votre soirée !",
  ];

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      tz_data.initializeTimeZones();
      final offset = DateTime.now().timeZoneOffset;
      tz.Location? matched;
      if (offset.inMinutes == 0) {
        try {
          matched = tz.getLocation('Africa/Abidjan');
        } catch (_) {}
      }
      if (matched == null) {
        for (final loc in tz.timeZoneDatabase.locations.values) {
          if (loc.currentTimeZone.offset == offset) {
            matched = loc;
            break;
          }
        }
      }
      tz.setLocalLocation(matched ?? tz.UTC);

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const settings = InitializationSettings(android: androidInit);
      await _plugin.initialize(settings: settings);

      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();
      await androidPlugin?.requestExactAlarmsPermission();

      const channels = [
        AndroidNotificationChannel(
          'pointagepro_urgent_alerts',
          'Annonces & Urgences Direction',
          description: 'Alertes push prioritaires de la direction et ordres de mission',
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
          enableLights: true,
        ),
        AndroidNotificationChannel(
          'watillo_reminders_morning',
          'Rappels de Pointage Matin',
          description: 'Rappels anti-oubli pour l\'arrivée au poste',
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
        AndroidNotificationChannel(
          'watillo_motivation',
          'Messages de Motivation',
          description: 'Citations positives de début et fin de journée',
          importance: Importance.defaultImportance,
          playSound: true,
        ),
        AndroidNotificationChannel(
          'watillo_reminders_evening',
          'Rappels de Fin de Journée',
          description: 'Rappels anti-oubli pour le pointage de départ',
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      ];
      for (final ch in channels) {
        await androidPlugin?.createNotificationChannel(ch);
      }

      _initialized = true;
    } catch (e) {
      debugPrint('Avertissement SmartReminderService init: $e');
    }
  }

  /// ID déterministe pour un jour donné (YYYYMMDD * 10 + slot)
  int _notifId(DateTime day, int slot) {
    final dayCode = (day.year % 100) * 10000 + day.month * 100 + day.day;
    return dayCode * 10 + slot;
  }

  Future<void> cancelMorningRemindersForToday() async {
    if (!_initialized) await initialize();
    final now = DateTime.now();
    try {
      await _plugin.cancel(id: _notifId(now, 1));
      await _plugin.cancel(id: _notifId(now, 2));
    } catch (_) {}
  }

  Future<void> cancelEveningReminderForToday() async {
    if (!_initialized) await initialize();
    final now = DateTime.now();
    try {
      await _plugin.cancel(id: _notifId(now, 5));
    } catch (_) {}
  }

  int _parseMinutes(String hhmm, int fallback) {
    final parts = hhmm.split(':');
    final h = int.tryParse(parts.first.trim());
    final m = parts.length > 1 ? int.tryParse(parts[1].trim()) : 0;
    if (h == null || m == null) return fallback;
    return h * 60 + m;
  }

  Future<void> scheduleForSession(
    EmployeeSession session, {
    bool hasCheckedInToday = false,
    bool hasCheckedOutToday = false,
  }) async {
    if (!_initialized) await initialize();
    final now = DateTime.now();

    for (int offset = 0; offset < 7; offset++) {
      final day = DateTime(now.year, now.month, now.day).add(Duration(days: offset));
      final eff = session.effectiveScheduleForDate(day);
      if (!eff.isWorkingDay) continue;

      final startMin = _parseMinutes(eff.morningStart, 8 * 60);
      final endMin = _parseMinutes(eff.afternoonEnd, 17 * 60);

      // 1 & 2 & 3 : Rappels d'arrivée & proverbe du matin (sauf Départ seul)
      if (!eff.isDepartureOnly && !(offset == 0 && hasCheckedInToday)) {
        await _scheduleAtMinute(
          id: _notifId(day, 1),
          day: day,
          minuteOfDay: startMin - 5,
          title: 'Bonne arrivée !',
          body: 'Prise de poste à ${eff.morningStart}. Pensez à pointer votre arrivée sur Watillo.',
          details: const NotificationDetails(android: _morningPreChannel),
        );

        final secondDelay = (eff.toleranceMinutes ~/ 2).clamp(3, 20);
        await _scheduleAtMinute(
          id: _notifId(day, 2),
          day: day,
          minuteOfDay: startMin + secondDelay,
          title: 'Rappel Pointage Matin',
          body: 'Avez-vous validé votre arrivée ? Effectuez votre pointage dans Watillo.',
          details: const NotificationDetails(android: _morningPreChannel),
        );
      }

      if (!eff.isDepartureOnly) {
        final quote = _morningProverbs[(day.day + offset) % _morningProverbs.length];
        await _scheduleAtMinute(
          id: _notifId(day, 3),
          day: day,
          minuteOfDay: startMin + 12,
          title: 'Belle journée à vous',
          body: quote,
          details: const NotificationDetails(android: _proverbChannel),
        );
      }

      // 4 & 5 : Motivation fin de journée & rappel départ (sauf Arrivée seule)
      if (!eff.isArrivalOnly) {
        final endQuote = _eveningProverbs[(day.day + offset) % _eveningProverbs.length];
        await _scheduleAtMinute(
          id: _notifId(day, 4),
          day: day,
          minuteOfDay: endMin + 7,
          title: 'Fin de service',
          body: endQuote,
          details: const NotificationDetails(android: _proverbChannel),
        );

        if (!(offset == 0 && hasCheckedOutToday)) {
          await _scheduleAtMinute(
            id: _notifId(day, 5),
            day: day,
            minuteOfDay: endMin + 17,
            title: 'Rappel Pointage Départ',
            body: 'Votre journée s\'est achevée à ${eff.afternoonEnd}. N\'oubliez pas de pointer votre départ.',
            details: const NotificationDetails(android: _eveningChannel),
          );
        }
      }
    }
  }

  Future<void> _scheduleAtMinute({
    required int id,
    required DateTime day,
    required int minuteOfDay,
    required String title,
    required String body,
    required NotificationDetails details,
  }) async {
    if (minuteOfDay < 0 || minuteOfDay >= 24 * 60) return;
    final h = minuteOfDay ~/ 60;
    final m = minuteOfDay % 60;
    final scheduledLocal = DateTime(day.year, day.month, day.day, h, m);
    if (!scheduledLocal.isAfter(DateTime.now())) return;

    try {
      final tzTime = tz.TZDateTime.from(scheduledLocal, tz.local);
      try {
        await _plugin.zonedSchedule(
          id: id,
          scheduledDate: tzTime,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          title: title,
          body: body,
        );
      } catch (_) {
        await _plugin.zonedSchedule(
          id: id,
          scheduledDate: tzTime,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: title,
          body: body,
        );
      }
    } catch (e) {
      debugPrint('Erreur planification rappel #$id: $e');
    }
  }
}
