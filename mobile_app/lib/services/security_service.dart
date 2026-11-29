import 'dart:io' show Platform;
import 'dart:math' show max;
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:flutter/services.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:geolocator/geolocator.dart';
import 'package:local_auth/local_auth.dart';
import 'package:network_info_plus/network_info_plus.dart';

class DeviceMetadata {
  final String deviceId;
  final String model;

  DeviceMetadata({required this.deviceId, required this.model});
}

class SecurityViolationException implements Exception {
  final String reasonCode;
  final String message;
  final Map<String, dynamic> details;

  SecurityViolationException({
    required this.reasonCode,
    required this.message,
    this.details = const {},
  });

  @override
  String toString() => message;

  /// Empreinte canonique d'une anomalie (code + paquets/indices détectés)
  /// permettant de signaler chaque nouvel outil ou changement de méthode de fraude.
  String get signature {
    final rawPkgs = details['spoofer_packages'] ??
        details['active_mock_apps'] ??
        details['installed_mock_apps'] ??
        details['reasons'] ??
        details['native_sources'];
    if (rawPkgs is List && rawPkgs.isNotEmpty) {
      final sorted = rawPkgs.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList()..sort();
      return '$reasonCode|${sorted.join(",")}';
    }
    if (details['emulator'] != null) {
      return '$reasonCode|${details['emulator']}';
    }
    return reasonCode;
  }
}

bool shouldAutoReportViolation({
  required String? lastReportedSignature,
  required DateTime? lastReportedAtUtc,
  required String currentSignature,
  required DateTime nowUtc,
  Duration cooldown = const Duration(seconds: 90),
}) {
  if (lastReportedSignature == null || lastReportedAtUtc == null) return true;
  if (lastReportedSignature != currentSignature) return true;
  return nowUtc.difference(lastReportedAtUtc) >= cooldown;
}

class VerifiedLocationResult {
  final Position position;
  final Map<String, dynamic> telemetry;
  final List<String> verifiedFlags;

  VerifiedLocationResult({
    required this.position,
    required this.telemetry,
    required this.verifiedFlags,
  });
}

class _GeoSample {
  final double lat;
  final double lon;
  final DateTime capturedAtUtc;

  _GeoSample(this.lat, this.lon, this.capturedAtUtc);
}

class SecurityService {
  static final SecurityService _instance = SecurityService._internal();
  factory SecurityService() => _instance;
  SecurityService._internal();

  static const MethodChannel _antiFraudChannel = MethodChannel('com.barouba.watillo/anti_fraud');

  final LocalAuthentication _localAuth = LocalAuthentication();
  final DeviceInfoPlugin _deviceInfo = DeviceInfoPlugin();
  final NetworkInfo _networkInfo = NetworkInfo();

  final List<_GeoSample> _recentTrustedSamples = [];

