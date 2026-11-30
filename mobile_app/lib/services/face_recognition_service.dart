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

class FaceMatchCandidate {
  final Map<String, dynamic> employee;
  final double score;

  const FaceMatchCandidate({
    required this.employee,
    required this.score,
  });
}

class FaceRecognitionService {
  static final FaceRecognitionService _instance = FaceRecognitionService._internal();
  factory FaceRecognitionService() => _instance;
  FaceRecognitionService._internal();

  static const String vectorPrefix = 'MLK_GEO_V2:';
  static const double minSimilarityThreshold = 90.0;
  static const int expectedDimensions = 22;

  /// Parse un vecteur mathématique MLK_GEO_V2 (les anciens profils V1 sont rejetés).
  List<double>? parseVectorV2(String? raw) {
    if (raw == null) return null;
    final clean = raw.trim();
    if (!clean.startsWith(vectorPrefix)) return null;
    final vals = clean
        .substring(vectorPrefix.length)
        .split(',')
        .map((s) => double.tryParse(s.trim()))
        .whereType<double>()
        .toList();
    if (vals.length != expectedDimensions) return null;
    return vals;
  }

  double compareVectors(String vectorA, String vectorB) {
    final a = parseVectorV2(vectorA);
    final b = parseVectorV2(vectorB);
    if (a == null || b == null) return 0.0;
    return computeSimilarityScore(a, b);
  }

  /// Identification 1:N sans liste préalable : retourne le meilleur collaborateur >= [minScore].
  FaceMatchCandidate? findBestMatch({
    required String capturedVector,
    required List<Map<String, dynamic>> candidates,
    double minScore = minSimilarityThreshold,
  }) {
    final target = parseVectorV2(capturedVector);
    if (target == null) return null;

    FaceMatchCandidate? best;
    for (final emp in candidates) {
      final raw = emp['face_embedding_vector']?.toString();
      final candVec = parseVectorV2(raw);
      if (candVec == null) continue;
      final score = computeSimilarityScore(candVec, target);
      if (score >= minScore && (best == null || score > best.score)) {
        best = FaceMatchCandidate(employee: emp, score: score);
      }
    }
    return best;
  }

