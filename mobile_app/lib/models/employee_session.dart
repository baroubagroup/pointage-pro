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

  // Planning de travail personnalisé
  final String? scheduleId;
  final String scheduleName;
  final String scheduleCategory;
  final double weeklyHours;
  final Map<String, dynamic> scheduleDayOverrides;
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

  /// Retourne le planning effectif pour une date donnée (en tenant compte des Jours Spéciaux).
  EffectiveDaySchedule effectiveScheduleForDate(DateTime date) {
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
}
