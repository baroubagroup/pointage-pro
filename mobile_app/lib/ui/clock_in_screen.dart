import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import '../models/employee_session.dart';
import '../models/punch_model.dart';
import '../services/face_recognition_service.dart';
import '../services/offline_sync_service.dart';
import '../services/security_service.dart';
import '../services/smart_reminder_service.dart';
import 'colleague_assistance_dialog.dart';
import 'enrollment_screen.dart';
import 'justification_modal.dart';
import 'live_face_scanner_dialog.dart';
import 'watillo_logo.dart';
import 'watillo_svg_icons.dart';

enum DayWorkState {
  notArrived,
  working,
  onBreak,
  completed,
}

class ClockInScreen extends StatefulWidget {
  final EmployeeSession session;
  final Future<void> Function(EmployeeSession)? onSwitchSession;

  const ClockInScreen({super.key, required this.session, this.onSwitchSession});

  @override
  State<ClockInScreen> createState() => _ClockInScreenState();
}

class _ClockInScreenState extends State<ClockInScreen> with SingleTickerProviderStateMixin {
  final SecurityService _securityService = SecurityService();
  final OfflineSyncService _syncService = OfflineSyncService();

  late Timer _clockTimer;
  late Timer _gpsDistanceTimer;
  late Timer _deviceBindingTimer;
  DateTime _currentTime = DateTime.now();
  bool _isLoading = false;
  int _pendingSyncCount = 0;

  // Radar GPS & Wi-Fi dynamique + Bouclier Anti-Fraude
  double _distanceToSiteMeters = 18.0;
  bool _isInGeofence = true;
  bool _gpsReady = false;
  String? _wifiBssid;
  String? _localPhotoPath;
  String? _securityViolationReason;
  String? _securityViolationCode;
  String? _lastAutoReportedSig;
  DateTime? _lastAutoReportedAt;
  String? _cachedDeviceId;
  EmployeeSession? _latestSession;
  bool _faceEnrollmentPromptActive = false;

  // Timeline 4 Temps & State Machine
  DayWorkState _workState = DayWorkState.notArrived;
  String _stateSubtitle = "Prêt pour votre arrivée";
  String? _todayCheckIn;
  String? _todayBreakStart;
  String? _todayBreakEnd;
  String? _todayCheckOut;
  bool _hasCompletedBreakCycle = false;
  bool _hasUsedReopenToday = false;
  int _todayPunchCount = 0;
  DateTime? _lastPunchActionTime;
  bool _isFingerprintPressed = false;

  static const MethodChannel _feedbackChannel = MethodChannel('com.barouba.watillo/feedback');

  // Animation Radar Pulse
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();

