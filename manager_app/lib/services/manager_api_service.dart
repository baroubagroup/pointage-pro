import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'maps_link_resolver.dart';

class ManagerSession {
  final String orgId;
  final String orgName;
  final String orgCode;
  final String managerName;

  const ManagerSession({
    required this.orgId,
    required this.orgName,
    required this.orgCode,
    required this.managerName,
  });

  Map<String, dynamic> toMap() => {
        'id': 1,
        'org_id': orgId,
        'org_name': orgName,
        'org_code': orgCode,
        'manager_name': managerName,
      };

  factory ManagerSession.fromMap(Map<String, dynamic> map) => ManagerSession(
        orgId: map['org_id']?.toString() ?? '',
        orgName: map['org_name']?.toString() ?? 'Watillo Enterprise',
        orgCode: map['org_code']?.toString() ?? '',
        managerName: map['manager_name']?.toString() ?? 'Direction',
      );
}

class ManagerApiService {
  static final ManagerApiService _instance = ManagerApiService._internal();
  factory ManagerApiService() => _instance;
  ManagerApiService._internal();

  static final Random _secureRand = Random.secure();
  static const String _tokenAlphabet = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';

  static String generateSecureEnrollmentToken() {
    final chars = List<String>.generate(
      12,
      (_) => _tokenAlphabet[_secureRand.nextInt(_tokenAlphabet.length)],
    ).join();
    return 'WTL-${chars.substring(0, 4)}-${chars.substring(4, 8)}-${chars.substring(8, 12)}';
  }

  /// Traduit tout code d'alerte anti-fraude (mobile_app v1.2+ / backend) en libellé lisible.
  static String translateFraudReason(String? reasonCode, [String? reasonLabel]) {
    final cleanLabel = reasonLabel?.trim() ?? '';
    final cleanCode = (reasonCode ?? '').trim().toUpperCase();
    if (cleanLabel.isNotEmpty && cleanLabel.toUpperCase() != cleanCode) {
      return cleanLabel;
    }
    const labels = <String, String>{
      'MOCK_GPS_DETECTED': 'Position GPS simulée (Fake GPS / Mock Location)',
      'FAKE_GPS_APP_INSTALLED': 'Application Fake GPS / spoofer détectée sur le téléphone',
      'ROOT_HOOK_DETECTED': 'Téléphone rooté ou hook détecté (Magisk / LSPosed / Frida)',
      'EMULATOR_DETECTED': 'Émulateur Android détecté au pointage',
      'GPS_NETWORK_DIVERGENCE': 'Incohérence majeure GPS satellite vs réseau GSM/Wi-Fi',
      'GNSS_SPOOF_ANOMALY': 'Anomalie matérielle GNSS (signal synthétique figé)',
      'TELEPORT_SPEED_ANOMALY': 'Téléportation GPS impossible détectée',
      'WIFI_BSSID_MISMATCH': 'Wi-Fi entreprise requis non détecté',
      'OUT_OF_GEOFENCE_ATTEMPT': 'Tentative de pointage hors du périmètre autorisé',
      'LATE_CHECKOUT_SUSPICION': 'Départ anormalement tardif (> +30 min après fin prévue)',
      'FACE_MISMATCH_ASSISTED': 'Échec de vérification faciale en pointage assisté',
      'FACE_MISMATCH_PUNCH': 'Échec vérification faciale directe au pointage (suspicion usurpation)',
      'FACE_DUPLICATE_ATTEMPT': 'Tentative d\'enrôlement de visage déjà lié à un autre compte',
      'DAY_REOPENED_EXCEPTION': 'Réouverture exceptionnelle d\'une journée clôturée (1×/jour)',
      'MULTI_ACCOUNT_DEVICE_ATTEMPT': 'Tentative multi-comptes sur un même téléphone',
    };
    return labels[cleanCode] ?? (cleanCode.isNotEmpty ? cleanCode : 'Anomalie de sécurité détectée');
  }

  static const String _defaultSupabaseUrl = 'https://ylrnxuphtaoazlhlmnsd.supabase.co';
  static const String _defaultApiKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Inlscm54dXBodGFvYXpsaGxtbnNkIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODYzMDc3NDgsImV4cCI6MjEwMTg4Mzc0OH0._F9Kr-vgD_nahWhVfYJDhP8xRhDw_HyukIHWw5yOC8g';
  static const String _defaultApiBaseUrl = 'https://watillo-pro.vercel.app';
  static const String _githubBootstrapUrl =
      'https://raw.githubusercontent.com/baroubagroup/pointage-pro/master/remote_bootstrap.json';

  String _supabaseUrl = _defaultSupabaseUrl;
  String _apiKey = _defaultApiKey;
  String _backupSupabaseUrl = '';
  String _backupSupabaseAnonKey = '';
  String _apiBaseUrl = _defaultApiBaseUrl;

