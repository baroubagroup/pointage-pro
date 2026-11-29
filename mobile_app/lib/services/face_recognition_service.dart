import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

class FaceVerificationResult {
  final bool isValidFace;
  final String? errorMessage;
  final double confidenceScore;
  final String biometricVector;

  FaceVerificationResult({
    required this.isValidFace,
    this.errorMessage,
    required this.confidenceScore,
    required this.biometricVector,
  });
}

class FaceRecognitionService {
  static final FaceRecognitionService _instance = FaceRecognitionService._internal();
  factory FaceRecognitionService() => _instance;
  FaceRecognitionService._internal();

  /// Analyse biométrique LIVE via Google ML Kit Face Detection (100% hors-ligne).
  /// - Vérifie présence d'un unique visage humain net + vivacité (yeux ouverts, tête droite)
  /// - Extrait 16 ratios géométriques normalisés par la distance inter-oculaire
  /// - Compare au vecteur du collègue lorsque [requireTargetMatch] est actif
  Future<FaceVerificationResult> analyzeFaceCapture({
    required String imagePath,
    Uint8List? imageBytes,
    String? targetColleagueVector,
    bool requireTargetMatch = false,
  }) async {
    // 1. Blocage immédiat si le collègue ciblé n'a pas encore configuré sa capture faciale live
    if (requireTargetMatch &&
        (targetColleagueVector == null || targetColleagueVector.trim().isEmpty)) {
      return FaceVerificationResult(
        isValidFace: false,
        errorMessage:
            "Impossible : ce collègue n'a pas encore enregistré sa photo de profil live sur son propre téléphone.",
        confidenceScore: 0.0,
        biometricVector: "",
      );
    }

    // 2. Contrôle basique du fichier image capturé
    final file = File(imagePath);
    if (!await file.exists()) {
      return FaceVerificationResult(
        isValidFace: false,
        errorMessage: "Capture caméra introuvable. Veuillez réessayer.",
        confidenceScore: 0.0,
        biometricVector: "",
      );
    }
    final bytes = imageBytes ?? await file.readAsBytes();
    if (bytes.length < 1500) {
      return FaceVerificationResult(
        isValidFace: false,
        errorMessage: "Objectif obstrué ou luminosité insuffisante.",
        confidenceScore: 0.0,
        biometricVector: "",
      );
    }

    final detector = FaceDetector(
      options: FaceDetectorOptions(
        enableLandmarks: true,
        enableClassification: true,
        enableContours: false,
        enableTracking: false,
        minFaceSize: 0.15,
        performanceMode: FaceDetectorMode.accurate,
      ),
    );

    try {
      final inputImage = InputImage.fromFilePath(imagePath);
      final List<Face> faces = await detector.processImage(inputImage);

      if (faces.isEmpty) {
        return FaceVerificationResult(
          isValidFace: false,
          errorMessage:
              "Aucun visage détecté. Placez votre visage bien éclairé au centre du cadre.",
          confidenceScore: 0.0,
          biometricVector: "",
        );
      }

      if (faces.length > 1) {
        return FaceVerificationResult(
          isValidFace: false,
          errorMessage:
              "Plusieurs visages détectés. Une seule personne doit apparaître devant la caméra.",
          confidenceScore: 0.0,
          biometricVector: "",
        );
      }

      final Face face = faces.first;
      final box = face.boundingBox;
      if (box.width < 70 || box.height < 70) {
        return FaceVerificationResult(
          isValidFace: false,
          errorMessage: "Visage trop éloigné. Rapprochez légèrement l'objectif.",
          confidenceScore: 0.0,
          biometricVector: "",
        );
      }

      // Contrôle posture tête
      final yaw = face.headEulerAngleY?.abs() ?? 0.0;
      final roll = face.headEulerAngleZ?.abs() ?? 0.0;
      if (yaw > 26.0 || roll > 24.0) {
        return FaceVerificationResult(
          isValidFace: false,
          errorMessage: "Tenez la tête droite face à la caméra.",
          confidenceScore: 0.0,
          biometricVector: "",
        );
      }

      // Contrôle vivacité (yeux ouverts, tolérant au soleil extérieur)
      final leftOpen = face.leftEyeOpenProbability;
      final rightOpen = face.rightEyeOpenProbability;
      if ((leftOpen != null && leftOpen < 0.18) ||
          (rightOpen != null && rightOpen < 0.18)) {
        return FaceVerificationResult(
          isValidFace: false,
          errorMessage:
              "Vivacité non validée : gardez les deux yeux bien ouverts face caméra.",
          confidenceScore: 0.0,
          biometricVector: "",
        );
      }

      // Extraction des points clés géométriques
      final leftEye = face.landmarks[FaceLandmarkType.leftEye]?.position;
      final rightEye = face.landmarks[FaceLandmarkType.rightEye]?.position;
      final noseBase = face.landmarks[FaceLandmarkType.noseBase]?.position;
      final bottomMouth = face.landmarks[FaceLandmarkType.bottomMouth]?.position;
      final leftMouth = face.landmarks[FaceLandmarkType.leftMouth]?.position;
      final rightMouth = face.landmarks[FaceLandmarkType.rightMouth]?.position;
      final leftCheek = face.landmarks[FaceLandmarkType.leftCheek]?.position;
      final rightCheek = face.landmarks[FaceLandmarkType.rightCheek]?.position;

      if (leftEye == null ||
          rightEye == null ||
          noseBase == null ||
          bottomMouth == null) {
        return FaceVerificationResult(
          isValidFace: false,
          errorMessage:
              "Repères faciaux incomplets. Dégagez votre visage (pas de masque ni contre-jour).",
          confidenceScore: 0.0,
          biometricVector: "",
        );
      }

      double ptDist(Point<int> a, Point<int> b) {
        final dx = (a.x - b.x).toDouble();
        final dy = (a.y - b.y).toDouble();
        return sqrt(dx * dx + dy * dy);
      }

      final eyeDist = max(12.0, ptDist(leftEye, rightEye));
      final midEyeX = (leftEye.x + rightEye.x) / 2.0;
      final midEyeY = (leftEye.y + rightEye.y) / 2.0;
      double midEyeDist(Point<int> p) {
        final dx = p.x - midEyeX;
        final dy = p.y - midEyeY;
        return sqrt(dx * dx + dy * dy);
      }

      final features = <double>[
        eyeDist / max(1.0, box.width),
        eyeDist / max(1.0, box.height),
        box.width / max(1.0, box.height),
        ptDist(leftEye, noseBase) / eyeDist,
        ptDist(rightEye, noseBase) / eyeDist,
        ptDist(noseBase, bottomMouth) / eyeDist,
        ptDist(leftEye, bottomMouth) / eyeDist,
        ptDist(rightEye, bottomMouth) / eyeDist,
        midEyeDist(noseBase) / eyeDist,
        midEyeDist(bottomMouth) / eyeDist,
        if (leftMouth != null && rightMouth != null)
          ptDist(leftMouth, rightMouth) / eyeDist
        else
          0.75,
        if (leftMouth != null) ptDist(leftEye, leftMouth) / eyeDist else 1.15,
        if (rightMouth != null) ptDist(rightEye, rightMouth) / eyeDist else 1.15,
        if (leftCheek != null && rightCheek != null)
          ptDist(leftCheek, rightCheek) / eyeDist
        else
          1.45,
        if (leftCheek != null) ptDist(leftCheek, noseBase) / eyeDist else 0.72,
        if (rightCheek != null) ptDist(rightCheek, noseBase) / eyeDist else 0.72,
      ];

      final String biometricVector =
          "MLK_GEO_V1:${features.map((v) => v.toStringAsFixed(4)).join(',')}";

      // 3. Comparaison géométrique si vecteur cible présent
      if (targetColleagueVector != null && targetColleagueVector.trim().isNotEmpty) {
        final cleanTarget = targetColleagueVector.trim();
        if (cleanTarget.startsWith('MLK_GEO_V1:')) {
          final targetVals = cleanTarget
              .substring('MLK_GEO_V1:'.length)
              .split(',')
              .map((s) => double.tryParse(s))
              .whereType<double>()
              .toList();

          if (targetVals.length == features.length) {
            final score = _computeSimilarityScore(targetVals, features);
            if (score < 80.0) {
              return FaceVerificationResult(
                isValidFace: false,
                errorMessage:
                    "Non-concordance Face ID (${score.toStringAsFixed(1)}%) : le visage ne correspond pas à la photo live du collaborateur.",
                confidenceScore: score,
                biometricVector: biometricVector,
              );
            }
            return FaceVerificationResult(
              isValidFace: true,
              confidenceScore: score,
              biometricVector: biometricVector,
            );
          }
        } else if (requireTargetMatch) {
          // Ancien format hash legacy incompatible : demander un ré-enrôlement live propre
          return FaceVerificationResult(
            isValidFace: false,
            errorMessage:
                "Ce collègue doit actualiser sa photo de profil live (nouveau format biométrique Face ID requis).",
            confidenceScore: 0.0,
            biometricVector: biometricVector,
          );
        }
      }

      return FaceVerificationResult(
        isValidFace: true,
        confidenceScore: 98.5,
        biometricVector: biometricVector,
      );
    } catch (e) {
      return FaceVerificationResult(
        isValidFace: false,
        errorMessage: "Erreur d'analyse faciale ML Kit : $e",
        confidenceScore: 0.0,
        biometricVector: "",
      );
    } finally {
      await detector.close();
    }
  }

  double _computeSimilarityScore(List<double> a, List<double> b) {
    double dot = 0.0, magA = 0.0, magB = 0.0;
    double sumRelErr = 0.0;
    for (int i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      magA += a[i] * a[i];
      magB += b[i] * b[i];
      final denom = max(0.05, (a[i].abs() + b[i].abs()) / 2.0);
      sumRelErr += ((a[i] - b[i]).abs() / denom).clamp(0.0, 1.0);
    }
    final cosine = (magA > 0 && magB > 0) ? (dot / (sqrt(magA) * sqrt(magB))) : 0.0;
    final meanErr = sumRelErr / a.length;
    final l1Score = (1.0 - meanErr * 1.45).clamp(0.0, 1.0);
    final combined = (cosine * 0.45 + l1Score * 0.55) * 100.0;
    return combined.clamp(0.0, 99.8);
  }
}
