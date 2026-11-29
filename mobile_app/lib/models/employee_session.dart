import 'dart:convert';

class EffectiveDaySchedule {
  final int weekday;
  final bool isWorkingDay;
  final String category;
  final bool isArrivalOnly;
  final bool isDepartureOnly;
  final bool hasBreak;
  final String morningStart;
  final String morningEnd;
  final String lunchStart;
  final String lunchEnd;
  final String afternoonStart;
  final String afternoonEnd;
  final int toleranceMinutes;
  final bool isSpecialOverride;

  const EffectiveDaySchedule({
    required this.weekday,
    required this.isWorkingDay,
    required this.category,
    required this.isArrivalOnly,
    required this.isDepartureOnly,
    required this.hasBreak,
    required this.morningStart,
    required this.morningEnd,
    required this.lunchStart,
    required this.lunchEnd,
    required this.afternoonStart,
    required this.afternoonEnd,
    required this.toleranceMinutes,
    this.isSpecialOverride = false,
  });
}

class EmployeeSession {
  final String id;
  final String orgId;
  final String orgName;
  final String orgCode;
  final String fullName;
  final String phone;
  final String role;
  final String enrollmentToken;
  final String establishmentId;
  final String establishmentName;
  final String? boundDeviceId;
  final String? deviceModel;
  final String? employeeMatricule;
  final String? faceEmbeddingVector;
  final int faceUpdateCount;
  final double? establishmentLat;
  final double? establishmentLng;
  final double? establishmentRadius;

  // Planning de travail personnalisé & Missions terrain ponctuelles
  final String? scheduleId;
  final String scheduleName;
  final String scheduleCategory;
  final double weeklyHours;
  final Map<String, dynamic> scheduleDayOverrides;
  final List<Map<String, dynamic>> activeMissions;
  final List<int> workingDays;
  final String morningStart;
  final String morningEnd;
  final String lunchStart;
  final String lunchEnd;
  final String afternoonStart;
  final String afternoonEnd;
  final int toleranceMinutes;

  EmployeeSession({
    required this.id,
    this.orgId = "53055b65-de5a-40af-9f1c-d27bd83e7c68",
    this.orgName = "Watillo Enterprise",
    this.orgCode = "ORG-NB-2026-3653TB",
    required this.fullName,
    required this.phone,
    required this.role,
    required this.enrollmentToken,
    required this.establishmentId,
    required this.establishmentName,
    this.boundDeviceId,
    this.deviceModel,
    this.employeeMatricule,
    this.faceEmbeddingVector,
    this.faceUpdateCount = 0,
    this.establishmentLat,
    this.establishmentLng,
    this.establishmentRadius = 120.0,
    this.scheduleId,
    this.scheduleName = "Horaire Continu",
    this.scheduleCategory = "Continu",
    this.weeklyHours = 40.0,
    this.scheduleDayOverrides = const {},
    this.activeMissions = const [],
    this.workingDays = const [1, 2, 3, 4, 5],
    this.morningStart = "08:00",
    this.morningEnd = "17:00",
    this.lunchStart = "12:00",
    this.lunchEnd = "12:00",
    this.afternoonStart = "08:00",
    this.afternoonEnd = "17:00",
    this.toleranceMinutes = 15,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'org_id': orgId,
      'org_name': orgName,
      'org_code': orgCode,
      'full_name': fullName,
      'phone': phone,
      'role': role,
      'enrollment_token': enrollmentToken,
      'establishment_id': establishmentId,
      'establishment_name': establishmentName,
      'bound_device_id': boundDeviceId,
      'device_model': deviceModel,
      'employee_matricule': employeeMatricule,
      'face_embedding_vector': faceEmbeddingVector,
      'face_update_count': faceUpdateCount,
      'establishment_lat': establishmentLat,
      'establishment_lng': establishmentLng,
      'establishment_radius': establishmentRadius,
      'schedule_id': scheduleId,
      'schedule_name': scheduleName,
      'schedule_category': scheduleCategory,
      'weekly_hours': weeklyHours,
      'schedule_day_overrides': jsonEncode(scheduleDayOverrides),
      'active_missions': jsonEncode(activeMissions),
      'working_days': workingDays.join(','),
      'morning_start': morningStart,
      'morning_end': morningEnd,
      'lunch_start': lunchStart,
      'lunch_end': lunchEnd,
      'afternoon_start': afternoonStart,
      'afternoon_end': afternoonEnd,
      'tolerance_minutes': toleranceMinutes,
    };
  }

