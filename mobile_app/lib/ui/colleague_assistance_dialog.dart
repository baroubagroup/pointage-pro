import 'dart:async';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import '../models/employee_session.dart';
import '../models/punch_model.dart';
import '../services/face_recognition_service.dart';
import '../services/offline_sync_service.dart';
import '../services/security_service.dart';

class ColleagueAssistanceDialog extends StatefulWidget {
  final EmployeeSession currentSession;

  const ColleagueAssistanceDialog({super.key, required this.currentSession});

  static Future<void> show(BuildContext context, EmployeeSession session) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => ColleagueAssistanceDialog(currentSession: session),
    );
  }

  @override
  State<ColleagueAssistanceDialog> createState() => _ColleagueAssistanceDialogState();
}

class _ColleagueAssistanceDialogState extends State<ColleagueAssistanceDialog> with SingleTickerProviderStateMixin {
  final OfflineSyncService _syncService = OfflineSyncService();
  final SecurityService _securityService = SecurityService();
  static const MethodChannel _feedbackChannel = MethodChannel('com.barouba.watillo/feedback');

  List<Map<String, dynamic>> _colleagues = [];
  Map<String, dynamic>? _matchedColleague;
  double _matchedScore = 0.0;
  bool _isLoadingColleagues = true;

  CameraController? _cameraController;
  List<CameraDescription> _availableCameras = [];
  bool _isCameraReady = false;
  bool _isVerifying = false;
  bool _verificationSuccess = false;
  String _scanStatusText = "Positionnez le visage du collègue face à la caméra : reconnaissance automatique >= 90%.";

  late AnimationController _scanAnimationController;

  @override
  void initState() {
    super.initState();
    _scanAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _loadColleagues();
    _initCamera();
  }

  Future<void> _loadColleagues() async {
    final list = await _syncService.getColleaguesList(
      widget.currentSession.id,
      orgId: widget.currentSession.orgId,
    );
    if (mounted) {
      setState(() {
        _colleagues = list;
        _isLoadingColleagues = false;
      });
    }
  }