  Future<void> startAntiFraudMonitoring() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _antiFraudChannel.invokeMethod('startGnssMonitor');
    } catch (e) {
      debugPrint('startAntiFraudMonitoring warning: $e');
    }
  }

  Future<void> stopAntiFraudMonitoring() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _antiFraudChannel.invokeMethod('stopGnssMonitor');
    } catch (_) {}
  }

  Future<Map<String, dynamic>> _inspectNativeAndroid({required bool sampleFreshLocations}) async {
    if (kIsWeb || !Platform.isAndroid) return const {};
    try {
      final raw = await _antiFraudChannel
          .invokeMethod<dynamic>('inspectLocationAndIntegrity', {
            'sampleFreshLocations': sampleFreshLocations,
          })
          .timeout(const Duration(seconds: 6));
      if (raw is Map) {
        return Map<String, dynamic>.from(raw);
      }
    } catch (e) {
      debugPrint('inspectNativeAndroid warning: $e');
    }
    return const {};
  }

  static List<String> _asStringListStatic(dynamic raw) {
    if (raw is List) {
      return raw.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList();
    }
    return const [];
  }

  /// Normalise une adresse MAC Wi-Fi (XX:XX:XX:XX:XX:XX en majuscules).
  static String normalizeWifiBssid(String bssid) =>
      bssid.trim().replaceAll('-', ':').toUpperCase();

  /// Vérifie si le BSSID capté appartient à la liste blanche du site.
  static bool isWifiBssidAuthorized(String? detectedBssid, List<String> allowedBssids) {
    if (allowedBssids.isEmpty) return true;
    final current = normalizeWifiBssid(detectedBssid ?? '');
    if (current.isEmpty) return false;
    return allowedBssids.map(normalizeWifiBssid).contains(current);
  }

  /// Détecte un signal synthétique figé lorsque 0 satellite GNSS physique est reçu.
  static bool isSyntheticGnssFrozen({
    required double firstLat,
    required double firstLon,
    required double secondLat,
    required double secondLon,
    required bool developerOptionsEnabled,
    required double accuracy,
  }) {
    final bool frozenIdentical =
        (firstLat - secondLat).abs() < 1e-7 && (firstLon - secondLon).abs() < 1e-7;
    return frozenIdentical && (developerOptionsEnabled || accuracy <= 6.0);
  }

  /// Évaluation déterministe des couches d'intégrité natives et contrôles croisés (Couches 1, 2, 3, 4 et 6).
  static List<String> validateNativeTelemetry({
    required double latitude,
    required double longitude,
    required double accuracy,
    required bool positionIsMocked,
    required DateTime timestampUtc,
    required Map<String, dynamic> native,
    bool hardBlock = true,
    bool deepScan = true,
    DateTime? nowUtcOverride,
    double? lastLat,
    double? lastLon,
    DateTime? lastCapturedAtUtc,
  }) {
    final List<String> flags = [];
    if (!hardBlock) {
      return flags;
    }

    // Couche 1 : Flag Mock sur Geolocator OU tout provider matériel/OS natif
    final bool nativeMock = native['anyProviderIsMock'] == true ||
        native['gpsIsMock'] == true ||
        native['netIsMock'] == true;
    if (positionIsMocked || nativeMock) {
      throw SecurityViolationException(
        reasonCode: 'MOCK_GPS_DETECTED',
        message:
            "Position GPS simulée (Fake GPS / Mock Location) détectée. Désactivez la localisation fictive pour pointer.",
        details: {
          'geolocator_mock': positionIsMocked,
          'native_sources': _asStringListStatic(native['mockProviderSources']),
          'accuracy': accuracy,
        },
      );
    }

    // Couche 2 : Applications Fake GPS / ACCESS_MOCK_LOCATION installées ou actives
    final activeMockApps = _asStringListStatic(native['activeMockApps']);
    final installedMockApps = _asStringListStatic(native['installedMockApps']);
    if (activeMockApps.isNotEmpty || installedMockApps.isNotEmpty) {
      final offenders = activeMockApps.isNotEmpty ? activeMockApps : installedMockApps;
      throw SecurityViolationException(
        reasonCode: 'FAKE_GPS_APP_INSTALLED',
        message:
            "Application de falsification GPS détectée : ${offenders.first}. Désinstallez toute application Fake GPS pour pouvoir pointer.",
        details: {
          'active_mock_apps': activeMockApps,
          'installed_mock_apps': installedMockApps,
          'spoofer_packages': offenders,
          'dev_opts': native['developerOptionsEnabled'] == true,
        },
      );
    }

    // Couche 3 : Root / Magisk / KernelSU / LSPosed / Xposed / Frida / App Cloner / Émulateur
    if (native['isRootedOrHooked'] == true || native['isClonedApp'] == true) {
      final reasons = _asStringListStatic(native['rootReasons']);
      final String detailHint = reasons.isNotEmpty
          ? " (Indices : ${reasons.take(3).join(', ')})"
          : (native['isClonedApp'] == true ? " (Exécution en environnement cloné)" : "");
      throw SecurityViolationException(
        reasonCode: 'ROOT_HOOK_DETECTED',
        message:
            "Manipulation système détectée (root, Magisk/LSPosed/Frida ou application clonée)$detailHint. Le pointage sécurisé est bloqué sur cet appareil.",
        details: {
          'reasons': reasons,
          'cloned': native['isClonedApp'] == true,
        },
      );
    }

    if (native['isEmulator'] == true) {
      throw SecurityViolationException(
        reasonCode: 'EMULATOR_DETECTED',
        message:
            "Émulateur Android détecté (${native['emulatorReason'] ?? 'appareil virtuel'}). Pointez uniquement depuis votre smartphone physique.",
        details: {'emulator': native['emulatorReason']},
      );
    }

    // Couche 4 : Divergence anormale entre puce GPS et localisation réseau cellulaire/Wi-Fi
    final double? gpsNetDist = (native['gpsNetworkDistanceMeters'] as num?)?.toDouble();
    final double gpsAcc = (native['gpsAccuracy'] as num?)?.toDouble() ?? accuracy;
    final int? netAgeMs = (native['netAgeMs'] as num?)?.toInt();
    final double? netAcc = (native['netAccuracy'] as num?)?.toDouble();
    if (gpsNetDist != null &&
        gpsAcc <= 40.0 &&
        (netAgeMs == null || netAgeMs <= 600000) &&
        (netAcc == null || netAcc <= 2500.0) &&
        gpsNetDist > 2500.0) {
      final km = (gpsNetDist / 1000.0).toStringAsFixed(1);
      throw SecurityViolationException(
        reasonCode: 'GPS_NETWORK_DIVERGENCE',
        message:
            "Incohérence géographique majeure ($km km d'écart entre le GPS et les antennes réseau). Soupçon de spoofing GPS.",
        details: {
          'gps_net_distance_m': gpsNetDist.round(),
          'gps_accuracy': gpsAcc,
          'net_accuracy': netAcc,
        },
      );
    }

    // Couche 6 : Fraîcheur de l'horodatage & Garde anti-téléportation (vitesse impossible)
    final DateTime nowUtc = nowUtcOverride ?? DateTime.now().toUtc();
    final int tsSkewSec = nowUtc.difference(timestampUtc.toUtc()).inSeconds;
    if (deepScan && (tsSkewSec > 180 || tsSkewSec < -120)) {
      throw SecurityViolationException(
        reasonCode: 'GNSS_SPOOF_ANOMALY',
        message:
            "Horodatage GPS incohérent (${tsSkewSec}s). Activez la date/heure automatique réseau et réessayez.",
        details: {'ts_skew_sec': tsSkewSec},
      );
    }

    if (lastLat != null && lastLon != null && lastCapturedAtUtc != null) {
      final int dtSec = nowUtc.difference(lastCapturedAtUtc).inSeconds;
      if (dtSec > 0 && dtSec <= 120) {
        final double jumpMeters = Geolocator.distanceBetween(
          lastLat,
          lastLon,
          latitude,
          longitude,
        );
        final double speedMs = jumpMeters / max(1, dtSec);
        if (jumpMeters > 1000.0 && speedMs > 55.0) {
          throw SecurityViolationException(
            reasonCode: 'TELEPORT_SPEED_ANOMALY',
            message:
                "Téléportation GPS impossible détectée (${jumpMeters.round()} m en ${dtSec}s). Pointage bloqué et signalé.",
            details: {
              'jump_meters': jumpMeters.round(),
              'dt_sec': dtSec,
              'speed_kmh': (speedMs * 3.6).round(),
            },
          );
        }
      }
    }

    final int gnssUsed = (native['gnssSatellitesUsedInFix'] as num?)?.toInt() ?? 0;
    if (gnssUsed > 0) flags.add('GNSS_${gnssUsed}SAT');
    if (native.isNotEmpty) flags.add('NATIVE_AUDIT_OK');
    return flags;
  }

  /// Récupération et validation multi-couches GPS + Intégrité OS Android :
  /// 1. Geolocator Fused + Providers natifs bruts (GPS / NETWORK / FUSED / PASSIVE)
  /// 2. Scan des applications Fake GPS / ACCESS_MOCK_LOCATION / Hide-Mock installées
  /// 3. Détection Root / Magisk / KernelSU / LSPosed / Xposed / Frida / Cloneur / Émulateur
  /// 4. Cohérence GPS vs Antennes Réseau (divergence kilométrique)
  /// 5. Télémétrie satellite GNSS physique + détection de coordonnées synthétiques figées
  /// 6. Contrôle anti-téléportation (vitesse physique impossible) & fraîcheur horodatage
  Future<VerifiedLocationResult> getVerifiedSecurePosition({
    bool deepScan = true,
    bool hardBlock = true,
  }) async {
    final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception("Veuillez activer la localisation GPS sur votre téléphone.");
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception("L'autorisation de géolocalisation est requise pour pointer.");
      }
    }

    if (permission == LocationPermission.deniedForever) {
      throw Exception("La géolocalisation est bloquée. Veuillez l'activer dans les paramètres.");
    }

    final Position position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.bestForNavigation,
      timeLimit: const Duration(seconds: 15),
    );

    final Map<String, dynamic> native = await _inspectNativeAndroid(
      sampleFreshLocations: deepScan,
    );

    final DateTime nowUtc = DateTime.now().toUtc();
    final List<String> flags = validateNativeTelemetry(
      latitude: position.latitude,
      longitude: position.longitude,
      accuracy: position.accuracy,
      positionIsMocked: position.isMocked,
      timestampUtc: position.timestamp.toUtc(),
      native: native,
      hardBlock: hardBlock,
      deepScan: deepScan,
      nowUtcOverride: nowUtc,
      lastLat: _recentTrustedSamples.isNotEmpty ? _recentTrustedSamples.last.lat : null,
      lastLon: _recentTrustedSamples.isNotEmpty ? _recentTrustedSamples.last.lon : null,
      lastCapturedAtUtc: _recentTrustedSamples.isNotEmpty ? _recentTrustedSamples.last.capturedAtUtc : null,
    );

    if (hardBlock) {
      // Couche 5 : Télémétrie GNSS matérielle & détection de coordonnée synthétique figée (en deepScan)
      final int gnssVisible = (native['gnssSatellitesVisible'] as num?)?.toInt() ?? 0;
      final int gnssUsed = (native['gnssSatellitesUsedInFix'] as num?)?.toInt() ?? 0;
      final int gnssAgeMs = (native['gnssAgeMs'] as num?)?.toInt() ?? -1;
      final bool gpsHasAlt = native['gpsHasAltitude'] == true;
      final double gpsAlt = (native['gpsAltitude'] as num?)?.toDouble() ?? position.altitude;
      final bool devOpts = native['developerOptionsEnabled'] == true;

      if (deepScan &&
          gnssAgeMs >= 0 &&
          gnssAgeMs < 15000 &&
          gnssUsed == 0 &&
          gnssVisible == 0 &&
          position.accuracy <= 10.0 &&
          (!gpsHasAlt || gpsAlt == 0.0)) {
        await Future.delayed(const Duration(milliseconds: 1100));
        final Position second = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.bestForNavigation,
          timeLimit: const Duration(seconds: 8),
        );
        if (second.isMocked) {
          throw SecurityViolationException(
            reasonCode: 'MOCK_GPS_DETECTED',
            message: "Position GPS simulée détectée au double échantillonnage.",
          );
        }
        if (isSyntheticGnssFrozen(
          firstLat: position.latitude,
          firstLon: position.longitude,
          secondLat: second.latitude,
          secondLon: second.longitude,
          developerOptionsEnabled: devOpts,
          accuracy: position.accuracy,
        )) {
          throw SecurityViolationException(
            reasonCode: 'GNSS_SPOOF_ANOMALY',
            message:
                "Signal GPS synthétique figé détecté (0 satellite GNSS physique avec coordonnées immobiles). Pointage bloqué.",
            details: {
              'gnss_visible': gnssVisible,
              'gnss_used': gnssUsed,
              'accuracy': position.accuracy,
              'altitude': gpsAlt,
              'dev_opts': devOpts,
            },
          );
        }
      }
    }

    _recentTrustedSamples.add(_GeoSample(position.latitude, position.longitude, nowUtc));
    if (_recentTrustedSamples.length > 10) {
      _recentTrustedSamples.removeAt(0);
    }

    return VerifiedLocationResult(
      position: position,
      telemetry: native,
      verifiedFlags: flags,
    );
  }

  /// Compatibilité simple (appelle `getVerifiedSecurePosition`)
  Future<Position> getCurrentSecurePosition() async {
    final res = await getVerifiedSecurePosition(deepScan: true, hardBlock: true);
    return res.position;
  }

  /// 2. Authentification biométrique native (FaceID / TouchID / Empreinte)
  Future<bool> authenticateBiometric() async {
    try {
      if (kIsWeb) return true;
      bool isDeviceSupported = await _localAuth.isDeviceSupported();
      if (!isDeviceSupported) {
        return true;
      }

      return await _localAuth.authenticate(
        localizedReason: "Watillo : Confirmez votre identité (Empreinte / Face ID / PIN)",
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
          useErrorDialogs: true,
        ),
      );
    } catch (e) {
      debugPrint("Erreur authenticateBiometric: $e");
      return false;
    }
  }

  /// 3. Empreinte unique du téléphone (Device Binding)
  Future<DeviceMetadata> getDeviceMetadata() async {
    if (kIsWeb) {
      return DeviceMetadata(
        deviceId: "DEV-WEB-TEST-CHROME",
        model: "Navigateur Web Chrome",
      );
    }

    if (Platform.isWindows) {
      return DeviceMetadata(
        deviceId: "DEV-WIN-TEST-DESKTOP",
        model: "Poste de Travail Windows",
      );
    }

    if (Platform.isAndroid) {
      AndroidDeviceInfo androidInfo = await _deviceInfo.androidInfo;
      return DeviceMetadata(
        deviceId: androidInfo.id,
        model: "${androidInfo.manufacturer} ${androidInfo.model}",
      );
    } else if (Platform.isIOS) {
      IosDeviceInfo iosInfo = await _deviceInfo.iosInfo;
      return DeviceMetadata(
        deviceId: iosInfo.identifierForVendor ?? "unknown_ios",
        model: iosInfo.utsname.machine,
      );
    }
    return DeviceMetadata(deviceId: "unknown_device", model: "Generic");
  }

  /// 4. Détection du Wi-Fi d'entreprise (BSSID / MAC de la box)
  Future<String?> getConnectedWifiBssid() async {
    try {
      if (kIsWeb) return "00:11:22:33:44:55";
      String? bssid = await _networkInfo.getWifiBSSID();
      return bssid;
    } catch (_) {
      return null;
    }
  }
}