  /// Analyse biométrique LIVE via Google ML Kit Face Detection (100% hors-ligne, format strict MLK_GEO_V2).
  Future<FaceVerificationResult> analyzeFaceCapture({
    required String imagePath,
    Uint8List? imageBytes,
    String? targetColleagueVector,
    bool requireTargetMatch = false,
  }) async {
    if (requireTargetMatch) {
      final cleanTarget = targetColleagueVector?.trim() ?? '';
      if (cleanTarget.isEmpty) {
        return FaceVerificationResult(
          isValidFace: false,
          errorMessage:
              "Impossible : ce collègue n'a pas encore enregistré son Face ID MLK_GEO_V2 sur son téléphone.",
          confidenceScore: 0.0,
          biometricVector: "",
        );
      }
      if (!cleanTarget.startsWith(vectorPrefix)) {
        return FaceVerificationResult(
          isValidFace: false,
          errorMessage:
              "Profil Face ID obsolète (V1) : ce collègue doit mettre à jour son empreinte faciale MLK_GEO_V2 depuis son onglet Profil.",
          confidenceScore: 0.0,
          biometricVector: "",
        );
      }
    }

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
        minFaceSize: 0.20,
        performanceMode: FaceDetectorMode.accurate,
      ),
    );

    try {
      final inputImage = InputImage.fromFilePath(imagePath);
      final List<Face> faces = await detector.processImage(inputImage);

      if (faces.isEmpty) {
        return FaceVerificationResult(
          isValidFace: false,
          errorMessage: "Aucun visage détecté. Placez votre visage bien éclairé au centre du cadre.",
          confidenceScore: 0.0,
          biometricVector: "",
        );
      }

      if (faces.length > 1) {
        return FaceVerificationResult(
          isValidFace: false,
          errorMessage: "Plusieurs visages détectés. Une seule personne doit apparaître devant la caméra.",
          confidenceScore: 0.0,
          biometricVector: "",
        );
      }

      final Face face = faces.first;
      final box = face.boundingBox;
      if (box.width < 85 || box.height < 85) {
        return FaceVerificationResult(
          isValidFace: false,
          errorMessage: "Visage trop éloigné. Rapprochez légèrement l'objectif.",
          confidenceScore: 0.0,
          biometricVector: "",
        );
      }

      // Contrôle strict posture frontale pour précision MLK_GEO_V2 >= 90%
      final pitch = face.headEulerAngleX?.abs() ?? 0.0;
      final yaw = face.headEulerAngleY?.abs() ?? 0.0;
      final roll = face.headEulerAngleZ?.abs() ?? 0.0;
      if (yaw > 14.0 || roll > 14.0 || pitch > 14.0) {
        return FaceVerificationResult(
          isValidFace: false,
          errorMessage: "Regardez bien droit face à l'objectif (tête droite sans inclinaison).",
          confidenceScore: 0.0,
          biometricVector: "",
        );
      }

      // Contrôle vivacité (yeux bien ouverts)
      final leftOpen = face.leftEyeOpenProbability;
      final rightOpen = face.rightEyeOpenProbability;
      if ((leftOpen != null && leftOpen < 0.35) ||
          (rightOpen != null && rightOpen < 0.35)) {
        return FaceVerificationResult(
          isValidFace: false,
          errorMessage: "Vivacité non validée : gardez les deux yeux grands ouverts face caméra.",
          confidenceScore: 0.0,
          biometricVector: "",
        );
      }

      // Repères géométriques essentiels MLK_GEO_V2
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
          bottomMouth == null ||
          leftMouth == null ||
          rightMouth == null ||
          leftCheek == null ||
          rightCheek == null) {
        return FaceVerificationResult(
          isValidFace: false,
          errorMessage:
              "Repères faciaux incomplets pour MLK_GEO_V2. Dégagez entièrement votre visage et améliorez l'éclairage.",
          confidenceScore: 0.0,
          biometricVector: "",
        );
      }

      double ptDist(Point<int> a, Point<int> b) {
        final dx = (a.x - b.x).toDouble();
        final dy = (a.y - b.y).toDouble();
        return sqrt(dx * dx + dy * dy);
      }

      final eyeDist = max(14.0, ptDist(leftEye, rightEye));
      final cheekDist = max(14.0, ptDist(leftCheek, rightCheek));
      final midEyeX = (leftEye.x + rightEye.x) / 2.0;
      final midEyeY = (leftEye.y + rightEye.y) / 2.0;
      final midMouthX = (leftMouth.x + rightMouth.x) / 2.0;
      final midMouthY = (leftMouth.y + rightMouth.y) / 2.0;

      double midEyeDist(Point<int> p) {
        final dx = p.x - midEyeX;
        final dy = p.y - midEyeY;
        return sqrt(dx * dx + dy * dy);
      }

      final faceHeight = max(14.0, midEyeDist(bottomMouth));
      final mouthWidth = max(6.0, ptDist(leftMouth, rightMouth));
      final mouthHeightDx = midMouthX - bottomMouth.x;
      final mouthHeightDy = midMouthY - bottomMouth.y;
      final mouthHalfHeight = sqrt(mouthHeightDx * mouthHeightDx + mouthHeightDy * mouthHeightDy);

      final features = <double>[
        eyeDist / max(1.0, box.width),
        eyeDist / max(1.0, box.height),
        cheekDist / eyeDist,
        faceHeight / eyeDist,
        faceHeight / cheekDist,
        ptDist(leftEye, noseBase) / eyeDist,
        ptDist(rightEye, noseBase) / eyeDist,
        ptDist(noseBase, bottomMouth) / eyeDist,
        ptDist(noseBase, bottomMouth) / faceHeight,
        midEyeDist(noseBase) / eyeDist,
        midEyeDist(noseBase) / faceHeight,
        ptDist(leftEye, bottomMouth) / eyeDist,
        ptDist(rightEye, bottomMouth) / eyeDist,
        mouthWidth / eyeDist,
        mouthWidth / cheekDist,
        mouthHalfHeight / eyeDist,
        ptDist(leftEye, leftMouth) / faceHeight,
        ptDist(rightEye, rightMouth) / faceHeight,
        ptDist(leftCheek, noseBase) / cheekDist,
        ptDist(rightCheek, noseBase) / cheekDist,
        ptDist(leftCheek, leftMouth) / faceHeight,
        ptDist(rightCheek, rightMouth) / faceHeight,
      ];

      final String biometricVector =
          "$vectorPrefix${features.map((v) => v.toStringAsFixed(4)).join(',')}";

      if (targetColleagueVector != null && targetColleagueVector.trim().isNotEmpty) {
        final targetVals = parseVectorV2(targetColleagueVector);
        if (targetVals == null) {
          return FaceVerificationResult(
            isValidFace: false,
            errorMessage:
                "Profil Face ID incompatible : format MLK_GEO_V2 requis.",
            confidenceScore: 0.0,
            biometricVector: biometricVector,
          );
        }

        final score = computeSimilarityScore(targetVals, features);
        if (score < minSimilarityThreshold) {
          return FaceVerificationResult(
            isValidFace: false,
            errorMessage:
                "Non-concordance Face ID (${score.toStringAsFixed(1)}% < ${minSimilarityThreshold.toStringAsFixed(0)}%) : le visage ne correspond pas.",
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

      return FaceVerificationResult(
        isValidFace: true,
        confidenceScore: 99.0,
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

  double computeSimilarityScore(List<double> a, List<double> b) {
    if (a.isEmpty || a.length != b.length) return 0.0;
    double dot = 0.0, magA = 0.0, magB = 0.0;
    double sumRelErr = 0.0;
    double maxRelErr = 0.0;
    for (int i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      magA += a[i] * a[i];
      magB += b[i] * b[i];
      final denom = max(0.05, (a[i].abs() + b[i].abs()) / 2.0);
      final err = ((a[i] - b[i]).abs() / denom).clamp(0.0, 1.0);
      sumRelErr += err;
      if (err > maxRelErr) maxRelErr = err;
    }
    final cosine = (magA > 0 && magB > 0) ? (dot / (sqrt(magA) * sqrt(magB))) : 0.0;
    final meanErr = sumRelErr / a.length;
    final l1Score = (1.0 - meanErr * 1.15).clamp(0.0, 1.0);
    final peakGuard = (1.0 - maxRelErr * 0.35).clamp(0.0, 1.0);
    final combined = (cosine * 0.35 + l1Score * 0.50 + peakGuard * 0.15) * 100.0;
    return combined.clamp(0.0, 99.8);
  }
}
