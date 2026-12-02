import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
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

/// Mesures brutes temps réel d'un cliché caméra pour l'anti-spoofing / vivacité active.
class LiveFrameTelemetry {
  final bool hasSingleFace;
  final bool isPoseValid;
  final String? guidanceMessage;
  final double leftEyeOpen;
  final double rightEyeOpen;
  final double smilingProbability;
  final double yaw;
  final double pitch;
  final double roll;
  final double? matchScoreVsTarget;
  final String? biometricVector;
  final String frameDigest;

  const LiveFrameTelemetry({
    required this.hasSingleFace,
    required this.isPoseValid,
    this.guidanceMessage,
    this.leftEyeOpen = 0.0,
    this.rightEyeOpen = 0.0,
    this.smilingProbability = 0.0,
    this.yaw = 0.0,
    this.pitch = 0.0,
    this.roll = 0.0,
    this.matchScoreVsTarget,
    this.biometricVector,
    this.frameDigest = '',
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

/// Moteur biométrique géométrique haute précision (`MLK_GEO_V3:`).
///
/// Combine deux passes ML Kit parallèles :
/// 1. `accurate + landmarks + classification` (détection multi-visages, Euler X/Y/Z, yeux ouverts, sourire)
/// 2. `fast + contours` (133 points anatomiques denses : mâchoire/pommettes, sourcils, yeux, nez, lèvres)
///
/// Puis projette tous les points dans un repère canonique centré sur les yeux et normalisé
/// par la distance inter-pupillaire (`IOD`), en extrayant 39 descripteurs ostéo-cartilagineux
/// invariants au cadrage, à l'échelle, à l'inclinaison et à la coupe de cheveux.
class FaceRecognitionService {
  static final FaceRecognitionService _instance = FaceRecognitionService._internal();
  factory FaceRecognitionService() => _instance;
  FaceRecognitionService._internal();

  static const String vectorPrefix = 'MLK_GEO_V3:';
  static const String legacyPrefixV2 = 'MLK_GEO_V2:';
  static const double minSimilarityThreshold = 86.0;
  static const double legacySimilarityThresholdV2 = 90.0;
  static const int vectorDimensionV3 = 39;

  // Passe 1 : détection précise multi-visages + classification (yeux ouverts / sourire) + repères clés
  final FaceDetector _landmarkDetector = FaceDetector(
    options: FaceDetectorOptions(
      enableLandmarks: true,
      enableClassification: true,
      enableContours: false,
      enableTracking: false,
      minFaceSize: 0.25,
      performanceMode: FaceDetectorMode.accurate,
    ),
  );

  // Passe 2 : contours haute densité (15 contours anatomiques)
  final FaceDetector _contourDetector = FaceDetector(
    options: FaceDetectorOptions(
      enableLandmarks: false,
      enableClassification: false,
      enableContours: true,
      enableTracking: false,
      minFaceSize: 0.25,
      performanceMode: FaceDetectorMode.fast,
    ),
  );

  /// Baselines anthropométriques empiriques [mu, sigma, weight] pour les 39 dimensions V3.
  /// Calibrées pour centrer la signature personnelle à moyenne nulle avant cosinus & distance Z-RMS.
  static const List<List<double>> _v3Stats = [
    // A. Proportions cranio-faciales & silhouette osseuse (0..10)
    [1.48, 0.140, 1.35], // 0: chinY (Eye line -> chin / IOD)
    [2.05, 0.145, 1.15], // 1: w00 (Temple width at y=0)
    [2.02, 0.150, 1.35], // 2: w25 (Zygomatic / cheekbone width)
    [1.84, 0.160, 1.25], // 3: w50 (Mid-cheek width)
    [1.50, 0.165, 1.40], // 4: w72 (Bigonial / jaw angle width)
    [1.02, 0.150, 1.30], // 5: w88 (Lower chin taper width)
    [0.74, 0.068, 1.40], // 6: jawToZygoRatio (w72 / w25)
    [0.68, 0.075, 1.30], // 7: chinTaperRatio (w88 / w72)
    [1.36, 0.125, 1.25], // 8: zygoAspect (w25 / chinY)
    [1.22, 0.115, 1.10], // 9: cheekLandmarkSpan / IOD
    [0.28, 0.055, 0.90], // 10: cheekDropRatio (cheekY / chinY)
    // B. Géométrie nasale (cartilage/os stable, 11..18)
    [0.58, 0.085, 1.45], // 11: noseBase.y / IOD
    [0.39, 0.048, 1.35], // 12: noseRatioChin (noseY / chinY)
    [0.62, 0.088, 1.45], // 13: alarWidth (noseBottom contour span / IOD)
    [0.75, 0.095, 1.30], // 14: alarToMouthRatio
    [1.07, 0.165, 1.30], // 15: alarAspect (alarWidth / noseY)
    [0.54, 0.090, 1.20], // 16: noseBridgeLength / IOD
    [0.27, 0.055, 1.40], // 17: philtrumHeight / IOD
    [0.46, 0.048, 1.25], // 18: noseApexAngle / pi
    // C. Géométrie oculaire & arcade sourcilière (19..28)
    [0.43, 0.052, 1.25], // 19: avgEyeWidth / IOD
    [0.13, 0.032, 0.55], // 20: avgEyeApertureHeight / IOD (faible poids pour tolérer léger plissement)
    [0.55, 0.068, 1.35], // 21: innerCanthusGap / IOD
    [1.43, 0.078, 1.25], // 22: outerCanthusSpan / IOD
    [0.71, 0.050, 1.25], // 23: outerCanthusToZygo
    [0.18, 0.048, 1.25], // 24: browToEyeVerticalGap / IOD
    [0.06, 0.035, 1.10], // 25: browArchCurve / IOD
    [0.58, 0.068, 1.05], // 26: browHorizontalSpan / IOD
    [0.42, 0.072, 1.25], // 27: innerBrowGap (glabella) / IOD
    [0.00, 0.055, 0.50], // 28: bilateralEyeWidthAsymmetry
    // D. Bouche, menton & angles faciaux (29..38)
    [0.82, 0.098, 1.00], // 29: mouthRestWidth / IOD
    [0.99, 0.090, 1.15], // 30: mouthMidlineY / IOD
    [0.10, 0.034, 1.15], // 31: upperLipThickness / IOD
    [0.13, 0.040, 1.15], // 32: lowerLipThickness / IOD
    [0.37, 0.075, 1.30], // 33: mouthToChinHeight / IOD
    [1.40, 0.300, 1.25], // 34: chinToPhiltrumRatio
    [0.55, 0.068, 1.10], // 35: mouthToJawRatio
    [0.62, 0.065, 1.10], // 36: cheekTriangleAngle / pi
    [0.63, 0.068, 1.30], // 37: jawToChinAngle / pi
    [1.70, 0.145, 1.20], // 38: eyeToMouthOverEyeToNose
  ];

  /// Inspecte une image temps réel (sans rejet bloquant pour le retour UX ou vivacité).
  Future<LiveFrameTelemetry> inspectLiveFrame({
    required String imagePath,
    Uint8List? imageBytes,
    String? targetVector,
    bool requireOpenEyes = false,
  }) async {
    try {
      final String digest = imageBytes != null ? sha256.convert(imageBytes).toString() : '';
      final InputImage inputImage = InputImage.fromFilePath(imagePath);

      final results = await Future.wait([
        _landmarkDetector.processImage(inputImage),
        _contourDetector.processImage(inputImage).catchError((_) => <Face>[]),
      ]);
      final List<Face> faces = results[0];
      final List<Face> contourFaces = results[1];

      if (faces.isEmpty) {
        return LiveFrameTelemetry(
          hasSingleFace: false,
          isPoseValid: false,
          guidanceMessage: "Aucun visage détecté. Placez votre visage face à l'objectif.",
          frameDigest: digest,
        );
      }

      if (faces.length > 1) {
        return LiveFrameTelemetry(
          hasSingleFace: false,
          isPoseValid: false,
          guidanceMessage: "Plusieurs visages détectés. Restez seul dans le cadre.",
          frameDigest: digest,
        );
      }

      final Face face = faces.first;
      final Face? contourFace = _pickBestMatchingContourFace(face, contourFaces);
      final double boxWidth = face.boundingBox.width;
      final double boxHeight = face.boundingBox.height;

      if (boxWidth < 110 || boxHeight < 110) {
        return LiveFrameTelemetry(
          hasSingleFace: true,
          isPoseValid: false,
          guidanceMessage: "Approchez votre visage plus près de l'écran.",
          frameDigest: digest,
        );
      }

      final double yaw = face.headEulerAngleY ?? 0.0;
      final double pitch = face.headEulerAngleX ?? 0.0;
      final double roll = face.headEulerAngleZ ?? 0.0;
      final double leftOpen = face.leftEyeOpenProbability ?? 0.8;
      final double rightOpen = face.rightEyeOpenProbability ?? 0.8;
      final double smile = face.smilingProbability ?? 0.0;

      if (yaw.abs() > 9.0) {
        return LiveFrameTelemetry(
          hasSingleFace: true,
          isPoseValid: false,
          leftEyeOpen: leftOpen,
          rightEyeOpen: rightOpen,
          smilingProbability: smile,
          yaw: yaw,
          pitch: pitch,
          roll: roll,
          guidanceMessage: "Regardez bien droit devant vous (tête tournée à ${yaw.abs().toStringAsFixed(0)}°).",
          frameDigest: digest,
        );
      }

      if (pitch.abs() > 9.0) {
        return LiveFrameTelemetry(
          hasSingleFace: true,
          isPoseValid: false,
          leftEyeOpen: leftOpen,
          rightEyeOpen: rightOpen,
          smilingProbability: smile,
          yaw: yaw,
          pitch: pitch,
          roll: roll,
          guidanceMessage: "Gardez le visage horizontal sans baisser ni lever le menton.",
          frameDigest: digest,
        );
      }

      if (roll.abs() > 12.0) {
        return LiveFrameTelemetry(
          hasSingleFace: true,
          isPoseValid: false,
          leftEyeOpen: leftOpen,
          rightEyeOpen: rightOpen,
          smilingProbability: smile,
          yaw: yaw,
          pitch: pitch,
          roll: roll,
          guidanceMessage: "Redressez la tête bien verticale dans le cadre.",
          frameDigest: digest,
        );
      }

      if (requireOpenEyes && (leftOpen < 0.45 || rightOpen < 0.45)) {
        return LiveFrameTelemetry(
          hasSingleFace: true,
          isPoseValid: false,
          leftEyeOpen: leftOpen,
          rightEyeOpen: rightOpen,
          smilingProbability: smile,
          yaw: yaw,
          pitch: pitch,
          roll: roll,
          guidanceMessage: "Gardez les deux yeux bien ouverts face à l'objectif.",
          frameDigest: digest,
        );
      }

      final List<double>? descriptor = extractGeometricVectorV3(
        landmarkFace: face,
        contourFace: contourFace,
      );
      if (descriptor == null) {
        return LiveFrameTelemetry(
          hasSingleFace: true,
          isPoseValid: false,
          leftEyeOpen: leftOpen,
          rightEyeOpen: rightOpen,
          smilingProbability: smile,
          yaw: yaw,
          pitch: pitch,
          roll: roll,
          guidanceMessage: "Contours du visage partiels : améliorez l'éclairage et retirez lunettes/masque.",
          frameDigest: digest,
        );
      }

      final String vecStr = encodeVectorV3(descriptor);
      double? score;
      if (targetVector != null && targetVector.isNotEmpty) {
        score = compareVectors(vecStr, targetVector);
      }

      return LiveFrameTelemetry(
        hasSingleFace: true,
        isPoseValid: true,
        leftEyeOpen: leftOpen,
        rightEyeOpen: rightOpen,
        smilingProbability: smile,
        yaw: yaw,
        pitch: pitch,
        roll: roll,
        matchScoreVsTarget: score,
        biometricVector: vecStr,
        frameDigest: digest,
      );
    } catch (e) {
      return LiveFrameTelemetry(
        hasSingleFace: false,
        isPoseValid: false,
        guidanceMessage: "Erreur d'analyse optique : $e",
      );
    }
  }

  /// Analyse une capture complète et retourne soit la signature `MLK_GEO_V3:`, soit l'erreur.
  Future<FaceVerificationResult> analyzeFaceCapture({
    required String imagePath,
    Uint8List? imageBytes,
    String? targetColleagueVector,
    bool requireTargetMatch = false,
  }) async {
    try {
      final telemetry = await inspectLiveFrame(
        imagePath: imagePath,
        imageBytes: imageBytes,
        targetVector: (requireTargetMatch && targetColleagueVector != null && targetColleagueVector.isNotEmpty)
            ? targetColleagueVector
            : null,
        requireOpenEyes: true,
      );

      if (!telemetry.hasSingleFace || !telemetry.isPoseValid || telemetry.biometricVector == null) {
        return FaceVerificationResult(
          isValidFace: false,
          confidenceScore: 0.0,
          biometricVector: '',
          errorMessage: telemetry.guidanceMessage ?? "Visage invalide ou mal cadré.",
        );
      }

      final String currentVector = telemetry.biometricVector!;
      double similarity = 100.0;

      if (requireTargetMatch && targetColleagueVector != null && targetColleagueVector.isNotEmpty) {
        similarity = compareVectors(currentVector, targetColleagueVector);
        if (similarity < minSimilarityThreshold) {
          return FaceVerificationResult(
            isValidFace: false,
            confidenceScore: similarity,
            biometricVector: currentVector,
            errorMessage:
                "Identité non reconnue (${similarity.toStringAsFixed(1)}% < ${minSimilarityThreshold.toStringAsFixed(0)}%). "
                "Ce visage ne correspond pas à la signature biométrique enregistrée.",
          );
        }
      }

      return FaceVerificationResult(
        isValidFace: true,
        confidenceScore: similarity,
        biometricVector: currentVector,
      );
    } catch (e) {
      return FaceVerificationResult(
        isValidFace: false,
        confidenceScore: 0.0,
        biometricVector: '',
        errorMessage: "Erreur moteur biométrique facial : $e",
      );
    }
  }

  /// Recherche 1:N haute précision dans une liste de candidats.
  FaceMatchCandidate? findBestMatch({
    required String capturedVector,
    required List<Map<String, dynamic>> candidates,
    double minScore = minSimilarityThreshold,
  }) {
    if (capturedVector.isEmpty) return null;
    Map<String, dynamic>? bestEmp;
    double bestScore = -1.0;

    for (final emp in candidates) {
      final vec = emp['face_embedding_vector']?.toString() ?? '';
      if (vec.isEmpty) continue;
      if (capturedVector.startsWith(vectorPrefix) && !vec.startsWith(vectorPrefix)) continue;
      if (capturedVector.startsWith(legacyPrefixV2) && !vec.startsWith(legacyPrefixV2)) continue;
      final s = compareVectors(capturedVector, vec);
      if (s > bestScore) {
        bestScore = s;
        bestEmp = emp;
      }
    }

    if (bestEmp != null && bestScore >= minScore) {
      return FaceMatchCandidate(employee: bestEmp, score: bestScore);
    }
    return null;
  }

  /// Compare deux signatures biométriques (V3 vs V3, ou rétrocompatibilité V2 vs V2).
  double compareVectors(String vectorA, String vectorB) {
    if (vectorA.startsWith(vectorPrefix) && vectorB.startsWith(vectorPrefix)) {
      final a = parseVectorV3(vectorA);
      final b = parseVectorV3(vectorB);
      if (a == null || b == null) return 0.0;
      return computeSimilarityScoreV3(a, b);
    }
    if (vectorA.startsWith(legacyPrefixV2) && vectorB.startsWith(legacyPrefixV2)) {
      final a = parseVectorV2(vectorA);
      final b = parseVectorV2(vectorB);
      if (a == null || b == null) return 0.0;
      return computeSimilarityScoreV2(a, b);
    }
    return 0.0;
  }

  /// Associe le visage issu de la passe contours à celui issu de la passe landmarks via IoU.
  Face? _pickBestMatchingContourFace(Face target, List<Face> contourFaces) {
    if (contourFaces.isEmpty) return null;
    if (contourFaces.length == 1) return contourFaces.first;
    final tCenterX = (target.boundingBox.left + target.boundingBox.right) * 0.5;
    final tCenterY = (target.boundingBox.top + target.boundingBox.bottom) * 0.5;
    Face? best;
    double bestDist = double.infinity;
    for (final c in contourFaces) {
      final cx = (c.boundingBox.left + c.boundingBox.right) * 0.5;
      final cy = (c.boundingBox.top + c.boundingBox.bottom) * 0.5;
      final d = math.pow(cx - tCenterX, 2).toDouble() + math.pow(cy - tCenterY, 2).toDouble();
      if (d < bestDist) {
        bestDist = d;
        best = c;
      }
    }
    return best;
  }

  /// Extrait les 39 descripteurs ostéo-cartilagineux canoniques V3 (invariants échelle & rotation 2D).
  List<double>? extractGeometricVectorV3({
    required Face landmarkFace,
    Face? contourFace,
  }) {
    final leftEyeLm = landmarkFace.landmarks[FaceLandmarkType.leftEye]?.position;
    final rightEyeLm = landmarkFace.landmarks[FaceLandmarkType.rightEye]?.position;
    final noseBaseLm = landmarkFace.landmarks[FaceLandmarkType.noseBase]?.position;
    final leftMouthLm = landmarkFace.landmarks[FaceLandmarkType.leftMouth]?.position;
    final rightMouthLm = landmarkFace.landmarks[FaceLandmarkType.rightMouth]?.position;
    final bottomMouthLm = landmarkFace.landmarks[FaceLandmarkType.bottomMouth]?.position;
    final leftCheekLm = landmarkFace.landmarks[FaceLandmarkType.leftCheek]?.position;
    final rightCheekLm = landmarkFace.landmarks[FaceLandmarkType.rightCheek]?.position;

    if (leftEyeLm == null ||
        rightEyeLm == null ||
        noseBaseLm == null ||
        leftMouthLm == null ||
        rightMouthLm == null ||
        bottomMouthLm == null) {
      return null;
    }

    final cf = contourFace ?? landmarkFace;
    final facePolyRaw = cf.contours[FaceContourType.face]?.points ?? const <math.Point<int>>[];
    final leftEyePolyRaw = cf.contours[FaceContourType.leftEye]?.points ?? const <math.Point<int>>[];
    final rightEyePolyRaw = cf.contours[FaceContourType.rightEye]?.points ?? const <math.Point<int>>[];
    final leftBrowTopRaw = cf.contours[FaceContourType.leftEyebrowTop]?.points ?? const <math.Point<int>>[];
    final leftBrowBotRaw = cf.contours[FaceContourType.leftEyebrowBottom]?.points ?? const <math.Point<int>>[];
    final rightBrowTopRaw = cf.contours[FaceContourType.rightEyebrowTop]?.points ?? const <math.Point<int>>[];
    final rightBrowBotRaw = cf.contours[FaceContourType.rightEyebrowBottom]?.points ?? const <math.Point<int>>[];
    final noseBridgeRaw = cf.contours[FaceContourType.noseBridge]?.points ?? const <math.Point<int>>[];
    final noseBottomRaw = cf.contours[FaceContourType.noseBottom]?.points ?? const <math.Point<int>>[];
    final upperLipTopRaw = cf.contours[FaceContourType.upperLipTop]?.points ?? const <math.Point<int>>[];
    final upperLipBotRaw = cf.contours[FaceContourType.upperLipBottom]?.points ?? const <math.Point<int>>[];
    final lowerLipTopRaw = cf.contours[FaceContourType.lowerLipTop]?.points ?? const <math.Point<int>>[];
    final lowerLipBotRaw = cf.contours[FaceContourType.lowerLipBottom]?.points ?? const <math.Point<int>>[];

    if (facePolyRaw.length < 20 || leftEyePolyRaw.length < 6 || rightEyePolyRaw.length < 6) {
      return null;
    }

    // Centres oculaires sous-pixel issus des contours (sinon repères)
    final lEyeCenter = _centroidInt(leftEyePolyRaw) ?? _toDoublePt(leftEyeLm);
    final rEyeCenter = _centroidInt(rightEyePolyRaw) ?? _toDoublePt(rightEyeLm);

    final double iod = _distD(lEyeCenter, rEyeCenter);
    if (iod < 34.0) return null;

    // Origine O = point médian entre les deux pupilles
    final double ox = (lEyeCenter.x + rEyeCenter.x) * 0.5;
    final double oy = (lEyeCenter.y + rEyeCenter.y) * 0.5;

    // Axe horizontal canonique u : œil droit -> œil gauche
    final double ux = (lEyeCenter.x - rEyeCenter.x) / iod;
    final double uy = (lEyeCenter.y - rEyeCenter.y) / iod;

    // Axe vertical canonique v orthogonal à u, orienté vers le bas du visage (vers bouche)
    double vx = -uy;
    double vy = ux;
    final double testMouthDot = (bottomMouthLm.x - ox) * vx + (bottomMouthLm.y - oy) * vy;
    if (testMouthDot < 0) {
      vx = -vx;
      vy = -vy;
    }

    math.Point<double> toCan(math.Point<int> p) {
      final dx = p.x - ox;
      final dy = p.y - oy;
      return math.Point<double>(
        (dx * ux + dy * uy) / iod,
        (dx * vx + dy * vy) / iod,
      );
    }

    List<math.Point<double>> polyCan(List<math.Point<int>> pts) => pts.map(toCan).toList();

    final facePoly = polyCan(facePolyRaw);
    final leftEyePoly = polyCan(leftEyePolyRaw);
    final rightEyePoly = polyCan(rightEyePolyRaw);
    final leftBrow = polyCan(leftBrowBotRaw.isNotEmpty ? leftBrowBotRaw : leftBrowTopRaw);
    final rightBrow = polyCan(rightBrowBotRaw.isNotEmpty ? rightBrowBotRaw : rightBrowTopRaw);
    final noseBridge = polyCan(noseBridgeRaw);
    final noseBottom = polyCan(noseBottomRaw);
    final upperLipTop = polyCan(upperLipTopRaw);
    final upperLipBot = polyCan(upperLipBotRaw);
    final lowerLipTop = polyCan(lowerLipTopRaw);
    final lowerLipBot = polyCan(lowerLipBotRaw);

    final noseBase = toCan(noseBaseLm);
    final leftMouth = toCan(leftMouthLm);
    final rightMouth = toCan(rightMouthLm);
    final bottomMouth = toCan(bottomMouthLm);
    final leftCheek = leftCheekLm != null ? toCan(leftCheekLm) : const math.Point<double>(0.61, 0.42);
    final rightCheek = rightCheekLm != null ? toCan(rightCheekLm) : const math.Point<double>(-0.61, 0.42);

    // Apex du menton (indépendant des cheveux)
    double chinY = 0.0;
    math.Point<double>? chinPt;
    for (final p in facePoly) {
      if (p.x.abs() <= 0.35 && p.y > chinY) {
        chinY = p.y;
        chinPt = p;
      }
    }
    if (chinY < 0.90 || chinPt == null) return null;

    // Largeurs horizontales exactes de la silhouette osseuse par balayage du polygone contour
    final slice00 = _scanlineHorizontalSpan(facePoly, 0.00);
    final slice25 = _scanlineHorizontalSpan(facePoly, 0.25 * chinY);
    final slice50 = _scanlineHorizontalSpan(facePoly, 0.50 * chinY);
    final slice72 = _scanlineHorizontalSpan(facePoly, 0.72 * chinY);
    final slice88 = _scanlineHorizontalSpan(facePoly, 0.88 * chinY);

    if (slice00 == null || slice25 == null || slice50 == null || slice72 == null || slice88 == null) {
      return null;
    }

    final double w00 = slice00.width;
    final double w25 = slice25.width;
    final double w50 = slice50.width;
    final double w72 = slice72.width;
    final double w88 = slice88.width;

    final double jawToZygoRatio = w72 / math.max(0.5, w25);
    final double chinTaperRatio = w88 / math.max(0.4, w72);
    final double zygoAspect = w25 / math.max(0.8, chinY);
    final double cheekSpan = _distD(leftCheek, rightCheek);
    final double cheekDrop = ((leftCheek.y + rightCheek.y) * 0.5) / chinY;

    // B. Nez (structure cartilagineuse & osseuse)
    final double noseDrop = noseBase.y;
    final double noseRatioChin = noseDrop / chinY;
    final double mouthWidth = _distD(leftMouth, rightMouth);

    double alarWidth;
    if (noseBottom.length >= 2) {
      alarWidth = _spanX(noseBottom);
    } else {
      alarWidth = (w25 * 0.30).clamp(0.40, 0.95);
    }
    final double alarToMouth = alarWidth / math.max(0.30, mouthWidth);
    final double alarAspect = alarWidth / math.max(0.20, noseDrop);
    final double bridgeLength = noseBridge.length >= 2 ? _spanY(noseBridge) : (noseDrop * 0.92);

    final double upperLipTopY = upperLipTop.isNotEmpty
        ? _meanY(upperLipTop)
        : (bottomMouth.y - 0.16);
    final double philtrum = (upperLipTopY - noseBase.y).clamp(0.05, 0.65);
    final double noseApexAngle = _angleBetweenNorm(
      const math.Point<double>(0.5, 0.0),
      noseBase,
      const math.Point<double>(-0.5, 0.0),
    );

    // C. Yeux & Sourcils
    final double wLeftEye = _spanX(leftEyePoly);
    final double wRightEye = _spanX(rightEyePoly);
    final double hLeftEye = _spanY(leftEyePoly);
    final double hRightEye = _spanY(rightEyePoly);
    final double avgEyeWidth = (wLeftEye + wRightEye) * 0.5;
    final double avgEyeHeight = (hLeftEye + hRightEye) * 0.5;

    final double leftMinAbsX = leftEyePoly.map((p) => p.x.abs()).reduce(math.min);
    final double rightMinAbsX = rightEyePoly.map((p) => p.x.abs()).reduce(math.min);
    final double innerCanthusGap = leftMinAbsX + rightMinAbsX;

    final double leftMaxAbsX = leftEyePoly.map((p) => p.x.abs()).reduce(math.max);
    final double rightMaxAbsX = rightEyePoly.map((p) => p.x.abs()).reduce(math.max);
    final double outerCanthusSpan = leftMaxAbsX + rightMaxAbsX;
    final double outerToZygo = outerCanthusSpan / math.max(0.8, w25);

    double browGap = 0.18;
    double browArch = 0.06;
    double browSpan = 0.58;
    double innerBrowGap = 0.42;
    if (leftBrow.length >= 3 && rightBrow.length >= 3) {
      final lMeanY = _meanY(leftBrow);
      final rMeanY = _meanY(rightBrow);
      browGap = ((0.0 - lMeanY) + (0.0 - rMeanY)) * 0.5;

      final lArch = (_endpointsMeanY(leftBrow) - _minY(leftBrow)).abs();
      final rArch = (_endpointsMeanY(rightBrow) - _minY(rightBrow)).abs();
      browArch = (lArch + rArch) * 0.5;

      browSpan = (_spanX(leftBrow) + _spanX(rightBrow)) * 0.5;
      final lInner = leftBrow.map((p) => p.x.abs()).reduce(math.min);
      final rInner = rightBrow.map((p) => p.x.abs()).reduce(math.min);
      innerBrowGap = lInner + rInner;
    }

    final double eyeAsym = (wLeftEye - wRightEye) / math.max(0.20, avgEyeWidth);

    // D. Bouche, lèvres, menton & angles
    final double upperLipBotY = upperLipBot.isNotEmpty ? _meanY(upperLipBot) : (upperLipTopY + 0.09);
    final double lowerLipTopY = lowerLipTop.isNotEmpty ? _meanY(lowerLipTop) : (upperLipBotY + 0.02);
    final double lowerLipBotY = lowerLipBot.isNotEmpty ? _meanY(lowerLipBot) : bottomMouth.y;

    final double mouthMidY = (upperLipBotY + lowerLipTopY) * 0.5;
    final double upperLipThick = (upperLipBotY - upperLipTopY).clamp(0.02, 0.35);
    final double lowerLipThick = (lowerLipBotY - lowerLipTopY).clamp(0.02, 0.40);
    final double mouthToChin = (chinY - bottomMouth.y).clamp(0.08, 0.90);
    final double chinToPhiltrum = mouthToChin / math.max(0.10, philtrum);
    final double mouthToJaw = mouthWidth / math.max(0.50, w72);

    final double cheekTriAngle = _angleBetweenNorm(leftCheek, noseBase, rightCheek);
    final double jawChinAngle = _angleBetweenNorm(
      math.Point<double>(slice72.maxX, 0.72 * chinY),
      chinPt,
      math.Point<double>(slice72.minX, 0.72 * chinY),
    );
    final double eyeMouthOverEyeNose =
        math.sqrt(mouthMidY * mouthMidY) / math.max(0.20, _distD(const math.Point<double>(0.0, 0.0), noseBase));

    return [
      chinY, w00, w25, w50, w72, w88, jawToZygoRatio, chinTaperRatio, zygoAspect, cheekSpan, cheekDrop,
      noseDrop, noseRatioChin, alarWidth, alarToMouth, alarAspect, bridgeLength, philtrum, noseApexAngle,
      avgEyeWidth, avgEyeHeight, innerCanthusGap, outerCanthusSpan, outerToZygo, browGap, browArch, browSpan, innerBrowGap, eyeAsym,
      mouthWidth, mouthMidY, upperLipThick, lowerLipThick, mouthToChin, chinToPhiltrum, mouthToJaw, cheekTriAngle, jawChinAngle, eyeMouthOverEyeNose,
    ];
  }

  String encodeVectorV3(List<double> vec) {
    final rounded = vec.map((v) => double.parse(v.toStringAsFixed(5))).toList();
    return '$vectorPrefix${jsonEncode(rounded)}';
  }

  List<double>? parseVectorV3(String encoded) {
    try {
      if (!encoded.startsWith(vectorPrefix)) return null;
      final raw = encoded.substring(vectorPrefix.length);
      final decoded = jsonDecode(raw);
      if (decoded is List && decoded.length == vectorDimensionV3) {
        return decoded.map((e) => (e as num).toDouble()).toList();
      }
    } catch (_) {}
    return null;
  }

  /// Score mathématique strict Z-normalisé V3 (0..100%).
  ///
  /// 1. Centre chaque coordonnée sur les moyennes anthropométriques (_v3Stats) :
  ///    a_tilde[i] = (a[i] - mu[i]) / sigma[i]
  ///    Ainsi le cosinus mesure la corrélation des traits individuels distinctifs
  ///    (et non plus ~0.99 sur des ratios tous positifs).
  /// 2. Combine distance Z-RMS pondérée + pénalité Chebyshev des plus grands écarts + cosinus centré.
  double computeSimilarityScoreV3(List<double> a, List<double> b) {
    if (a.length != vectorDimensionV3 || b.length != vectorDimensionV3) return 0.0;

    double weightedSqDiffSum = 0.0;
    double weightSum = 0.0;
    double dotCentered = 0.0;
    double normACenteredSq = 0.0;
    double normBCenteredSq = 0.0;
    final List<double> zDiffs = <double>[];

    for (int i = 0; i < vectorDimensionV3; i++) {
      final stat = _v3Stats[i];
      final double mu = stat[0];
      final double sigma = stat[1];
      final double w = stat[2];

      final double za = (a[i] - mu) / sigma;
      final double zb = (b[i] - mu) / sigma;
      final double diff = (za - zb).abs();

      weightedSqDiffSum += w * diff * diff;
      weightSum += w;

      dotCentered += w * za * zb;
      normACenteredSq += w * za * za;
      normBCenteredSq += w * zb * zb;
      zDiffs.add(diff * math.sqrt(w));
    }

    if (weightSum <= 0) return 0.0;
    final double dRms = math.sqrt(weightedSqDiffSum / weightSum);

    // Moyenne des 6 plus fortes divergences pondérées (empêche un autre individu de masquer 4 traits très différents)
    zDiffs.sort((x, y) => y.compareTo(x));
    final double dPeak = zDiffs.take(6).reduce((x, y) => x + y) / 6.0;

    final double normA = math.sqrt(normACenteredSq / weightSum);
    final double normB = math.sqrt(normBCenteredSq / weightSum);
    final double normDenom = math.sqrt(normACenteredSq) * math.sqrt(normBCenteredSq);
    final double cosCentered = normDenom > 1e-6 ? (dotCentered / normDenom).clamp(-1.0, 1.0) : 1.0;

    final double sRms = 100.0 * math.exp(-0.52 * dRms * dRms);
    final double sPeak = 100.0 * math.exp(-0.20 * dPeak * dPeak);
    final double sCos = 100.0 * ((cosCentered + 0.15) / 1.15).clamp(0.0, 1.0);

    // Poids du cosinus modulé uniquement quand l'individu s'écarte suffisamment de la moyenne neutre
    final double minStdNorm = math.min(normA, normB);
    final double cosWeight = 0.30 * (minStdNorm / 1.25).clamp(0.0, 1.0);
    final double remWeight = 1.0 - cosWeight;
    final double rmsWeight = remWeight * 0.65;
    final double peakWeight = remWeight * 0.35;

    return (sRms * rmsWeight + sPeak * peakWeight + sCos * cosWeight).clamp(0.0, 100.0);
  }

  // ==================== RÉTROCOMPATIBILITÉ V2 ====================

  List<double>? parseVectorV2(String encoded) {
    try {
      if (!encoded.startsWith(legacyPrefixV2)) return null;
      final raw = encoded.substring(legacyPrefixV2.length);
      final decoded = jsonDecode(raw);
      if (decoded is List && decoded.length >= 20) {
        return decoded.map((e) => (e as num).toDouble()).toList();
      }
    } catch (_) {}
    return null;
  }

  double computeSimilarityScoreV2(List<double> a, List<double> b) {
    final len = math.min(a.length, b.length);
    if (len < 16) return 0.0;

    double dot = 0, normA = 0, normB = 0;
    double sumAbsRel = 0;
    double maxDiff = 0;

    for (int i = 0; i < len; i++) {
      dot += a[i] * b[i];
      normA += a[i] * a[i];
      normB += b[i] * b[i];

      final denom = math.max(0.05, (a[i].abs() + b[i].abs()) * 0.5);
      final rel = (a[i] - b[i]).abs() / denom;
      sumAbsRel += rel;
      if (rel > maxDiff) maxDiff = rel;
    }

    if (normA == 0 || normB == 0) return 0.0;
    final double cosine = (dot / (math.sqrt(normA) * math.sqrt(normB))).clamp(0.0, 1.0);
    final double l1Score = (1.0 - (sumAbsRel / len)).clamp(0.0, 1.0);
    final double peakGuard = (1.0 - (maxDiff * 0.35)).clamp(0.0, 1.0);

    return ((cosine * 0.35 + l1Score * 0.50 + peakGuard * 0.15) * 100.0).clamp(0.0, 100.0);
  }

  // ==================== HELPERS GÉOMÉTRIQUES ====================

  math.Point<double> _toDoublePt(math.Point<int> p) => math.Point<double>(p.x.toDouble(), p.y.toDouble());

  math.Point<double>? _centroidInt(List<math.Point<int>> pts) {
    if (pts.isEmpty) return null;
    double sx = 0, sy = 0;
    for (final p in pts) {
      sx += p.x;
      sy += p.y;
    }
    return math.Point<double>(sx / pts.length, sy / pts.length);
  }

  double _distD(math.Point<double> a, math.Point<double> b) {
    final dx = a.x - b.x;
    final dy = a.y - b.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  double _angleBetweenNorm(math.Point<double> a, math.Point<double> vertex, math.Point<double> b) {
    final ax = a.x - vertex.x;
    final ay = a.y - vertex.y;
    final bx = b.x - vertex.x;
    final by = b.y - vertex.y;
    final norm = math.sqrt(ax * ax + ay * ay) * math.sqrt(bx * bx + by * by);
    if (norm < 1e-6) return 0.5;
    final cosVal = ((ax * bx + ay * by) / norm).clamp(-1.0, 1.0);
    return math.acos(cosVal) / math.pi;
  }

  double _spanX(List<math.Point<double>> pts) {
    if (pts.isEmpty) return 0.0;
    double minX = pts.first.x, maxX = pts.first.x;
    for (final p in pts) {
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
    }
    return (maxX - minX).abs();
  }

  double _spanY(List<math.Point<double>> pts) {
    if (pts.isEmpty) return 0.0;
    double minY = pts.first.y, maxY = pts.first.y;
    for (final p in pts) {
      if (p.y < minY) minY = p.y;
      if (p.y > maxY) maxY = p.y;
    }
    return (maxY - minY).abs();
  }

  double _meanY(List<math.Point<double>> pts) {
    if (pts.isEmpty) return 0.0;
    double sy = 0;
    for (final p in pts) {
      sy += p.y;
    }
    return sy / pts.length;
  }

  double _minY(List<math.Point<double>> pts) {
    if (pts.isEmpty) return 0.0;
    double m = pts.first.y;
    for (final p in pts) {
      if (p.y < m) m = p.y;
    }
    return m;
  }

  double _endpointsMeanY(List<math.Point<double>> pts) {
    if (pts.isEmpty) return 0.0;
    return (pts.first.y + pts.last.y) * 0.5;
  }

  _HorizontalSpan? _scanlineHorizontalSpan(List<math.Point<double>> closedPoly, double targetY) {
    if (closedPoly.length < 3) return null;
    double minX = double.infinity;
    double maxX = -double.infinity;
    int hits = 0;

    for (int i = 0; i < closedPoly.length; i++) {
      final a = closedPoly[i];
      final b = closedPoly[(i + 1) % closedPoly.length];
      final bool crosses = (a.y <= targetY && b.y > targetY) || (b.y <= targetY && a.y > targetY);
      if (crosses) {
        final t = (targetY - a.y) / (b.y - a.y);
        final x = a.x + t * (b.x - a.x);
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        hits++;
      }
    }
    if (hits < 2 || maxX <= minX) return null;
    return _HorizontalSpan(minX: minX, maxX: maxX);
  }
}

class _HorizontalSpan {
  final double minX;
  final double maxX;
  const _HorizontalSpan({required this.minX, required this.maxX});
  double get width => maxX - minX;
}
