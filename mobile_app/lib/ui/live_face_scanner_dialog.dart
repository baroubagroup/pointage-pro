import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../services/face_recognition_service.dart';
import 'watillo_svg_icons.dart';

enum FaceScanMode {
  mandatoryFirstEnrollment,
  updateProfile,
  verifyPunch,
}

class LiveFaceScanOutcome {
  final bool verified;
  final String biometricVector;
  final double similarityScore;
  final String? photoPath;
  final String? livenessMethod;
  final bool requestedLogout;

  const LiveFaceScanOutcome({
    required this.verified,
    required this.biometricVector,
    this.similarityScore = 100.0,
    this.photoPath,
    this.livenessMethod,
    this.requestedLogout = false,
  });
}

/// Scanner facial biométrique V3 en direct avec preuve de vivacité active.
///
/// Utilisé pour :
/// - L'enrôlement obligatoire dès la première ouverture (`mandatoryFirstEnrollment`)
/// - La mise à jour volontaire depuis l'onglet Profil (`updateProfile`)
/// - La preuve physique en direct à chaque pointage (`verifyPunch`)
class LiveFaceScannerDialog extends StatefulWidget {
  final FaceScanMode mode;
  final String employeeName;
  final String? expectedVector;
  final bool keepPhotoFile;
  final Future<void> Function(double score)? onIdentityMismatch;

  const LiveFaceScannerDialog({
    super.key,
    required this.mode,
    required this.employeeName,
    this.expectedVector,
    this.keepPhotoFile = false,
    this.onIdentityMismatch,
  });

  @override
  State<LiveFaceScannerDialog> createState() => _LiveFaceScannerDialogState();
}

enum _ScanStage {
  ready,
  capturingBaseline,
  livenessChallenge,
  success,
  error,
}

