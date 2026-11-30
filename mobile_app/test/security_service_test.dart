import 'package:flutter_test/flutter_test.dart';
import 'package:pointage_mobile/models/employee_session.dart';
import 'package:pointage_mobile/services/face_recognition_service.dart';
import 'package:pointage_mobile/services/security_service.dart';

void main() {
  final DateTime baseUtc = DateTime.utc(2026, 11, 29, 12, 0, 0);

  group('SecurityService.validateNativeTelemetry (Bouclier Anti-Fraude Multi-Couches)', () {
    test('Accepts clean physical GNSS telemetry even when USB developer options are ON', () {
      final flags = SecurityService.validateNativeTelemetry(
        latitude: 11.2470,
        longitude: -4.2918,
        accuracy: 7.5,
        positionIsMocked: false,
        timestampUtc: baseUtc.subtract(const Duration(seconds: 4)),
        nowUtcOverride: baseUtc,
        native: {
          'anyProviderIsMock': false,
          'gpsIsMock': false,
          'netIsMock': false,
          'activeMockApps': <String>[],
          'installedMockApps': <String>[],
          'isRootedOrHooked': false,
          'isClonedApp': false,
          'isEmulator': false,
          'developerOptionsEnabled': true,
          'gpsNetworkDistanceMeters': 180.0,
          'gpsAccuracy': 7.5,
          'netAccuracy': 120.0,
          'netAgeMs': 5000,
          'gnssSatellitesUsedInFix': 9,
        },
      );

      expect(flags, contains('GNSS_9SAT'));
      expect(flags, contains('NATIVE_AUDIT_OK'));
    });

    test('Couche 1: Blocks native raw mock provider even when Fused positionIsMocked is false', () {
      expect(
        () => SecurityService.validateNativeTelemetry(
          latitude: 11.2470,
          longitude: -4.2918,
          accuracy: 3.0,
          positionIsMocked: false,
          timestampUtc: baseUtc,
          nowUtcOverride: baseUtc,
          native: {
            'anyProviderIsMock': true,
            'gpsIsMock': true,
            'mockProviderSources': ['raw_gps'],
          },
        ),
        throwsA(
          isA<SecurityViolationException>().having((e) => e.reasonCode, 'reasonCode', 'MOCK_GPS_DETECTED'),
        ),
      );
    });

    test('Couche 2: Blocks installed Fake GPS / ACCESS_MOCK_LOCATION app', () {
      expect(
        () => SecurityService.validateNativeTelemetry(
          latitude: 11.2470,
          longitude: -4.2918,
          accuracy: 5.0,
          positionIsMocked: false,
          timestampUtc: baseUtc,
          nowUtcOverride: baseUtc,
          native: {
            'installedMockApps': ['Fake GPS Location (com.lexa.fakegps)'],
          },
        ),
        throwsA(
          isA<SecurityViolationException>()
              .having((e) => e.reasonCode, 'reasonCode', 'FAKE_GPS_APP_INSTALLED')
              .having((e) => e.message, 'message', contains('com.lexa.fakegps')),
        ),
      );
    });

    test('Couche 3: Blocks rooted / hooked (Magisk, LSPosed, Frida) and emulated environments', () {
      expect(
        () => SecurityService.validateNativeTelemetry(
          latitude: 11.2470,
          longitude: -4.2918,
          accuracy: 5.0,
          positionIsMocked: false,
          timestampUtc: baseUtc,
          nowUtcOverride: baseUtc,
          native: {
            'isRootedOrHooked': true,
            'rootReasons': ['magisk_mount', 'frida_maps'],
          },
        ),
        throwsA(
          isA<SecurityViolationException>().having((e) => e.reasonCode, 'reasonCode', 'ROOT_HOOK_DETECTED'),
        ),
      );

      expect(
        () => SecurityService.validateNativeTelemetry(
          latitude: 11.2470,
          longitude: -4.2918,
          accuracy: 5.0,
          positionIsMocked: false,
          timestampUtc: baseUtc,
          nowUtcOverride: baseUtc,
          native: {
            'isEmulator': true,
            'emulatorReason': 'goldfish_ranchu',
          },
        ),
        throwsA(
          isA<SecurityViolationException>().having((e) => e.reasonCode, 'reasonCode', 'EMULATOR_DETECTED'),
        ),
      );
    });

    test('Couche 4: Detects GPS vs Cell/Wi-Fi divergence > 2.5km only when network sample is valid and fresh', () {
      expect(
        () => SecurityService.validateNativeTelemetry(
          latitude: 11.2470,
          longitude: -4.2918,
          accuracy: 5.0,
          positionIsMocked: false,
          timestampUtc: baseUtc,
          nowUtcOverride: baseUtc,
          native: {
            'gpsNetworkDistanceMeters': 5400.0,
            'gpsAccuracy': 8.0,
            'netAccuracy': 450.0,
            'netAgeMs': 15000,
          },
        ),
        throwsA(
          isA<SecurityViolationException>().having((e) => e.reasonCode, 'reasonCode', 'GPS_NETWORK_DIVERGENCE'),
        ),
      );

      // Should NOT false-trigger when cellular network fix is stale (>10min)
      expect(
        () => SecurityService.validateNativeTelemetry(
          latitude: 11.2470,
          longitude: -4.2918,
          accuracy: 8.0,
          positionIsMocked: false,
          timestampUtc: baseUtc,
          nowUtcOverride: baseUtc,
          native: {
            'gpsNetworkDistanceMeters': 5400.0,
            'gpsAccuracy': 8.0,
            'netAccuracy': 450.0,
            'netAgeMs': 900000,
          },
        ),
        returnsNormally,
      );
    });

    test('Couche 5: Detects frozen synthetic coordinates when no GNSS satellites exist', () {
      expect(
        SecurityService.isSyntheticGnssFrozen(
          firstLat: 11.247000,
          firstLon: -4.291800,
          secondLat: 11.247000,
          secondLon: -4.291800,
          developerOptionsEnabled: false,
          accuracy: 1.5,
        ),
        isTrue,
      );

      expect(
        SecurityService.isSyntheticGnssFrozen(
          firstLat: 11.247000,
          firstLon: -4.291800,
          secondLat: 11.247015,
          secondLon: -4.291812,
          developerOptionsEnabled: true,
          accuracy: 1.5,
        ),
        isFalse,
      );
    });

    test('Couche 6: Blocks impossible teleportation jump (>1km at >55 m/s)', () {
      expect(
        () => SecurityService.validateNativeTelemetry(
          latitude: 11.3000,
          longitude: -4.2918,
          accuracy: 6.0,
          positionIsMocked: false,
          timestampUtc: baseUtc,
          nowUtcOverride: baseUtc,
          lastLat: 11.2470,
          lastLon: -4.2918,
          lastCapturedAtUtc: baseUtc.subtract(const Duration(seconds: 15)),
          native: const {},
        ),
        throwsA(
          isA<SecurityViolationException>().having((e) => e.reasonCode, 'reasonCode', 'TELEPORT_SPEED_ANOMALY'),
        ),
      );
    });
  });

  group('Wi-Fi BSSID Normalization & Authorization', () {
    test('Normalizes dashes/case and checks whitelist accurately', () {
      expect(SecurityService.normalizeWifiBssid('6a-9e-29-2b-43-08'), '6A:9E:29:2B:43:08');
      expect(
        SecurityService.isWifiBssidAuthorized('6a-9e-29-2b-43-08', ['6A:9E:29:2B:43:08']),
        isTrue,
      );
      expect(
        SecurityService.isWifiBssidAuthorized('aa:bb:cc:dd:ee:ff', ['6A:9E:29:2B:43:08']),
        isFalse,
      );
      expect(
        SecurityService.isWifiBssidAuthorized(null, ['6A:9E:29:2B:43:08']),
        isFalse,
      );
      expect(SecurityService.isWifiBssidAuthorized(null, []), isTrue);
    });
  });

  group('Realtime Fraud Auto-Reporting & Signature Deduplication', () {
    test('Triggers immediate re-report when employee switches to a different Fake GPS app', () {
      final t0 = DateTime.utc(2026, 11, 29, 14, 0, 0);
      final app1 = SecurityViolationException(
        reasonCode: 'FAKE_GPS_APP_INSTALLED',
        message: 'Fake GPS 1',
        details: {'spoofer_packages': ['Fake GPS (com.lexa.fakegps)']},
      );
      final app2 = SecurityViolationException(
        reasonCode: 'FAKE_GPS_APP_INSTALLED',
        message: 'Fake GPS 2',
        details: {'spoofer_packages': ['Lockito (fr.dvilleneuve.lockito)']},
      );

      expect(
        shouldAutoReportViolation(
          lastReportedSignature: null,
          lastReportedAtUtc: null,
          currentSignature: app1.signature,
          nowUtc: t0,
        ),
        isTrue,
      );

      // Same Fake GPS 12s later -> throttled
      expect(
        shouldAutoReportViolation(
          lastReportedSignature: app1.signature,
          lastReportedAtUtc: t0,
          currentSignature: app1.signature,
          nowUtc: t0.add(const Duration(seconds: 12)),
        ),
        isFalse,
      );

      // Switched to a DIFFERENT Fake GPS app 12s later -> reported immediately
      expect(
        shouldAutoReportViolation(
          lastReportedSignature: app1.signature,
          lastReportedAtUtc: t0,
          currentSignature: app2.signature,
          nowUtc: t0.add(const Duration(seconds: 12)),
        ),
        isTrue,
      );

      // Same violation persisting past cooldown -> re-reported to escalate score
      expect(
        shouldAutoReportViolation(
          lastReportedSignature: app1.signature,
          lastReportedAtUtc: t0,
          currentSignature: app1.signature,
          nowUtc: t0.add(const Duration(seconds: 95)),
        ),
        isTrue,
      );
    });
  });

  group('30-Minute Early Check-In Lock (morning_start - 30 min)', () {
    test('Blocks before 06:30 and unlocks cleanly at 06:30 for a 07:00 shift', () {
      const int start0700 = 7 * 60; // 07:00
      const int end1700 = 17 * 60; // 17:00
      expect(EmployeeSession.earliestCheckInMinutes(start0700), 6 * 60 + 30);

      // Too early: 05:30 & 06:29 & previous night 22:25
      expect(EmployeeSession.isEarlyCheckInLocked(currentMinutes: 5 * 60 + 30, startMinutes: start0700, endMinutes: end1700), isTrue);
      expect(EmployeeSession.isEarlyCheckInLocked(currentMinutes: 6 * 60 + 29, startMinutes: start0700, endMinutes: end1700), isTrue);
      expect(EmployeeSession.isEarlyCheckInLocked(currentMinutes: 22 * 60 + 25, startMinutes: start0700, endMinutes: end1700), isTrue);

      // Open: 06:30 & 07:00 & 07:45 (late)
      expect(EmployeeSession.isEarlyCheckInLocked(currentMinutes: 6 * 60 + 30, startMinutes: start0700, endMinutes: end1700), isFalse);
      expect(EmployeeSession.isEarlyCheckInLocked(currentMinutes: 7 * 60, startMinutes: start0700, endMinutes: end1700), isFalse);
      expect(EmployeeSession.isEarlyCheckInLocked(currentMinutes: 7 * 60 + 45, startMinutes: start0700, endMinutes: end1700), isFalse);
    });

    test('Handles midnight wrap cleanly for 00:15 shift (opens at 23:45)', () {
      const int start0015 = 15;
      const int end0600 = 6 * 60;
      expect(EmployeeSession.earliestCheckInMinutes(start0015), 23 * 60 + 45);
      expect(EmployeeSession.isEarlyCheckInLocked(currentMinutes: 23 * 60 + 30, startMinutes: start0015, endMinutes: end0600), isTrue);
      expect(EmployeeSession.isEarlyCheckInLocked(currentMinutes: 23 * 60 + 45, startMinutes: start0015, endMinutes: end0600), isFalse);
      expect(EmployeeSession.isEarlyCheckInLocked(currentMinutes: 20, startMinutes: start0015, endMinutes: end0600), isFalse);
    });
  });

  group('FaceRecognitionService MLK_GEO_V2 (Strict >= 90% & 1:N Identification)', () {
    test('Rejects legacy MLK_GEO_V1 profiles and enforces 90% threshold on MLK_GEO_V2', () {
      final faceSvc = FaceRecognitionService();
      expect(FaceRecognitionService.vectorPrefix, 'MLK_GEO_V2:');
      expect(FaceRecognitionService.minSimilarityThreshold, 90.0);

      final v1Legacy = 'MLK_GEO_V1:${List.filled(16, '0.8000').join(',')}';
      expect(faceSvc.parseVectorV2(v1Legacy), isNull);

      final baseVals = List<double>.generate(22, (i) => 0.70 + (i % 5) * 0.12);
      final vecA = 'MLK_GEO_V2:${baseVals.map((v) => v.toStringAsFixed(4)).join(',')}';
      final vecNearSame = 'MLK_GEO_V2:${baseVals.map((v) => (v * 1.02).toStringAsFixed(4)).join(',')}';
      final vecDifferent = 'MLK_GEO_V2:${baseVals.asMap().entries.map((e) => (e.key.isEven ? e.value * 0.55 : e.value * 1.65).toStringAsFixed(4)).join(',')}';

      expect(faceSvc.compareVectors(vecA, v1Legacy), 0.0);
      expect(faceSvc.compareVectors(vecA, vecNearSame), greaterThanOrEqualTo(90.0));
      expect(faceSvc.compareVectors(vecA, vecDifferent), lessThan(90.0));

      final match = faceSvc.findBestMatch(
        capturedVector: vecNearSame,
        candidates: [
          {'id': 'emp-1', 'full_name': 'Alice Traore', 'face_embedding_vector': v1Legacy},
          {'id': 'emp-2', 'full_name': 'Benoit Kone', 'face_embedding_vector': vecDifferent},
          {'id': 'emp-3', 'full_name': 'Chantal Ouedraogo', 'face_embedding_vector': vecA},
        ],
      );
      expect(match, isNotNull);
      expect(match!.employee['id'], 'emp-3');
      expect(match.score, greaterThanOrEqualTo(90.0));
    });
  });
}