  factory EmployeeSession.fromMap(Map<String, dynamic> map) {
    List<int> parsedDays = [1, 2, 3, 4, 5];
    if (map['working_days'] != null) {
      if (map['working_days'] is List) {
        parsedDays = List<int>.from(map['working_days'].map((e) => (e as num).toInt()));
      } else if (map['working_days'] is String) {
        parsedDays = (map['working_days'] as String)
            .split(',')
            .where((s) => s.trim().isNotEmpty)
            .map((s) => int.tryParse(s.trim()) ?? 1)
            .toList();
      }
    }

    Map<String, dynamic> parsedOverrides = {};
    final rawOv = map['schedule_day_overrides'];
    if (rawOv is Map) {
      parsedOverrides = Map<String, dynamic>.from(rawOv);
    } else if (rawOv is String && rawOv.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawOv);
        if (decoded is Map) {
          parsedOverrides = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }

    List<Map<String, dynamic>> parsedMissions = [];
    final rawMissions = map['active_missions'];
    if (rawMissions is List) {
      parsedMissions = rawMissions.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } else if (rawMissions is String && rawMissions.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawMissions);
        if (decoded is List) {
          parsedMissions = decoded.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        }
      } catch (_) {}
    }

    final rawCat = map['schedule_category']?.toString().trim();
    final lStart = map['lunch_start']?.toString() ?? "12:00";
    final lEnd = map['lunch_end']?.toString() ?? "12:00";
    final inferredCat = (rawCat != null && rawCat.isNotEmpty)
        ? rawCat
        : ((lStart != lEnd && lStart.isNotEmpty && lEnd.isNotEmpty) ? 'Avec pause' : 'Continu');

    return EmployeeSession(
      id: map['id'] ?? '',
      orgId: map['org_id'] ?? '53055b65-de5a-40af-9f1c-d27bd83e7c68',
      orgName: map['org_name'] ?? 'Watillo Enterprise',
      orgCode: map['org_code'] ?? 'ORG-NB-2026-3653TB',
      fullName: map['full_name'] ?? 'Collaborateur',
      phone: map['phone'] ?? '',
      role: map['role'] ?? 'EMPLOYEE',
      enrollmentToken: map['enrollment_token'] ?? '',
      establishmentId: map['establishment_id'] ?? '',
      establishmentName: map['establishment_name'] ?? 'Siège Principal Bobo-Dioulasso',
      boundDeviceId: map['bound_device_id'],
      deviceModel: map['device_model'],
      employeeMatricule: map['employee_matricule'],
      faceEmbeddingVector: map['face_embedding_vector'],
      faceUpdateCount: map['face_update_count'] is int ? map['face_update_count'] : 0,
      establishmentLat: map['establishment_lat'] != null ? (map['establishment_lat'] as num).toDouble() : null,
      establishmentLng: map['establishment_lng'] != null ? (map['establishment_lng'] as num).toDouble() : null,
      establishmentRadius: map['establishment_radius'] != null ? (map['establishment_radius'] as num).toDouble() : 120.0,
      scheduleId: map['schedule_id'],
      scheduleName: map['schedule_name'] ?? "Horaire Standard",
      scheduleCategory: inferredCat,
      weeklyHours: map['weekly_hours'] != null ? (map['weekly_hours'] as num).toDouble() : 40.0,
      scheduleDayOverrides: parsedOverrides,
      activeMissions: parsedMissions,
      workingDays: parsedDays.isNotEmpty ? parsedDays : [1, 2, 3, 4, 5],
      morningStart: map['morning_start'] ?? "08:00",
      morningEnd: map['morning_end'] ?? "17:00",
      lunchStart: lStart,
      lunchEnd: lEnd,
      afternoonStart: map['afternoon_start'] ?? "08:00",
      afternoonEnd: map['afternoon_end'] ?? "17:00",
      toleranceMinutes: map['tolerance_minutes'] is int ? map['tolerance_minutes'] : 15,
    );
  }

  String _hhmm(String? v, String fallback) {
    if (v == null || v.trim().isEmpty) return fallback;
    final clean = v.trim();
    return clean.length >= 5 ? clean.substring(0, 5) : clean;
  }

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Retourne la mission / activité terrain active pour ce collaborateur à une date donnée, s'il y en a une.
  Map<String, dynamic>? activeMissionForDate(DateTime date) {
    final dk = _dateKey(date);
    for (final m in activeMissions) {
      if (m['is_active'] == false) continue;
      final startD = (m['start_date']?.toString() ?? '').trim();
      final endD = (m['end_date']?.toString() ?? startD).trim();
      if (startD.isEmpty || dk.compareTo(startD) < 0 || dk.compareTo(endD) > 0) continue;
      final bool allAssigned = m['assign_all'] == true;
      final List<String> ids = (m['employee_ids'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList();
      if (allAssigned || ids.contains(id)) {
        return m;
      }
    }
    return null;
  }

  double get effectiveLatToday =>
      (activeMissionForDate(DateTime.now())?['latitude'] as num?)?.toDouble() ?? establishmentLat ?? 11.24700;
  double get effectiveLngToday =>
      (activeMissionForDate(DateTime.now())?['longitude'] as num?)?.toDouble() ?? establishmentLng ?? -4.29180;
  double get effectiveRadiusToday =>
      (activeMissionForDate(DateTime.now())?['radius_meters'] as num?)?.toDouble() ?? establishmentRadius ?? 120.0;
  String get effectiveSiteNameToday =>
      activeMissionForDate(DateTime.now())?['site_name']?.toString() ?? establishmentName;

  /// Retourne le planning effectif pour une date donnée (priorité à une Mission active ce jour-là, puis Jours Spéciaux).
  EffectiveDaySchedule effectiveScheduleForDate(DateTime date) {
    final mission = activeMissionForDate(date);
    if (mission != null) {
      final dk = _dateKey(date);
      final wd = date.weekday;
      final rawMissionOvs = mission['day_overrides'] is Map
          ? Map<String, dynamic>.from(mission['day_overrides'])
          : <String, dynamic>{};
      final rawDayOv = rawMissionOvs[dk] ?? rawMissionOvs[wd.toString()];
      final bool hasDayOv = rawDayOv is Map;
      final Map<String, dynamic> ov = hasDayOv ? Map<String, dynamic>.from(rawDayOv) : {};

      final mCat = (mission['category']?.toString() ?? 'Continu').trim();
      final isArrOnly = mCat == 'Arrivée seule';
      final isDepOnly = mCat == 'Départ seul';

      final mStart = _hhmm(hasDayOv ? ov['morning_start']?.toString() : null, _hhmm(mission['morning_start']?.toString(), '08:00'));
      final aEnd = _hhmm(hasDayOv ? ov['afternoon_end']?.toString() : null, _hhmm(mission['afternoon_end']?.toString(), '17:00'));
      final lStart = _hhmm(hasDayOv ? ov['lunch_start']?.toString() : null, _hhmm(mission['lunch_start']?.toString(), '12:00'));
      final lEnd = _hhmm(hasDayOv ? ov['lunch_end']?.toString() : null, _hhmm(mission['lunch_end']?.toString(), '13:00'));
      final tol = (mission['tolerance_minutes'] as num?)?.toInt() ?? 15;

      final bool hasBreak;
      if (isArrOnly || isDepOnly) {
        hasBreak = false;
      } else if (hasDayOv && ov.containsKey('has_break')) {
        hasBreak = ov['has_break'] == true;
      } else if (mCat == 'Continu') {
        hasBreak = false;
      } else if (mCat == 'Avec pause') {
        hasBreak = true;
      } else {
        hasBreak = lStart != lEnd && lStart.isNotEmpty && lEnd.isNotEmpty;
      }

      return EffectiveDaySchedule(
        weekday: wd,
        isWorkingDay: true,
        category: mCat,
        isArrivalOnly: isArrOnly,
        isDepartureOnly: isDepOnly,
        hasBreak: hasBreak,
        morningStart: mStart,
        morningEnd: hasBreak ? lStart : (isArrOnly ? mStart : aEnd),
        lunchStart: lStart,
        lunchEnd: lEnd,
        afternoonStart: hasBreak ? lEnd : (isDepOnly ? aEnd : mStart),
        afternoonEnd: aEnd,
        toleranceMinutes: isDepOnly ? 0 : tol,
        isSpecialOverride: true,
      );
    }

    final wd = date.weekday;
    final rawOv = scheduleDayOverrides[wd.toString()];
    final bool hasOv = rawOv is Map;
    final Map<String, dynamic> ov = hasOv ? Map<String, dynamic>.from(rawOv) : {};

    final isWorking = workingDays.contains(wd) || hasOv;
    final isArrOnly = scheduleCategory == 'Arrivée seule';
    final isDepOnly = scheduleCategory == 'Départ seul';

    final mStart = _hhmm(hasOv ? ov['morning_start']?.toString() : null, morningStart);
    final aEnd = _hhmm(hasOv ? ov['afternoon_end']?.toString() : null, afternoonEnd);
    final lStart = _hhmm(hasOv ? ov['lunch_start']?.toString() : null, lunchStart);
    final lEnd = _hhmm(hasOv ? ov['lunch_end']?.toString() : null, lunchEnd);

    final bool hasBreak;
    if (isArrOnly || isDepOnly) {
      hasBreak = false;
    } else if (hasOv && ov.containsKey('has_break')) {
      hasBreak = ov['has_break'] == true;
    } else if (scheduleCategory == 'Continu') {
      hasBreak = false;
    } else if (scheduleCategory == 'Avec pause') {
      hasBreak = true;
    } else {
      hasBreak = lStart != lEnd && lStart.isNotEmpty && lEnd.isNotEmpty;
    }

    return EffectiveDaySchedule(
      weekday: wd,
      isWorkingDay: isWorking,
      category: scheduleCategory,
      isArrivalOnly: isArrOnly,
      isDepartureOnly: isDepOnly,
      hasBreak: hasBreak,
      morningStart: mStart,
      morningEnd: hasBreak ? lStart : (isArrOnly ? mStart : aEnd),
      lunchStart: lStart,
      lunchEnd: lEnd,
      afternoonStart: hasBreak ? lEnd : (isDepOnly ? aEnd : mStart),
      afternoonEnd: aEnd,
      toleranceMinutes: isDepOnly ? 0 : toleranceMinutes,
      isSpecialOverride: hasOv,
    );
  }

  bool get isArrivalOnly => scheduleCategory == 'Arrivée seule';
  bool get isDepartureOnly => scheduleCategory == 'Départ seul';
  bool get hasBreakToday => effectiveScheduleForDate(DateTime.now()).hasBreak;

  /// Vérifie si aujourd'hui est un jour de travail prévu pour ce collaborateur
  bool isWorkingToday() {
    return effectiveScheduleForDate(DateTime.now()).isWorkingDay;
  }

  String get matricule => employeeMatricule ?? 'MAT-2026-001';

  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    } else if (parts.isNotEmpty && parts[0].isNotEmpty) {
      return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
    }
    return 'CP';
  }

  String get displayRole {
    if (role == 'EMPLOYEE') return 'Collaborateur';
    if (role == 'MANAGER') return 'Responsable de Site';
    if (role == 'ADMIN') return 'Directeur / Gérant';
    return role;
  }

  static int parseClockMinutes(String hhmm, [int fallbackMinutes = 480]) {
    final parts = hhmm.split(':');
    final h = int.tryParse(parts.first.trim());
    final m = parts.length > 1 ? int.tryParse(parts[1].trim()) : 0;
    if (h == null || m == null) return fallbackMinutes;
    return h.clamp(0, 23) * 60 + m.clamp(0, 59);
  }

  static String formatMinutesHHMM(int totalMin) {
    final safe = ((totalMin % 1440) + 1440) % 1440;
    final h = (safe ~/ 60).toString().padLeft(2, '0');
    final m = (safe % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }

  /// Heure minimale d'ouverture du pointage d'arrivée (`morning_start - 30 min`).
  static int earliestCheckInMinutes(int startMinutes, {int windowMinutes = 30}) {
    return (startMinutes - windowMinutes + 1440) % 1440;
  }

  /// Indique si le pointage d'arrivée doit être bloqué car effectué trop tôt avant `morning_start - 30 min`.
  static bool isEarlyCheckInLocked({
    required int currentMinutes,
    required int startMinutes,
    required int endMinutes,
    int windowMinutes = 30,
  }) {
    final earliest = earliestCheckInMinutes(startMinutes, windowMinutes: windowMinutes);
    if (startMinutes >= windowMinutes) {
      if (currentMinutes < earliest) return true;
      // Pour un service de jour (début <= 12h00, fin <= 18h00), bloque aussi tard le soir (>= 21h00).
      if (startMinutes <= 12 * 60 && endMinutes <= 18 * 60 && currentMinutes >= 21 * 60) {
        return true;
      }
      return false;
    }
    return currentMinutes >= startMinutes + 120 && currentMinutes < earliest;
  }
}