  Future<void> _initCamera() async {
    try {
      _availableCameras = await availableCameras();
      if (_availableCameras.isNotEmpty) {
        final frontCam = _availableCameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.front,
          orElse: () => _availableCameras.first,
        );
        _cameraController = CameraController(
          frontCam,
          ResolutionPreset.medium,
          enableAudio: false,
        );
        await _cameraController!.initialize();
        if (mounted) {
          setState(() => _isCameraReady = true);
        }
      }
    } catch (e) {
      debugPrint("Erreur initialisation caméra : $e");
    }
  }

  @override
  void dispose() {
    _scanAnimationController.dispose();
    _cameraController?.dispose();
    super.dispose();
  }

  /// Étape 1 : Identification automatique 1:N par vecteur mathématique MLK_GEO_V2 (>= 90%)
  Future<void> _scanAndIdentifyColleague() async {
    if (_colleagues.isEmpty) {
      setState(() => _scanStatusText = "Aucun collègue actif disponible dans l'entreprise.");
      return;
    }
    final v2Count = _colleagues
        .where((c) => (c['face_embedding_vector']?.toString() ?? '').startsWith(FaceRecognitionService.vectorPrefix))
        .length;
    if (v2Count == 0) {
      setState(() {
        _scanStatusText =
            "Aucun profil MLK_GEO_V3 enregistré chez vos collègues. Ils doivent d'abord certifier leur visage dans l'application.";
      });
      return;
    }

    setState(() {
      _isVerifying = true;
      _matchedColleague = null;
      _matchedScore = 0.0;
      _scanStatusText =
          "Extraction MLK_GEO_V3 (39 points) en mémoire vive et recherche 1:N (>= ${FaceRecognitionService.minSimilarityThreshold.toStringAsFixed(0)}%)...";
    });

    try {
      if (_cameraController == null || !_cameraController!.value.isInitialized) {
        throw Exception("La caméra frontale n'est pas prête. Veuillez patienter.");
      }

      final XFile photo = await _cameraController!.takePicture();
      final Uint8List imageBytes = await photo.readAsBytes();

      final faceService = FaceRecognitionService();
      final capture = await faceService.analyzeFaceCapture(
        imagePath: photo.path,
        imageBytes: imageBytes,
        requireTargetMatch: false,
      );

      try {
        await File(photo.path).delete();
      } catch (_) {}

      if (!capture.isValidFace) {
        throw Exception(capture.errorMessage ?? "Visage non détecté.");
      }

      final match = faceService.findBestMatch(
        capturedVector: capture.biometricVector,
        candidates: _colleagues,
        minScore: FaceRecognitionService.minSimilarityThreshold,
      );

      if (match == null) {
        throw Exception(
          "Aucun visage reconnu à >= ${FaceRecognitionService.minSimilarityThreshold.toStringAsFixed(0)}% dans votre organisation. Demandez au collègue de se placer bien face à l'objectif ou de certifier son profil facial V3.",
        );
      }

      if (mounted) {
        setState(() {
          _isVerifying = false;
          _matchedColleague = match.employee;
          _matchedScore = match.score;
          _scanStatusText =
              "Visage identifié à ${match.score.toStringAsFixed(1)}% ! Confirmez ci-dessous s'il s'agit bien de ce collaborateur.";
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isVerifying = false;
          _scanStatusText = e.toString().replaceAll("Exception: ", "");
        });
      }
    }
  }

  /// Étape 2 : Validation finale du pointage après confirmation humaine
  Future<void> _confirmAndSaveAssistedPunch() async {
    final colleague = _matchedColleague;
    if (colleague == null) return;

    final colleagueId = colleague['id'].toString();
    final colleagueName = colleague['full_name']?.toString() ?? 'Collaborateur';

    // Contrôle strict d'ouverture 30 min avant l'heure prévue pour ce collègue
    final sched = colleague['pointage_schedules'] is Map
        ? Map<String, dynamic>.from(colleague['pointage_schedules'] as Map)
        : null;
    final String colCat = (sched?['category']?.toString() ?? widget.currentSession.scheduleCategory).trim();
    if (colCat != 'Départ seul') {
      final now = DateTime.now();
      final int currentMin = now.hour * 60 + now.minute;
      final String mStartRaw = sched?['morning_start']?.toString() ?? widget.currentSession.effectiveScheduleForDate(now).morningStart;
      final String aEndRaw = sched?['afternoon_end']?.toString() ?? widget.currentSession.effectiveScheduleForDate(now).afternoonEnd;
      final int startMin = EmployeeSession.parseClockMinutes(mStartRaw, 8 * 60);
      final int endMin = EmployeeSession.parseClockMinutes(aEndRaw, 17 * 60);
      if (EmployeeSession.isEarlyCheckInLocked(
        currentMinutes: currentMin,
        startMinutes: startMin,
        endMinutes: endMin,
      )) {
        final opensAt = EmployeeSession.formatMinutesHHMM(EmployeeSession.earliestCheckInMinutes(startMin));
        if (mounted) {
          setState(() {
            _scanStatusText =
                "Pointage impossible avant $opensAt (prise de poste de $colleagueName prévue à ${EmployeeSession.formatMinutesHHMM(startMin)}).";
          });
        }
        return;
      }
    }

    setState(() {
      _isVerifying = true;
      _scanStatusText = "Vérification GPS anti-fraude & enregistrement pour $colleagueName...";
    });

    try {
      final device = await _securityService.getDeviceMetadata();
      final String? currentBssid = await _securityService.getConnectedWifiBssid();
      late VerifiedLocationResult verifiedLoc;
      try {
        verifiedLoc = await _securityService.getVerifiedSecurePosition(
          deepScan: true,
          hardBlock: true,
        );
      } on SecurityViolationException catch (secEx) {
        _syncService.reportFraudSuspicion(
          orgId: widget.currentSession.orgId,
          orgCode: widget.currentSession.orgCode,
          employeeId: widget.currentSession.id,
          employeeName: widget.currentSession.fullName,
          reasonCode: secEx.reasonCode,
          deviceId: device.deviceId,
          details: {
            'context': 'colleague_assistance',
            'colleague_id': colleagueId,
            ...secEx.details,
          },
        );
        throw Exception(secEx.message);
      }
      final Position position = verifiedLoc.position;

      final assistedPunch = PunchModel(
        userId: colleagueId,
        establishmentId: widget.currentSession.establishmentId,
        type: PunchType.checkIn,
        recordedAtUtc: position.timestamp,
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyMeters: position.accuracy,
        distanceToSiteMeters: 14.0,
        isMockLocation: position.isMocked,
        deviceId: device.deviceId,
        deviceModel: "${device.model} (Assistance par ${widget.currentSession.fullName})",
        wifiBssid: currentBssid,
        flagReasons: <String>{
          "ASSISTANCE_DEPANNAGE",
          "MLK_GEO_V3_1N_${_matchedScore.round()}",
          "SANS_STOCKAGE_PHOTO",
          ...verifiedLoc.verifiedFlags,
        }.toList(),
      );

      await _syncService.savePunchLocally(
        assistedPunch,
        isAssisted: true,
        assistedByEmployeeId: widget.currentSession.id,
      );

      HapticFeedback.heavyImpact();
      _feedbackChannel.invokeMethod('playSuccessChime').catchError((_) => null);

      if (mounted) {
        setState(() {
          _isVerifying = false;
          _verificationSuccess = true;
          _scanStatusText =
              "Pointage validé pour $colleagueName (${_matchedScore.toStringAsFixed(1)}% Face ID V3) !";
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isVerifying = false;
          _scanStatusText = "Erreur : ${e.toString().replaceAll("Exception: ", "")}";
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final matchedName = _matchedColleague?['full_name']?.toString() ?? '';
    final matchedMatricule = _matchedColleague?['employee_matricule']?.toString() ?? '';

    return Dialog(
      backgroundColor: const Color(0xFF0F172A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF38BDF8).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.face_retouching_natural_rounded, color: Color(0xFF38BDF8), size: 22),
                      ),
                      const SizedBox(width: 10),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Dépanner un Collègue",
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                          Text(
                            "Reconnaissance auto Face ID V3 (>= 86%)",
                            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                          ),
                        ],
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Color(0xFF94A3B8)),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // Carte de confirmation si un collègue vient d'être identifié automatiquement
              if (_matchedColleague != null && !_verificationSuccess) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF064E3B),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFF34D399), width: 1.5),
                  ),
                  child: Column(
                    children: [
                      Text(
                        "CORRESPONDANCE ${_matchedScore.toStringAsFixed(1)}% • EST-CE BIEN :",
                        style: const TextStyle(color: Color(0xFF6EE7B7), fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        matchedName,
                        style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900),
                        textAlign: TextAlign.center,
                      ),
                      if (matchedMatricule.isNotEmpty)
                        Text(
                          "Matricule : $matchedMatricule",
                          style: const TextStyle(color: Color(0xFFA7F3D0), fontSize: 11.5, fontFamily: 'monospace'),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // Viseur Biométrique Circulaire
              Center(
                child: Container(
                  width: 210,
                  height: 210,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _verificationSuccess || _matchedColleague != null
                          ? const Color(0xFF10B981)
                          : (_isVerifying ? const Color(0xFF38BDF8) : const Color(0xFF64748B)),
                      width: 3,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (_verificationSuccess || _matchedColleague != null
                                ? const Color(0xFF10B981)
                                : const Color(0xFF38BDF8))
                            .withValues(alpha: 0.25),
                        blurRadius: 20,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (_isCameraReady && _cameraController != null)
                          CameraPreview(_cameraController!)
                        else
                          Container(
                            color: const Color(0xFF1E293B),
                            child: const Center(
                              child: Icon(Icons.face_retouching_natural_rounded, color: Color(0xFF64748B), size: 70),
                            ),
                          ),
                        if (_isVerifying)
                          AnimatedBuilder(
                            animation: _scanAnimationController,
                            builder: (ctx, child) {
                              return Align(
                                alignment: Alignment(0, (_scanAnimationController.value * 2) - 1),
                                child: Container(
                                  height: 2,
                                  color: const Color(0xFF38BDF8),
                                  width: double.infinity,
                                ),
                              );
                            },
                          ),
                        if (_verificationSuccess)
                          Container(
                            color: const Color(0xFF10B981).withValues(alpha: 0.4),
                            child: const Center(
                              child: Icon(Icons.check_circle_rounded, color: Colors.white, size: 72),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 14),

              Text(
                _scanStatusText,
                style: TextStyle(
                  color: _verificationSuccess ? const Color(0xFF34D399) : const Color(0xFFE2E8F0),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 10),

              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.lock_rounded, color: Color(0xFF10B981), size: 16),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        "MLK_GEO_V3 (39 points >= 86%) : Zéro sélection manuelle et zéro photo conservée. L'empreinte est identifiée directement en RAM.",
                        style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              if (_verificationSuccess)
                ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 46),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text("Fermer et retourner à l'accueil", style: TextStyle(fontWeight: FontWeight.bold)),
                )
              else if (_matchedColleague != null)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _isVerifying
                            ? null
                            : () => setState(() {
                                  _matchedColleague = null;
                                  _matchedScore = 0.0;
                                  _scanStatusText = "Positionnez à nouveau le visage du collègue.";
                                }),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF94A3B8),
                          side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                          minimumSize: const Size(0, 46),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: const Text("Rescanner"),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed: _isVerifying ? null : _confirmAndSaveAssistedPunch,
                        icon: _isVerifying
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.check_circle_rounded, size: 18),
                        label: const Text("Oui, valider le pointage", style: TextStyle(fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 46),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ),
                  ],
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _isVerifying ? null : () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF94A3B8),
                          side: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
                          minimumSize: const Size(0, 46),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: const Text("Annuler"),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: (_isVerifying || _isLoadingColleagues) ? null : _scanAndIdentifyColleague,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF38BDF8),
                          foregroundColor: const Color(0xFF0F172A),
                          minimumSize: const Size(double.infinity, 46),
                          elevation: 4,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: _isVerifying
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0F172A)),
                              )
                            : const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.camera_alt_rounded, size: 18),
                                  SizedBox(width: 6),
                                  Text("Scanner le visage", style: TextStyle(fontWeight: FontWeight.bold)),
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