class _LiveFaceScannerDialogState extends State<LiveFaceScannerDialog>
    with SingleTickerProviderStateMixin {
  final FaceRecognitionService _faceService = FaceRecognitionService();

  CameraController? _cameraController;
  bool _camReady = false;
  bool _busy = false;
  _ScanStage _stage = _ScanStage.ready;
  String _headline = '';
  String _instruction = '';
  String? _errorDetail;
  double? _lastScore;
  late final AnimationController _ringPulseCtrl;

  bool get _isMandatory => widget.mode == FaceScanMode.mandatoryFirstEnrollment;
  bool get _isVerifyPunch => widget.mode == FaceScanMode.verifyPunch;

  @override
  void initState() {
    super.initState();
    _ringPulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    if (_isVerifyPunch) {
      _headline = 'Vérification Faciale Directe';
      _instruction = 'Placez votre visage face à l\'objectif puis appuyez sur « Vérifier maintenant ».';
    } else if (_isMandatory) {
      _headline = 'Enrôlement Biométrique Requis';
      _instruction =
          'Votre entreprise exige un profil facial certifié V3 avant le premier pointage. Regardez bien droit face à la caméra.';
    } else {
      _headline = 'Mise à jour du Profil Facial V3';
      _instruction = 'Placez votre visage dans l\'ovale pour capturer votre signature haute précision.';
    }

    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        if (mounted) {
          setState(() {
            _stage = _ScanStage.error;
            _errorDetail = "Permission caméra refusée. Autorisez l'accès caméra dans les paramètres Android.";
          });
        }
        return;
      }

      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) {
          setState(() {
            _stage = _ScanStage.error;
            _errorDetail = "Aucune caméra disponible sur cet appareil.";
          });
        }
        return;
      }

      final front = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      CameraController ctrl = CameraController(
        front,
        ResolutionPreset.high,
        enableAudio: false,
      );
      try {
        await ctrl.initialize();
      } catch (_) {
        ctrl = CameraController(
          front,
          ResolutionPreset.medium,
          enableAudio: false,
        );
        await ctrl.initialize();
      }

      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() {
        _cameraController = ctrl;
        _camReady = true;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _stage = _ScanStage.error;
          _errorDetail = "Impossible d'initialiser la caméra frontale : $e";
        });
      }
    }
  }

  @override
  void dispose() {
    _ringPulseCtrl.dispose();
    _cameraController?.dispose();
    super.dispose();
  }

  Future<void> _deleteQuietly(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  Future<void> _startScanPipeline() async {
    if (_busy || _cameraController == null || !_cameraController!.value.isInitialized) return;

    setState(() {
      _busy = true;
      _stage = _ScanStage.capturingBaseline;
      _errorDetail = null;
      _lastScore = null;
      _instruction = "Étape 1/2 : Capture haute précision et analyse 39 points V3...";
    });

    String? baselinePhotoPath;
    try {
      // 1. Cliché principal net face à la caméra (yeux ouverts, tête droite)
      final XFile f1 = await _cameraController!.takePicture();
      baselinePhotoPath = f1.path;
      final Uint8List bytes1 = await f1.readAsBytes();

      final baseline = await _faceService.inspectLiveFrame(
        imagePath: f1.path,
        imageBytes: bytes1,
        targetVector: _isVerifyPunch ? widget.expectedVector : null,
        requireOpenEyes: true,
      );

      if (!baseline.hasSingleFace || !baseline.isPoseValid || baseline.biometricVector == null) {
        await _deleteQuietly(baselinePhotoPath);
        if (mounted) {
          setState(() {
            _busy = false;
            _stage = _ScanStage.error;
            _errorDetail = baseline.guidanceMessage ?? "Cadrage facial invalide.";
          });
        }
        return;
      }

      // Contrôle strict d'identité en mode vérification de pointage
      if (_isVerifyPunch && widget.expectedVector != null && widget.expectedVector!.isNotEmpty) {
        final score = baseline.matchScoreVsTarget ??
            _faceService.compareVectors(baseline.biometricVector!, widget.expectedVector!);
        _lastScore = score;
        if (score < FaceRecognitionService.minSimilarityThreshold) {
          await _deleteQuietly(baselinePhotoPath);
          await widget.onIdentityMismatch?.call(score);
          if (mounted) {
            setState(() {
              _busy = false;
              _stage = _ScanStage.error;
              _errorDetail =
                  "Échec biométrique (${score.toStringAsFixed(1)}% < ${FaceRecognitionService.minSimilarityThreshold.toStringAsFixed(0)}%). Ce visage ne correspond pas au compte de ${widget.employeeName}.";
            });
          }
          return;
        }
      }

      // 2. Étape de vivacité active (clignement des yeux OU sourire en direct -> bloque photos papier / écrans)
      if (mounted) {
        setState(() {
          _stage = _ScanStage.livenessChallenge;
          _instruction = "Étape 2/2 (Vivacité) : CLIGNEZ DES YEUX ou SOURIEZ maintenant !";
        });
      }

      String? livenessReason;
      await Future.delayed(const Duration(milliseconds: 300));

      for (int attempt = 0; attempt < 4; attempt++) {
        if (!mounted || _cameraController == null || !_cameraController!.value.isInitialized) break;

        final XFile fk = await _cameraController!.takePicture();
        final Uint8List bk = await fk.readAsBytes();
        final telK = await _faceService.inspectLiveFrame(
          imagePath: fk.path,
          imageBytes: bk,
          requireOpenEyes: false,
        );
        await _deleteQuietly(fk.path);

        // Image strictement distincte (bloque flux figé)
        if (telK.frameDigest.isEmpty || telK.frameDigest == baseline.frameDigest) {
          await Future.delayed(const Duration(milliseconds: 220));
          continue;
        }

        // Vérifier que c'est bien le même individu (pas d'échange de photo pendant le test)
        if (telK.biometricVector != null && baseline.biometricVector != null) {
          final continuity = _faceService.compareVectors(baseline.biometricVector!, telK.biometricVector!);
          if (continuity < 80.0) {
            await _deleteQuietly(baselinePhotoPath);
            if (mounted) {
              setState(() {
                _busy = false;
                _stage = _ScanStage.error;
                _errorDetail = "Rupture de continuité faciale détectée durant le test de vivacité.";
              });
            }
            return;
          }
        }

        if (telK.hasSingleFace) {
          final bool blinkDetected = telK.leftEyeOpen < 0.34 || telK.rightEyeOpen < 0.34;
          final double smileDelta = (telK.smilingProbability - baseline.smilingProbability).abs();
          final bool smileTransition =
              (telK.smilingProbability >= 0.58 && smileDelta >= 0.14) ||
              (baseline.smilingProbability >= 0.58 && telK.smilingProbability <= 0.35 && smileDelta >= 0.14);

          if (blinkDetected) {
            livenessReason = 'BLINK_VERIFIED';
            break;
          }
          if (smileTransition) {
            livenessReason = 'EXPRESSION_VERIFIED';
            break;
          }
        }

        await Future.delayed(const Duration(milliseconds: 260));
      }

      if (livenessReason == null) {
        await _deleteQuietly(baselinePhotoPath);
        if (mounted) {
          setState(() {
            _busy = false;
            _stage = _ScanStage.error;
            _errorDetail =
                "Preuve de vivacité non détectée. Veuillez franchement cligner des yeux ou sourire juste après le lancement du scan (les photos/écrans sont refusés).";
          });
        }
        return;
      }

      if (!widget.keepPhotoFile) {
        await _deleteQuietly(baselinePhotoPath);
        baselinePhotoPath = null;
      }

      if (mounted) {
        setState(() {
          _stage = _ScanStage.success;
          _instruction = _isVerifyPunch
              ? "Identité confirmée (${(baseline.matchScoreVsTarget ?? 100.0).toStringAsFixed(1)}%) & Vivacité certifiée !"
              : "Profil facial V3 capturé & vivacité certifiée !";
        });
      }

      await Future.delayed(const Duration(milliseconds: 420));
      if (mounted) {
        Navigator.of(context).pop(
          LiveFaceScanOutcome(
            verified: true,
            biometricVector: baseline.biometricVector!,
            similarityScore: baseline.matchScoreVsTarget ?? 100.0,
            photoPath: baselinePhotoPath,
            livenessMethod: livenessReason,
          ),
        );
      }
    } catch (e) {
      await _deleteQuietly(baselinePhotoPath);
      if (mounted) {
        setState(() {
          _busy = false;
          _stage = _ScanStage.error;
          _errorDetail = "Erreur durant le scan facial : $e";
        });
      }
    }
  }

  Color _ringColor() {
    switch (_stage) {
      case _ScanStage.success:
        return const Color(0xFF10B981);
      case _ScanStage.error:
        return const Color(0xFFEF4444);
      case _ScanStage.livenessChallenge:
        return const Color(0xFFF59E0B);
      case _ScanStage.capturingBaseline:
        return const Color(0xFF38BDF8);
      case _ScanStage.ready:
        return const Color(0xFF2563EB);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ringColor = _ringColor();
    return PopScope(
      canPop: !_isMandatory && !_busy,
      child: Dialog(
        backgroundColor: const Color(0xFF0F172A),
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: ringColor.withValues(alpha: 0.45), width: 1.5),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Badge sécurité V3
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: ringColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: ringColor.withValues(alpha: 0.45)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      WatilloSvg('shield', size: 13, color: ringColor),
                      const SizedBox(width: 6),
                      Text(
                        _isVerifyPunch
                            ? 'CONTRÔLE PRÉSENCE FACE ID V3'
                            : 'BIOMÉTRIE FACIALE V3 + VIVACITÉ',
                        style: TextStyle(
                          color: ringColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                Text(
                  _headline,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.2,
                  ),
                ),

                const SizedBox(height: 4),

                Text(
                  widget.employeeName,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),

                const SizedBox(height: 16),

                // Caméra frontale dans cadre ovale biométrique pulsant
                AnimatedBuilder(
                  animation: _ringPulseCtrl,
                  builder: (context, child) {
                    final glow = 4.0 + (_ringPulseCtrl.value * 10.0);
                    return Container(
                      width: 224,
                      height: 256,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(112),
                        border: Border.all(color: ringColor, width: 3.2),
                        boxShadow: [
                          BoxShadow(
                            color: ringColor.withValues(alpha: 0.35),
                            blurRadius: glow,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(108),
                        child: _camReady && _cameraController != null
                            ? FittedBox(
                                fit: BoxFit.cover,
                                child: SizedBox(
                                  width: _cameraController!.value.previewSize?.height ?? 220,
                                  height: _cameraController!.value.previewSize?.width ?? 250,
                                  child: CameraPreview(_cameraController!),
                                ),
                              )
                            : Container(
                                color: const Color(0xFF1E293B),
                                child: const Center(
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                                ),
                              ),
                      ),
                    );
                  },
                ),

                const SizedBox(height: 16),

                // Instruction temps réel ou erreur
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _errorDetail != null
                        ? const Color(0xFF7F1D1D).withValues(alpha: 0.45)
                        : const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _errorDetail != null
                          ? const Color(0xFFEF4444).withValues(alpha: 0.5)
                          : Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        _errorDetail ?? _instruction,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _errorDetail != null ? const Color(0xFFFCA5A5) : const Color(0xFFE2E8F0),
                          fontSize: 12.2,
                          height: 1.38,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (_lastScore != null && _errorDetail != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Score relevé : ${_lastScore!.toStringAsFixed(1)}% (Seuil requis : ${FaceRecognitionService.minSimilarityThreshold.toStringAsFixed(0)}%)',
                          style: const TextStyle(
                            color: Color(0xFFFDE68A),
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                if (_busy)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      children: [
                        CircularProgressIndicator(color: Color(0xFF38BDF8), strokeWidth: 2.8),
                        SizedBox(height: 8),
                        Text(
                          'Analyse en mémoire vive...',
                          style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  )
                else
                  Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton.icon(
                          onPressed: _camReady ? _startScanPipeline : null,
                          icon: const WatilloSvg('camera', size: 18, color: Colors.white),
                          label: Text(
                            _stage == _ScanStage.error
                                ? 'Réessayer le Scan Facial'
                                : (_isVerifyPunch ? 'Vérifier mon Visage' : 'Capturer & Certifier mon Visage'),
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2563EB),
                            foregroundColor: Colors.white,
                            disabledBackgroundColor: const Color(0xFF334155),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            elevation: 0,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (_isMandatory)
                        TextButton(
                          onPressed: () {
                            Navigator.of(context).pop(
                              const LiveFaceScanOutcome(
                                verified: false,
                                biometricVector: '',
                                requestedLogout: true,
                              ),
                            );
                          },
                          child: const Text(
                            'Changer de compte / Déconnexion',
                            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        )
                      else
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(null),
                          child: const Text(
                            'Annuler',
                            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