  String get supabaseUrl => _supabaseUrl;
  String get supabaseAnonKey => _apiKey;
  String get apiBaseUrl => _apiBaseUrl;
  Database? _db;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'apikey': _apiKey,
        'Authorization': 'Bearer $_apiKey',
        'Prefer': 'return=representation',
      };

  Future<Database> _getDb() async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'watillo_gerant.db');
    _db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE manager_session (
            id INTEGER PRIMARY KEY,
            org_id TEXT,
            org_name TEXT,
            org_code TEXT,
            manager_name TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE app_meta (
            meta_key TEXT PRIMARY KEY,
            meta_value TEXT
          )
        ''');
      },
    );
    return _db!;
  }

  Future<void> initialize() async {
    await _getDb();
    await _loadRemoteConfig();
    refreshRemoteConfig().catchError((_) => false);
  }

  Future<String?> getMeta(String key) async {
    try {
      final db = await _getDb();
      final rows = await db.query('app_meta', where: 'meta_key = ?', whereArgs: [key], limit: 1);
      if (rows.isNotEmpty) return rows.first['meta_value']?.toString();
    } catch (_) {}
    return null;
  }

  Future<void> setMeta(String key, String value) async {
    try {
      final db = await _getDb();
      await db.insert('app_meta', {'meta_key': key, 'meta_value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
    } catch (_) {}
  }

  Future<void> _loadRemoteConfig() async {
    final sUrl = await getMeta('remote_supabase_url');
    final sKey = await getMeta('remote_supabase_anon_key');
    final bUrl = await getMeta('remote_backup_supabase_url');
    final bKey = await getMeta('remote_backup_supabase_anon_key');
    final apiUrl = await getMeta('remote_api_base_url');
    if (sUrl != null && sUrl.startsWith('http')) _supabaseUrl = sUrl;
    if (sKey != null && sKey.isNotEmpty) _apiKey = sKey;
    if (bUrl != null && bUrl.startsWith('http')) _backupSupabaseUrl = bUrl;
    if (bKey != null && bKey.isNotEmpty) _backupSupabaseAnonKey = bKey;
    if (apiUrl != null && apiUrl.startsWith('http')) {
      if (apiUrl.contains('pointage-pro.vercel.app')) {
        _apiBaseUrl = _defaultApiBaseUrl;
        await setMeta('remote_api_base_url', _apiBaseUrl);
      } else {
        _apiBaseUrl = apiUrl;
      }
    }
  }

  Future<bool> refreshRemoteConfig() async {
    try {
      final res = await http.get(Uri.parse(_githubBootstrapUrl)).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final cfg = jsonDecode(res.body);
        if (cfg is Map<String, dynamic>) {
          final pUrl = (cfg['supabase_url'] ?? cfg['primary_supabase_url'])?.toString() ?? '';
          final pKey = (cfg['supabase_anon_key'] ?? cfg['primary_supabase_anon_key'])?.toString() ?? '';
          final bUrl = cfg['backup_supabase_url']?.toString() ?? '';
          final bKey = cfg['backup_supabase_anon_key']?.toString() ?? '';
          final aBase = cfg['api_base_url']?.toString() ?? '';
          if (pUrl.startsWith('http') && pKey.isNotEmpty) {
            _supabaseUrl = pUrl;
            _apiKey = pKey;
            await setMeta('remote_supabase_url', pUrl);
            await setMeta('remote_supabase_anon_key', pKey);
          }
          if (bUrl.startsWith('http') && bKey.isNotEmpty) {
            _backupSupabaseUrl = bUrl;
            _backupSupabaseAnonKey = bKey;
            await setMeta('remote_backup_supabase_url', bUrl);
            await setMeta('remote_backup_supabase_anon_key', bKey);
          }
          if (aBase.startsWith('http')) {
            _apiBaseUrl = aBase;
            await setMeta('remote_api_base_url', aBase);
          }
          return true;
        }
      }
    } catch (_) {}
    if (_backupSupabaseUrl.startsWith('http') && _backupSupabaseAnonKey.isNotEmpty) {
      _supabaseUrl = _backupSupabaseUrl;
      _apiKey = _backupSupabaseAnonKey;
      return true;
    }
    return false;
  }

  // ==================== SESSION GÉRANT ====================

  Future<ManagerSession?> getStoredSession() async {
    try {
      final db = await _getDb();
      final rows = await db.query('manager_session', limit: 1);
      if (rows.isNotEmpty) {
        final s = ManagerSession.fromMap(rows.first);
        if (s.orgId.isNotEmpty) return s;
      }
    } catch (_) {}
    return null;
  }

  Future<void> saveSession(ManagerSession session) async {
    final db = await _getDb();
    await db.delete('manager_session');
    await db.insert('manager_session', session.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> clearSession() async {
    final db = await _getDb();
    await db.delete('manager_session');
  }

  Future<ManagerSession> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty || !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(cleanEmail)) {
      throw Exception("Veuillez saisir une adresse email professionnelle valide (le code entreprise ne sert pas à se connecter).");
    }
    if (password.isEmpty) {
      throw Exception("Veuillez saisir votre mot de passe.");
    }

    final encEmail = Uri.encodeQueryComponent(cleanEmail);
    final url = Uri.parse(
      '$_supabaseUrl/rest/v1/pointage_organizations?select=id,name,org_code,security_config&security_config->>manager_email=ilike.$encEmail&limit=1',
    );
    final resp = await http.get(url, headers: _headers).timeout(const Duration(seconds: 12));
    if (resp.statusCode != 200) {
      throw Exception("Impossible de joindre le serveur d'authentification (${resp.statusCode}).");
    }

    final list = jsonDecode(resp.body) as List<dynamic>;
    if (list.isEmpty) {
      throw Exception("Aucun compte dirigeant trouvé pour cet email professionnel.");
    }

    final org = Map<String, dynamic>.from(list.first as Map);
    final orgId = org['id']?.toString() ?? '';
    final orgCode = org['org_code']?.toString() ?? '';
    final orgName = org['name']?.toString() ?? 'Watillo Enterprise';
    final rawSc = org['security_config'];
    final sc = rawSc is Map ? Map<String, dynamic>.from(rawSc) : <String, dynamic>{};

    bool authenticated = false;

    // 1. Authentification Supabase Auth si l'email dispose d'un compte Auth
    try {
      final authResp = await http
          .post(
            Uri.parse('$_supabaseUrl/auth/v1/token?grant_type=password'),
            headers: {
              'Content-Type': 'application/json',
              'apikey': _apiKey,
            },
            body: jsonEncode({
              'email': (sc['manager_email']?.toString().trim().isNotEmpty ?? false)
                  ? sc['manager_email'].toString().trim().toLowerCase()
                  : cleanEmail,
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (authResp.statusCode == 200) {
        authenticated = true;
      }
    } catch (_) {}

    // 2. Empreinte SHA-256 compatible web (/register & /login : watillo-v1:<org_code>:<password>)
    final storedHash = sc['manager_password_hash']?.toString() ?? '';
    if (!authenticated && storedHash.isNotEmpty) {
      final expected = sha256
          .convert(utf8.encode('watillo-v1:${orgCode.trim().toLowerCase()}:$password'))
          .toString();
      if (expected == storedHash) {
        authenticated = true;
      }
    }

    // 3. Fallback historique uniquement si manager_password_hash absent
    final legacyPassword = sc['manager_password']?.toString() ?? '';
    if (!authenticated && storedHash.isEmpty && legacyPassword.isNotEmpty && legacyPassword == password) {
      authenticated = true;
    }

    if (!authenticated) {
      await recordAuditEvent(
        orgId: orgId,
        eventType: 'LOGIN_FAILED',
        details: {'actor_email': cleanEmail, 'reason': 'Mot de passe incorrect (App Gérant)'},
      );
      throw Exception("Mot de passe incorrect pour cet email professionnel.");
    }

    final mgrName = (sc['manager_name']?.toString() ?? '').trim();
    final session = ManagerSession(
      orgId: orgId,
      orgName: orgName,
      orgCode: orgCode,
      managerName: mgrName.isNotEmpty ? mgrName : 'Direction',
    );
    await saveSession(session);
    await recordAuditEvent(
      orgId: orgId,
      eventType: 'LOGIN_SUCCESS',
      details: {'actor_email': cleanEmail, 'surface': 'manager_mobile'},
    );
    return session;
  }

  // ==================== CHARGEMENT COMPLET DU COCKPIT ====================

  Future<Map<String, dynamic>> loadDashboardSnapshot({
    required String orgId,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final startUtc = DateTime(startDate.year, startDate.month, startDate.day, 0, 0, 0).toUtc().toIso8601String();
    final endUtc = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59).toUtc().toIso8601String();

    final results = await Future.wait([
      http.get(Uri.parse('$_supabaseUrl/rest/v1/pointage_organizations?id=eq.$orgId&select=*&limit=1'), headers: _headers),
      http.get(
        Uri.parse('$_supabaseUrl/rest/v1/pointage_establishments?org_id=eq.$orgId&is_active=eq.true&order=created_at.asc'),
        headers: _headers,
      ),
      http.get(
        Uri.parse(
          '$_supabaseUrl/rest/v1/pointage_employees?org_id=eq.$orgId&is_active=eq.true&select=*,pointage_establishments(id,name),pointage_schedules(id,name)&order=full_name.asc',
        ),
        headers: _headers,
      ),
      http.get(
        Uri.parse('$_supabaseUrl/rest/v1/pointage_schedules?org_id=eq.$orgId&is_active=eq.true&order=created_at.asc'),
        headers: _headers,
      ),
      http.get(
        Uri.parse(
          '$_supabaseUrl/rest/v1/pointage_logs?org_id=eq.$orgId&recorded_at_utc=gte.$startUtc&recorded_at_utc=lte.$endUtc&select=*,pointage_employees(full_name,employee_matricule,phone,device_model),pointage_establishments(name,radius_meters)&order=recorded_at_utc.desc&limit=250',
        ),
        headers: _headers,
      ),
      http.get(
        Uri.parse(
          '$_supabaseUrl/rest/v1/pointage_audit_logs?org_id=eq.$orgId&order=created_at.desc&limit=80',
        ),
        headers: _headers,
      ),
      http.get(
        Uri.parse(
          '$_supabaseUrl/rest/v1/pointage_audit_logs?org_id=eq.$orgId&event_type=eq.FRAUD_SUSPICION&order=created_at.desc&limit=200',
        ),
        headers: _headers,
      ),
    ]);

    Map<String, dynamic>? org;
    if (results[0].statusCode == 200) {
      final list = jsonDecode(results[0].body) as List<dynamic>;
      if (list.isNotEmpty) org = Map<String, dynamic>.from(list.first);
    }

    final sites = results[1].statusCode == 200
        ? List<Map<String, dynamic>>.from(jsonDecode(results[1].body))
        : <Map<String, dynamic>>[];

    final employees = results[2].statusCode == 200
        ? List<Map<String, dynamic>>.from(jsonDecode(results[2].body))
        : <Map<String, dynamic>>[];

    final schedules = results[3].statusCode == 200
        ? List<Map<String, dynamic>>.from(jsonDecode(results[3].body))
        : <Map<String, dynamic>>[];

    final logs = results[4].statusCode == 200
        ? List<Map<String, dynamic>>.from(jsonDecode(results[4].body))
        : <Map<String, dynamic>>[];

    final auditLogs = results[5].statusCode == 200
        ? List<Map<String, dynamic>>.from(jsonDecode(results[5].body))
        : <Map<String, dynamic>>[];

    final fraudAuditLogs = results.length > 6 && results[6].statusCode == 200
        ? List<Map<String, dynamic>>.from(jsonDecode(results[6].body))
        : <Map<String, dynamic>>[];

    final knownAuditIds = auditLogs.map((a) => a['id']?.toString()).toSet();
    final mergedAuditLogs = <Map<String, dynamic>>[
      ...auditLogs,
      ...fraudAuditLogs.where((f) => !knownAuditIds.contains(f['id']?.toString())),
    ]..sort((a, b) => (b['created_at']?.toString() ?? '').compareTo(a['created_at']?.toString() ?? ''));

    // Charger les justifications des collaborateurs de l'org
    List<Map<String, dynamic>> justifications = [];
    if (employees.isNotEmpty) {
      final ids = employees.map((e) => e['id'].toString()).join(',');
      try {
        final jResp = await http.get(
          Uri.parse(
            '$_supabaseUrl/rest/v1/pointage_justifications?employee_id=in.($ids)&select=*,pointage_employees(full_name,employee_matricule,phone)&order=created_at.desc&limit=100',
          ),
          headers: _headers,
        );
        if (jResp.statusCode == 200) {
          justifications = List<Map<String, dynamic>>.from(jsonDecode(jResp.body));
        }
      } catch (_) {}
    }

    // Synthèse anti-fraude 3 paliers directe depuis Supabase + gestion acquittement (non persistant)
    final scOrg = org?['security_config'] is Map ? Map<String, dynamic>.from(org!['security_config']) : <String, dynamic>{};
    final ackAllBefore = scOrg['acknowledged_all_fraud_before']?.toString() ?? '';
    final ackMap = scOrg['acknowledged_fraud_employees'] is Map
        ? Map<String, dynamic>.from(scOrg['acknowledged_fraud_employees'])
        : <String, dynamic>{};

    final cutoff = DateTime.now().toUtc().subtract(const Duration(days: 30));
    final Map<String, Map<String, dynamic>> byEmp = {};
    int totalEventsDirect = 0;
    for (final ev in mergedAuditLogs) {
      if (ev['event_type'] != 'FRAUD_SUSPICION') continue;
      final createdAtRaw = ev['created_at']?.toString() ?? '';
      final createdAt = DateTime.tryParse(createdAtRaw)?.toUtc();
      if (createdAt != null && createdAt.isBefore(cutoff)) continue;
      final d = ev['details'];
      if (d is! Map) continue;
      final empId = (d['employee_id']?.toString() ?? ev['actor_identifier']?.toString() ?? '').trim();
      if (empId.isEmpty) continue;
      totalEventsDirect++;
      final empAck = ackMap[empId]?.toString() ?? '';
      final ackList = [ackAllBefore, empAck].where((s) => s.isNotEmpty).toList()..sort();
      final effectiveAck = ackList.isNotEmpty ? ackList.last : '';
      final ackDt = effectiveAck.isNotEmpty ? DateTime.tryParse(effectiveAck)?.toUtc() : null;

      final cur = byEmp.putIfAbsent(empId, () {
        final isAck = ackDt != null && createdAt != null && !createdAt.isAfter(ackDt);
        return {
          'employee_id': empId,
          'employee_name': d['employee_name']?.toString() ?? ev['actor_name']?.toString() ?? 'Collaborateur',
          'occurrences': 0,
          'total_score': 0,
          'last_at': createdAtRaw,
          'is_acknowledged': isAck,
          'acknowledged_at': effectiveAck.isNotEmpty ? effectiveAck : null,
          'last_reason': translateFraudReason(
            d['reason_code']?.toString(),
            d['reason_label']?.toString(),
          ),
        };
      });
      cur['occurrences'] = (cur['occurrences'] as int) + 1;
      cur['total_score'] = (cur['total_score'] as int) + ((d['score_delta'] as num?)?.toInt() ?? 20);
    }
    final suspectsDirect = byEmp.values.map((s) {
      final occ = s['occurrences'] as int;
      final score = s['total_score'] as int;
      final tier = (score >= 80 || occ >= 3) ? 'CRITICAL' : ((score >= 40 || occ == 2) ? 'MODERATE' : 'LOW');
      return {...s, 'tier': tier};
    }).toList()
      ..sort((a, b) => (b['total_score'] as int).compareTo(a['total_score'] as int));

    final activeSuspectsDirect = suspectsDirect.where((s) => s['is_acknowledged'] != true).toList();
    final totalActiveEventsDirect = activeSuspectsDirect.fold<int>(0, (acc, s) => acc + ((s['occurrences'] as int?) ?? 0));

    Map<String, dynamic> fraudSummary = {
      'suspects': suspectsDirect,
      'active_suspects': activeSuspectsDirect,
      'active_count': activeSuspectsDirect.length,
      'total_active_events': totalActiveEventsDirect,
      'critical_count': activeSuspectsDirect.where((s) => s['tier'] == 'CRITICAL').length,
      'moderate_count': activeSuspectsDirect.where((s) => s['tier'] == 'MODERATE').length,
      'total_events': totalEventsDirect,
    };

    try {
      final fResp = await http
          .get(Uri.parse('$_apiBaseUrl/api/fraud/summary?org_id=${Uri.encodeQueryComponent(orgId)}'))
          .timeout(const Duration(seconds: 6));
      if (fResp.statusCode == 200) {
        final fJson = jsonDecode(fResp.body);
        if (fJson is Map && fJson['success'] == true) {
          final apiEvents = (fJson['total_events'] as num?)?.toInt() ?? 0;
          if (apiEvents >= totalEventsDirect && fJson.containsKey('active_suspects')) {
            fraudSummary = Map<String, dynamic>.from(fJson);
          }
        }
      }
    } catch (_) {}

    return {
      'org': org,
      'sites': sites,
      'employees': employees,
      'schedules': schedules,
      'logs': logs,
      'justifications': justifications,
      'auditLogs': mergedAuditLogs,
      'fraudSummary': fraudSummary,
    };
  }

  // ==================== AUDIT SHA-256 INVIOLABLE ====================

  Future<void> recordAuditEvent({
    required String orgId,
    required String eventType,
    String severity = 'INFO',
    Map<String, dynamic>? details,
  }) async {
    try {
      String prevHash = 'GENESIS';
      final latestResp = await http.get(
        Uri.parse('$_supabaseUrl/rest/v1/pointage_audit_logs?select=entry_hash&order=created_at.desc&limit=1'),
        headers: _headers,
      );
      if (latestResp.statusCode == 200) {
        final rows = jsonDecode(latestResp.body) as List<dynamic>;
        if (rows.isNotEmpty) prevHash = rows.first['entry_hash']?.toString() ?? 'GENESIS';
      }

      final createdAt = DateTime.now().toUtc().toIso8601String();
      final payload = {
        'prev_hash': prevHash,
        'org_id': orgId,
        'event_type': eventType,
        'severity': severity,
        'details': details ?? {},
        'created_at': createdAt,
      };
      final entryHash = sha256.convert(utf8.encode(jsonEncode(payload))).toString();

      await http.post(
        Uri.parse('$_supabaseUrl/rest/v1/pointage_audit_logs'),
        headers: _headers,
        body: jsonEncode({
          'org_id': orgId,
          'event_type': eventType,
          'severity': severity,
          'details': details ?? {},
          'ip_address': 'Watillo Gérant APK',
          'user_agent': 'Watillo Gérant Android',
          'prev_hash': prevHash,
          'entry_hash': entryHash,
          'created_at': createdAt,
        }),
      );
    } catch (e) {
      debugPrint('Audit warning: $e');
    }
  }

  // ==================== SITES & GÉOFENCING ====================

  Future<Map<String, dynamic>> resolveMapsUrl(String inputUrl) async {
    return MapsLinkResolver.resolve(inputUrl, backendBaseUrl: _apiBaseUrl);
  }

  Future<void> saveSite({
    required String orgId,
    String? siteId,
    required String name,
    required String city,
    required double latitude,
    required double longitude,
    required int radiusMeters,
    String? wifiSsid,
    List<String>? wifiBssids,
  }) async {
    final body = {
      'org_id': orgId,
      'name': name.trim(),
      'city': city.trim().isNotEmpty ? city.trim() : 'Principal',
      'latitude': latitude,
      'longitude': longitude,
      'radius_meters': radiusMeters,
      'wifi_ssid': (wifiSsid != null && wifiSsid.trim().isNotEmpty) ? wifiSsid.trim() : null,
      'wifi_bssids': wifiBssids ?? [],
      'is_active': true,
    };

    final resp = siteId != null
        ? await http.patch(Uri.parse('$_supabaseUrl/rest/v1/pointage_establishments?id=eq.$siteId'), headers: _headers, body: jsonEncode(body))
        : await http.post(Uri.parse('$_supabaseUrl/rest/v1/pointage_establishments'), headers: _headers, body: jsonEncode(body));

    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Erreur sauvegarde site (${resp.statusCode}) : ${resp.body}');
    }
    await recordAuditEvent(orgId: orgId, eventType: siteId != null ? 'SITE_UPDATED' : 'SITE_CREATED', details: {'name': name, 'radius_meters': radiusMeters});
  }

  Future<void> deleteSite(String orgId, String siteId, String siteName) async {
    final resp = await http.patch(
      Uri.parse('$_supabaseUrl/rest/v1/pointage_establishments?id=eq.$siteId'),
      headers: _headers,
      body: jsonEncode({'is_active': false}),
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Erreur suppression site (${resp.statusCode})');
    }
    await recordAuditEvent(orgId: orgId, eventType: 'SITE_ARCHIVED', severity: 'WARNING', details: {'site_id': siteId, 'name': siteName});
  }

  // ==================== COLLABORATEURS & ENRÔLEMENT ====================

  Future<void> _assertEmployeeQuota({
    required String orgId,
    required int addingCount,
  }) async {
    final orgResp = await http
        .get(Uri.parse('$_supabaseUrl/rest/v1/pointage_organizations?id=eq.$orgId&select=security_config&limit=1'), headers: _headers)
        .timeout(const Duration(seconds: 8));
    if (orgResp.statusCode != 200) return;
    final orgRows = jsonDecode(orgResp.body) as List<dynamic>;
    if (orgRows.isEmpty) return;

    final sc = (orgRows.first['security_config'] is Map)
        ? Map<String, dynamic>.from(orgRows.first['security_config'] as Map)
        : <String, dynamic>{};

    int? limit;
    final rawMax = sc['max_employees'];
    if (rawMax is num && rawMax.toInt() > 0) {
      limit = rawMax.toInt();
    } else if (sc['subscription_plan'] == 'starter' || sc['employee_range'] == '1-5') {
      limit = 5;
    } else if (sc['subscription_plan'] == 'croissance' || sc['employee_range'] == '6-15') {
      limit = 15;
    }

    if (limit == null) return;

    final empResp = await http
        .get(Uri.parse('$_supabaseUrl/rest/v1/pointage_employees?org_id=eq.$orgId&is_active=eq.true&select=id'), headers: _headers)
        .timeout(const Duration(seconds: 8));
    if (empResp.statusCode != 200) return;
    final activeCount = (jsonDecode(empResp.body) as List<dynamic>).length;

    if (activeCount + addingCount > limit) {
      final planLabel = limit == 5 ? 'Pack Starter (max 5)' : 'Pack Croissance (max 15)';
      throw Exception('Quota du $planLabel atteint ($activeCount/$limit actifs). Passez au forfait supérieur depuis Paramètres → Abonnement sur le portail Web.');
    }
  }

  Future<void> saveEmployee({
    required String orgId,
    String? employeeId,
    required String fullName,
    String? phone,
    required String role,
    required String matricule,
    String? establishmentId,
    String? scheduleId,
  }) async {
    if (employeeId == null) {
      await _assertEmployeeQuota(orgId: orgId, addingCount: 1);
    }
    final token = generateSecureEnrollmentToken();
    final body = <String, dynamic>{
      'org_id': orgId,
      'full_name': fullName.trim(),
      'phone': phone?.trim() ?? '',
      'role': role.trim(),
      'employee_matricule': matricule.trim(),
      if (establishmentId != null && establishmentId.isNotEmpty) 'default_establishment_id': establishmentId,
      if (scheduleId != null && scheduleId.isNotEmpty) 'schedule_id': scheduleId,
      'is_active': true,
      if (employeeId == null) 'enrollment_token': token,
      if (employeeId == null) 'is_enrolled': false,
    };

    final resp = employeeId != null
        ? await http.patch(Uri.parse('$_supabaseUrl/rest/v1/pointage_employees?id=eq.$employeeId'), headers: _headers, body: jsonEncode(body))
        : await http.post(Uri.parse('$_supabaseUrl/rest/v1/pointage_employees'), headers: _headers, body: jsonEncode(body));

    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Erreur enregistrement salarié (${resp.statusCode}) : ${resp.body}');
    }
    await recordAuditEvent(orgId: orgId, eventType: employeeId != null ? 'EMPLOYEE_UPDATED' : 'EMPLOYEE_CREATED', details: {'full_name': fullName, 'matricule': matricule});
  }

  Future<int> bulkImportEmployees({
    required String orgId,
    required List<Map<String, dynamic>> rows,
    String? establishmentId,
    String? scheduleId,
  }) async {
    if (rows.isEmpty) return 0;
    await _assertEmployeeQuota(orgId: orgId, addingCount: rows.length);
    int count = 0;
    for (final row in rows) {
      final rowSiteId = (row['establishment_id']?.toString() ?? '').trim();
      final rowSchedId = (row['schedule_id']?.toString() ?? '').trim();
      final effectiveSiteId = rowSiteId.isNotEmpty ? rowSiteId : (establishmentId ?? '').trim();
      final effectiveSchedId = rowSchedId.isNotEmpty ? rowSchedId : (scheduleId ?? '').trim();
      final token = generateSecureEnrollmentToken();
      final resp = await http.post(
        Uri.parse('$_supabaseUrl/rest/v1/pointage_employees'),
        headers: _headers,
        body: jsonEncode({
          'org_id': orgId,
          'full_name': row['full_name'],
          'employee_matricule': row['matricule'],
          'phone': row['phone'] ?? '',
          'role': row['role'] ?? 'Collaborateur',
          if (effectiveSiteId.isNotEmpty) 'default_establishment_id': effectiveSiteId,
          if (effectiveSchedId.isNotEmpty) 'schedule_id': effectiveSchedId,
          'enrollment_token': token,
          'is_enrolled': false,
          'is_active': true,
        }),
      );
      if (resp.statusCode >= 200 && resp.statusCode < 300) count++;
    }
    await recordAuditEvent(orgId: orgId, eventType: 'BULK_EMPLOYEES_IMPORTED', details: {'count': count});
    return count;
  }

  /// Affecte un lot de collaborateurs à un site et/ou un couloir horaire en masse.
  Future<int> assignEmployeesBulk({
    required String orgId,
    required List<String> employeeIds,
    String? establishmentId,
    String? scheduleId,
  }) async {
    final ids = employeeIds.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet().toList();
    if (ids.isEmpty) return 0;

    final patchBody = <String, dynamic>{};
    if (establishmentId != null && establishmentId.trim().isNotEmpty) {
      patchBody['default_establishment_id'] = establishmentId.trim();
    }
    if (scheduleId != null && scheduleId.trim().isNotEmpty) {
      patchBody['schedule_id'] = scheduleId.trim();
    }
    if (patchBody.isEmpty) return 0;

    int updated = 0;
    const chunkSize = 80;
    for (int i = 0; i < ids.length; i += chunkSize) {
      final chunk = ids.sublist(i, i + chunkSize > ids.length ? ids.length : i + chunkSize);
      final inFilter = chunk.join(',');
      final resp = await http.patch(
        Uri.parse('$_supabaseUrl/rest/v1/pointage_employees?org_id=eq.$orgId&id=in.($inFilter)'),
        headers: _headers,
        body: jsonEncode(patchBody),
      );
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw Exception('Erreur affectation en masse (${resp.statusCode})');
      }
      updated += chunk.length;
    }

    await recordAuditEvent(
      orgId: orgId,
      eventType: 'EMPLOYEES_BULK_ASSIGNED',
      details: {
        'count': updated,
        if (establishmentId != null) 'establishment_id': establishmentId,
        if (scheduleId != null) 'schedule_id': scheduleId,
      },
    );
    return updated;
  }

  Future<void> approvePendingEmployee(String orgId, String employeeId, String fullName) async {
    final resp = await http.patch(
      Uri.parse('$_supabaseUrl/rest/v1/pointage_employees?id=eq.$employeeId'),
      headers: _headers,
      body: jsonEncode({'is_enrolled': true, 'is_active': true}),
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Erreur approbation (${resp.statusCode})');
    }
    await recordAuditEvent(orgId: orgId, eventType: 'ADMISSION_APPROVED', details: {'employee_id': employeeId, 'full_name': fullName});
  }

  Future<void> unbindDevice(String orgId, String employeeId, String fullName) async {
    final resp = await http.patch(
      Uri.parse('$_supabaseUrl/rest/v1/pointage_employees?id=eq.$employeeId'),
      headers: _headers,
      body: jsonEncode({'bound_device_id': null, 'device_model': null, 'is_enrolled': false}),
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Erreur dissociation appareil (${resp.statusCode})');
    }
    await recordAuditEvent(orgId: orgId, eventType: 'DEVICE_UNBOUND', severity: 'WARNING', details: {'employee_id': employeeId, 'full_name': fullName});
  }

  Future<void> resetFaceQuota(String orgId, String employeeId, String fullName) async {
    final resp = await http.patch(
      Uri.parse('$_supabaseUrl/rest/v1/pointage_employees?id=eq.$employeeId'),
      headers: _headers,
      body: jsonEncode({'face_update_count': 0}),
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Erreur réinitialisation Face ID (${resp.statusCode})');
    }
    await recordAuditEvent(orgId: orgId, eventType: 'FACE_QUOTA_RESET', details: {'employee_id': employeeId, 'full_name': fullName});
  }

  Future<void> archiveEmployee(String orgId, String employeeId, String fullName) async {
    final resp = await http.patch(
      Uri.parse('$_supabaseUrl/rest/v1/pointage_employees?id=eq.$employeeId'),
      headers: _headers,
      body: jsonEncode({'is_active': false, 'is_enrolled': false, 'bound_device_id': null}),
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Erreur archivage salarié (${resp.statusCode})');
    }
    await recordAuditEvent(orgId: orgId, eventType: 'EMPLOYEE_ARCHIVED', severity: 'WARNING', details: {'employee_id': employeeId, 'full_name': fullName});
  }

  Future<void> reverseBindDevice({
    required String orgId,
    required String employeeId,
    required String deviceId,
    String? deviceModel,
  }) async {
    final resp = await http.patch(
      Uri.parse('$_supabaseUrl/rest/v1/pointage_employees?id=eq.$employeeId'),
      headers: _headers,
      body: jsonEncode({
        'bound_device_id': deviceId.trim(),
        'device_model': (deviceModel != null && deviceModel.trim().isNotEmpty) ? deviceModel.trim() : 'Smartphone Enrôlé Caméra',
        'is_enrolled': true,
      }),
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Erreur liaison QR inversée (${resp.statusCode})');
    }
    await recordAuditEvent(orgId: orgId, eventType: 'REVERSE_QR_BOUND', details: {'employee_id': employeeId, 'device_id': deviceId});
  }

  Future<List<Map<String, dynamic>>> loadLogsForRange({
    required String orgId,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final startUtc = DateTime(startDate.year, startDate.month, startDate.day, 0, 0, 0).toUtc().toIso8601String();
    final endUtc = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59).toUtc().toIso8601String();
    final resp = await http.get(
      Uri.parse(
        '$_supabaseUrl/rest/v1/pointage_logs?org_id=eq.$orgId&recorded_at_utc=gte.$startUtc&recorded_at_utc=lte.$endUtc&select=*,pointage_employees(full_name,employee_matricule,phone,device_model),pointage_establishments(name,radius_meters)&order=recorded_at_utc.desc&limit=1000',
      ),
      headers: _headers,
    );
    if (resp.statusCode == 200) {
      return List<Map<String, dynamic>>.from(jsonDecode(resp.body));
    }
    return [];
  }

  // ==================== COULOIRS HORAIRES ====================

  Future<Map<String, dynamic>?> saveSchedule({
    required String orgId,
    String? scheduleId,
    required String name,
    required String category,
    required List<int> workingDays,
    required String morningStart,
    required String morningEnd,
    required String lunchStart,
    required String lunchEnd,
    required String afternoonStart,
    required String afternoonEnd,
    required int toleranceMinutes,
    required double weeklyHours,
  }) async {
    final body = {
      'org_id': orgId,
      'name': name.trim(),
      'category': category,
      'working_days': workingDays,
      'morning_start': morningStart,
      'morning_end': morningEnd,
      'lunch_start': lunchStart,
      'lunch_end': lunchEnd,
      'afternoon_start': afternoonStart,
      'afternoon_end': afternoonEnd,
      'tolerance_minutes': toleranceMinutes,
      'weekly_hours': weeklyHours,
      'is_active': true,
    };

    final resp = scheduleId != null
        ? await http.patch(Uri.parse('$_supabaseUrl/rest/v1/pointage_schedules?id=eq.$scheduleId'), headers: _headers, body: jsonEncode(body))
        : await http.post(Uri.parse('$_supabaseUrl/rest/v1/pointage_schedules'), headers: _headers, body: jsonEncode(body));

    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Erreur sauvegarde couloir (${resp.statusCode}) : ${resp.body}');
    }
    await recordAuditEvent(
      orgId: orgId,
      eventType: scheduleId != null ? 'SCHEDULE_UPDATED' : 'SCHEDULE_CREATED',
      details: {'name': name, 'category': category},
    );
    final rows = jsonDecode(resp.body);
    if (rows is List && rows.isNotEmpty) {
      return Map<String, dynamic>.from(rows.first);
    }
    return null;
  }

  Future<void> deleteSchedule(String orgId, String scheduleId, String name) async {
    final resp = await http.patch(
      Uri.parse('$_supabaseUrl/rest/v1/pointage_schedules?id=eq.$scheduleId'),
      headers: _headers,
      body: jsonEncode({'is_active': false}),
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Erreur suppression couloir (${resp.statusCode})');
    }
    await recordAuditEvent(orgId: orgId, eventType: 'SCHEDULE_ARCHIVED', severity: 'WARNING', details: {'name': name});
  }

  // ==================== ARBITRAGE JUSTIFICATIONS ====================

  Future<void> reviewJustification({
    required String orgId,
    required String justifId,
    required String status, // 'APPROVED' | 'REJECTED'
    required String reviewedBy,
    String? notes,
  }) async {
    final baseBody = <String, dynamic>{
      'status': status,
      'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      'reviewed_by': reviewedBy,
    };
    final cleanNotes = notes?.trim() ?? '';
    final fullBody = <String, dynamic>{
      ...baseBody,
      if (cleanNotes.isNotEmpty) 'review_notes': cleanNotes,
    };

    var resp = await http.patch(
      Uri.parse('$_supabaseUrl/rest/v1/pointage_justifications?id=eq.$justifId'),
      headers: _headers,
      body: jsonEncode(fullBody),
    );

    // Fallback si la colonne optionnelle review_notes n'a pas encore été ajoutée dans Supabase
    if (resp.statusCode == 400 || resp.body.contains('review_notes')) {
      resp = await http.patch(
        Uri.parse('$_supabaseUrl/rest/v1/pointage_justifications?id=eq.$justifId'),
        headers: _headers,
        body: jsonEncode(baseBody),
      );
    }

    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Erreur décision arbitrage (${resp.statusCode}) : ${resp.body}');
    }
    await recordAuditEvent(
      orgId: orgId,
      eventType: 'JUSTIFICATION_$status',
      details: {
        'justif_id': justifId,
        'reviewed_by': reviewedBy,
        if (cleanNotes.isNotEmpty) 'review_notes': cleanNotes,
      },
    );
  }

  // ==================== BROADCAST PUSH & PARAMÈTRES ====================

  Future<Map<String, dynamic>> sendBroadcastPush({
    required String orgId,
    required String message,
    required String sender,
    String targetMode = 'ALL', // 'ALL' | 'SITES' | 'CUSTOM'
    List<String> targetSiteIds = const [],
    List<String> targetEmployeeIds = const [],
    List<String> excludedEmployeeIds = const [],
    String? targetSummary,
  }) async {
    final cleanMsg = message.trim();
    if (cleanMsg.isEmpty) {
      throw Exception('Veuillez saisir un message avant de diffuser.');
    }

    // 1. Tenter l'API Backend Vercel (qui envoie le FCM Push segmenté + écrit Supabase)
    try {
      final resp = await http
          .post(
            Uri.parse('$_apiBaseUrl/api/broadcast'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'org_id': orgId,
              'message': cleanMsg,
              'sender': sender,
              'urgent': true,
              'target_mode': targetMode,
              'target_site_ids': targetSiteIds,
              'target_employee_ids': targetEmployeeIds,
              'excluded_employee_ids': excludedEmployeeIds,
              if (targetSummary != null) 'target_summary': targetSummary,
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final decoded = Map<String, dynamic>.from(jsonDecode(resp.body));
        final fcmObj = decoded['fcm'];
        decoded['fcm_sent'] = (fcmObj is Map && fcmObj['sent'] == true) || decoded['fcm_sent'] == true;
        return decoded;
      }
    } catch (_) {
      // Fallback automatique Supabase si Vercel /api/broadcast renvoie 404 ou hors-ligne
    }

    // 2. Fallback direct Supabase REST avec calcul exact des destinataires ciblés
    List<String>? resolvedTargetIds;
    if (targetMode == 'SITES' || (targetMode == 'CUSTOM') || excludedEmployeeIds.isNotEmpty) {
      if (targetMode == 'CUSTOM' && targetEmployeeIds.isNotEmpty) {
        resolvedTargetIds = targetEmployeeIds.where((id) => !excludedEmployeeIds.contains(id)).toList();
      } else {
        final empResp = await http
            .get(
              Uri.parse('$_supabaseUrl/rest/v1/pointage_employees?org_id=eq.$orgId&is_active=eq.true&select=id,default_establishment_id'),
              headers: _headers,
            )
            .timeout(const Duration(seconds: 8));
        if (empResp.statusCode == 200) {
          final empRows = jsonDecode(empResp.body) as List<dynamic>;
          resolvedTargetIds = empRows
              .where((e) {
                final id = e['id']?.toString() ?? '';
                if (excludedEmployeeIds.contains(id)) return false;
                if (targetMode == 'SITES') {
                  return targetSiteIds.contains(e['default_establishment_id']?.toString() ?? '');
                }
                return targetEmployeeIds.isEmpty || targetEmployeeIds.contains(id);
              })
              .map((e) => e['id'].toString())
              .toList();
        }
      }
    }

    final orgResp = await http
        .get(
          Uri.parse('$_supabaseUrl/rest/v1/pointage_organizations?id=eq.$orgId&select=id,security_config&limit=1'),
          headers: _headers,
        )
        .timeout(const Duration(seconds: 8));
    if (orgResp.statusCode != 200) {
      throw Exception('Impossible de contacter Supabase (${orgResp.statusCode}).');
    }
    final rows = jsonDecode(orgResp.body) as List<dynamic>;
    if (rows.isEmpty) {
      throw Exception('Organisation introuvable.');
    }
    final rawSc = rows.first['security_config'];
    final existingConfig = rawSc is Map ? Map<String, dynamic>.from(rawSc) : <String, dynamic>{};
    final existingHistory = existingConfig['broadcast_history'] is List
        ? List<dynamic>.from(existingConfig['broadcast_history'])
        : <dynamic>[];

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final announcement = {
      'id': 'bcast-${DateTime.now().microsecondsSinceEpoch}',
      'message': cleanMsg,
      'sender': sender,
      'sent_at': nowIso,
      'urgent': true,
      'target_mode': targetMode,
      'target_employee_ids': resolvedTargetIds,
      'target_summary': targetSummary ??
          (resolvedTargetIds == null ? 'Toute l\'équipe' : '${resolvedTargetIds.length} collaborateur(s) ciblé(s)'),
    };

    final nextConfig = {
      ...existingConfig,
      'latest_broadcast': announcement,
      'broadcast_history': [announcement, ...existingHistory].take(15).toList(),
    };

    final patchResp = await http
        .patch(
          Uri.parse('$_supabaseUrl/rest/v1/pointage_organizations?id=eq.$orgId'),
          headers: _headers,
          body: jsonEncode({'security_config': nextConfig}),
        )
        .timeout(const Duration(seconds: 10));
    if (patchResp.statusCode < 200 || patchResp.statusCode >= 300) {
      throw Exception('Erreur enregistrement annonce (${patchResp.statusCode}).');
    }

    await recordAuditEvent(
      orgId: orgId,
      eventType: 'EMERGENCY_BROADCAST_SENT',
      severity: 'WARNING',
      details: {
        'broadcast_id': announcement['id'],
        'message_preview': cleanMsg,
        'target_mode': targetMode,
        'target_summary': announcement['target_summary'],
      },
    );

    return {
      'success': true,
      'delivery_mode': 'supabase_live_sync',
      'fcm_sent': false,
      'broadcast': announcement,
    };
  }

  /// Acquitte/ferme une ou toutes les alertes anti-fraude (sans effacer le journal d'audit SHA-256).
  Future<bool> dismissFraudAlert({
    required String orgId,
    String? employeeId,
    bool dismissAll = false,
    String managerName = 'Direction',
  }) async {
    try {
      final resp = await http
          .post(
            Uri.parse('$_apiBaseUrl/api/fraud/dismiss'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'org_id': orgId,
              if (employeeId != null && employeeId.isNotEmpty) 'employee_id': employeeId,
              'dismiss_all': dismissAll,
              'manager_name': managerName,
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        return true;
      }
    } catch (_) {}

    // Fallback direct Supabase REST
    try {
      final orgResp = await http
          .get(Uri.parse('$_supabaseUrl/rest/v1/pointage_organizations?id=eq.$orgId&select=id,security_config&limit=1'), headers: _headers)
          .timeout(const Duration(seconds: 8));
      if (orgResp.statusCode != 200) return false;
      final rows = jsonDecode(orgResp.body) as List<dynamic>;
      if (rows.isEmpty) return false;
      final rawSc = rows.first['security_config'];
      final sc = rawSc is Map ? Map<String, dynamic>.from(rawSc) : <String, dynamic>{};
      final ackMap = sc['acknowledged_fraud_employees'] is Map
          ? Map<String, dynamic>.from(sc['acknowledged_fraud_employees'])
          : <String, dynamic>{};
      final nowIso = DateTime.now().toUtc().toIso8601String();
      if (dismissAll) {
        sc['acknowledged_all_fraud_before'] = nowIso;
      } else if (employeeId != null && employeeId.isNotEmpty) {
        ackMap[employeeId] = nowIso;
      }
      sc['acknowledged_fraud_employees'] = ackMap;

      final patchResp = await http
          .patch(
            Uri.parse('$_supabaseUrl/rest/v1/pointage_organizations?id=eq.$orgId'),
            headers: _headers,
            body: jsonEncode({'security_config': sc}),
          )
          .timeout(const Duration(seconds: 8));
      if (patchResp.statusCode >= 200 && patchResp.statusCode < 300) {
        await recordAuditEvent(
          orgId: orgId,
          eventType: 'FRAUD_ALERT_ACKNOWLEDGED',
          severity: 'INFO',
          details: {
            'dismiss_all': dismissAll,
            'target_employee_id': employeeId,
            'manager_name': managerName,
            'acknowledged_at': nowIso,
          },
        );
        return true;
      }
    } catch (_) {}
    return false;
  }

  /// Charge le classement ponctualité (API Vercel ou calcul direct Supabase en fallback).
  Future<Map<String, dynamic>> fetchLeaderboard({
    required String orgId,
    String period = 'month',
    String? customStart,
    String? customEnd,
    String siteId = 'ALL',
  }) async {
    final params = <String, String>{
      'org_id': orgId,
      'period': period,
      if (customStart != null && customStart.isNotEmpty) 'start': customStart,
      if (customEnd != null && customEnd.isNotEmpty) 'end': customEnd,
      if (siteId.isNotEmpty && siteId != 'ALL') 'site_id': siteId,
    };
    final query = params.entries.map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}').join('&');

    try {
      final resp = await http
          .get(Uri.parse('$_apiBaseUrl/api/leaderboard?$query'))
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map && decoded['success'] == true) {
          return Map<String, dynamic>.from(decoded);
        }
      }
    } catch (_) {}

    // Fallback direct Supabase REST aligné V2 (4 grades, 3 zones d'arrivée, critères dynamiques, malus illimité)
    final nowUtc = DateTime.now().toUtc();
    final today = DateTime.utc(nowUtc.year, nowUtc.month, nowUtc.day);
    DateTime start = DateTime.utc(today.year, today.month, 1);
    DateTime end = today;
    switch (period) {
      case 'today':
        start = today;
        end = today;
        break;
      case 'yesterday':
        start = today.subtract(const Duration(days: 1));
        end = start;
        break;
      case 'week':
        start = today.subtract(Duration(days: today.weekday - 1));
        end = today;
        break;
      case 'year':
        start = DateTime.utc(today.year, 1, 1);
        end = today;
        break;
      case 'custom':
        final ps = DateTime.tryParse(customStart ?? '');
        final pe = DateTime.tryParse(customEnd ?? '');
        start = ps != null ? DateTime.utc(ps.year, ps.month, ps.day) : today;
        end = pe != null ? DateTime.utc(pe.year, pe.month, pe.day) : start;
        if (end.isBefore(start)) {
          final t = start;
          start = end;
          end = t;
        }
        if (end.isAfter(today)) end = today;
        break;
    }

    final spanDays = end.difference(start).inDays;
    DateTime prevStart = start;
    DateTime prevEnd = end;
    if (period == 'week') {
      prevStart = start.subtract(const Duration(days: 7));
      prevEnd = end.subtract(const Duration(days: 7));
    } else if (period == 'month') {
      final pmY = start.month == 1 ? start.year - 1 : start.year;
      final pmM = start.month == 1 ? 12 : start.month - 1;
      final prevLastDay = DateTime.utc(pmY, pmM + 1, 0).day;
      prevStart = DateTime.utc(pmY, pmM, 1);
      prevEnd = DateTime.utc(pmY, pmM, end.day > prevLastDay ? prevLastDay : end.day);
    } else if (period == 'year') {
      prevStart = DateTime.utc(start.year - 1, 1, 1);
      prevEnd = DateTime.utc(end.year - 1, end.month, end.day);
    } else {
      prevEnd = start.subtract(const Duration(days: 1));
      prevStart = prevEnd.subtract(Duration(days: spanDays));
    }

    final prevStartIso = DateTime.utc(prevStart.year, prevStart.month, prevStart.day, 0, 0, 0).toIso8601String();
    final endIso = DateTime.utc(end.year, end.month, end.day, 23, 59, 59).toIso8601String();
    final res = await Future.wait([
      http.get(Uri.parse('$_supabaseUrl/rest/v1/pointage_organizations?id=eq.$orgId&select=security_config&limit=1'), headers: _headers),
      http.get(Uri.parse('$_supabaseUrl/rest/v1/pointage_employees?org_id=eq.$orgId&is_active=eq.true&select=*'), headers: _headers),
      http.get(Uri.parse('$_supabaseUrl/rest/v1/pointage_schedules?org_id=eq.$orgId&is_active=eq.true&select=*'), headers: _headers),
      http.get(
        Uri.parse('$_supabaseUrl/rest/v1/pointage_logs?org_id=eq.$orgId&recorded_at_utc=gte.$prevStartIso&recorded_at_utc=lte.$endIso&select=id,employee_id,punch_type,status,late_minutes,recorded_at_utc&limit=10000'),
        headers: _headers,
      ),
    ]);

    Map<String, dynamic> secCfg = {};
    if (res[0].statusCode == 200) {
      final list = jsonDecode(res[0].body) as List<dynamic>;
      if (list.isNotEmpty && list.first['security_config'] is Map) {
        secCfg = Map<String, dynamic>.from(list.first['security_config']);
      }
    }
    final employees = res[1].statusCode == 200 ? List<Map<String, dynamic>>.from(jsonDecode(res[1].body)) : <Map<String, dynamic>>[];
    final schedules = res[2].statusCode == 200 ? List<Map<String, dynamic>>.from(jsonDecode(res[2].body)) : <Map<String, dynamic>>[];
    final allLogs = res[3].statusCode == 200 ? List<Map<String, dynamic>>.from(jsonDecode(res[3].body)) : <Map<String, dynamic>>[];

    final trackBreaks = secCfg['leaderboard_track_breaks'] == true;
    final trackDeparture = secCfg['leaderboard_track_departure'] == true;
    final holidays = <String>{};
    if (secCfg['holidays'] is List) {
      for (final h in secCfg['holidays']) {
        final d = (h is Map ? h['date']?.toString() : null) ?? '';
        if (d.length >= 10) holidays.add(d.substring(0, 10));
      }
    }
    final approvedLeaves = (secCfg['approved_leaves'] is List ? secCfg['approved_leaves'] as List : const [])
        .whereType<Map>()
        .where((l) => (l['status']?.toString() ?? 'APPROVED').toUpperCase() != 'CANCELLED')
        .toList();
    final activeMissions = (secCfg['missions'] is List ? secCfg['missions'] as List : const [])
        .whereType<Map>()
        .where((m) => m['is_active'] != false)
        .toList();

    bool isDateInLeave(String empId, String dk) {
      for (final lv in approvedLeaves) {
        final te = lv['employee_id']?.toString() ?? '';
        if (lv['applies_to_all'] != true && te != 'ALL' && te != empId) continue;
        final sd = lv['start_date']?.toString() ?? '';
        final ed = lv['end_date']?.toString() ?? sd;
        if (sd.length >= 10 && dk.compareTo(sd.substring(0, 10)) >= 0 && dk.compareTo(ed.substring(0, 10)) <= 0) {
          return true;
        }
      }
      return false;
    }

    Map? missionForEmpDate(String empId, String dk) {
      for (final m in activeMissions) {
        final sd = m['start_date']?.toString() ?? '';
        final ed = m['end_date']?.toString() ?? sd;
        if (sd.length < 10 || dk.compareTo(sd.substring(0, 10)) < 0 || dk.compareTo(ed.substring(0, 10)) > 0) continue;
        if (m['assign_all'] == true) return m;
        final ids = (m['employee_ids'] is List ? m['employee_ids'] as List : const []).map((e) => e.toString()).toSet();
        if (ids.contains(empId)) return m;
      }
      return null;
    }
    final schedMap = {for (final s in schedules) if (s['id'] != null) s['id'].toString(): s};
    final scopedEmps = siteId != 'ALL'
        ? employees.where((e) => e['default_establishment_id']?.toString() == siteId).toList()
        : employees;

    int parseMin(String? v, int fb) {
      if (v == null || v.trim().isEmpty) return fb;
      final parts = v.trim().split(':');
      final h = int.tryParse(parts[0]);
      final m = parts.length > 1 ? int.tryParse(parts[1]) : 0;
      return (h != null && m != null) ? h * 60 + m : fb;
    }

    String normPunch(dynamic raw) {
      final s = (raw?.toString() ?? '').trim().toUpperCase();
      if (s == 'CHECK_IN' || s == 'CHECKIN' || s == 'IN') return 'CHECK_IN';
      if (s == 'CHECK_OUT' || s == 'CHECKOUT' || s == 'OUT') return 'CHECK_OUT';
      if (s == 'BREAK_START' || s == 'BREAKSTART' || s == 'BREAK') return 'BREAK_START';
      if (s == 'BREAK_END' || s == 'BREAKEND') return 'BREAK_END';
      return 'OTHER';
    }

    List<Map<String, dynamic>> scoreWindow(DateTime wStart, DateTime wEnd, List<Map<String, dynamic>> wLogs) {
      final byEmpDay = <String, Map<String, List<Map<String, dynamic>>>>{};
      for (final l in wLogs) {
        final eid = l['employee_id']?.toString() ?? '';
        final dt = DateTime.tryParse(l['recorded_at_utc']?.toString() ?? '')?.toUtc();
        if (eid.isEmpty || dt == null) continue;
        final dk = '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
        byEmpDay.putIfAbsent(eid, () => {}).putIfAbsent(dk, () => []).add({...l, '_dt': dt, '_min': dt.hour * 60 + dt.minute});
      }
      final todayDk = '${nowUtc.year}-${nowUtc.month.toString().padLeft(2, '0')}-${nowUtc.day.toString().padLeft(2, '0')}';
      final nowMin = nowUtc.hour * 60 + nowUtc.minute;

      final list = scopedEmps.map((emp) {
        final empId = emp['id'].toString();
        final sched = schedMap[emp['schedule_id']?.toString() ?? ''];
        final workDays = (sched?['working_days'] is List && (sched!['working_days'] as List).isNotEmpty)
            ? (sched['working_days'] as List).map((e) => (e as num).toInt()).toSet()
            : {1, 2, 3, 4, 5};
        final baseCat = sched?['category']?.toString().trim() ?? '';
        final baseStartMin = parseMin(sched?['morning_start']?.toString(), 8 * 60);
        final baseTol = (sched?['tolerance_minutes'] as num?)?.toInt() ?? 15;
        final baseLunchStart = parseMin((sched?['lunch_start'] ?? sched?['morning_end'])?.toString(), 12 * 60);
        final baseLunchEnd = parseMin((sched?['lunch_end'] ?? sched?['afternoon_start'])?.toString(), 14 * 60);
        final baseEndMin = parseMin(sched?['afternoon_end']?.toString(), 17 * 60);
        final empDays = byEmpDay[empId] ?? {};

        int expectedDays = 0, presentDays = 0, excusedLeaveDays = 0, onTime = 0, exactOnTime = 0, inTolerance = 0, totalEarlyMins = 0, late = 0, lateMins = 0;
        int brkIssues = 0, missingBrks = 0, brkOverMins = 0, earlyDepCount = 0, missingCheckouts = 0, earlyDepMins = 0;
        double weightedPunc = 0.0, expectedHrsAccum = 0.0;

        DateTime cur = DateTime.utc(wStart.year, wStart.month, wStart.day);
        final lim = DateTime.utc(wEnd.year, wEnd.month, wEnd.day);
        while (!cur.isAfter(lim)) {
          final dk = '${cur.year}-${cur.month.toString().padLeft(2, '0')}-${cur.day.toString().padLeft(2, '0')}';
          final dayLogs = empDays[dk];
          final mission = missionForEmpDate(empId, dk);
          final onLeave = isDateInLeave(empId, dk);
          final isWd = (workDays.contains(cur.weekday) || mission != null) && !holidays.contains(dk);

          if (onLeave && (dayLogs == null || dayLogs.isEmpty)) {
            if (isWd) excusedLeaveDays++;
            cur = cur.add(const Duration(days: 1));
            continue;
          }

          final cat = (mission?['category']?.toString() ?? baseCat).trim();
          final startMin = parseMin(mission?['morning_start']?.toString(), baseStartMin);
          final tol = (mission?['tolerance_minutes'] as num?)?.toInt() ?? baseTol;
          final lunchStartMin = parseMin(mission?['lunch_start']?.toString(), baseLunchStart);
          final lunchEndMin = parseMin(mission?['lunch_end']?.toString(), baseLunchEnd);
          final endMin = parseMin(mission?['afternoon_end']?.toString(), baseEndMin);
          final hasSplitBreak = cat != 'Continu' && cat != 'Arrivée seule' && cat != 'Départ seul' && lunchEndMin > lunchStartMin;
          final plannedBrkDur = (lunchEndMin - lunchStartMin) > 15 ? (lunchEndMin - lunchStartMin) : 15;
          final dayHrs = ((endMin - startMin - (hasSplitBreak ? plannedBrkDur : 0)) / 60.0).clamp(1.0, 16.0);

          if (isWd) {
            expectedDays++;
            expectedHrsAccum += dayHrs;
          }
          if (dayLogs != null && dayLogs.isNotEmpty) {
            presentDays++;
            dayLogs.sort((a, b) => (a['_dt'] as DateTime).compareTo(b['_dt'] as DateTime));
            final ci = dayLogs.firstWhere((l) => normPunch(l['punch_type']) == 'CHECK_IN', orElse: () => dayLogs.first);
            final inMin = ci['_min'] as int;
            final st = ci['status']?.toString().toUpperCase() ?? '';
            double arrCredit = 0.0;
            if (inMin <= startMin && st != 'LATE') {
              arrCredit = 1.0;
              exactOnTime++;
              onTime++;
              final eDiff = startMin - inMin;
              if (eDiff > 0) totalEarlyMins += eDiff > 30 ? 30 : eDiff;
            } else if (inMin <= startMin + tol && st != 'LATE') {
              arrCredit = 0.8;
              inTolerance++;
              onTime++;
            } else {
              late++;
              final recLate = (ci['late_minutes'] as num?)?.toInt() ?? 0;
              final diff = inMin - (startMin + tol);
              lateMins += recLate > 0 ? recLate : (diff > 0 ? diff : 1);
            }

            final brkClosed = dk.compareTo(todayDk) < 0 || (dk == todayDk && nowMin >= lunchEndMin + 30);
            final evalBrk = trackBreaks && hasSplitBreak && brkClosed;
            double brkCredit = 1.0;
            if (evalBrk) {
              final brkOut = dayLogs.cast<Map<String, dynamic>?>().firstWhere((l) => normPunch(l?['punch_type']) == 'BREAK_START', orElse: () => null);
              final brkIn = dayLogs.reversed.cast<Map<String, dynamic>?>().firstWhere((l) => normPunch(l?['punch_type']) == 'BREAK_END', orElse: () => null);
              if (brkOut != null && brkIn != null) {
                final bOutMin = brkOut['_min'] as int;
                final bInMin = brkIn['_min'] as int;
                final eLeave = (lunchStartMin - bOutMin) > 0 ? (lunchStartMin - bOutMin) : 0;
                final lBack = (bInMin - lunchEndMin) > 0 ? (bInMin - lunchEndMin) : 0;
                final exDur = ((bInMin - bOutMin) - plannedBrkDur) > 0 ? ((bInMin - bOutMin) - plannedBrkDur) : 0;
                final over = (eLeave + lBack) > exDur ? (eLeave + lBack) : exDur;
                if (over <= 0) {
                  brkCredit = 1.0;
                } else if (over <= 5) {
                  brkCredit = 0.75;
                  brkOverMins += over;
                } else {
                  brkCredit = 0.0;
                  brkIssues++;
                  brkOverMins += over;
                }
              } else {
                brkCredit = 0.0;
                missingBrks++;
                brkOverMins += brkOut != null ? 45 : 30;
              }
            }

            final shiftClosed = dk.compareTo(todayDk) < 0 || (dk == todayDk && nowMin >= endMin + 30);
            final evalDep = trackDeparture && shiftClosed;
            double depCredit = 1.0;
            if (evalDep) {
              final co = dayLogs.reversed.cast<Map<String, dynamic>?>().firstWhere((l) => normPunch(l?['punch_type']) == 'CHECK_OUT', orElse: () => null);
              if (co != null) {
                final outMin = co['_min'] as int;
                if (outMin >= endMin) {
                  depCredit = 1.0;
                } else {
                  depCredit = 0.0;
                  earlyDepCount++;
                  earlyDepMins += (endMin - outMin) > 0 ? (endMin - outMin) : 1;
                }
              } else {
                depCredit = 0.0;
                missingCheckouts++;
                earlyDepMins += 60;
              }
            }

            double dayCredit = arrCredit;
            if (evalBrk && evalDep) {
              dayCredit = arrCredit * 0.50 + brkCredit * 0.20 + depCredit * 0.30;
            } else if (evalDep) {
              dayCredit = arrCredit * 0.60 + depCredit * 0.40;
            } else if (evalBrk) {
              dayCredit = arrCredit * 0.65 + brkCredit * 0.35;
            }
            weightedPunc += dayCredit;
          }
          cur = cur.add(const Duration(days: 1));
        }

        final dailyHrs = expectedDays > 0 ? (expectedHrsAccum / expectedDays) : ((baseEndMin - baseStartMin) / 60.0).clamp(1.0, 16.0);
        final effExpected = expectedDays > presentDays ? expectedDays : presentDays;
        final absentDays = expectedDays > presentDays ? expectedDays - presentDays : 0;
        final attRate = effExpected > 0 ? ((presentDays / effExpected) * 100).round().clamp(0, 100) : 100;
        final puncRate = effExpected > 0 ? ((weightedPunc / effExpected) * 100).round().clamp(0, 100) : (excusedLeaveDays > 0 ? 100 : 0);
        final extraPenaltyMins = lateMins + brkOverMins + earlyDepMins;
        final totalLostMins = extraPenaltyMins + absentDays * (dailyHrs * 60).round();
        final absHours = (((absentDays * dailyHrs) + (extraPenaltyMins / 60.0)) * 10).round() / 10.0;
        final malus = effExpected > 0 ? totalLostMins / (2.0 * effExpected) : 0.0;
        final rawTrophies = effExpected > 0 ? (puncRate * 0.85 + attRate * 0.15 - malus).round() : 0;
        final trophies = rawTrophies > 100 ? 100 : rawTrophies;
        final league = (presentDays <= 0 || puncRate < 75 || trophies < 75)
            ? 'Hors cadence'
            : (puncRate >= 100 && trophies >= 100)
                ? 'Irréprochable'
                : (puncRate >= 90 && trophies >= 90 ? 'Exemplaire' : 'Régulier');
        final avgEarlyMins = exactOnTime > 0 ? (totalEarlyMins / exactOnTime).round() : 0;

        return {
          'rank': 0,
          'prev_rank': 0,
          'rank_delta': 0,
          'employee_id': empId,
          'full_name': emp['full_name']?.toString() ?? 'Collaborateur',
          'matricule': emp['employee_matricule']?.toString() ?? '',
          'establishment_id': emp['default_establishment_id']?.toString() ?? '',
          'expected_days': expectedDays,
          'present_days': presentDays,
          'excused_leave_days': excusedLeaveDays,
          'on_time_count': onTime,
          'exact_on_time_days': exactOnTime,
          'in_tolerance_days': inTolerance,
          'avg_early_minutes': avgEarlyMins,
          'total_early_minutes': totalEarlyMins,
          'late_count': late,
          'absent_days': absentDays,
          'late_minutes': lateMins,
          'break_issue_count': brkIssues,
          'missing_break_count': missingBrks,
          'break_overshoot_minutes': brkOverMins,
          'early_departure_count': earlyDepCount,
          'missing_checkout_count': missingCheckouts,
          'early_departure_minutes': earlyDepMins,
          'absence_hours': absHours,
          'punctuality_rate': puncRate,
          'attendance_rate': attRate,
          'trophies': trophies,
          'league': league,
        };
      }).toList();

      list.sort((a, b) {
        final t = (b['trophies'] as int).compareTo(a['trophies'] as int);
        if (t != 0) return t;
        final p = (b['punctuality_rate'] as int).compareTo(a['punctuality_rate'] as int);
        if (p != 0) return p;
        final ab = (a['absent_days'] as int).compareTo(b['absent_days'] as int);
        if (ab != 0) return ab;
        final la = (a['late_minutes'] as int) + (a['break_overshoot_minutes'] as int) + (a['early_departure_minutes'] as int);
        final lb = (b['late_minutes'] as int) + (b['break_overshoot_minutes'] as int) + (b['early_departure_minutes'] as int);
        if (la != lb) return la.compareTo(lb);
        final ex = (b['exact_on_time_days'] as int).compareTo(a['exact_on_time_days'] as int);
        if (ex != 0) return ex;
        return (b['total_early_minutes'] as int).compareTo(a['total_early_minutes'] as int);
      });
      for (int i = 0; i < list.length; i++) {
        list[i]['rank'] = i + 1;
      }
      return list;
    }

    final startBoundary = DateTime.utc(start.year, start.month, start.day, 0, 0, 0);
    final prevEndBoundary = DateTime.utc(prevEnd.year, prevEnd.month, prevEnd.day, 23, 59, 59, 999);
    final currentLogs = <Map<String, dynamic>>[];
    final prevLogs = <Map<String, dynamic>>[];
    for (final l in allLogs) {
      final dt = DateTime.tryParse(l['recorded_at_utc']?.toString() ?? '')?.toUtc();
      if (dt == null) continue;
      if (!dt.isBefore(startBoundary)) currentLogs.add(l);
      if (!dt.isAfter(prevEndBoundary)) prevLogs.add(l);
    }

    final rankings = scoreWindow(start, end, currentLogs);
    final prevRankings = scoreWindow(prevStart, prevEnd, prevLogs);
    final prevMap = {for (final p in prevRankings) p['employee_id'].toString(): p['rank'] as int};
    for (final r in rankings) {
      final pr = prevMap[r['employee_id'].toString()] ?? (r['rank'] as int);
      r['prev_rank'] = pr;
      r['rank_delta'] = pr - (r['rank'] as int);
    }

    return {
      'success': true,
      'leaderboard_enabled': secCfg['leaderboard_enabled'] != false,
      'criteria': {
        'track_arrival': true,
        'track_breaks': trackBreaks,
        'track_departure': trackDeparture,
      },
      'period': period,
      'rankings': rankings,
    };
  }

  /// Sauvegarde la liste des Missions & Activités Terrain et envoie les convocations FCM ciblées.
  Future<void> saveMissionsAndNotify({
    required String orgId,
    required Map<String, dynamic> securityConfig,
    required List<Map<String, dynamic>> missions,
    Map<String, dynamic>? notifyMission,
    required String managerName,
    String auditEvent = 'MISSION_SAVED',
  }) async {
    await updateSecurityConfig(
      orgId: orgId,
      securityConfig: {
        ...securityConfig,
        'missions': missions,
      },
      auditEvent: auditEvent,
    );

    if (notifyMission != null) {
      bool backendNotified = false;
      try {
        final resp = await http
            .post(
              Uri.parse('$_apiBaseUrl/api/missions/notify'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'org_id': orgId,
                'mission_id': notifyMission['id'],
                'title': notifyMission['title'],
                'site_name': notifyMission['site_name'],
                'start_date': notifyMission['start_date'],
                'end_date': notifyMission['end_date'],
                'morning_start': notifyMission['morning_start'],
                'assign_all': notifyMission['assign_all'] == true,
                'employee_ids': notifyMission['employee_ids'] ?? [],
                'sender': managerName,
              }),
            )
            .timeout(const Duration(seconds: 8));
        backendNotified = resp.statusCode >= 200 && resp.statusCode < 300;
      } catch (_) {}

      if (!backendNotified) {
        final empIds = List<String>.from(
          (notifyMission['employee_ids'] as List<dynamic>? ?? []).map((e) => e.toString()),
        );
        await sendBroadcastPush(
          orgId: orgId,
          sender: managerName,
          message:
              'Convocation Mission « ${notifyMission['title']} » : rendez-vous à ${notifyMission['site_name']} du ${notifyMission['start_date']} au ${notifyMission['end_date']} à ${notifyMission['morning_start']}.',
          targetMode: notifyMission['assign_all'] == true ? 'ALL' : 'CUSTOM',
          targetEmployeeIds: empIds,
          targetSummary: notifyMission['assign_all'] == true
              ? 'Mission (Toute l\'entreprise)'
              : 'Mission (${empIds.length} convoqué(s))',
        );
      }
    }
  }

  Future<void> updateSecurityConfig({
    required String orgId,
    String? newName,
    String? newOrgCode,
    required Map<String, dynamic> securityConfig,
    String auditEvent = 'ORG_SECURITY_UPDATED',
  }) async {
    final body = <String, dynamic>{'security_config': securityConfig};
    if (newName != null && newName.trim().isNotEmpty) body['name'] = newName.trim();
    if (newOrgCode != null && newOrgCode.trim().isNotEmpty) body['org_code'] = newOrgCode.trim().toUpperCase();

    final resp = await http.patch(
      Uri.parse('$_supabaseUrl/rest/v1/pointage_organizations?id=eq.$orgId'),
      headers: _headers,
      body: jsonEncode(body),
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Erreur mise à jour organisation (${resp.statusCode})');
    }
    await recordAuditEvent(orgId: orgId, eventType: auditEvent, details: {'org_code': body['org_code']});
  }

  Future<String> downloadBackupJson(String orgId) async {
    try {
      final resp = await http
          .get(Uri.parse('$_apiBaseUrl/api/backup/export?org_id=${Uri.encodeQueryComponent(orgId)}'))
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        return resp.body;
      }
    } catch (_) {}

    // Fallback direct Supabase si /api/backup/export est indisponible
    final snap = await loadDashboardSnapshot(
      orgId: orgId,
      startDate: DateTime.now().subtract(const Duration(days: 90)),
      endDate: DateTime.now(),
    );
    return const JsonEncoder.withIndent('  ').convert({
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'org_id': orgId,
      'organization': snap['org'],
      'establishments': snap['sites'],
      'employees': snap['employees'],
      'schedules': snap['schedules'],
      'logs_90d': snap['logs'],
      'justifications': snap['justifications'],
    });
  }

  static String generateCanonicalOrgCode(String orgName) {
    const stopWords = {'DE', 'DU', 'DES', 'LE', 'LA', 'LES', 'ET', 'AU', 'AUX', 'OF', 'THE', 'AND', 'SARL', 'SA', 'SAS', 'ONG'};
    final words = orgName
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), '')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty && !stopWords.contains(w.toUpperCase()))
        .toList();
    String initials = words.isEmpty
        ? 'PRO'
        : (words.length == 1
            ? words.first.substring(0, words.first.length >= 3 ? 3 : words.first.length).toUpperCase()
            : words.map((w) => w[0]).join().substring(0, words.length >= 4 ? 4 : words.length).toUpperCase());
    if (initials.length < 2) {
      initials = ('${initials}PRO').substring(0, 3);
    }
    const charset = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
    final rng = Random.secure();
    final entropy = List.generate(5, (_) => charset[rng.nextInt(charset.length)]).join();
    return 'ORG-$entropy-$initials';
  }
}
