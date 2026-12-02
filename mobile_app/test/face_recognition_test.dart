import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:pointage_mobile/services/face_recognition_service.dart';

void main() {
  final service = FaceRecognitionService();

  // Visage A : mâchoire plutôt carrée, nez fin, yeux moyens
  final List<double> personA = [
    1.52, 2.08, 2.06, 1.92, 1.62, 1.12, 0.786, 0.691, 1.355, 1.24, 0.27,
    0.57, 0.375, 0.54, 0.67, 0.947, 0.52, 0.25, 0.455,
    0.44, 0.13, 0.53, 1.41, 0.684, 0.17, 0.055, 0.59, 0.40, 0.01,
    0.81, 0.96, 0.095, 0.125, 0.41, 1.64, 0.50, 0.61, 0.66, 1.68,
  ];

  // Même personne A lors d'un pointage réel (légère gigue caméra/lumière ~2-4% sur quelques traits)
  final List<double> personAJittered = [
    1.54, 2.06, 2.09, 1.90, 1.60, 1.10, 0.766, 0.688, 1.357, 1.26, 0.28,
    0.58, 0.377, 0.55, 0.66, 0.948, 0.53, 0.26, 0.450,
    0.43, 0.11, 0.54, 1.43, 0.684, 0.18, 0.058, 0.58, 0.41, -0.01,
    0.83, 0.98, 0.098, 0.128, 0.40, 1.54, 0.52, 0.60, 0.65, 1.69,
  ];

  // Personne B : visage plus ovale/fin, nez plus large, philtrum court, menton pointu
  final List<double> personB = [
    1.41, 1.94, 1.90, 1.66, 1.28, 0.84, 0.674, 0.656, 1.348, 1.12, 0.31,
    0.63, 0.447, 0.72, 0.85, 1.143, 0.60, 0.21, 0.430,
    0.40, 0.14, 0.61, 1.41, 0.742, 0.23, 0.085, 0.54, 0.49, 0.02,
    0.85, 0.99, 0.135, 0.165, 0.29, 1.38, 0.66, 0.57, 0.58, 1.57,
  ];

  // Personne C : "faux ami / sosie partiel" partageant plusieurs traits mais différent sur nez/menton/arcade
  final List<double> personLookalike = [
    1.49, 2.06, 2.02, 1.85, 1.46, 0.94, 0.723, 0.644, 1.356, 1.22, 0.28,
    0.64, 0.430, 0.67, 0.81, 1.047, 0.59, 0.33, 0.410,
    0.44, 0.13, 0.58, 1.46, 0.723, 0.14, 0.035, 0.58, 0.45, 0.01,
    0.83, 1.05, 0.120, 0.145, 0.31, 0.94, 0.57, 0.61, 0.59, 1.64,
  ];

  test('MLK_GEO_V3 exact self-match equals 100%', () {
    final vec = service.encodeVectorV3(personA);
    final score = service.compareVectors(vec, vec);
    expect(score, closeTo(100.0, 0.01));
  });

  test('MLK_GEO_V3 jittered same-person match passes strictly >= 86%', () {
    final vecA = service.encodeVectorV3(personA);
    final vecJitter = service.encodeVectorV3(personAJittered);
    final score = service.compareVectors(vecA, vecJitter);
    // ignore: avoid_print
    print('Same person jittered score: ${score.toStringAsFixed(2)}%');
    expect(score, greaterThanOrEqualTo(FaceRecognitionService.minSimilarityThreshold));
  });

  test('MLK_GEO_V3 distinct person is strongly rejected below 86%', () {
    final vecA = service.encodeVectorV3(personA);
    final vecB = service.encodeVectorV3(personB);
    final score = service.compareVectors(vecA, vecB);
    // ignore: avoid_print
    print('Distinct person score: ${score.toStringAsFixed(2)}%');
    expect(score, lessThan(65.0));
  });

  test('MLK_GEO_V3 lookalike person is still rejected cleanly below 86%', () {
    final vecA = service.encodeVectorV3(personA);
    final vecLookalike = service.encodeVectorV3(personLookalike);
    final score = service.compareVectors(vecA, vecLookalike);
    // ignore: avoid_print
    print('Lookalike person score: ${score.toStringAsFixed(2)}%');
    expect(score, lessThan(FaceRecognitionService.minSimilarityThreshold));
  });

  test('MLK_GEO_V3 rejects cross-version V2 comparison', () {
    final vecV3 = service.encodeVectorV3(personA);
    final vecV2 = 'MLK_GEO_V2:[${List.filled(22, 0.8).join(',')}]';
    expect(service.compareVectors(vecV3, vecV2), equals(0.0));
  });

  test('V3 vs symmetric near-mean average profile still matches self robustly', () {
    // Baseline moyen exact
    final meanPerson = [
      1.48, 2.05, 2.02, 1.84, 1.50, 1.02, 0.74, 0.68, 1.36, 1.22, 0.28,
      0.58, 0.39, 0.62, 0.75, 1.07, 0.54, 0.27, 0.46,
      0.43, 0.13, 0.55, 1.43, 0.71, 0.18, 0.06, 0.58, 0.42, 0.00,
      0.82, 0.99, 0.10, 0.13, 0.37, 1.40, 0.55, 0.62, 0.63, 1.70,
    ];
    final meanJittered = List<double>.from(meanPerson);
    meanJittered[0] += 0.02;
    meanJittered[2] -= 0.02;
    meanJittered[13] += 0.015;
    meanJittered[30] += 0.015;
    final s = service.computeSimilarityScoreV3(meanPerson, meanJittered);
    // ignore: avoid_print
    print('Mean-profile jittered self-score: ${s.toStringAsFixed(2)}%');
    expect(s, greaterThanOrEqualTo(92.0));
    // Vérifie que la formule mathématique n'explose jamais (NaN/Infinity)
    expect(s.isFinite, isTrue);
    expect(math.max(0.0, s), lessThanOrEqualTo(100.0));
  });

  test('Stress test: noisy same-person outdoor lighting stays >= 86% vs close colleague < 86%', () {
    // Gigue réaliste un peu plus marquée (~3-4% sur contours & pose à 7°)
    final noisySame = List<double>.from(personA);
    for (int i = 0; i < noisySame.length; i++) {
      noisySame[i] += (i.isEven ? 0.025 : -0.022) * (noisySame[i].abs().clamp(0.15, 2.0));
    }
    final noisyScore = service.computeSimilarityScoreV3(personA, noisySame);

    // Imposteur proche ne différant fortement que sur 6 traits osseux/nasaux clés
    final closeImpostor = List<double>.from(personA);
    closeImpostor[4] = 1.32;  // mâchoire plus étroite
    closeImpostor[6] = 0.64;  // ratio bigonial/zygo différent
    closeImpostor[13] = 0.74; // nez nettement plus large
    closeImpostor[17] = 0.19; // philtrum court
    closeImpostor[21] = 0.65; // yeux plus écartés
    closeImpostor[33] = 0.28; // menton plus court
    final impostorScore = service.computeSimilarityScoreV3(personA, closeImpostor);

    // ignore: avoid_print
    print('Noisy same-person score: ${noisyScore.toStringAsFixed(2)}% | Close 6-trait impostor: ${impostorScore.toStringAsFixed(2)}%');
    expect(noisyScore, greaterThanOrEqualTo(FaceRecognitionService.minSimilarityThreshold));
    expect(impostorScore, lessThan(FaceRecognitionService.minSimilarityThreshold));
  });
}