    // 1. Animation de pulsation respirante continue pour le radar
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1850),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.35).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // 2. Horloge temps réel inaltérable
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {
          _currentTime = DateTime.now();
        });
      }
    });

    // 3. Écoute de l'état de synchronisation Supabase
    _syncService.pendingCountStream.listen((count) {
      if (mounted) {
        setState(() {
          _pendingSyncCount = count;
        });
      }
    });

    _refreshDayFSM();
    _loadLocalPhoto();
    _enforceInitialFaceEnrollmentIfRequired();
    _securityService.startAntiFraudMonitoring();
    _startLiveGpsTracking();
    _verifyDeviceLinkActive();
    _deviceBindingTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      _verifyDeviceLinkActive();
    });
  }

  Future<void> _enforceInitialFaceEnrollmentIfRequired() async {
    try {
      final secConfig = await _syncService.getOrganizationSecurityConfig(widget.session.orgId);
      final bool requireFace = secConfig['require_face_on_punch'] != false;
      _syncService.leaderboardEnabledNotifier.value = secConfig['leaderboard_enabled'] != false;
      if (!requireFace || !mounted) return;

      final effSession = _latestSession ?? widget.session;
      final existingVec = effSession.faceEmbeddingVector ?? '';
      if (existingVec.startsWith(FaceRecognitionService.vectorPrefix)) return;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _promptMandatoryFaceEnrollment();
        }
      });
    } catch (e) {
      debugPrint("Erreur contrôle initial Face ID: $e");
    }
  }

  Future<bool> _promptMandatoryFaceEnrollment() async {
    if (_faceEnrollmentPromptActive || !mounted) return false;
    _faceEnrollmentPromptActive = true;
    try {
      while (mounted) {
        final effSession = _latestSession ?? widget.session;
        if ((effSession.faceEmbeddingVector ?? '').startsWith(FaceRecognitionService.vectorPrefix)) {
          return true;
        }
        final outcome = await showDialog<LiveFaceScanOutcome>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => LiveFaceScannerDialog(
            mode: FaceScanMode.mandatoryFirstEnrollment,
            employeeName: effSession.fullName,
            keepPhotoFile: true,
          ),
        );

        if (!mounted) return false;
        if (outcome == null) return false;

        if (outcome.requestedLogout) {
          final fallback = await _syncService.leaveCompanyMembership(effSession.id);
          if (!mounted) return false;
          if (fallback != null && widget.onSwitchSession != null) {
            await widget.onSwitchSession!(fallback);
          } else {
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const EnrollmentScreen()),
              (route) => false,
            );
          }
          return false;
        }

        if (!outcome.verified) continue;

        final res = await _syncService.updateFaceSignature(
          employeeId: effSession.id,
          newVector: outcome.biometricVector,
          currentUpdateCount: effSession.faceUpdateCount,
          orgId: effSession.orgId,
          orgCode: effSession.orgCode,
          employeeName: effSession.fullName,
          allowInitialMigration: true,
        );

        if (res['success'] == true) {
          if (outcome.photoPath != null) {
            final saved = await _syncService.saveLocalProfilePhoto(effSession.id, outcome.photoPath!);
            if (mounted && saved != null) setState(() => _localPhotoPath = saved);
          }
          final updated = await _syncService.getStoredEmployeeSession();
          if (updated != null && mounted) {
            setState(() => _latestSession = updated);
            _showSnackbar("Visage V3 certifié ! Votre compte est protégé par Face ID au pointage.");
            if (widget.onSwitchSession != null) {
              unawaited(widget.onSwitchSession!(updated));
            }
          }
          return true;
        } else {
          if (outcome.photoPath != null) {
            try {
              await File(outcome.photoPath!).delete();
            } catch (_) {}
          }
          if (!mounted) return false;
          await showDialog<void>(
            context: context,
            builder: (errCtx) => AlertDialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
              title: const Text(
                "Enrôlement facial refusé",
                style: TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.w900, fontSize: 16),
              ),
              content: Text(
                res['message']?.toString() ?? "Impossible d'enregistrer cette signature faciale.",
                style: const TextStyle(color: Color(0xFF334155), fontSize: 13),
              ),
              actions: [
                ElevatedButton(
                  onPressed: () => Navigator.pop(errCtx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1D4ED8),
                    foregroundColor: Colors.white,
                  ),
                  child: const Text("Reprendre"),
                ),
              ],
            ),
          );
        }
      }
      return false;
    } finally {
      _faceEnrollmentPromptActive = false;
    }
  }

  Future<void> _loadLocalPhoto() async {
    final path = await _syncService.getLocalProfilePhotoPath(widget.session.id);
    if (mounted && path != null) {
      setState(() => _localPhotoPath = path);
      _syncService.localProfilePhotoNotifier.value = path;
    }
  }

  Future<void> _verifyDeviceLinkActive() async {
    try {
      final meta = await _securityService.getDeviceMetadata();
      final isStillActive = await _syncService.verifyDeviceBindingActive(
        widget.session.id,
        meta.deviceId,
      );
      if (!isStillActive && mounted) {
        final nextSession = await _syncService.leaveCompanyMembership(widget.session.id);
        _showDeviceUnboundDialog(nextSession);
      }
    } catch (e) {
      debugPrint("Erreur vérification liaison: $e");
    }
  }

  void _showDeviceUnboundDialog([EmployeeSession? fallbackSession]) {
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Row(
          children: [
            Icon(Icons.phonelink_erase, color: Color(0xFFEF4444), size: 24),
            SizedBox(width: 8),
            Text("Appareil Dissocié", style: TextStyle(color: Color(0xFF0F172A), fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          fallbackSession != null
              ? "Ce smartphone a été délié de ${widget.session.orgName} par son responsable.\n\nVos autres espaces d'entreprise restent actifs. Vous pouvez basculer vers ${fallbackSession.orgName} ou réenrôler cet établissement."
              : "Ce smartphone a été délié de votre compte par votre superviseur ou la session a expiré.\n\nVeuillez scanner à nouveau votre QR code d'enrôlement ou saisir votre code d'activation.",
          style: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
        ),
        actions: [
          if (fallbackSession != null)
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                widget.onSwitchSession?.call(fallbackSession);
              },
              child: Text("Basculer vers ${fallbackSession.orgName}"),
            ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (c) => const EnrollmentScreen()),
                (route) => false,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: const Text("Réenrôler mon Téléphone", style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _clockTimer.cancel();
    _gpsDistanceTimer.cancel();
    _deviceBindingTimer.cancel();
    _pulseController.dispose();
    _securityService.stopAntiFraudMonitoring();
    super.dispose();
  }

  /// Calcul en continu de la distance au site de l'entreprise
  void _startLiveGpsTracking() {
    _updateGpsDistance();
    _gpsDistanceTimer = Timer.periodic(const Duration(seconds: 12), (timer) {
      _updateGpsDistance();
    });
  }

  Future<void> _updateGpsDistance() async {
    try {
      final verified = await _securityService.getVerifiedSecurePosition(
        deepScan: false,
        hardBlock: true,
      );
      final Position pos = verified.position;

      // Coordonnées cibles (Mission ponctuelle du jour si active, sinon site permanent)
      final double siteLat = widget.session.effectiveLatToday;
      final double siteLng = widget.session.effectiveLngToday;
      final double radius = widget.session.effectiveRadiusToday;

      final double dist = Geolocator.distanceBetween(
        pos.latitude,
        pos.longitude,
        siteLat,
        siteLng,
      );

      final bssid = await _securityService.getConnectedWifiBssid();
      if (mounted) {
        setState(() {
          _securityViolationReason = null;
          _securityViolationCode = null;
          // Lissage exponentiel (Moving Average) pour amortir la gigue des satellites
          if (_distanceToSiteMeters == 18.0 || !_gpsReady) {
            _distanceToSiteMeters = dist;
          } else {
            _distanceToSiteMeters = (_distanceToSiteMeters * 0.35 + dist * 0.65);
          }
          _isInGeofence = _distanceToSiteMeters <= radius;
          _gpsReady = true;
          _wifiBssid = bssid;
        });
      }
    } on SecurityViolationException catch (secEx) {
      if (mounted) {
        setState(() {
          _securityViolationReason = secEx.message;
          _securityViolationCode = secEx.reasonCode;
          _isInGeofence = false;
          _gpsReady = true;
        });
      }
      _reportRealtimeSecurityViolation(secEx);
    } catch (e) {
      // Conserver la dernière mesure connue en cas d'atténuation du signal GPS en intérieur
      if (mounted) {
        setState(() {
          if (_securityViolationReason == null) {
            _isInGeofence = _distanceToSiteMeters <= widget.session.effectiveRadiusToday;
          } else {
            _isInGeofence = false;
          }
          _gpsReady = true;
        });
      }
    }
  }

  Future<void> _reportRealtimeSecurityViolation(SecurityViolationException secEx) async {
    final nowUtc = DateTime.now().toUtc();
    final sig = secEx.signature;
    if (!shouldAutoReportViolation(
      lastReportedSignature: _lastAutoReportedSig,
      lastReportedAtUtc: _lastAutoReportedAt,
      currentSignature: sig,
      nowUtc: nowUtc,
    )) {
      return;
    }

    _lastAutoReportedSig = sig;
    _lastAutoReportedAt = nowUtc;

    try {
      _cachedDeviceId ??= (await _securityService.getDeviceMetadata()).deviceId;
    } catch (_) {}

    _syncService.reportFraudSuspicion(
      orgId: widget.session.orgId,
      orgCode: widget.session.orgCode,
      employeeId: widget.session.id,
      employeeName: widget.session.fullName,
      reasonCode: secEx.reasonCode,
      deviceId: _cachedDeviceId,
      details: {
        'trigger': 'realtime_shield_scan',
        ...secEx.details,
      },
    );
  }

  /// Machine à États Finis (FSM) : empêche le double pointage d'arrivée
  Future<void> _refreshDayFSM() async {
    final punches = await _syncService.getRecentPunches(widget.session.id);
    if (punches.isEmpty) {
      if (mounted) {
        setState(() {
          _workState = DayWorkState.notArrived;
          _stateSubtitle = "Prêt pour votre arrivée du matin";
        });
      }
      return;
    }

    // Filtrer les pointages d'aujourd'hui
    final now = DateTime.now();
    final todayPunches = punches.where((p) {
      final punchDate = p.recordedAtUtc.toLocal();
      return punchDate.year == now.year &&
          punchDate.month == now.month &&
          punchDate.day == now.day;
    }).toList();

    if (todayPunches.isEmpty) {
      if (mounted) {
        setState(() {
          _workState = DayWorkState.notArrived;
          _stateSubtitle = "Prêt pour votre arrivée du matin";
          _todayCheckIn = null;
          _todayBreakStart = null;
          _todayBreakEnd = null;
          _todayCheckOut = null;
          _hasCompletedBreakCycle = false;
        });
      }
      return;
    }

    String? ci;
    String? bs;
    String? be;
    String? co;
    for (final p in todayPunches.reversed) {
      final hhmm = DateFormat('HH:mm').format(p.recordedAtUtc.toLocal());
      switch (p.type) {
        case PunchType.checkIn:
          ci ??= hhmm;
          break;
        case PunchType.breakStart:
          bs ??= hhmm;
          break;
        case PunchType.breakEnd:
          be = hhmm;
          break;
        case PunchType.checkOut:
          co = hhmm;
          break;
      }
    }

    final latest = todayPunches.first;
    final timeStr = DateFormat('HH:mm').format(latest.recordedAtUtc.toLocal());
    final eff = widget.session.effectiveScheduleForDate(now);
    final reopenedAtUtc = await _syncService.getDailyReopenAtUtc(widget.session.id, now);
    final reopenedPunchCount = await _syncService.getDailyReopenPunchCount(widget.session.id, now);
    final bool reopenConsumed = reopenedAtUtc != null;
    final bool awaitingSingleReopenPunch = reopenConsumed &&
        ((reopenedPunchCount != null && todayPunches.length <= reopenedPunchCount) ||
            (reopenedPunchCount == null && !latest.recordedAtUtc.isAfter(reopenedAtUtc)));

    // Détermination de l'état adapté au mode de couloir horaire
    DayWorkState newState = DayWorkState.notArrived;
    String newSubtitle = "";

    switch (latest.type) {
      case PunchType.checkIn:
        if (eff.isArrivalOnly) {
          if (awaitingSingleReopenPunch) {
            newState = DayWorkState.notArrived;
            newSubtitle = "Journée réouverte (1 seule fois) — Prêt à repointer";
          } else {
            newState = DayWorkState.completed;
            newSubtitle = "Arrivée du jour validée à $timeStr ✓";
          }
        } else {
          newState = DayWorkState.working;
          newSubtitle = "En poste depuis $timeStr • Arrivée certifiée";
        }
        break;
      case PunchType.breakStart:
        newState = DayWorkState.onBreak;
        newSubtitle = "En pause déjeuner depuis $timeStr";
        break;
      case PunchType.breakEnd:
        newState = DayWorkState.working;
        newSubtitle = "En poste • Retour de pause à $timeStr";
        break;
      case PunchType.checkOut:
        if (awaitingSingleReopenPunch) {
          newState = DayWorkState.working;
          newSubtitle = "Journée réouverte (essai unique) — En poste";
        } else {
          newState = DayWorkState.completed;
          newSubtitle = "Journée clôturée à $timeStr";
        }
        break;
    }

    if (mounted) {
      setState(() {
        _workState = newState;
        _stateSubtitle = newSubtitle;
        _todayCheckIn = ci;
        _todayBreakStart = bs;
        _todayBreakEnd = be;
        _todayCheckOut = co;
        _hasCompletedBreakCycle = be != null;
        _hasUsedReopenToday = reopenConsumed;
        _todayPunchCount = todayPunches.length;
      });
    }

    unawaited(
      SmartReminderService().scheduleForSession(
        widget.session,
        hasCheckedInToday: ci != null,
        hasCheckedOutToday: newState == DayWorkState.completed,
      ),
    );
  }

  /// Déclencheur avec garde-fous anti-spam et dialogues de confirmation
  Future<void> _handlePunchWithGuardrails(PunchType type) async {
    if (_isLoading) return;

    // 0. Vérification de liaison active avec Supabase (Déconnexion immédiate si délié par l'admin)
    try {
      final meta = await _securityService.getDeviceMetadata();
      final isStillActive = await _syncService.verifyDeviceBindingActive(
        widget.session.id,
        meta.deviceId,
      );
      if (!isStillActive) {
        final nextSession = await _syncService.leaveCompanyMembership(widget.session.id);
        if (mounted) _showDeviceUnboundDialog(nextSession);
        return;
      }
    } catch (_) {}

    // 1. Protection Anti-Spam (délai de sécurité entre 2 actions rapides)
    if (_lastPunchActionTime != null) {
      final elapsed = DateTime.now().difference(_lastPunchActionTime!);
      if (elapsed < const Duration(seconds: 40)) {
        final confirmRapid = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: const Color(0xFF1E293B),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Row(
              children: [
                Icon(Icons.timer_outlined, color: Color(0xFFF59E0B)),
                SizedBox(width: 8),
                Text("Pointage Rapproché", style: TextStyle(color: Colors.white, fontSize: 16)),
              ],
            ),
            content: Text(
              "Votre précédente action date de seulement ${elapsed.inSeconds} secondes. Confirmez-vous vouloir enregistrer cette nouvelle action immédiatement ?",
              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text("Attendre", style: TextStyle(color: Color(0xFF94A3B8))),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF38BDF8)),
                child: const Text("Confirmer"),
              ),
            ],
          ),
        );
        if (confirmRapid != true) return;
      }
    }

    // 2. Contrôle de prise de poste tardive (horaires dépassés)
    if (type == PunchType.checkIn && widget.session.isWorkingToday()) {
      final now = DateTime.now();
      final parts = widget.session.afternoonEnd.split(':');
      final endHour = int.tryParse(parts[0]) ?? 17;
      final endMin = int.tryParse(parts.length > 1 ? parts[1] : '30') ?? 30;
      final endMinutes = endHour * 60 + endMin;
      final curMinutes = now.hour * 60 + now.minute;
      if (curMinutes > endMinutes + 15) {
        final confirmLateShift = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: const Color(0xFF1E293B),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Row(
              children: [
                Icon(Icons.nightlight_round, color: Color(0xFFF59E0B)),
                SizedBox(width: 8),
                Text("Prise de Poste Tardive", style: TextStyle(color: Colors.white, fontSize: 16)),
              ],
            ),
            content: Text(
              "Attention : L'horaire officiel de service d'aujourd'hui s'est achevé à ${widget.session.afternoonEnd}.\n\nConfirmez-vous cette prise de poste exceptionnelle (astreinte, heures supplémentaires ou décalage autorisé) ?",
              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text("Annuler", style: TextStyle(color: Color(0xFF94A3B8))),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF59E0B)),
                child: const Text("Confirmer"),
              ),
            ],
          ),
        );
        if (confirmLateShift != true) return;
      }
    }

    // 3. Dialogues de confirmation selon le type d'action
    if (type == PunchType.breakStart) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.free_breakfast_rounded, color: Color(0xFFF59E0B)),
              SizedBox(width: 8),
              Text("Départ en Pause Déjeuner", style: TextStyle(color: Colors.white, fontSize: 16)),
            ],
          ),
          content: Text(
            "Confirmez-vous votre départ en pause repas ? (Plage officielle : ${widget.session.lunchStart} - ${widget.session.lunchEnd}).",
            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text("Annuler", style: TextStyle(color: Color(0xFF94A3B8))),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF59E0B)),
              child: const Text("Confirmer la Pause"),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    } else if (type == PunchType.breakEnd) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.restart_alt_rounded, color: Color(0xFF38BDF8)),
              SizedBox(width: 8),
              Text("Reprise de Poste", style: TextStyle(color: Colors.white, fontSize: 16)),
            ],
          ),
          content: const Text(
            "Confirmez-vous votre retour de pause repas et la reprise immédiate de votre travail ?",
            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text("Annuler", style: TextStyle(color: Color(0xFF94A3B8))),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF38BDF8)),
              child: const Text("Confirmer la Reprise"),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    } else if (type == PunchType.checkOut) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.logout_rounded, color: Color(0xFFF43F5E)),
              SizedBox(width: 8),
              Text("Clôturer la Journée", style: TextStyle(color: Colors.white, fontSize: 16)),
            ],
          ),
          content: Text(
            "Confirmez-vous la fin définitive de votre journée de travail ? Vos heures seront certifiées. (Fin officielle : ${widget.session.afternoonEnd}).",
            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text("Annuler", style: TextStyle(color: Color(0xFF94A3B8))),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF43F5E),
                foregroundColor: Colors.white,
              ),
              child: const Text("Confirmer la Clôture"),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }

    _lastPunchActionTime = DateTime.now();
    await _triggerPunch(type);
  }

  /// Réouverture exceptionnelle autorisée 1 seule fois par jour, puis verrouillée avec justificatif Gérant.
  Future<void> _showReopenDayDialog() async {
    final alreadyReopened = await _syncService.hasUsedDailyReopenException(widget.session.id, DateTime.now());
    if (!mounted) return;
    if (alreadyReopened != _hasUsedReopenToday) {
      setState(() => _hasUsedReopenToday = alreadyReopened);
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Icon(
              alreadyReopened ? Icons.lock_clock_rounded : Icons.restart_alt_rounded,
              color: alreadyReopened ? const Color(0xFF1D4ED8) : const Color(0xFFD97706),
              size: 24,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                alreadyReopened ? "Journée définitivement clôturée" : "Réouvrir la journée ?",
                style: const TextStyle(color: Color(0xFF0F172A), fontSize: 16, fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        content: Text(
          alreadyReopened
              ? "Vous avez déjà utilisé votre unique réouverture exceptionnelle pour aujourd'hui.\n\nPour toute nouvelle modification, veuillez envoyer un justificatif à votre Gérant."
              : "Vous avez déjà clôturé votre journée. En cas d'oubli de scan de départ, vous pouvez la réouvrir 1 seule fois aujourd'hui pour repointer.\n\nAprès cette tentative unique, la journée sera définitivement verrouillée.",
          style: const TextStyle(color: Color(0xFF475569), fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Fermer", style: TextStyle(color: Color(0xFF64748B))),
          ),
          if (!alreadyReopened)
            ElevatedButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                await _syncService.markDailyReopenExceptionUsed(
                  session: widget.session,
                  localDay: DateTime.now(),
                  currentTodayPunchCount: _todayPunchCount,
                );
                await _refreshDayFSM();
                if (mounted) {
                  _showSnackbar("Journée réouverte (essai unique 1/1). Effectuez votre pointage.", isError: false);
                }
              },
              icon: const Icon(Icons.lock_open_rounded, size: 16),
              label: const Text("Réouvrir (1 fois/jour)"),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD97706),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            )
          else
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                JustificationModal.show(context, employeeId: widget.session.id);
              },
              icon: const Icon(Icons.assignment_late_outlined, size: 16),
              label: const Text("Justifier au Gérant"),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1D4ED8),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
        ],
      ),
    );
  }

  int _parseClockMinutes(String hhmm, int fallbackMinutes) {
    final parts = hhmm.split(':');
    final h = int.tryParse(parts.first.trim());
    final m = parts.length > 1 ? int.tryParse(parts[1].trim()) : 0;
    if (h == null || m == null) return fallbackMinutes;
    return h * 60 + m;
  }

  String _formatMinutesHHMM(int totalMin) {
    final safe = totalMin.clamp(0, 23 * 60 + 59);
    final h = (safe ~/ 60).toString().padLeft(2, '0');
    final m = (safe % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }

  /// Exécution du pointage avec contrôles de sécurité réels
  Future<void> _triggerPunch(PunchType type) async {
    // 0. Bouclier Anti-Fraude immédiat : si une anomalie active a été détectée par la sonde, on re-vérifie à la volée avant même le géofencing
    if (_securityViolationReason != null) {
      setState(() => _isLoading = true);
      try {
        final precheck = await _securityService.getVerifiedSecurePosition(
          deepScan: true,
          hardBlock: true,
        );
        final dist = Geolocator.distanceBetween(
          precheck.position.latitude,
          precheck.position.longitude,
          widget.session.effectiveLatToday,
          widget.session.effectiveLngToday,
        );
        if (mounted) {
          setState(() {
            _securityViolationReason = null;
            _securityViolationCode = null;
            _distanceToSiteMeters = dist;
            _isInGeofence = dist <= widget.session.effectiveRadiusToday;
            _isLoading = false;
          });
        }
      } on SecurityViolationException catch (secEx) {
        final dev = await _securityService.getDeviceMetadata();
        _syncService.reportFraudSuspicion(
          orgId: widget.session.orgId,
          orgCode: widget.session.orgCode,
          employeeId: widget.session.id,
          employeeName: widget.session.fullName,
          reasonCode: secEx.reasonCode,
          deviceId: dev.deviceId,
          details: {
            'punch_type': type.name,
            ...secEx.details,
          },
        );
        if (mounted) {
          setState(() {
            _securityViolationReason = secEx.message;
            _securityViolationCode = secEx.reasonCode;
            _isInGeofence = false;
            _isLoading = false;
          });
          await _showSecurityViolationDialog(secEx.reasonCode, secEx.message, secEx.details);
        }
        return;
      } catch (_) {
        if (mounted) setState(() => _isLoading = false);
      }
    }

    // 1. Verrouillage matinal strict : interdiction de pointer l'arrivée plus de 30 min avant l'heure prévue
    final now = DateTime.now();
    final eff = widget.session.effectiveScheduleForDate(now);
    final int currentMinutes = now.hour * 60 + now.minute;
    final int startMinutes = EmployeeSession.parseClockMinutes(eff.morningStart, 8 * 60);
    final int endMinutes = EmployeeSession.parseClockMinutes(eff.afternoonEnd, 17 * 60);

    if (type == PunchType.checkIn && !eff.isDepartureOnly) {
      if (EmployeeSession.isEarlyCheckInLocked(
        currentMinutes: currentMinutes,
        startMinutes: startMinutes,
        endMinutes: endMinutes,
      )) {
        final int earliestAllowed = EmployeeSession.earliestCheckInMinutes(startMinutes);
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            title: const Row(
              children: [
                Icon(Icons.lock_clock_rounded, color: Color(0xFFF59E0B), size: 24),
                SizedBox(width: 8),
                Expanded(
                  child: Text("Pointage pas encore ouvert", style: TextStyle(color: Color(0xFF0F172A), fontSize: 16, fontWeight: FontWeight.w900)),
                ),
              ],
            ),
            content: Text(
              "Votre prise de poste est prévue à ${eff.morningStart}.\nLe pointage d'arrivée n'est autorisé qu'à partir de 30 minutes avant (${EmployeeSession.formatMinutesHHMM(earliestAllowed)}).",
              style: const TextStyle(color: Color(0xFF475569), fontSize: 13, height: 1.4),
            ),
            actions: [
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
                child: const Text("Compris"),
              ),
            ],
          ),
        );
        return;
      }
    }

    // 2. Contrôle du géofencing + remontée suspicion palier
    final maxRadius = widget.session.effectiveRadiusToday;
    if (!_isInGeofence && _distanceToSiteMeters > maxRadius) {
      _syncService.reportFraudSuspicion(
        orgId: widget.session.orgId,
        orgCode: widget.session.orgCode,
        employeeId: widget.session.id,
        employeeName: widget.session.fullName,
        reasonCode: 'OUT_OF_GEOFENCE_ATTEMPT',
        details: {
          'distance_meters': _distanceToSiteMeters.round(),
          'max_radius_meters': maxRadius.round(),
          'punch_type': type.name,
        },
      );
      _showOutOfZoneDialog();
      return;
    }

    setState(() => _isLoading = true);

    try {
      // 3. Biométrie appareil (Touch ID / Face ID) selon la politique d'entreprise
      final secConfig = await _syncService.getOrganizationSecurityConfig(widget.session.orgId);
      if (secConfig['require_biometrics'] == true) {
        bool authenticated = await _securityService.authenticateBiometric();
        if (!authenticated) {
          _showSnackbar("Pointage annulé : la validation biométrique (Empreinte / FaceID) est exigée par l'entreprise.", isError: true);
          setState(() => _isLoading = false);
          return;
        }
      }

      // 3b. Scan facial haute précision en direct (preuve physique réelle sur site, anti-prêt de téléphone)
      final bool requireFaceOnPunch = secConfig['require_face_on_punch'] != false;
      if (requireFaceOnPunch) {
        String currentFaceVec = (_latestSession ?? widget.session).faceEmbeddingVector ?? '';
        if (!currentFaceVec.startsWith(FaceRecognitionService.vectorPrefix)) {
          if (mounted) setState(() => _isLoading = false);
          final enrolledOk = await _promptMandatoryFaceEnrollment();
          if (!enrolledOk || !mounted) return;
          currentFaceVec = (_latestSession ?? widget.session).faceEmbeddingVector ?? '';
          if (!currentFaceVec.startsWith(FaceRecognitionService.vectorPrefix)) {
            _showSnackbar("Enrôlement facial V3 requis avant tout pointage.", isError: true);
            return;
          }
          setState(() => _isLoading = true);
        }

        if (!mounted) return;
        final deviceForFraud = await _securityService.getDeviceMetadata();
        if (!mounted) return;
        final faceOutcome = await showDialog<LiveFaceScanOutcome>(
          context: context,
          barrierDismissible: false,
          builder: (_) => LiveFaceScannerDialog(
            mode: FaceScanMode.verifyPunch,
            employeeName: (_latestSession ?? widget.session).fullName,
            expectedVector: currentFaceVec,
            keepPhotoFile: false,
            onIdentityMismatch: (double mismatchScore) async {
              await _syncService.reportFraudSuspicion(
                orgId: widget.session.orgId,
                orgCode: widget.session.orgCode,
                employeeId: widget.session.id,
                employeeName: widget.session.fullName,
                reasonCode: 'FACE_MISMATCH_PUNCH',
                deviceId: deviceForFraud.deviceId,
                details: {
                  'punch_type': type.name,
                  'similarity_percent': double.parse(mismatchScore.toStringAsFixed(1)),
                  'threshold_percent': FaceRecognitionService.minSimilarityThreshold,
                },
              );
            },
          ),
        );

        if (faceOutcome == null || !faceOutcome.verified) {
          if (mounted) {
            setState(() => _isLoading = false);
            _showSnackbar(
              "Pointage bloqué : vérification faciale directe + vivacité requise par l'entreprise.",
              isError: true,
            );
          }
          return;
        }
      }

      // 4. Capture GPS satellite & intégrité native multi-couches (Raw LocationManager, GNSS, Root/Hook, Divergence)
      final bool hardBlockMockGps = secConfig['hard_block_mock_gps'] != false;
      final verifiedLoc = await _securityService.getVerifiedSecurePosition(
        deepScan: true,
        hardBlock: hardBlockMockGps,
      );
      final Position position = verifiedLoc.position;
      final device = await _securityService.getDeviceMetadata();
      final String? currentBssid = await _securityService.getConnectedWifiBssid();
      final activeMission = widget.session.activeMissionForDate(now);

      final double verifiedDistance = Geolocator.distanceBetween(
        position.latitude,
        position.longitude,
        widget.session.effectiveLatToday,
        widget.session.effectiveLngToday,
      );
      _distanceToSiteMeters = verifiedDistance;
      if (verifiedDistance > maxRadius) {
        _syncService.reportFraudSuspicion(
          orgId: widget.session.orgId,
          orgCode: widget.session.orgCode,
          employeeId: widget.session.id,
          employeeName: widget.session.fullName,
          reasonCode: 'OUT_OF_GEOFENCE_ATTEMPT',
          deviceId: device.deviceId,
          details: {
            'distance_meters': verifiedDistance.round(),
            'max_radius_meters': maxRadius.round(),
            'punch_type': type.name,
          },
        );
        if (mounted) {
          setState(() {
            _isInGeofence = false;
            _isLoading = false;
          });
          _showOutOfZoneDialog();
        }
        return;
      }

      // 4b. Enforcement strict du Wi-Fi BSSID si exigé par l'organisation (hors mission terrain)
      final bool requireWifiBssid = secConfig['require_wifi_bssid'] == true;
      if (requireWifiBssid && activeMission == null) {
        final List<String> allowedBssids = await _syncService.getAllowedSiteWifiBssids();
        if (allowedBssids.isNotEmpty && !SecurityService.isWifiBssidAuthorized(currentBssid, allowedBssids)) {
          final String normalizedCurrent = SecurityService.normalizeWifiBssid(currentBssid ?? '');
          _syncService.reportFraudSuspicion(
            orgId: widget.session.orgId,
            orgCode: widget.session.orgCode,
            employeeId: widget.session.id,
            employeeName: widget.session.fullName,
            reasonCode: 'WIFI_BSSID_MISMATCH',
            deviceId: device.deviceId,
            details: {
              'punch_type': type.name,
              'detected_bssid': normalizedCurrent.isEmpty ? 'AUCUN' : normalizedCurrent,
              'expected_bssids': allowedBssids,
            },
          );
          if (mounted) {
            setState(() => _isLoading = false);
            await _showSecurityViolationDialog(
              'WIFI_BSSID_MISMATCH',
              normalizedCurrent.isEmpty
                  ? "L'établissement exige d'être connecté au réseau Wi-Fi du site pour valider le pointage."
                  : "Le réseau Wi-Fi détecté ($normalizedCurrent) ne correspond pas aux bornes autorisées de l'établissement.",
              {'detected_bssid': normalizedCurrent, 'expected_bssids': allowedBssids},
            );
          }
          return;
        }
      }

      // 5. Détection réelle des retards (arrivée) et départs tardifs (> +30 min après fin prévue)
      bool isLate = false;
      int lateMin = 0;
      bool isLateCheckoutSuspicion = false;
      final List<String> flags = <String>{
        "GPS_CONFIRMED",
        "HORLOGE_UTC_OK",
        "FSM_STRICT",
        ...verifiedLoc.verifiedFlags,
        if (currentBssid != null && currentBssid.isNotEmpty) "WIFI_BSSID_OK",
        if (activeMission != null && activeMission['id'] != null) "MISSION_${activeMission['id']}",
        if (activeMission != null && activeMission['title'] != null) "MISSION_NAME:${activeMission['title']}",
      }.toList();

      if (type == PunchType.checkIn && eff.isWorkingDay && !eff.isDepartureOnly) {
        final limitMinutes = startMinutes + eff.toleranceMinutes;
        if (currentMinutes > limitMinutes) {
          isLate = true;
          lateMin = currentMinutes - startMinutes;
          flags.add("LATE");
          flags.add("RETARD_${lateMin}MIN");
        }
      }

      if (type == PunchType.checkOut && eff.isWorkingDay && !eff.isArrivalOnly) {
        if (currentMinutes > endMinutes + 30) {
          isLateCheckoutSuspicion = true;
          flags.add("LATE_CHECKOUT_SUSPICION");
        }
      }

      // 6. Création du pointage avec statut réel
      PunchModel punch = PunchModel(
        userId: widget.session.id,
        establishmentId: widget.session.establishmentId,
        type: type,
        recordedAtUtc: position.timestamp,
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyMeters: position.accuracy,
        distanceToSiteMeters: _distanceToSiteMeters,
        isMockLocation: position.isMocked,
        deviceId: device.deviceId,
        deviceModel: device.model,
        wifiBssid: currentBssid,
        flagReasons: flags,
      );

      // 7. Sauvegarde locale SQLite + envoi Supabase en temps réel + annulation rappels du jour
      await _syncService.savePunchLocally(punch);
      if (type == PunchType.checkIn) {
        SmartReminderService().cancelMorningRemindersForToday();
      } else if (type == PunchType.checkOut) {
        SmartReminderService().cancelEveningReminderForToday();
      }
      await _refreshDayFSM();

      if (isLateCheckoutSuspicion) {
        _syncService.reportFraudSuspicion(
          orgId: widget.session.orgId,
          orgCode: widget.session.orgCode,
          employeeId: widget.session.id,
          employeeName: widget.session.fullName,
          reasonCode: 'LATE_CHECKOUT_SUSPICION',
          deviceId: device.deviceId,
          details: {
            'delay_after_end_min': currentMinutes - endMinutes,
            'punch_type': 'CHECK_OUT',
          },
        );
      }

      _playSuccessFeedback(punch);
      if (isLateCheckoutSuspicion && mounted) {
        _showLateCheckoutNeutralDialog(punch);
      } else {
        _showSuccessDialog(punch, isLate: isLate, lateMinutes: lateMin);
      }
    } on SecurityViolationException catch (secEx) {
      final dev = await _securityService.getDeviceMetadata();
      _syncService.reportFraudSuspicion(
        orgId: widget.session.orgId,
        orgCode: widget.session.orgCode,
        employeeId: widget.session.id,
        employeeName: widget.session.fullName,
        reasonCode: secEx.reasonCode,
        deviceId: dev.deviceId,
        details: {
          'punch_type': type.name,
          ...secEx.details,
        },
      );
      if (mounted) {
        setState(() {
          _securityViolationReason = secEx.message;
          _securityViolationCode = secEx.reasonCode;
          _isInGeofence = false;
          _isLoading = false;
        });
        await _showSecurityViolationDialog(secEx.reasonCode, secEx.message, secEx.details);
      }
    } catch (e) {
      _showSnackbar(e.toString().replaceAll("Exception: ", ""), isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showSecurityViolationDialog(
    String code,
    String message,
    Map<String, dynamic> details,
  ) async {
    final List<dynamic>? spoofApps = details['spoofer_packages'] is List ? details['spoofer_packages'] as List<dynamic> : null;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Row(
          children: [
            Icon(Icons.gpp_bad_rounded, color: Color(0xFFDC2626), size: 26),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                "Alerte Sécurité Anti-Fraude",
                style: TextStyle(color: Color(0xFF991B1B), fontSize: 16, fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Text(
                "Code blocage : $code",
                style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 11, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              message,
              style: const TextStyle(color: Color(0xFF334155), fontSize: 13, height: 1.45, fontWeight: FontWeight.w600),
            ),
            if (spoofApps != null && spoofApps.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                "Applications à désinstaller :\n• ${spoofApps.take(4).join('\n• ')}",
                style: const TextStyle(color: Color(0xFF991B1B), fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ],
            const SizedBox(height: 10),
            const Text(
              "Cet incident a été journalisé et remonté à votre direction. Désactivez ou désinstallez tout outil de simulation GPS puis réessayez.",
              style: TextStyle(color: Color(0xFF64748B), fontSize: 11.5, height: 1.35),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _updateGpsDistance();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text("Compris & Revérifier"),
          ),
        ],
      ),
    );
  }

  Future<void> _showLateCheckoutNeutralDialog(PunchModel punch) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Row(
          children: [
            Icon(Icons.nightlight_round, color: Color(0xFFF59E0B), size: 24),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                "Départ enregistré",
                style: TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w900, fontSize: 16),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Votre départ a bien été pointé à ${DateFormat('HH:mm').format(punch.recordedAtUtc.toLocal())}.",
              style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w700, fontSize: 13),
            ),
            const SizedBox(height: 8),
            const Text(
              "Vous pointez nettement plus tard que votre horaire habituel. Souhaitez-vous soumettre un justificatif ?",
              style: TextStyle(color: Color(0xFF475569), fontSize: 12.5, height: 1.4),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Non merci", style: TextStyle(color: Color(0xFF64748B))),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              JustificationModal.show(context, employeeId: widget.session.id);
            },
            icon: const Icon(Icons.assignment_late_outlined, size: 16),
            label: const Text("Soumettre un justificatif"),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1D4ED8),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ],
      ),
    );
  }

  void _showOutOfZoneDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Row(
          children: [
            Icon(Icons.location_off_rounded, color: Color(0xFFEF4444), size: 28),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                "Hors de la zone autorisée",
                style: TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Vous êtes actuellement situé à ${_distanceToSiteMeters.toInt()} mètres du site.",
              style: const TextStyle(color: Color(0xFF0F172A), fontSize: 13, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              "Le rayon autorisé est de ${widget.session.establishmentRadius?.toInt() ?? 80} mètres autour de l'établissement '${widget.session.establishmentName}'.",
              style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFBFDBFE)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, color: Color(0xFF2563EB), size: 16),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "Rapprochez-vous de votre lieu de travail pour déverrouiller le bouton de pointage.",
                      style: TextStyle(color: Color(0xFF1E40AF), fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text("Compris"),
          ),
        ],
      ),
    );
  }

  void _playSuccessFeedback(PunchModel punch) {
    HapticFeedback.heavyImpact();
    _feedbackChannel.invokeMethod('playSuccessChime').catchError((_) => null);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 3),
        backgroundColor: const Color(0xFF065F46),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(18, 0, 18, 96),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFF34D399), width: 1.2),
        ),
        content: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: const BoxDecoration(color: Color(0xFF10B981), shape: BoxShape.circle),
              child: const Icon(Icons.check_rounded, color: Colors.white, size: 16),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "${punch.label} confirmé avec succès",
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12.5),
                  ),
                  Text(
                    "${DateFormat('HH:mm:ss').format(punch.recordedAtUtc.toLocal())} • ${punch.distanceToSiteMeters.toStringAsFixed(0)}m",
                    style: const TextStyle(color: Color(0xFFA7F3D0), fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSuccessDialog(PunchModel punch, {bool isLate = false, int lateMinutes = 0}) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            const Icon(Icons.check_circle, color: Color(0xFF10B981), size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                "${punch.label} validé !",
                style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Collaborateur : ${widget.session.fullName}",
              style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.bold, fontSize: 13),
            ),
            Text(
              "Matricule : ${widget.session.matricule}",
              style: const TextStyle(color: Color(0xFF64748B), fontSize: 11),
            ),
            const SizedBox(height: 10),
            _buildDialogRow(
              icon: Icons.access_time_rounded,
              label: "Horloge Satellite UTC",
              value: DateFormat('HH:mm:ss').format(punch.recordedAtUtc.toLocal()),
            ),
            const SizedBox(height: 6),
            _buildDialogRow(
              icon: Icons.radar_rounded,
              label: "Distance au Site",
              value: "${punch.distanceToSiteMeters.toStringAsFixed(1)} mètres (Conforme)",
            ),
            if (isLate) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: Color(0xFFEF4444), size: 16),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        "Retard de $lateMinutes min détecté. Vous pouvez transmettre une justification si nécessaire.",
                        style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (isLate) ...[
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("Plus tard", style: TextStyle(color: Color(0xFF64748B))),
            ),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                JustificationModal.show(
                  context,
                  employeeId: widget.session.id,
                  delayMinutes: lateMinutes,
                );
              },
              icon: const Icon(Icons.edit_note_rounded, size: 18),
              label: Text("Justifier ($lateMinutes min)", style: const TextStyle(fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF59E0B),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ] else ...[
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text("Continuer"),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDialogRow({required IconData icon, required String label, required String value}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: const Color(0xFF2563EB), size: 16),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(color: Color(0xFF64748B), fontSize: 10)),
              Text(value, style: const TextStyle(color: Color(0xFF0F172A), fontSize: 12, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ],
    );
  }

  void _showSnackbar(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? const Color(0xFFEF4444) : const Color(0xFF10B981),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final timeStr = DateFormat('HH:mm:ss').format(_currentTime);

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FD),
      body: Column(
        children: [
          // 1. HEADER BLEU ROYAL UNIFIÉ WATILLO
          _buildTopHeader(),

          // 2. CORPS HARMONISÉ : CONTEXTE HAUT + CAPTEUR POUCE CENTRÉ EN BAS
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 108),
              child: Column(
                children: [
                  if (_securityViolationReason != null) ...[
                    _buildSecurityAlertBanner(),
                    const SizedBox(height: 10),
                  ],
                  _buildCompactClockAndZoneBanner(timeStr),
                  if (widget.session.activeMissionForDate(_currentTime) != null) ...[
                    const SizedBox(height: 10),
                    _buildMissionDayBanner(widget.session.activeMissionForDate(_currentTime)!),
                  ],
                  const SizedBox(height: 12),
                  _buildFourTimeTimelineCard(),
                  const SizedBox(height: 10),
                  _buildCompactShortcutsRow(),
                  const SizedBox(height: 14),
                  _buildBentoThumbPunchCard(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopHeader() {
    return Container(
      color: const Color(0xFFF4F7FD),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: BoxDecoration(
              color: const Color(0xFF1D4ED8),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: const Color(0xFF60A5FA).withValues(alpha: 0.7),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF1D4ED8).withValues(alpha: 0.25),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                // Avatar local réactif (photo caméra live si capturée, sinon initiales)
                ValueListenableBuilder<String?>(
                  valueListenable: _syncService.localProfilePhotoNotifier,
                  builder: (ctx, notifiedPath, _) {
                    final activePath = notifiedPath ?? _localPhotoPath;
                    final hasPhoto = activePath != null && File(activePath).existsSync();
                    return Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1.4),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12.5),
                        child: hasPhoto
                            ? Image.file(
                                File(activePath),
                                fit: BoxFit.cover,
                                width: 40,
                                height: 40,
                              )
                            : Center(
                                child: Text(
                                  widget.session.initials,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                      ),
                    );
                  },
                ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            widget.session.fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFF34D399),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 1),
                    GestureDetector(
                      onTap: _openWorkspaceSwitcherSheet,
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              "${widget.session.orgName} • ${widget.session.matricule}",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.9),
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const WatilloSvg('switch_org', size: 11, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: _openWorkspaceSwitcherSheet,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                  ),
                  child: const Center(child: WatilloSvg('building', size: 18, color: Colors.white)),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                onTap: _showNotificationsDialog,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                  ),
                  child: const Icon(Icons.notifications_outlined, color: Colors.white, size: 19),
                ),
              ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openWorkspaceSwitcherSheet() async {
    final memberships = await _syncService.getEmployeeMemberships();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    WatilloSvg('building', size: 20, color: Color(0xFF1D4ED8)),
                    SizedBox(width: 8),
                    Text(
                      'Mes Entreprises',
                      style: TextStyle(color: Color(0xFF0F172A), fontSize: 16.5, fontWeight: FontWeight.w900),
                    ),
                  ],
                ),
                IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
                ),
              ],
            ),
            const Text(
              'Basculez d\'une entreprise à l\'autre sur le même téléphone sans perdre vos pointages.',
              style: TextStyle(color: Color(0xFF64748B), fontSize: 11.5),
            ),
            const SizedBox(height: 14),
            ...memberships.map((m) {
              final isCurrent = m.id == widget.session.id;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: isCurrent ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isCurrent ? const Color(0xFF2563EB) : const Color(0xFFE2E8F0),
                    width: isCurrent ? 1.5 : 1,
                  ),
                ),
                child: ListTile(
                  dense: true,
                  leading: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: isCurrent ? const Color(0xFF1D4ED8) : const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: WatilloSvg(
                        'building',
                        size: 18,
                        color: isCurrent ? Colors.white : const Color(0xFF475569),
                      ),
                    ),
                  ),
                  title: Text(
                    m.orgName,
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: Color(0xFF0F172A)),
                  ),
                  subtitle: Text(
                    '${m.establishmentName} • ${m.matricule}',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                  ),
                  trailing: isCurrent
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'Actif',
                            style: TextStyle(color: Color(0xFF047857), fontSize: 10.5, fontWeight: FontWeight.w900),
                          ),
                        )
                      : const WatilloSvg('switch_org', size: 17, color: Color(0xFF1D4ED8)),
                  onTap: isCurrent
                      ? null
                      : () async {
                          Navigator.pop(ctx);
                          await widget.onSwitchSession?.call(m);
                        },
                ),
              );
            }),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => EnrollmentScreen(
                        isAddingWorkspace: true,
                        onWorkspaceAdded: (s) => widget.onSwitchSession?.call(s),
                      ),
                    ),
                  );
                },
                icon: const WatilloSvg('plus', size: 16, color: Colors.white),
                label: const Text('Rejoindre une nouvelle entreprise', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1D4ED8),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  int _computeDayProgressPercent() {
    switch (_workState) {
      case DayWorkState.notArrived:
        return 0;
      case DayWorkState.working:
        return _hasCompletedBreakCycle ? 75 : 50;
      case DayWorkState.onBreak:
        return 50;
      case DayWorkState.completed:
        return 100;
    }
  }

  Widget _buildMissionDayBanner(Map<String, dynamic> mission) {
    final title = mission['title']?.toString() ?? 'Mission Terrain';
    final place = mission['site_name']?.toString() ?? 'Lieu désigné';
    final endD = mission['end_date']?.toString() ?? '';
    final rad = (mission['radius_meters'] as num?)?.round() ?? 120;
    final eff = widget.session.effectiveScheduleForDate(_currentTime);
    final horaire = eff.isArrivalOnly
        ? 'Arrivée ${eff.morningStart}'
        : (eff.isDepartureOnly ? 'Départ ${eff.afternoonEnd}' : '${eff.morningStart} → ${eff.afternoonEnd}');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFFDE68A), width: 1.4),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(Icons.flag_rounded, color: Colors.white, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'MISSION DU JOUR • $title',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFF92400E), fontSize: 10.5, fontWeight: FontWeight.w900, letterSpacing: 0.3),
                ),
                const SizedBox(height: 2),
                Text(
                  '$place (${rad}m) • $horaire${endD.isNotEmpty ? ' • Jusqu\'au $endD' : ''}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFF78350F), fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactClockAndZoneBanner(String timeStr) {
    final progressPct = _computeDayProgressPercent();
    final hasWifi = _wifiBssid != null && _wifiBssid!.isNotEmpty;
    final hasMission = widget.session.activeMissionForDate(_currentTime) != null;
    final targetLabel = hasMission
        ? "Mission Terrain • ${widget.session.effectiveSiteNameToday}"
        : "Horloge Satellite • ${widget.session.establishmentName}";
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1D4ED8), Color(0xFF2563EB), Color(0xFF3B82F6)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2563EB).withValues(alpha: 0.28),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  targetLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFDBEAFE),
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  timeStr,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    fontFamily: 'monospace',
                    letterSpacing: -0.5,
                  ),
                ),
                if (_pendingSyncCount > 0)
                  Text(
                    "$_pendingSyncCount hors-ligne en attente",
                    style: const TextStyle(color: Color(0xFFFDE68A), fontSize: 10, fontWeight: FontWeight.w700),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: _isInGeofence
                      ? const Color(0xFF10B981).withValues(alpha: 0.32)
                      : const Color(0xFFF43F5E).withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.location_on_rounded, color: Colors.white, size: 12),
                    const SizedBox(width: 4),
                    Text(
                      _isInGeofence
                          ? "Zone OK (${_distanceToSiteMeters.round()}m)"
                          : "Hors zone (${_distanceToSiteMeters.round()}m)",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(hasWifi ? Icons.wifi_rounded : Icons.gps_fixed_rounded, color: Colors.white, size: 11),
                    const SizedBox(width: 4),
                    Text(
                      "${hasWifi ? 'Wi-Fi OK' : 'GPS seul'} • $progressPct%",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFourTimeTimelineCard() {
    final eff = widget.session.effectiveScheduleForDate(_currentTime);
    final List<(String, String?)> slots;
    final String timelineTitle;
    final String rightHoursText;

    if (eff.isArrivalOnly) {
      slots = [('Arrivée', _todayCheckIn)];
      timelineTitle = "Ma Journée (Arrivée seule)";
      rightHoursText = eff.isWorkingDay ? "Entrée ${eff.morningStart}" : "Repos programmé";
    } else if (eff.isDepartureOnly) {
      slots = [('Départ', _todayCheckOut)];
      timelineTitle = "Ma Journée (Départ seul)";
      rightHoursText = eff.isWorkingDay ? "Sortie ${eff.afternoonEnd}" : "Repos programmé";
    } else if (!eff.hasBreak) {
      slots = [('Arrivée', _todayCheckIn), ('Départ', _todayCheckOut)];
      timelineTitle = "Ma Journée (Continu)";
      rightHoursText = eff.isWorkingDay ? "${eff.morningStart} - ${eff.afternoonEnd}" : "Repos programmé";
    } else {
      slots = [
        ('Arrivée', _todayCheckIn),
        ('Pause', _todayBreakStart),
        ('Reprise', _todayBreakEnd),
        ('Départ', _todayCheckOut),
      ];
      timelineTitle = "Ma Journée en Direct (4 Temps)";
      rightHoursText = eff.isWorkingDay ? "${eff.morningStart} - ${eff.afternoonEnd}" : "Repos programmé";
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1E3A8A).withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.schedule_rounded, color: Color(0xFF1D4ED8), size: 15),
                  const SizedBox(width: 6),
                  Text(
                    timelineTitle,
                    style: const TextStyle(
                      color: Color(0xFF0F172A),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              Text(
                rightHoursText,
                style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10.5, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: slots.map((slot) {
              final hasVal = slot.$2 != null;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                    decoration: BoxDecoration(
                      color: hasVal ? const Color(0xFFECFDF5) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: hasVal ? const Color(0xFFA7F3D0) : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          slot.$1.toUpperCase(),
                          style: TextStyle(
                            color: hasVal ? const Color(0xFF047857) : const Color(0xFF94A3B8),
                            fontSize: 8.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          slot.$2 ?? '--:--',
                          style: TextStyle(
                            color: hasVal ? const Color(0xFF065F46) : const Color(0xFF94A3B8),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactShortcutsRow() {
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: () => JustificationModal.show(context, employeeId: widget.session.id),
            borderRadius: BorderRadius.circular(18),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.assignment_late_outlined, color: Color(0xFFD97706), size: 16),
                  ),
                  const SizedBox(width: 9),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Justifier",
                          style: TextStyle(color: Color(0xFF0F172A), fontSize: 11.5, fontWeight: FontWeight.w900),
                        ),
                        Text(
                          "Retard / Absence",
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 9.5, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: InkWell(
            onTap: () => ColleagueAssistanceDialog.show(context, widget.session),
            borderRadius: BorderRadius.circular(18),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.group_add_rounded, color: Color(0xFF1D4ED8), size: 16),
                  ),
                  const SizedBox(width: 9),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Aider Collègue",
                          style: TextStyle(color: Color(0xFF0F172A), fontSize: 11.5, fontWeight: FontWeight.w900),
                        ),
                        Text(
                          "Pointage assisté",
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 9.5, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSecurityAlertBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F2),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFDA4AF), width: 1.4),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFE11D48).withValues(alpha: 0.10),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: const Color(0xFFDC2626),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.gpp_bad_rounded, color: Colors.white, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "BOUCLIER ANTI-FRAUDE : POINTAGE BLOQUÉ",
                  style: TextStyle(
                    color: Color(0xFF991B1B),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _securityViolationReason ?? "Anomalie de sécurité GPS détectée.",
                  style: const TextStyle(
                    color: Color(0xFF881337),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                ),
                if (_securityViolationCode != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    "Signalement actif : $_securityViolationCode",
                    style: const TextStyle(
                      color: Color(0xFFBE123C),
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBentoThumbPunchCard() {
    String badgeText;
    String actionTitle;
    String shortLabel;
    Color badgeBg;
    Color badgeBorder;
    Color badgeFg;
    PunchType punchType;

    final eff = widget.session.effectiveScheduleForDate(_currentTime);
    final int nowMin = _currentTime.hour * 60 + _currentTime.minute;
    final int startMin = EmployeeSession.parseClockMinutes(eff.morningStart, 8 * 60);
    final int endMin = EmployeeSession.parseClockMinutes(eff.afternoonEnd, 17 * 60);
    final bool isEarlyCheckInBlocked = _workState == DayWorkState.notArrived &&
        !eff.isDepartureOnly &&
        EmployeeSession.isEarlyCheckInLocked(
          currentMinutes: nowMin,
          startMinutes: startMin,
          endMinutes: endMin,
        );
    final String opensAtLabel = EmployeeSession.formatMinutesHHMM(
      EmployeeSession.earliestCheckInMinutes(startMin),
    );
    final bool hasSecViolation = _securityViolationReason != null;

    if (hasSecViolation) {
      badgeText = "BOUCLIER ANTI-FRAUDE ACTIF";
      badgeBg = const Color(0xFFFFF1F2);
      badgeBorder = const Color(0xFFFDA4AF);
      badgeFg = const Color(0xFF991B1B);
    } else if (isEarlyCheckInBlocked) {
      badgeText = "OUVERTURE À $opensAtLabel (PRÉVU ${eff.morningStart})";
      badgeBg = const Color(0xFFFFFBEB);
      badgeBorder = const Color(0xFFFDE68A);
      badgeFg = const Color(0xFFB45309);
    } else if (!_isInGeofence) {
      badgeText = "RAPPROCHEZ-VOUS DU SITE";
      badgeBg = const Color(0xFFFFF1F2);
      badgeBorder = const Color(0xFFFECDD3);
      badgeFg = const Color(0xFFBE123C);
    } else if (_workState == DayWorkState.notArrived) {
      badgeText = "PRÊT À DÉMARRER";
      badgeBg = const Color(0xFFECFDF5);
      badgeBorder = const Color(0xFFA7F3D0);
      badgeFg = const Color(0xFF047857);
    } else if (_workState == DayWorkState.working) {
      badgeText = "EN POSTE ACTUELLEMENT";
      badgeBg = const Color(0xFFEFF6FF);
      badgeBorder = const Color(0xFFBFDBFE);
      badgeFg = const Color(0xFF1D4ED8);
    } else if (_workState == DayWorkState.onBreak) {
      badgeText = "PAUSE DÉJEUNER EN COURS";
      badgeBg = const Color(0xFFEEF2FF);
      badgeBorder = const Color(0xFFC7D2FE);
      badgeFg = const Color(0xFF4338CA);
    } else {
      badgeText = "JOURNÉE COMPLÉTÉE";
      badgeBg = const Color(0xFFF1F5F9);
      badgeBorder = const Color(0xFFCBD5E1);
      badgeFg = const Color(0xFF334155);
    }

    switch (_workState) {
      case DayWorkState.notArrived:
        if (eff.isDepartureOnly) {
          actionTitle = "Pointer mon Départ (Sortie)";
          shortLabel = _isInGeofence ? "SORTIE" : "HORS ZONE";
          punchType = PunchType.checkOut;
        } else {
          actionTitle = eff.isArrivalOnly ? "Valider mon Arrivée" : "Pointer mon Arrivée";
          shortLabel = _isInGeofence ? "POINTER" : "HORS ZONE";
          punchType = PunchType.checkIn;
        }
        break;
      case DayWorkState.working:
        if (!eff.hasBreak || _hasCompletedBreakCycle) {
          actionTitle = "Pointer mon Départ (Sortie)";
          shortLabel = _isInGeofence ? "SORTIE" : "HORS ZONE";
          punchType = PunchType.checkOut;
        } else {
          actionTitle = "Départ Pause Déjeuner";
          shortLabel = _isInGeofence ? "PAUSE" : "HORS ZONE";
          punchType = PunchType.breakStart;
        }
        break;
      case DayWorkState.onBreak:
        actionTitle = "Reprise de Poste";
        shortLabel = _isInGeofence ? "REPRISE" : "HORS ZONE";
        punchType = PunchType.breakEnd;
        break;
      case DayWorkState.completed:
        actionTitle = eff.isArrivalOnly ? "Arrivée du jour validée ✓" : "Journée Clôturée ✓";
        shortLabel = "TERMINÉ";
        punchType = PunchType.checkOut;
        break;
    }

    if (hasSecViolation) {
      actionTitle = "Signal GPS Bloqué (Sécurité)";
      shortLabel = "BLOQUÉ";
    } else if (isEarlyCheckInBlocked) {
      actionTitle = "Pointage bloqué avant $opensAtLabel";
      shortLabel = "DÈS $opensAtLabel";
    }

    final Color sensorBorder = hasSecViolation
        ? const Color(0xFFDC2626)
        : (isEarlyCheckInBlocked
            ? const Color(0xFFD97706)
            : (!_isInGeofence
                ? const Color(0xFFF43F5E)
                : (_workState == DayWorkState.completed ? const Color(0xFF64748B) : const Color(0xFF1D4ED8))));
    final Color sensorTint = hasSecViolation
        ? const Color(0xFFDC2626)
        : (isEarlyCheckInBlocked
            ? const Color(0xFFF59E0B)
            : (!_isInGeofence
                ? const Color(0xFFF43F5E)
                : (_workState == DayWorkState.completed ? const Color(0xFF64748B) : const Color(0xFF2563EB))));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1D4ED8).withValues(alpha: 0.08),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: badgeBorder),
            ),
            child: Text(
              badgeText,
              style: TextStyle(
                color: badgeFg,
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            actionTitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF0F172A),
              fontSize: 17,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            _stateSubtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF64748B),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),

          // GRAND CAPTEUR EMPREINTE VIVANT BLEU ROYAL WATILLO (7 TRAITS)
          GestureDetector(
            onTapDown: _isLoading
                ? null
                : (_) {
                    HapticFeedback.lightImpact();
                    setState(() => _isFingerprintPressed = true);
                  },
            onTapCancel: () {
              if (_isFingerprintPressed) setState(() => _isFingerprintPressed = false);
            },
            onTapUp: (_) {
              if (_isFingerprintPressed) setState(() => _isFingerprintPressed = false);
            },
            onTap: _isLoading
                ? null
                : () {
                    HapticFeedback.mediumImpact();
                    if (_workState == DayWorkState.completed) {
                      _showReopenDayDialog();
                    } else {
                      _handlePunchWithGuardrails(punchType);
                    }
                  },
            child: AnimatedScale(
              scale: _isFingerprintPressed ? 0.90 : 1.0,
              duration: const Duration(milliseconds: 110),
              curve: Curves.easeOutCubic,
              child: AnimatedBuilder(
                animation: _pulseAnimation,
                builder: (ctx, _) {
                  final pulse = _pulseAnimation.value;
                  final breathFactor = ((pulse - 1.0) / 0.35).clamp(0.0, 1.0);
                  final coreScale = _isFingerprintPressed ? 1.0 : (1.0 + 0.042 * breathFactor);
                  return SizedBox(
                    width: 184,
                    height: 184,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        // Onde radar externe respirante
                        Container(
                          width: 158 + (24 * breathFactor),
                          height: 158 + (24 * breathFactor),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: sensorTint.withValues(alpha: (_isFingerprintPressed ? 0.28 : 0.16) * (1.15 - 0.55 * breathFactor)),
                          ),
                        ),
                        // Anneau intermédiaire lumineux
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          width: _isFingerprintPressed ? 160 : (148 + 8 * breathFactor),
                          height: _isFingerprintPressed ? 160 : (148 + 8 * breathFactor),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: sensorTint.withValues(alpha: _isFingerprintPressed ? 0.22 : (0.10 + 0.06 * breathFactor)),
                            border: Border.all(
                              color: sensorTint.withValues(alpha: _isFingerprintPressed ? 0.85 : (0.38 + 0.24 * breathFactor)),
                              width: _isFingerprintPressed ? 2.6 : 1.9,
                            ),
                          ),
                        ),
                        // Bouton tactile central Watillo 7 traits (respiration vivante)
                        Transform.scale(
                          scale: coreScale,
                          child: Container(
                          width: 132,
                          height: 132,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: (hasSecViolation || !_isInGeofence)
                                  ? const [Color(0xFFFFF1F2), Color(0xFFFFE4E6)]
                                  : (isEarlyCheckInBlocked
                                      ? const [Color(0xFFFFFBEB), Color(0xFFFEF3C7)]
                                      : (_workState == DayWorkState.completed
                                          ? const [Color(0xFFF1F5F9), Color(0xFFE2E8F0)]
                                          : const [Color(0xFFEFF6FF), Color(0xFFDBEAFE), Color(0xFFBFDBFE)])),
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            border: Border.all(color: sensorBorder, width: _isFingerprintPressed ? 4.2 : 3.5),
                            boxShadow: [
                              BoxShadow(
                                color: sensorTint.withValues(alpha: _isFingerprintPressed ? 0.45 : 0.28),
                                blurRadius: _isFingerprintPressed ? 28 : 22,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Center(
                            child: _isLoading
                                ? Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      SizedBox(
                                        width: 72,
                                        height: 72,
                                        child: CircularProgressIndicator(color: sensorBorder, strokeWidth: 3.5),
                                      ),
                                      WatilloLogoMark(size: 40, color: sensorBorder, accentColor: const Color(0xFF10B981)),
                                    ],
                                  )
                                : Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      WatilloLogoMark(
                                        size: 64,
                                        color: sensorBorder,
                                        accentColor: (hasSecViolation || !_isInGeofence)
                                            ? const Color(0xFFBE123C)
                                            : (isEarlyCheckInBlocked
                                                ? const Color(0xFFD97706)
                                                : const Color(0xFF10B981)),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        shortLabel,
                                        style: TextStyle(
                                          color: sensorBorder,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 1.1,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _workState == DayWorkState.completed
                ? (_hasUsedReopenToday
                    ? "Journée verrouillée • Justificatif requis"
                    : "Erreur de clôture ? Appuyez pour réouvrir (1 fois/jour)")
                : "Posez votre pouce sur l'empreinte pour valider",
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF64748B),
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),

          if (eff.hasBreak && _workState == DayWorkState.working && !_hasCompletedBreakCycle) ...[
            const SizedBox(height: 12),
            InkWell(
              onTap: _isLoading ? null : () => _handlePunchWithGuardrails(PunchType.checkOut),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF1F2),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFFECDD3)),
                ),
                child: const Text(
                  "Clôturer ma journée (Sortie définitive)",
                  style: TextStyle(
                    color: Color(0xFFBE123C),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showNotificationsDialog() async {
    showDialog(
      context: context,
      builder: (ctx) => FutureBuilder<List<Map<String, dynamic>>>(
        future: _syncService.getEmployeeJustifications(widget.session.id),
        builder: (context, snapshot) {
          return AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            title: const Row(
              children: [
                Icon(Icons.notifications_active_rounded, color: Color(0xFF2563EB), size: 24),
                SizedBox(width: 8),
                Text(
                  "Notifications & Retards",
                  style: TextStyle(color: Color(0xFF0F172A), fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.6,
              ),
              child: SizedBox(
                width: double.maxFinite,
              child: snapshot.connectionState == ConnectionState.waiting
                  ? const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator(color: Color(0xFF2563EB))))
                  : (snapshot.data == null || snapshot.data!.isEmpty)
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.inbox_outlined, color: Color(0xFF94A3B8), size: 40),
                            SizedBox(height: 10),
                            Text("Aucune notification pour le moment.", style: TextStyle(color: Color(0xFF64748B), fontSize: 13)),
                          ],
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: snapshot.data!.length,
                          separatorBuilder: (_, __) => const Divider(color: Color(0xFFE2E8F0)),
                          itemBuilder: (context, idx) {
                            final item = snapshot.data![idx];
                            final status = item['status'] as String? ?? 'PENDING';
                            final delayMin = item['delay_minutes'] ?? 0;
                            final reason = item['reason_category'] ?? 'Retard';
                            final reviewNote = item['review_notes'] as String?;
                            final createdAt = item['created_at'] != null ? DateTime.tryParse(item['created_at']) : null;
                            final dateStr = createdAt != null ? DateFormat('dd/MM HH:mm').format(createdAt.toLocal()) : '';

                            Color badgeColor = const Color(0xFFF59E0B);
                            String statusLabel = "En attente d'examen";
                            IconData statusIcon = Icons.hourglass_top_rounded;

                            if (status == 'APPROVED') {
                              badgeColor = const Color(0xFF10B981);
                              statusLabel = "Retard Approuvé (Excusé)";
                              statusIcon = Icons.check_circle_rounded;
                            } else if (status == 'REJECTED') {
                              badgeColor = const Color(0xFFEF4444);
                              statusLabel = "Retard Rejeté (Non excusé)";
                              statusIcon = Icons.cancel_rounded;
                            }

                            return Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: badgeColor.withValues(alpha: 0.3)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(statusIcon, color: badgeColor, size: 16),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          statusLabel,
                                          style: TextStyle(color: badgeColor, fontWeight: FontWeight.bold, fontSize: 12),
                                        ),
                                      ),
                                      Text(dateStr, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10)),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    "Motif : $reason ($delayMin min)",
                                    style: const TextStyle(color: Color(0xFF0F172A), fontSize: 11, fontWeight: FontWeight.w700),
                                  ),
                                  if (item['custom_comment'] != null && (item['custom_comment'] as String).isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        "\"${item['custom_comment']}\"",
                                        style: const TextStyle(color: Color(0xFF64748B), fontSize: 11, fontStyle: FontStyle.italic),
                                      ),
                                    ),
                                  if (reviewNote != null && reviewNote.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Container(
                                        padding: const EdgeInsets.all(6),
                                        decoration: BoxDecoration(
                                          color: badgeColor.withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          "Décision RH : $reviewNote",
                                          style: TextStyle(color: badgeColor, fontSize: 10, fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text("Fermer", style: TextStyle(color: Color(0xFF2563EB), fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }
}
