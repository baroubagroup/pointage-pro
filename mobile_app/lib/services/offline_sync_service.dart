import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import '../models/employee_session.dart';
import '../models/punch_model.dart';
import 'face_recognition_service.dart';

class PendingApprovalException implements Exception {
  final String orgName;
  final String fullName;
  final String matricule;

  PendingApprovalException({
    required this.orgName,
    required this.fullName,
    required this.matricule,
  });

  @override
  String toString() =>
      "Demande envoyée à $orgName ($fullName • $matricule). En attente d'approbation par le Gérant.";
}

class OfflineSyncService {
  static final OfflineSyncService _instance = OfflineSyncService._internal();
  factory OfflineSyncService() => _instance;
  OfflineSyncService._internal();

  static final Random _secureRand = Random.secure();
  static const String _tokenAlphabet = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';

  static String generateSecureEnrollmentToken() {
    final chars = List<String>.generate(
      12,
      (_) => _tokenAlphabet[_secureRand.nextInt(_tokenAlphabet.length)],
    ).join();
    return 'WTL-${chars.substring(0, 4)}-${chars.substring(4, 8)}-${chars.substring(8, 12)}';
  }

  Database? _db;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  // Configuration Supabase Direct REST (mutable pour bascule distante Anti-Blocage)
  static const String _defaultSupabaseUrl = "https://ylrnxuphtaoazlhlmnsd.supabase.co";
  static const String _defaultApiKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Inlscm54dXBodGFvYXpsaGxtbnNkIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODYzMDc3NDgsImV4cCI6MjEwMTg4Mzc0OH0._F9Kr-vgD_nahWhVfYJDhP8xRhDw_HyukIHWw5yOC8g";
  static const String _defaultApiBaseUrl = "https://watillo-pro.vercel.app";
  static const String _githubBootstrapUrl = "https://raw.githubusercontent.com/baroubagroup/pointage-pro/master/remote_bootstrap.json";

  String _supabaseUrl = _defaultSupabaseUrl;
  String _apiKey = _defaultApiKey;
  String _backupSupabaseUrl = "";
  String _backupSupabaseAnonKey = "";
  String _apiBaseUrl = _defaultApiBaseUrl;

  String get supabaseUrl => _supabaseUrl;
  String get supabaseAnonKey => _apiKey;
  String get apiBaseUrl => _apiBaseUrl;

  final _pendingCountController = StreamController<int>.broadcast();
  Stream<int> get pendingCountStream => _pendingCountController.stream;

  /// Notifieur réactif pour synchroniser instantanément la photo de profil entre ProfilTab et ClockInScreen.
  final ValueNotifier<String?> localProfilePhotoNotifier = ValueNotifier<String?>(null);

  /// Notifieur réactif contrôlé par le Gérant (active/désactive l'onglet Classement en direct).
  final ValueNotifier<bool> leaderboardEnabledNotifier = ValueNotifier<bool>(true);

  Map<String, String> get _headers => {
    "Content-Type": "application/json",
    "apikey": _apiKey,
    "Authorization": "Bearer $_apiKey",
    "Prefer": "return=representation",
  };

  Future<void> initialize() async {
    _db = await _initDatabase();
    await _loadRemoteConfigFromSqlite();
    await _updatePendingCount();
    refreshRemoteConfig().catchError((_) => false);

    // Écoute automatique des changements de connexion
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((results) {
      bool hasConnection = results.any((r) => r != ConnectivityResult.none);
      if (hasConnection) {
        refreshRemoteConfig().catchError((_) => false);
        syncPendingPunches();
      }
    });
  }

  void dispose() {
    _connectivitySubscription?.cancel();
    _pendingCountController.close();
  }

  Future<void> _ensureMetaTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_meta (
        meta_key TEXT PRIMARY KEY,
        meta_value TEXT NOT NULL
      )
    ''');
  }

  Future<void> _ensureTableColumns(Database db, String tableName) async {
    try {
      final info = await db.rawQuery('PRAGMA table_info($tableName)');
      final cols = info.map((r) => r['name']?.toString()).toSet();
      if (!cols.contains('org_id')) {
        await db.execute("ALTER TABLE $tableName ADD COLUMN org_id TEXT");
      }
      if (!cols.contains('org_name')) {
        await db.execute("ALTER TABLE $tableName ADD COLUMN org_name TEXT");
      }
      if (!cols.contains('org_code')) {
        await db.execute("ALTER TABLE $tableName ADD COLUMN org_code TEXT");
      }
      if (!cols.contains('schedule_category')) {
        await db.execute("ALTER TABLE $tableName ADD COLUMN schedule_category TEXT DEFAULT 'Continu'");
      }
      if (!cols.contains('weekly_hours')) {
        await db.execute("ALTER TABLE $tableName ADD COLUMN weekly_hours REAL DEFAULT 40.0");
      }
      if (!cols.contains('schedule_day_overrides')) {
        await db.execute("ALTER TABLE $tableName ADD COLUMN schedule_day_overrides TEXT DEFAULT '{}'");
      }
      if (!cols.contains('active_missions')) {
        await db.execute("ALTER TABLE $tableName ADD COLUMN active_missions TEXT DEFAULT '[]'");
      }
    } catch (_) {}
  }

  Future<void> _ensureMembershipsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS employee_memberships (
        id TEXT PRIMARY KEY,
        org_id TEXT,
        org_name TEXT,
        org_code TEXT,
        full_name TEXT NOT NULL,
        phone TEXT,
        role TEXT NOT NULL,
        enrollment_token TEXT NOT NULL,
        establishment_id TEXT NOT NULL,
        establishment_name TEXT NOT NULL,
        bound_device_id TEXT,
        device_model TEXT,
        employee_matricule TEXT,
        face_embedding_vector TEXT,
        face_update_count INTEGER DEFAULT 0,
        establishment_lat REAL,
        establishment_lng REAL,
        establishment_radius REAL,
        schedule_id TEXT,
        schedule_name TEXT,
        schedule_category TEXT,
        weekly_hours REAL,
        schedule_day_overrides TEXT,
        active_missions TEXT,
        working_days TEXT,
        morning_start TEXT,
        morning_end TEXT,
        lunch_start TEXT,
        lunch_end TEXT,
        afternoon_start TEXT,
        afternoon_end TEXT,
        tolerance_minutes INTEGER,
        joined_at_ms INTEGER DEFAULT 0
      )
    ''');
  }

  Future<void> _migrateLegacySessionToMemberships(Database db) async {
    try {
      final legacyRows = await db.query('employee_session');
      if (legacyRows.isEmpty) return;
      for (final row in legacyRows) {
        final copy = Map<String, dynamic>.from(row)
          ..['joined_at_ms'] = DateTime.now().millisecondsSinceEpoch;
        await db.insert('employee_memberships', copy, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      final activeMeta = await db.query('app_meta', where: 'meta_key = ?', whereArgs: ['active_membership_id'], limit: 1);
      if (activeMeta.isEmpty) {
        final firstId = legacyRows.first['id']?.toString() ?? '';
        if (firstId.isNotEmpty) {
          await db.insert(
            'app_meta',
            {'meta_key': 'active_membership_id', 'meta_value': firstId},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
    } catch (_) {}
  }

  Future<Database> _initDatabase() async {
    String dbPath = join(await getDatabasesPath(), 'attendance_offline_v4.db');
    return await openDatabase(
      dbPath,
      version: 1,
      onOpen: (db) async {
        await _ensureMetaTable(db);
        await _ensureMembershipsTable(db);
        await _ensureTableColumns(db, 'employee_session');
        await _ensureTableColumns(db, 'employee_memberships');
        await _migrateLegacySessionToMemberships(db);
      },
      onCreate: (db, version) async {
        await _ensureMetaTable(db);
        await _ensureMembershipsTable(db);
        // Table des sessions collaborateur
        await db.execute('''
          CREATE TABLE employee_session (
            id TEXT PRIMARY KEY,
            org_id TEXT,
            org_name TEXT,
            org_code TEXT,
            full_name TEXT NOT NULL,
            phone TEXT,
            role TEXT NOT NULL,
            enrollment_token TEXT NOT NULL,
            establishment_id TEXT NOT NULL,
            establishment_name TEXT NOT NULL,
            bound_device_id TEXT,
            device_model TEXT,
            employee_matricule TEXT,
            face_embedding_vector TEXT,
            face_update_count INTEGER DEFAULT 0,
            establishment_lat REAL,
            establishment_lng REAL,
            establishment_radius REAL,
            schedule_id TEXT,
            schedule_name TEXT,
            schedule_category TEXT,
            weekly_hours REAL,
            schedule_day_overrides TEXT,
            active_missions TEXT,
            working_days TEXT,
            morning_start TEXT,
            morning_end TEXT,
            lunch_start TEXT,
            lunch_end TEXT,
            afternoon_start TEXT,
            afternoon_end TEXT,
            tolerance_minutes INTEGER
          )
        ''');

        // Table des pointages locaux
        await db.execute('''
          CREATE TABLE offline_punches (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id TEXT NOT NULL,
            establishment_id TEXT NOT NULL,
            punch_type TEXT NOT NULL,
            recorded_at_utc TEXT NOT NULL,
            latitude REAL NOT NULL,
            longitude REAL NOT NULL,
            accuracy_meters REAL NOT NULL,
            distance_to_site_meters REAL,
            is_mock_location INTEGER NOT NULL,
            device_id TEXT NOT NULL,
            device_model TEXT NOT NULL,
            wifi_bssid TEXT,
            selfie_path TEXT,
            sync_status TEXT NOT NULL,
            flag_reasons TEXT,
            is_assisted INTEGER DEFAULT 0,
            assisted_by_employee_id TEXT
          )
        ''');
      },
    );
  }

  // ==================== GESTION DE LA SESSION & MULTI-ENTREPRISES ====================

  Future<EmployeeSession?> getStoredEmployeeSession() async {
    try {
      final db = _db ?? await _initDatabase();
      final activeId = await getMetaValue('active_membership_id');
      if (activeId != null && activeId.isNotEmpty) {
        final matched = await db.query(
          'employee_memberships',
          where: 'id = ?',
          whereArgs: [activeId],
          limit: 1,
        );
        if (matched.isNotEmpty) {
          return EmployeeSession.fromMap(matched.first);
        }
      }
      final anyMembership = await db.query('employee_memberships', orderBy: 'joined_at_ms DESC', limit: 1);
      if (anyMembership.isNotEmpty) {
        final s = EmployeeSession.fromMap(anyMembership.first);
        await setMetaValue('active_membership_id', s.id);
        return s;
      }
      final List<Map<String, dynamic>> maps = await db.query('employee_session', limit: 1);
      if (maps.isNotEmpty) {
        return EmployeeSession.fromMap(maps.first);
      }
    } catch (e) {
      debugPrint("Erreur getStoredEmployeeSession: $e");
    }
    return null;
  }

  Future<List<EmployeeSession>> getEmployeeMemberships() async {
    try {
      final db = _db ?? await _initDatabase();
      final rows = await db.query('employee_memberships', orderBy: 'org_name ASC');
      return rows.map((r) => EmployeeSession.fromMap(r)).toList();
    } catch (e) {
      debugPrint("Erreur getEmployeeMemberships: $e");
      return [];
    }
  }

  Future<void> saveEmployeeSession(EmployeeSession session) async {
    final db = _db ?? await _initDatabase();
    final map = Map<String, dynamic>.from(session.toMap());
    await db.insert(
      'employee_memberships',
      {
        ...map,
        'joined_at_ms': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await db.delete('employee_session');
    await db.insert('employee_session', map, conflictAlgorithm: ConflictAlgorithm.replace);
    await setMetaValue('active_membership_id', session.id);
  }

  Future<void> _upsertMembershipOnly(EmployeeSession session) async {
    final db = _db ?? await _initDatabase();
    final map = Map<String, dynamic>.from(session.toMap());
    await db.insert(
      'employee_memberships',
      {
        ...map,
        'joined_at_ms': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    final activeId = await getMetaValue('active_membership_id');
    if (activeId == session.id) {
      await db.delete('employee_session');
      await db.insert('employee_session', map, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<EmployeeSession?> switchActiveMembership(String employeeId) async {
    final db = _db ?? await _initDatabase();
    final rows = await db.query(
      'employee_memberships',
      where: 'id = ?',
      whereArgs: [employeeId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final selected = EmployeeSession.fromMap(rows.first);
    await db.delete('employee_session');
    await db.insert('employee_session', selected.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    await setMetaValue('active_membership_id', selected.id);
    // Rafraîchit silencieusement si en ligne sans bloquer le switch
    final refreshed = await refreshSessionFromCloud(selected);
    return refreshed ?? selected;
  }

  Future<EmployeeSession?> leaveCompanyMembership(String employeeId) async {
    final db = _db ?? await _initDatabase();
    final rows = await db.query('employee_memberships', where: 'id = ?', whereArgs: [employeeId], limit: 1);
    final orgId = rows.isNotEmpty ? (rows.first['org_id']?.toString() ?? '') : '';
    await db.delete('employee_memberships', where: 'id = ?', whereArgs: [employeeId]);
    if (orgId.isNotEmpty) {
      await db.delete('app_meta', where: 'meta_key = ?', whereArgs: ['device_locked_emp_org_$orgId']);
    }
    final legacyLock = await getMetaValue('device_locked_employee_id');
    if (legacyLock == employeeId) {
      await db.delete('app_meta', where: 'meta_key IN (?, ?)', whereArgs: ['device_locked_employee_id', 'device_locked_org_id']);
    }
    final remaining = await db.query('employee_memberships', orderBy: 'joined_at_ms DESC', limit: 1);
    if (remaining.isNotEmpty) {
      final nextSession = EmployeeSession.fromMap(remaining.first);
      await saveEmployeeSession(nextSession);
      return nextSession;
    }
    await db.delete('employee_session');
    await db.delete('app_meta', where: 'meta_key = ?', whereArgs: ['active_membership_id']);
    return null;
  }

  Future<void> clearEmployeeSession() async {
    final db = _db ?? await _initDatabase();
    await db.delete('employee_memberships');
    await db.delete('employee_session');
    await db.delete('app_meta', where: "meta_key = ? OR meta_key LIKE ? OR meta_key IN (?, ?)", whereArgs: [
      'active_membership_id',
      'device_locked_emp_org_%',
      'device_locked_employee_id',
      'device_locked_org_id',
    ]);
  }

  // ==================== ENRÔLEMENT VIA TOKEN SUPABASE ====================

  /// Validation réelle du jeton d'enrôlement auprès de Supabase
  Future<EmployeeSession> enrollWithToken(String rawToken, String deviceId, String deviceModel) async {
    final cleanToken = rawToken.trim().toUpperCase();
    if (cleanToken.isEmpty) {
      throw Exception("Veuillez renseigner un code d'activation.");
    }
    if (cleanToken.length < 10) {
      throw Exception("Code d'activation incomplet (format attendu : WTL-XXXX-XXXX-XXXX).");
    }

    final encodedToken = Uri.encodeQueryComponent(cleanToken);
    // 1. Recherche exacte (sans joker %) de l'employé dans Supabase avec établissement, organisation et planning
    Uri buildUrl() => Uri.parse(
      "$_supabaseUrl/rest/v1/pointage_employees?select=*,pointage_organizations(id,name,org_code,security_config),pointage_establishments(id,name,latitude,longitude,radius_meters,wifi_ssid,wifi_bssids),pointage_schedules(id,name,category,weekly_hours,working_days,morning_start,morning_end,lunch_start,lunch_end,afternoon_start,afternoon_end,tolerance_minutes)&enrollment_token=ilike.$encodedToken&is_active=eq.true&limit=1"
    );

    late http.Response response;
    try {
      response = await http.get(buildUrl(), headers: _headers).timeout(const Duration(seconds: 10));
      if (_shouldFailoverStatus(response.statusCode)) {
        final switched = await _tryFailoverSupabase();
        if (switched) {
          response = await http.get(buildUrl(), headers: _headers).timeout(const Duration(seconds: 10));
        }
      }
    } catch (_) {
      final switched = await _tryFailoverSupabase();
      if (switched) {
        response = await http.get(buildUrl(), headers: _headers).timeout(const Duration(seconds: 10));
      } else {
        throw Exception("Connexion Internet requise pour contacter le serveur d'activation.");
      }
    }

    if (response.statusCode != 200) {
      throw Exception("Impossible de contacter le serveur cloud (${response.statusCode}). Vérifiez le code saisi ou votre connexion.");
    }

    final List<dynamic> data = jsonDecode(response.body);
    if (data.isEmpty) {
      throw Exception("Code d'activation '$cleanToken' introuvable. Veuillez vérifier auprès de votre responsable.");
    }

    final emp = data.first;
    // Données de l'organisation rattachée
    final orgData = emp['pointage_organizations'];
    final session = _buildSessionFromSupabaseEmp(
      emp,
      orgData: orgData is Map ? Map<String, dynamic>.from(orgData) : null,
      deviceId: deviceId,
      deviceModel: deviceModel,
      fallbackToken: cleanToken,
    );

    // Garde Anti-Multi-Compte sur ce téléphone
    await _enforceSingleAccountDeviceGuard(
      targetEmployeeId: session.id,
      targetEmployeeName: session.fullName,
      orgId: session.orgId,
      orgCode: session.orgCode,
      deviceId: deviceId,
    );

    // 2. Scellement matériel du smartphone (Device Binding) dans Supabase
    try {
      final patchUrl = Uri.parse("$_supabaseUrl/rest/v1/pointage_employees?id=eq.${session.id}");
      await http.patch(
        patchUrl,
        headers: _headers,
        body: jsonEncode({
          "bound_device_id": deviceId,
          "device_model": deviceModel,
          "is_enrolled": true,
        }),
      );
    } catch (e) {
      print("Avertissement mise à jour device_id: $e");
    }

    await saveEmployeeSession(session);
    await saveDeviceLock(session.id, session.orgId);
    return session;
  }

  /// Lecture légère de la politique d'admission d'un établissement depuis son code canonique
  Future<Map<String, dynamic>?> fetchOrganizationAdmissionInfo(String rawOrgCode) async {
    final cleanOrg = rawOrgCode.trim().toUpperCase();
    if (cleanOrg.length < 3) return null;
    try {
      final encOrg = Uri.encodeQueryComponent(cleanOrg);
      final Uri url = Uri.parse(
        "$_supabaseUrl/rest/v1/pointage_organizations?select=id,name,org_code,security_config&org_code=ilike.$encOrg&limit=1"
      );
      var resp = await http.get(url, headers: _headers).timeout(const Duration(seconds: 7));
      if (_shouldFailoverStatus(resp.statusCode)) {
        final switched = await _tryFailoverSupabase();
        if (switched) {
          final retryUrl = Uri.parse(
            "$_supabaseUrl/rest/v1/pointage_organizations?select=id,name,org_code,security_config&org_code=ilike.$encOrg&limit=1"
          );
          resp = await http.get(retryUrl, headers: _headers).timeout(const Duration(seconds: 7));
        }
      }
      if (resp.statusCode == 200) {
        final List<dynamic> data = jsonDecode(resp.body);
        if (data.isNotEmpty) {
          final org = data.first;
          final sc = (org['security_config'] is Map) ? Map<String, dynamic>.from(org['security_config']) : <String, dynamic>{};
          return {
            'id': org['id'],
            'name': org['name'] ?? 'Établissement',
            'org_code': org['org_code'] ?? cleanOrg,
            'admission_policy': (sc['admission_policy'] as String?) ?? 'STRICT',
          };
        }
      }
    } catch (_) {}
    return null;
  }

  /// Enrôlement par Code Établissement (avec Matricule optionnel selon politique STRICT / MODERATE / OPEN)
  Future<EmployeeSession> enrollWithOrganizationAndMatricule({
    required String rawOrgCode,
    String rawMatricule = '',
    String rawFullName = '',
    required String deviceId,
    required String deviceModel,
  }) async {
    final cleanOrg = rawOrgCode.trim().toUpperCase();
    final cleanMat = rawMatricule.trim().toUpperCase();
    final cleanName = rawFullName.trim();

    if (cleanOrg.isEmpty) throw Exception("Veuillez saisir le Code de votre Établissement (ex: ORG-NTMHH-NB).");

    final encOrg = Uri.encodeQueryComponent(cleanOrg);
    // 1. Recherche de l'organisation
    Uri buildOrgUrl() => Uri.parse(
      "$_supabaseUrl/rest/v1/pointage_organizations?select=id,name,org_code,city,latitude,longitude,security_config&org_code=ilike.$encOrg&limit=1"
    );

    late http.Response orgResp;
    try {
      orgResp = await http.get(buildOrgUrl(), headers: _headers).timeout(const Duration(seconds: 10));
      if (_shouldFailoverStatus(orgResp.statusCode)) {
        final switched = await _tryFailoverSupabase();
        if (switched) {
          orgResp = await http.get(buildOrgUrl(), headers: _headers).timeout(const Duration(seconds: 10));
        }
      }
    } catch (_) {
      final switched = await _tryFailoverSupabase();
      if (switched) {
        orgResp = await http.get(buildOrgUrl(), headers: _headers).timeout(const Duration(seconds: 10));
      } else {
        throw Exception("Connexion Internet requise pour contacter le serveur cloud.");
      }
    }

    if (orgResp.statusCode != 200) {
      throw Exception("Impossible de contacter le serveur cloud (${orgResp.statusCode}).");
    }
    final List<dynamic> orgData = jsonDecode(orgResp.body);
    if (orgData.isEmpty) {
      throw Exception("Code Établissement '$cleanOrg' introuvable ou désactivé. Vérifiez auprès de votre responsable.");
    }
    final org = orgData.first;
    final orgId = org['id'] as String;
    final orgName = org['name'] as String? ?? 'Établissement';
    final secCfg = (org['security_config'] is Map) ? Map<String, dynamic>.from(org['security_config']) : <String, dynamic>{};
    final admissionPolicy = (secCfg['admission_policy'] as String?) ?? 'STRICT';

    if (admissionPolicy == 'STRICT' && cleanMat.isEmpty) {
      throw Exception("Cet établissement ($orgName) est en Mode Strict : veuillez saisir votre Matricule officiel ou scanner votre QR Code personnel.");
    }

    // 2. Recherche du collaborateur/élève (par matricule/jeton, ou par appareil déjà enregistré)
    const empSelect =
        "*,pointage_establishments(id,name,latitude,longitude,radius_meters,wifi_ssid,wifi_bssids),pointage_schedules(id,name,category,weekly_hours,working_days,morning_start,morning_end,lunch_start,lunch_end,afternoon_start,afternoon_end,tolerance_minutes)";
    List<dynamic> empList = [];

    if (cleanMat.isNotEmpty) {
      final encMat = Uri.encodeQueryComponent(cleanMat);
      final Uri empUrl = Uri.parse(
        "$_supabaseUrl/rest/v1/pointage_employees?select=$empSelect&org_id=eq.$orgId&or=(employee_matricule.ilike.$encMat,enrollment_token.ilike.$encMat)&limit=1"
      );
      final empResp = await http.get(empUrl, headers: _headers).timeout(const Duration(seconds: 10));
      if (empResp.statusCode != 200) {
        throw Exception("Erreur de recherche employé (${empResp.statusCode}).");
      }
      empList = jsonDecode(empResp.body);
    } else {
      final encDev = Uri.encodeQueryComponent(deviceId);
      final Uri devUrl = Uri.parse(
        "$_supabaseUrl/rest/v1/pointage_employees?select=$empSelect&org_id=eq.$orgId&bound_device_id=eq.$encDev&is_active=eq.true&limit=1"
      );
      final devResp = await http.get(devUrl, headers: _headers).timeout(const Duration(seconds: 10));
      if (devResp.statusCode == 200) {
        empList = jsonDecode(devResp.body);
      }
    }

    if (empList.isEmpty) {
      if (admissionPolicy == 'STRICT') {
        throw Exception("Matricule '$cleanMat' introuvable chez $orgName (Mode Strict actif). Contactez la direction.");
      }

      if (cleanName.length < 2 && cleanMat.isEmpty) {
        throw Exception("Veuillez saisir votre Nom & Prénoms pour rejoindre $orgName.");
      }

      // Vérifier le quota du forfait actif avant auto-enrôlement
      int? planLimit;
      final rawMax = secCfg['max_employees'];
      if (rawMax is num && rawMax.toInt() > 0) {
        planLimit = rawMax.toInt();
      } else if (secCfg['subscription_plan'] == 'starter' || secCfg['employee_range'] == '1-5') {
        planLimit = 5;
      } else if (secCfg['subscription_plan'] == 'croissance' || secCfg['employee_range'] == '6-15') {
        planLimit = 15;
      }
      if (planLimit != null) {
        try {
          final countResp = await http
              .get(
                Uri.parse("$_supabaseUrl/rest/v1/pointage_employees?org_id=eq.$orgId&is_active=eq.true&select=id"),
                headers: _headers,
              )
              .timeout(const Duration(seconds: 6));
          if (countResp.statusCode == 200) {
            final currentActive = (jsonDecode(countResp.body) as List<dynamic>).length;
            if (currentActive >= planLimit) {
              throw Exception("Effectif maximum atteint pour le forfait de $orgName ($currentActive/$planLimit). Contactez la direction.");
            }
          }
        } catch (e) {
          if (e.toString().contains("Effectif maximum atteint")) rethrow;
        }
      }

      // Mode MODERATE (approbation manuelle) ou OPEN (salons/événements)
      final bool isOpen = admissionPolicy == 'OPEN';
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final rand4 = 1000 + (nowMs % 9000);
      final generatedMat = cleanMat.isNotEmpty ? cleanMat : "${isOpen ? 'EVT' : 'REQ'}-${DateTime.now().year}-$rand4";
      final generatedToken = generateSecureEnrollmentToken();
      final resolvedFullName = cleanName.length >= 2 ? cleanName : "Collaborateur $generatedMat";

      // Récupérer site et planning par défaut de l'organisation
      String? defaultSiteId;
      String? defaultSchedId;
      try {
        final siteResp = await http.get(
          Uri.parse("$_supabaseUrl/rest/v1/pointage_establishments?select=id&org_id=eq.$orgId&is_active=eq.true&order=created_at.asc&limit=1"),
          headers: _headers,
        ).timeout(const Duration(seconds: 6));
        if (siteResp.statusCode == 200) {
          final sList = jsonDecode(siteResp.body) as List<dynamic>;
          if (sList.isNotEmpty) defaultSiteId = sList.first['id'] as String?;
        }
        final schedResp = await http.get(
          Uri.parse("$_supabaseUrl/rest/v1/pointage_schedules?select=id&org_id=eq.$orgId&is_active=eq.true&order=created_at.asc&limit=1"),
          headers: _headers,
        ).timeout(const Duration(seconds: 6));
        if (schedResp.statusCode == 200) {
          final scList = jsonDecode(schedResp.body) as List<dynamic>;
          if (scList.isNotEmpty) defaultSchedId = scList.first['id'] as String?;
        }
      } catch (_) {}

      final insertResp = await http.post(
        Uri.parse("$_supabaseUrl/rest/v1/pointage_employees"),
        headers: {
          ..._headers,
          'Prefer': 'return=representation',
        },
        body: jsonEncode({
          'org_id': orgId,
          if (defaultSiteId != null) 'default_establishment_id': defaultSiteId,
          if (defaultSchedId != null) 'schedule_id': defaultSchedId,
          'full_name': resolvedFullName,
          'employee_matricule': generatedMat,
          'enrollment_token': generatedToken,
          'role': isOpen ? 'Participant' : 'Collaborateur',
          'bound_device_id': deviceId,
          'device_model': deviceModel,
          'is_enrolled': isOpen,
          'is_active': true,
        }),
      ).timeout(const Duration(seconds: 10));

      if (insertResp.statusCode < 200 || insertResp.statusCode >= 300) {
        throw Exception("Impossible de créer votre profil (${insertResp.statusCode}).");
      }

      if (!isOpen) {
        throw PendingApprovalException(
          orgName: orgName,
          fullName: resolvedFullName,
          matricule: generatedMat,
        );
      }

      final createdRows = jsonDecode(insertResp.body) as List<dynamic>;
      final createdId = createdRows.isNotEmpty ? createdRows.first['id'] as String? : null;
      if (createdId == null) {
        throw Exception("Profil créé mais identifiant manquant.");
      }

      // Recharger la fiche complète avec site & planning en Mode Ouvert
      final retryResp = await http.get(
        Uri.parse("$_supabaseUrl/rest/v1/pointage_employees?select=$empSelect&id=eq.$createdId&limit=1"),
        headers: _headers,
      ).timeout(const Duration(seconds: 10));
      if (retryResp.statusCode != 200) {
        throw Exception("Profil créé mais erreur de rechargement.");
      }
      empList = jsonDecode(retryResp.body);
      if (empList.isEmpty) {
        throw Exception("Profil créé introuvable après activation.");
      }
    }

    final emp = empList.first;
    final empId = emp['id'] as String;
    final orgCodeResolved = (org['org_code'] as String?) ?? cleanOrg;

    await _enforceSingleAccountDeviceGuard(
      targetEmployeeId: empId,
      targetEmployeeName: emp['full_name']?.toString() ?? 'Collaborateur',
      orgId: orgId,
      orgCode: orgCodeResolved,
      deviceId: deviceId,
    );

    if (emp['is_active'] == false) {
      throw Exception("Ce profil collaborateur a été archivé par la direction.");
    }

    // Si en attente d'approbation manuelle (MODERATE)
    if (admissionPolicy == 'MODERATE' && emp['is_enrolled'] != true) {
      // Lier l'appareil à la demande s'il n'était pas encore posé
      if (emp['bound_device_id'] == null || emp['bound_device_id'].toString().isEmpty) {
        try {
          await http.patch(
            Uri.parse("$_supabaseUrl/rest/v1/pointage_employees?id=eq.$empId"),
            headers: _headers,
            body: jsonEncode({"bound_device_id": deviceId, "device_model": deviceModel}),
          );
        } catch (_) {}
      }
      throw PendingApprovalException(
        orgName: orgName,
        fullName: emp['full_name']?.toString() ?? 'Collaborateur',
        matricule: emp['employee_matricule']?.toString() ?? cleanMat,
      );
    }

    // 3. Contrôle Anti-Vol d'Appareil (Device Binding)
    final existingDeviceId = emp['bound_device_id'] as String?;
    final isEnrolled = emp['is_enrolled'] == true;
    if (isEnrolled && existingDeviceId != null && existingDeviceId.isNotEmpty && existingDeviceId != deviceId) {
      final boundModel = emp['device_model'] as String? ?? 'un autre smartphone';
      throw Exception("Ce matricule est déjà scellé à l'appareil ($boundModel). Veuillez demander à l'administrateur de délier l'ancien appareil avant de pouvoir l'associer à ce téléphone.");
    }

    // 5. Scellement Matériel du Smartphone
    try {
      final patchUrl = Uri.parse("$_supabaseUrl/rest/v1/pointage_employees?id=eq.$empId");
      await http.patch(
        patchUrl,
        headers: _headers,
        body: jsonEncode({
          "bound_device_id": deviceId,
          "device_model": deviceModel,
          "is_enrolled": true,
        }),
      );
    } catch (e) {
      print("Erreur binding device: $e");
    }

    final session = _buildSessionFromSupabaseEmp(
      emp,
      orgData: org is Map ? Map<String, dynamic>.from(org) : null,
      deviceId: deviceId,
      deviceModel: deviceModel,
      fallbackOrgCode: cleanOrg,
      fallbackMat: cleanMat,
    );

    await saveEmployeeSession(session);
    await saveDeviceLock(session.id, session.orgId);
    return session;
  }

  EmployeeSession _buildSessionFromSupabaseEmp(
    Map<String, dynamic> emp, {
    Map<String, dynamic>? orgData,
    required String deviceId,
    required String deviceModel,
    String? fallbackOrgCode,
    String? fallbackToken,
    String? fallbackMat,
  }) {
    final orgId = (emp['org_id'] as String?) ?? (orgData?['id'] as String?) ?? '53055b65-de5a-40af-9f1c-d27bd83e7c68';
    final orgName = (orgData?['name'] as String?) ?? 'Watillo Enterprise';
    final orgCode = (orgData?['org_code'] as String?) ?? fallbackOrgCode ?? 'ORG-PRO';
    final estData = emp['pointage_establishments'];
    final schedData = emp['pointage_schedules'];
    final scheduleId = emp['schedule_id'] as String?;

    List<int> workingDays = [1, 2, 3, 4, 5];
    if (schedData?['working_days'] != null) {
      workingDays = List<int>.from(schedData['working_days'].map((e) => (e as num).toInt()));
    }

    final secCfg = (orgData?['security_config'] is Map)
        ? Map<String, dynamic>.from(orgData!['security_config'])
        : <String, dynamic>{};
    final allOverrides = (secCfg['schedule_day_overrides'] is Map)
        ? Map<String, dynamic>.from(secCfg['schedule_day_overrides'])
        : <String, dynamic>{};
    Map<String, dynamic> schedOverrides = {};
    if (scheduleId != null && allOverrides[scheduleId] is Map) {
      schedOverrides = Map<String, dynamic>.from(allOverrides[scheduleId]);
    }
    final List<Map<String, dynamic>> rawMissions = (secCfg['missions'] is List)
        ? (secCfg['missions'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];

    final List<String> allowedWifiBssids = _extractNormalizedBssids(estData);
    _cachedAllowedWifiBssids = allowedWifiBssids;
    setMetaValue('site_wifi_bssids', jsonEncode(allowedWifiBssids));
    final bool lbEnabled = secCfg['leaderboard_enabled'] != false;
    leaderboardEnabledNotifier.value = lbEnabled;
    setMetaValue('leaderboard_enabled', lbEnabled ? '1' : '0');

    final lunchStartRaw = (schedData?['lunch_start'] as String? ?? '').trim();
    final lunchEndRaw = (schedData?['lunch_end'] as String? ?? '').trim();
    final rawCategory = (schedData?['category'] as String?)?.trim();
    final scheduleCategory = (rawCategory != null && rawCategory.isNotEmpty)
        ? rawCategory
        : ((lunchStartRaw.isNotEmpty && lunchEndRaw.isNotEmpty && lunchStartRaw != lunchEndRaw)
            ? 'Avec pause'
            : 'Continu');

    return EmployeeSession(
      id: emp['id'] as String,
      orgId: orgId,
      orgName: orgName,
      orgCode: orgCode,
      fullName: emp['full_name'] as String? ?? 'Collaborateur',
      phone: emp['phone'] as String? ?? '',
      role: emp['role'] as String? ?? 'EMPLOYEE',
      enrollmentToken: emp['enrollment_token'] as String? ?? fallbackToken ?? 'WTL-ACTIVE',
      establishmentId: emp['default_establishment_id'] as String? ?? '00000000-0000-0000-0000-000000000010',
      establishmentName: estData?['name'] as String? ?? orgName,
      boundDeviceId: deviceId,
      deviceModel: deviceModel,
      employeeMatricule: emp['employee_matricule'] as String? ?? fallbackMat,
      faceEmbeddingVector: emp['face_embedding_vector'] as String?,
      faceUpdateCount: emp['face_update_count'] is int ? emp['face_update_count'] as int : 0,
      establishmentLat: estData?['latitude'] != null ? (estData['latitude'] as num).toDouble() : 11.24700,
      establishmentLng: estData?['longitude'] != null ? (estData['longitude'] as num).toDouble() : -4.29180,
      establishmentRadius: estData?['radius_meters'] != null ? (estData['radius_meters'] as num).toDouble() : 120.0,
      scheduleId: scheduleId,
      scheduleName: schedData?['name'] as String? ?? 'Horaire Standard',
      scheduleCategory: scheduleCategory,
      weeklyHours: schedData?['weekly_hours'] != null ? (schedData['weekly_hours'] as num).toDouble() : 40.0,
      scheduleDayOverrides: schedOverrides,
      activeMissions: rawMissions,
      workingDays: workingDays,
      morningStart: (schedData?['morning_start'] as String? ?? '08:00').sliceSafe(0, 5),
      morningEnd: (schedData?['morning_end'] as String? ?? '17:00').sliceSafe(0, 5),
      lunchStart: (lunchStartRaw.isNotEmpty ? lunchStartRaw : '12:00').sliceSafe(0, 5),
      lunchEnd: (lunchEndRaw.isNotEmpty ? lunchEndRaw : '12:00').sliceSafe(0, 5),
      afternoonStart: (schedData?['afternoon_start'] as String? ?? '08:00').sliceSafe(0, 5),
      afternoonEnd: (schedData?['afternoon_end'] as String? ?? '17:00').sliceSafe(0, 5),
      toleranceMinutes: schedData?['tolerance_minutes'] is int ? schedData['tolerance_minutes'] as int : 15,
    );
  }

  /// Synchronise silencieusement le planning, le site et les Jours Spéciaux depuis Supabase.
  Future<EmployeeSession?> refreshSessionFromCloud(EmployeeSession current) async {
    try {
      final Uri url = Uri.parse(
        "$_supabaseUrl/rest/v1/pointage_employees?select=*,pointage_organizations(id,name,org_code,security_config),pointage_establishments(id,name,latitude,longitude,radius_meters,wifi_ssid,wifi_bssids),pointage_schedules(id,name,category,weekly_hours,working_days,morning_start,morning_end,lunch_start,lunch_end,afternoon_start,afternoon_end,tolerance_minutes)&id=eq.${current.id}&limit=1",
      );
      final resp = await http.get(url, headers: _headers).timeout(const Duration(seconds: 7));
      if (resp.statusCode == 200) {
        final List<dynamic> rows = jsonDecode(resp.body);
        if (rows.isNotEmpty) {
          final emp = Map<String, dynamic>.from(rows.first);
          final orgData = emp['pointage_organizations'];
          final updated = _buildSessionFromSupabaseEmp(
            emp,
            orgData: orgData is Map ? Map<String, dynamic>.from(orgData) : null,
            deviceId: current.boundDeviceId ?? '',
            deviceModel: current.deviceModel ?? 'Smartphone Sécurisé',
            fallbackOrgCode: current.orgCode,
            fallbackToken: current.enrollmentToken,
            fallbackMat: current.employeeMatricule,
          );
          await _upsertMembershipOnly(updated);
          return updated;
        }
      }
    } catch (_) {}
    return null;
  }

  /// Vérifie si l'appareil a été enrôlé en mode inversé / approbation par le superviseur
  Future<EmployeeSession?> checkReverseEnrollment(
    String deviceId, {
    String? pendingOrgCode,
    String? pendingMatricule,
  }) async {
    try {
      final encDev = Uri.encodeQueryComponent(deviceId);
      final Uri url = Uri.parse(
        "$_supabaseUrl/rest/v1/pointage_employees?select=*,pointage_organizations(id,name,org_code,security_config),pointage_establishments(id,name,latitude,longitude,radius_meters,wifi_ssid,wifi_bssids),pointage_schedules(id,name,category,weekly_hours,working_days,morning_start,morning_end,lunch_start,lunch_end,afternoon_start,afternoon_end,tolerance_minutes)&bound_device_id=eq.$encDev&is_enrolled=eq.true&is_active=eq.true&order=created_at.desc&limit=20"
      );
      final response = await http.get(url, headers: _headers).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        if (data.isNotEmpty) {
          final existingMemberships = await getEmployeeMemberships();
          final existingIds = existingMemberships.map((m) => m.id).toSet();
          final targetOrg = pendingOrgCode?.trim().toUpperCase();
          final targetMat = pendingMatricule?.trim().toUpperCase();

          Map<String, dynamic>? matchedEmp;
          for (final raw in data) {
            final emp = Map<String, dynamic>.from(raw as Map);
            final orgData = emp['pointage_organizations'];
            final empOrgCode = (orgData is Map ? orgData['org_code']?.toString() : null)?.trim().toUpperCase() ?? '';
            final empMat = (emp['employee_matricule']?.toString() ?? '').trim().toUpperCase();

            if (targetOrg != null && targetOrg.isNotEmpty) {
              if (empOrgCode == targetOrg && (targetMat == null || targetMat.isEmpty || empMat == targetMat)) {
                matchedEmp = emp;
                break;
              }
              continue;
            }
            if (!existingIds.contains(emp['id']?.toString())) {
              matchedEmp = emp;
              break;
            }
          }

          if (matchedEmp == null && existingIds.isEmpty && targetOrg == null) {
            matchedEmp = Map<String, dynamic>.from(data.first as Map);
          }

          if (matchedEmp != null) {
            final orgData = matchedEmp['pointage_organizations'];
            final session = _buildSessionFromSupabaseEmp(
              matchedEmp,
              orgData: orgData is Map ? Map<String, dynamic>.from(orgData) : null,
              deviceId: deviceId,
              deviceModel: matchedEmp['device_model'] ?? 'Smartphone Sécurisé',
            );
            await saveEmployeeSession(session);
            await saveDeviceLock(session.id, session.orgId);
            return session;
          }
        }
      }
    } catch (e) {
      debugPrint("Erreur checkReverseEnrollment: $e");
    }
    return null;
  }

  /// Vérifie auprès de Supabase si cet appareil est toujours lié au collaborateur
  /// Renvoie false si le manager a dissocié ("délié") l'appareil ou si l'employé est inactif
  Future<bool> verifyDeviceBindingActive(String employeeId, String deviceId) async {
    try {
      final Uri url = Uri.parse(
        "$_supabaseUrl/rest/v1/pointage_employees?id=eq.$employeeId&select=id,bound_device_id,is_enrolled,is_active&limit=1"
      );
      final response = await http.get(url, headers: _headers);
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        if (data.isNotEmpty) {
          final emp = data.first;
          final boundDev = emp['bound_device_id'];
          final isEnrolled = emp['is_enrolled'] == true;
          final isActive = emp['is_active'] != false;
          
          if (!isEnrolled || boundDev == null || boundDev != deviceId || !isActive) {
            return false;
          }
        }
      }
    } catch (e) {
      // En cas de coupure réseau temporaire, on garde la session locale
      return true;
    }
    return true;
  }

  /// Récupère l'historique des justifications et décisions du manager pour les notifications
  Future<List<Map<String, dynamic>>> getEmployeeJustifications(String employeeId) async {
    try {
      final Uri url = Uri.parse(
        "$_supabaseUrl/rest/v1/pointage_justifications?employee_id=eq.$employeeId&select=*&order=created_at.desc&limit=20"
      );
      final response = await http.get(url, headers: _headers);
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((e) => Map<String, dynamic>.from(e)).toList();
      }
    } catch (e) {
      print("Erreur getEmployeeJustifications: $e");
    }
    return [];
  }

  // ==================== CONFIGURATION ANTI-TRICHE D'ENTREPRISE ====================

  /// Récupère la matrice de sécurité anti-triche définie dans l'admin dashboard pour l'organisation
  Future<Map<String, dynamic>> getOrganizationSecurityConfig([String? orgId]) async {
    try {
      String query = "$_supabaseUrl/rest/v1/pointage_organizations?select=security_config";
      if (orgId != null && orgId.isNotEmpty) {
        query += "&id=eq.$orgId";
      }
      query += "&limit=1";
      final Uri url = Uri.parse(query);
      final response = await http.get(url, headers: _headers);
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        if (data.isNotEmpty && data.first['security_config'] != null) {
          return Map<String, dynamic>.from(data.first['security_config']);
        }
      }
    } catch (e) {
      print("Erreur getOrganizationSecurityConfig: $e");
    }
    return {
      "require_biometrics": true,
      "require_face_on_punch": true,
      "require_wifi_bssid": false,
      "hard_block_mock_gps": true,
      "require_device_binding": true,
      "require_face_on_colleague_assist": true,
      "block_early_arrival": true,
      "auto_prompt_delay_justification": true,
      "allow_offline": true,
      "grace_delay_minutes": 15,
      "max_break_minutes": 60,
    };
  }

  // ==================== GESTION DES POINTAGES & SYNCHRO ====================

  Future<PunchModel> savePunchLocally(
    PunchModel punch, {
    bool isAssisted = false,
    String? assistedByEmployeeId,
  }) async {
    final db = _db ?? await _initDatabase();

    Map<String, dynamic> row = punch.toMap();
    row['is_assisted'] = isAssisted ? 1 : 0;
    row['assisted_by_employee_id'] = assistedByEmployeeId;

    int id = await db.insert('offline_punches', row);
    PunchModel saved = punch.copyWith(id: id);

    await _updatePendingCount();

    // Tentative immédiate de synchronisation en tâche de fond
    syncPendingPunches();

    return saved;
  }

  Future<void> syncPendingPunches() async {
    await flushPendingFraudReports();
    final db = _db ?? await _initDatabase();
    final List<Map<String, dynamic>> pending = await db.query(
      'offline_punches',
      where: 'sync_status = ?',
      whereArgs: [SyncStatus.pending.name],
    );

    if (pending.isEmpty) return;

    final session = await getStoredEmployeeSession();
    final orgId = session?.orgId ?? "53055b65-de5a-40af-9f1c-d27bd83e7c68";

    final Uri postUrl = Uri.parse("$_supabaseUrl/rest/v1/pointage_logs");

    for (var map in pending) {
      try {
        final punch = PunchModel.fromMap(map);
        final bool isAssisted = (map['is_assisted'] == 1);
        final String? assistedBy = map['assisted_by_employee_id'];

        final bool isLate = punch.flagReasons.contains('LATE') ||
            punch.flagReasons.any((r) => r.startsWith('RETARD_'));
        final bool isFlagged = punch.flagReasons.contains('LATE_CHECKOUT_SUSPICION');
        final String resolvedStatus = isLate
            ? "LATE"
            : (isFlagged
                ? "FLAGGED"
                : (isAssisted ? "ASSISTED_VERIFIED" : "VERIFIED"));
        final List<String> resolvedFlags = punch.flagReasons.isNotEmpty
            ? punch.flagReasons
            : (isAssisted
                ? ["ASSISTANCE_COLLEGUE", "VISAGE_CERTIFIE"]
                : ["GPS_CONFIRMED", "HORLOGE_UTC_OK"]);

        final payload = {
          "org_id": orgId,
          "employee_id": punch.userId,
          "establishment_id": punch.establishmentId,
          "punch_type": _toCanonicalPunchType(punch.type),
          "recorded_at_utc": punch.recordedAtUtc.toIso8601String(),
          "synced_at_utc": DateTime.now().toUtc().toIso8601String(),
          "is_offline_sync": true,
          "latitude": punch.latitude,
          "longitude": punch.longitude,
          "accuracy_meters": punch.accuracyMeters,
          "distance_to_site_meters": punch.distanceToSiteMeters,
          "device_id": punch.deviceId,
          "device_model": punch.deviceModel,
          "wifi_bssid": punch.wifiBssid,
          "is_mock_location": punch.isMockLocation,
          "status": resolvedStatus,
          "flag_reasons": resolvedFlags,
          "is_assisted": isAssisted,
          "assisted_by_employee_id": assistedBy,
        };

        var response = await http.post(
          postUrl,
          headers: _headers,
          body: jsonEncode(payload),
        ).timeout(const Duration(seconds: 8));

        if (_shouldFailoverStatus(response.statusCode)) {
          final switched = await _tryFailoverSupabase();
          if (switched) {
            final retryUrl = Uri.parse("$_supabaseUrl/rest/v1/pointage_logs");
            response = await http.post(
              retryUrl,
              headers: _headers,
              body: jsonEncode(payload),
            ).timeout(const Duration(seconds: 8));
          }
        }

        if (response.statusCode == 201 || response.statusCode == 200) {
          if (map['id'] != null) {
            await db.update(
              'offline_punches',
              {'sync_status': SyncStatus.synced.name},
              where: 'id = ?',
              whereArgs: [map['id']],
            );
          }
        }
      } catch (e) {
        print("Erreur réseau sync: $e");
      }
    }

    await _updatePendingCount();
  }

  Future<int> _updatePendingCount() async {
    final db = _db ?? await _initDatabase();
    final count = Sqflite.firstIntValue(await db.rawQuery(
      'SELECT COUNT(*) FROM offline_punches WHERE sync_status = ?',
      [SyncStatus.pending.name],
    )) ?? 0;
    _pendingCountController.add(count);
    return count;
  }

  Future<List<PunchModel>> getRecentPunches(String userId, {int limit = 500}) async {
    final db = _db ?? await _initDatabase();
    final rows = await db.query(
      'offline_punches',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'recorded_at_utc DESC',
      limit: limit,
    );
    return rows.map((r) => PunchModel.fromMap(r)).toList();
  }

  // ==================== JUSTIFICATIONS DES RETARDS ====================

  String _toCanonicalPunchType(PunchType type) {
    switch (type) {
      case PunchType.checkIn:
        return 'CHECK_IN';
      case PunchType.checkOut:
        return 'CHECK_OUT';
      case PunchType.breakStart:
        return 'BREAK_START';
      case PunchType.breakEnd:
        return 'BREAK_END';
    }
  }

  Future<bool> submitJustification({
    required String employeeId,
    required String category,
    required String reasonText,
    String? punchId,
  }) async {
    try {
      final session = await getStoredEmployeeSession();
      final Uri postUrl = Uri.parse("$_supabaseUrl/rest/v1/pointage_justifications");
      final response = await http.post(
        postUrl,
        headers: _headers,
        body: jsonEncode({
          if (session != null && session.orgId.isNotEmpty) "org_id": session.orgId,
          "employee_id": employeeId,
          "punch_id": punchId,
          "reason_text": "[$category] $reasonText",
          "status": "PENDING",
        }),
      );
      final ok = response.statusCode == 201 || response.statusCode == 200;
      if (ok && session != null && session.orgId.isNotEmpty) {
        // Notification temps réel vers Watillo Gérant (sans bloquer la réponse UX)
        http
            .post(
              Uri.parse("$_apiBaseUrl/api/justifications/notify"),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                "org_id": session.orgId,
                "employee_name": session.fullName,
                "category": category,
                "reason": reasonText,
              }),
            )
            .timeout(const Duration(seconds: 5))
            .catchError((_) => http.Response('', 500));
      }
      return ok;
    } catch (e) {
      print("Erreur submitJustification: $e");
      return false;
    }
  }

  // ==================== ASSISTANCE COLLÈGUE & RECONNAISSANCE FACIALE ====================

  Future<List<Map<String, dynamic>>> getColleaguesList(String currentEmployeeId, {String? orgId}) async {
    try {
      String filter = "id=neq.$currentEmployeeId&is_active=eq.true";
      if (orgId != null && orgId.isNotEmpty) {
        filter += "&org_id=eq.$orgId";
      }
      final Uri url = Uri.parse(
        "$_supabaseUrl/rest/v1/pointage_employees?select=id,full_name,employee_matricule,face_embedding_vector,face_update_count,schedule_id,pointage_schedules(id,name,category,morning_start,afternoon_end,tolerance_minutes)&$filter&order=full_name.asc"
      );
      final response = await http.get(url, headers: _headers);
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return List<Map<String, dynamic>>.from(data);
      }
    } catch (e) {
      print("Erreur getColleaguesList: $e");
    }
    return [];
  }

  Future<Map<String, dynamic>> updateFaceSignature({
    required String employeeId,
    required String newVector,
    required int currentUpdateCount,
    String? orgId,
    String? orgCode,
    String? employeeName,
    bool allowInitialMigration = false,
  }) async {
    if (!newVector.startsWith(FaceRecognitionService.vectorPrefix)) {
      return {
        "success": false,
        "message": "Format biométrique MLK_GEO_V3 requis. Veuillez reprendre votre scan facial."
      };
    }

    final memberships = await getEmployeeMemberships();
    EmployeeSession? matchedMembership;
    for (final m in memberships) {
      if (m.id == employeeId) {
        matchedMembership = m;
        break;
      }
    }
    final existingVec = matchedMembership?.faceEmbeddingVector ?? '';
    final bool isUpgradeOrFirstV3 =
        allowInitialMigration || !existingVec.startsWith(FaceRecognitionService.vectorPrefix);

    if (currentUpdateCount >= 2 && !isUpgradeOrFirstV3) {
      return {
        "success": false,
        "message": "Quota d'enrôlement facial atteint (2/2). Toute modification nécessite l'approbation du Responsable RH."
      };
    }
    final int nextUpdateCount = isUpgradeOrFirstV3
        ? (currentUpdateCount <= 0 ? 1 : currentUpdateCount)
        : (currentUpdateCount + 1);

    try {
      final session = await getStoredEmployeeSession();
      final effectiveOrgId = (orgId != null && orgId.isNotEmpty) ? orgId : session?.orgId;
      // Anti-doublon inter-comptes strict (>= 86% V3) : un visage déjà enregistré ne peut pas être utilisé sur un autre compte
      final colleagues = await getColleaguesList(employeeId, orgId: effectiveOrgId);
      final duplicate = FaceRecognitionService().findBestMatch(
        capturedVector: newVector,
        candidates: colleagues,
        minScore: FaceRecognitionService.minSimilarityThreshold,
      );
      if (duplicate != null) {
        final dupName = duplicate.employee['full_name']?.toString() ?? 'un autre collaborateur';
        if (effectiveOrgId != null && effectiveOrgId.isNotEmpty) {
          reportFraudSuspicion(
            orgId: effectiveOrgId,
            orgCode: orgCode ?? session?.orgCode,
            employeeId: employeeId,
            employeeName: employeeName ?? session?.fullName ?? 'Collaborateur',
            reasonCode: 'FACE_DUPLICATE_ATTEMPT',
            details: {
              'matched_employee_id': duplicate.employee['id'],
              'matched_employee_name': dupName,
              'similarity_percent': double.parse(duplicate.score.toStringAsFixed(1)),
            },
          );
        }
        return {
          "success": false,
          "message":
              "Enrôlement refusé : ce visage correspond déjà au compte de $dupName (${duplicate.score.toStringAsFixed(1)}%). Impossible d'enrôler un même visage sur deux comptes."
        };
      }

      final Uri patchUrl = Uri.parse("$_supabaseUrl/rest/v1/pointage_employees?id=eq.$employeeId");
      final response = await http.patch(
        patchUrl,
        headers: _headers,
        body: jsonEncode({
          "face_embedding_vector": newVector,
          "face_update_count": nextUpdateCount,
        }),
      );

      if (response.statusCode == 200 || response.statusCode == 204) {
        final latestMemberships = await getEmployeeMemberships();
        EmployeeSession? targetSession;
        for (final m in latestMemberships) {
          if (m.id == employeeId) {
            targetSession = m;
            break;
          }
        }
        targetSession ??= await getStoredEmployeeSession();
        if (targetSession != null && targetSession.id == employeeId) {
          final updated = EmployeeSession(
            id: targetSession.id,
            orgId: targetSession.orgId,
            orgName: targetSession.orgName,
            orgCode: targetSession.orgCode,
            fullName: targetSession.fullName,
            phone: targetSession.phone,
            role: targetSession.role,
            enrollmentToken: targetSession.enrollmentToken,
            establishmentId: targetSession.establishmentId,
            establishmentName: targetSession.establishmentName,
            boundDeviceId: targetSession.boundDeviceId,
            deviceModel: targetSession.deviceModel,
            employeeMatricule: targetSession.employeeMatricule,
            faceEmbeddingVector: newVector,
            faceUpdateCount: nextUpdateCount,
            establishmentLat: targetSession.establishmentLat,
            establishmentLng: targetSession.establishmentLng,
            establishmentRadius: targetSession.establishmentRadius,
            scheduleId: targetSession.scheduleId,
            scheduleName: targetSession.scheduleName,
            scheduleCategory: targetSession.scheduleCategory,
            weeklyHours: targetSession.weeklyHours,
            scheduleDayOverrides: targetSession.scheduleDayOverrides,
            activeMissions: targetSession.activeMissions,
            workingDays: targetSession.workingDays,
            morningStart: targetSession.morningStart,
            morningEnd: targetSession.morningEnd,
            lunchStart: targetSession.lunchStart,
            lunchEnd: targetSession.lunchEnd,
            afternoonStart: targetSession.afternoonStart,
            afternoonEnd: targetSession.afternoonEnd,
            toleranceMinutes: targetSession.toleranceMinutes,
          );
          await _upsertMembershipOnly(updated);
        }
        return {"success": true, "message": "Signature faciale V3 certifiée avec succès (Quota : $nextUpdateCount/2)."};
      }
    } catch (e) {
      return {"success": false, "message": "Erreur serveur : $e"};
    }
    return {"success": false, "message": "Impossible de mettre à jour le visage."};
  }

  // ==================== STATISTIQUES CONSOLIDÉES ====================

  Future<Map<String, dynamic>> getPeriodActivitySummary(
    EmployeeSession session, {
    required String period, // 'day' | 'week' | 'month' | 'year'
    required DateTime anchorDate,
  }) async {
    final anchor = DateTime(anchorDate.year, anchorDate.month, anchorDate.day);
    late final DateTime startLocal;
    late final DateTime endLocal;

    switch (period) {
      case 'day':
        startLocal = DateTime(anchor.year, anchor.month, anchor.day, 0, 0, 0);
        endLocal = DateTime(anchor.year, anchor.month, anchor.day, 23, 59, 59);
        break;
      case 'week':
        final monday = anchor.subtract(Duration(days: anchor.weekday - 1));
        startLocal = DateTime(monday.year, monday.month, monday.day, 0, 0, 0);
        final sunday = startLocal.add(const Duration(days: 6));
        endLocal = DateTime(sunday.year, sunday.month, sunday.day, 23, 59, 59);
        break;
      case 'year':
        startLocal = DateTime(anchor.year, 1, 1, 0, 0, 0);
        endLocal = DateTime(anchor.year, 12, 31, 23, 59, 59);
        break;
      case 'month':
      default:
        startLocal = DateTime(anchor.year, anchor.month, 1, 0, 0, 0);
        final lastDay = DateTime(anchor.year, anchor.month + 1, 0);
        endLocal = DateTime(lastDay.year, lastDay.month, lastDay.day, 23, 59, 59);
        break;
    }

    // 1. Lire pointages locaux + synchroniser l'historique cloud de ce collaborateur sur la plage demandée
    final localAll = await getRecentPunches(session.id, limit: 1000);
    final merged = <PunchModel>[];
    final seenKeys = <String>{};

    for (final p in localAll) {
      final localDt = p.recordedAtUtc.toLocal();
      if (localDt.isBefore(startLocal) || localDt.isAfter(endLocal)) continue;
      final minuteBucket = p.recordedAtUtc.millisecondsSinceEpoch ~/ 60000;
      final key = '${p.type.name}-$minuteBucket';
      if (seenKeys.add(key)) {
        merged.add(p);
      }
    }

    try {
      final startIso = Uri.encodeQueryComponent(startLocal.toUtc().toIso8601String());
      final endIso = Uri.encodeQueryComponent(endLocal.toUtc().toIso8601String());
      final cloudResp = await http
          .get(
            Uri.parse(
              "$_supabaseUrl/rest/v1/pointage_logs?employee_id=eq.${session.id}&recorded_at_utc=gte.$startIso&recorded_at_utc=lte.$endIso&select=id,employee_id,establishment_id,punch_type,recorded_at_utc,latitude,longitude,accuracy_meters,distance_to_site_meters,is_mock_location,device_id,device_model,wifi_bssid&order=recorded_at_utc.desc&limit=500",
            ),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 7));
      if (cloudResp.statusCode == 200) {
        final List<dynamic> cloudRows = jsonDecode(cloudResp.body);
        for (final raw in cloudRows) {
          if (raw is! Map) continue;
          final recAt = DateTime.tryParse(raw['recorded_at_utc']?.toString() ?? '');
          if (recAt == null) continue;
          final ptRaw = (raw['punch_type']?.toString() ?? 'CHECK_IN').toUpperCase();
          final pt = ptRaw == 'CHECK_OUT'
              ? PunchType.checkOut
              : ptRaw == 'BREAK_START'
                  ? PunchType.breakStart
                  : ptRaw == 'BREAK_END'
                      ? PunchType.breakEnd
                      : PunchType.checkIn;
          final minuteBucket = recAt.toUtc().millisecondsSinceEpoch ~/ 60000;
          final key = '${pt.name}-$minuteBucket';
          if (!seenKeys.add(key)) continue;

          merged.add(
            PunchModel(
              userId: session.id,
              establishmentId: raw['establishment_id']?.toString() ?? session.establishmentId,
              type: pt,
              recordedAtUtc: recAt.toUtc(),
              latitude: (raw['latitude'] as num?)?.toDouble() ?? session.effectiveLatToday,
              longitude: (raw['longitude'] as num?)?.toDouble() ?? session.effectiveLngToday,
              accuracyMeters: (raw['accuracy_meters'] as num?)?.toDouble() ?? 5.0,
              distanceToSiteMeters: (raw['distance_to_site_meters'] as num?)?.toDouble() ?? 0.0,
              isMockLocation: raw['is_mock_location'] == true,
              deviceId: raw['device_id']?.toString() ?? (session.boundDeviceId ?? ''),
              deviceModel: raw['device_model']?.toString() ?? (session.deviceModel ?? 'Smartphone'),
              wifiBssid: raw['wifi_bssid']?.toString(),
              syncStatus: SyncStatus.synced,
            ),
          );
        }
      }
    } catch (_) {}

    merged.sort((a, b) => b.recordedAtUtc.compareTo(a.recordedAtUtc));

    final Map<String, List<PunchModel>> dayPunches = {};
    for (final p in merged) {
      final ld = p.recordedAtUtc.toLocal();
      final dk = '${ld.year}-${ld.month.toString().padLeft(2, '0')}-${ld.day.toString().padLeft(2, '0')}';
      dayPunches.putIfAbsent(dk, () => []).add(p);
    }

    final nowLocal = DateTime.now();
    final todayKey = '${nowLocal.year}-${nowLocal.month.toString().padLeft(2, '0')}-${nowLocal.day.toString().padLeft(2, '0')}';

    int workedMinutes = 0;
    int expectedMinutes = 0;
    int lateMinutes = 0;
    int lateCount = 0;
    int checkInDays = 0;
    int expectedWorkDays = 0;

    // Heures attendues sur la plage selon le planning réel (jusqu'à aujourd'hui si plage courante)
    final todayMidnight = DateTime(nowLocal.year, nowLocal.month, nowLocal.day, 23, 59, 59);
    DateTime cursor = DateTime(startLocal.year, startLocal.month, startLocal.day);
    final capEnd = endLocal.isAfter(todayMidnight) && !startLocal.isAfter(todayMidnight) ? todayMidnight : endLocal;
    while (!cursor.isAfter(DateTime(capEnd.year, capEnd.month, capEnd.day))) {
      final eff = session.effectiveScheduleForDate(cursor);
      if (eff.isWorkingDay) {
        expectedWorkDays++;
        if (!eff.isArrivalOnly && !eff.isDepartureOnly) {
          final sMin = EmployeeSession.parseClockMinutes(eff.morningStart, 8 * 60);
          final eMin = EmployeeSession.parseClockMinutes(eff.afternoonEnd, 17 * 60);
          int bMin = 0;
          if (eff.hasBreak) {
            final ls = EmployeeSession.parseClockMinutes(eff.lunchStart, 12 * 60);
            final le = EmployeeSession.parseClockMinutes(eff.lunchEnd, 13 * 60);
            if (le > ls) bMin = le - ls;
          }
          final dayNet = eMin - sMin - bMin;
          if (dayNet > 0) expectedMinutes += dayNet;
        }
      }
      cursor = cursor.add(const Duration(days: 1));
    }

    dayPunches.forEach((dk, dayList) {
      dayList.sort((a, b) => a.recordedAtUtc.compareTo(b.recordedAtUtc));
      final firstDate = dayList.first.recordedAtUtc.toLocal();
      final eff = session.effectiveScheduleForDate(firstDate);

      final checkIns = dayList.where((p) => p.type == PunchType.checkIn).toList();
      if (checkIns.isNotEmpty) {
        checkInDays++;
        if (eff.isWorkingDay && !eff.isDepartureOnly) {
          final firstIn = checkIns.first.recordedAtUtc.toLocal();
          final sMin = EmployeeSession.parseClockMinutes(eff.morningStart, 8 * 60);
          final schedStart = DateTime(firstIn.year, firstIn.month, firstIn.day, sMin ~/ 60, sMin % 60);
          final diff = firstIn.difference(schedStart).inMinutes;
          if (diff > eff.toleranceMinutes) {
            lateMinutes += (diff - eff.toleranceMinutes);
            lateCount++;
          }
        }
      }

      DateTime? currentIn;
      int dayMins = 0;
      for (final p in dayList) {
        switch (p.type) {
          case PunchType.checkIn:
            currentIn = p.recordedAtUtc.toLocal();
            break;
          case PunchType.breakStart:
            if (currentIn != null) {
              dayMins += p.recordedAtUtc.toLocal().difference(currentIn).inMinutes.clamp(0, 1440);
              currentIn = null;
            }
            break;
          case PunchType.breakEnd:
            currentIn = p.recordedAtUtc.toLocal();
            break;
          case PunchType.checkOut:
            if (currentIn != null) {
              dayMins += p.recordedAtUtc.toLocal().difference(currentIn).inMinutes.clamp(0, 1440);
              currentIn = null;
            }
            break;
        }
      }
      if (currentIn != null && dk == todayKey) {
        dayMins += nowLocal.difference(currentIn).inMinutes.clamp(0, 1440);
      }
      workedMinutes += dayMins;
    });

    final pendingSyncCount = merged.where((p) => p.syncStatus == SyncStatus.pending).length;
    final bool hasPunctualityData = checkInDays > 0;
    final double? punctualityRate = hasPunctualityData
        ? (((checkInDays - lateCount).clamp(0, checkInDays) / checkInDays) * 100.0).roundToDouble()
        : null;

    String fmtMin(int mins) {
      final safe = mins < 0 ? 0 : mins;
      final h = safe ~/ 60;
      final m = safe % 60;
      return '${h}h ${m.toString().padLeft(2, '0')}m';
    }

    return {
      'totalPunches': merged.length,
      'workedMinutes': workedMinutes,
      'expectedMinutes': expectedMinutes,
      'workedFormatted': fmtMin(workedMinutes),
      'expectedFormatted': fmtMin(expectedMinutes),
      'lateMinutes': lateMinutes,
      'lateCount': lateCount,
      'checkInDays': checkInDays,
      'expectedWorkDays': expectedWorkDays,
      'hasPunctualityData': hasPunctualityData,
      'punctualityRate': punctualityRate,
      'pendingSyncCount': pendingSyncCount,
      'logs': merged,
    };
  }

  Future<Map<String, dynamic>> getEmployeeStats(String userId, {EmployeeSession? session}) async {
    if (session != null) {
      final monthSummary = await getPeriodActivitySummary(session, period: 'month', anchorDate: DateTime.now());
      final weekSummary = await getPeriodActivitySummary(session, period: 'week', anchorDate: DateTime.now());
      return {
        'totalPunches': monthSummary['totalPunches'],
        'workedHoursMonth': monthSummary['workedFormatted'],
        'workedHoursWeek': weekSummary['workedFormatted'],
        'lateMinutes': monthSummary['lateMinutes'],
        'lateCount': monthSummary['lateCount'],
        'punctualityRate': monthSummary['punctualityRate'] ?? 100.0,
        'hasPunctualityData': monthSummary['hasPunctualityData'],
        'recentPunches': monthSummary['logs'],
      };
    }
    final punches = await getRecentPunches(userId, limit: 200);
    return {
      'totalPunches': punches.length,
      'workedHoursMonth': '0h 00m',
      'workedHoursWeek': '0h 00m',
      'lateMinutes': 0,
      'lateCount': 0,
      'punctualityRate': 100.0,
      'hasPunctualityData': punches.isNotEmpty,
      'recentPunches': punches,
    };
  }

  // ==================== ANTI-BLOCAGE & CONFIG DISTANTE + ALERTES PUSH ====================

  Future<String?> getMetaValue(String key) async {
    try {
      final db = _db ?? await _initDatabase();
      await _ensureMetaTable(db);
      final rows = await db.query(
        'app_meta',
        where: 'meta_key = ?',
        whereArgs: [key],
        limit: 1,
      );
      if (rows.isNotEmpty) {
        return rows.first['meta_value']?.toString();
      }
    } catch (_) {}
    return null;
  }

  Future<void> setMetaValue(String key, String value) async {
    try {
      final db = _db ?? await _initDatabase();
      await _ensureMetaTable(db);
      await db.insert(
        'app_meta',
        {'meta_key': key, 'meta_value': value},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}
  }

  Future<void> _loadRemoteConfigFromSqlite() async {
    final savedUrl = await getMetaValue('remote_supabase_url');
    final savedKey = await getMetaValue('remote_supabase_anon_key');
    final savedBackupUrl = await getMetaValue('remote_backup_supabase_url');
    final savedBackupKey = await getMetaValue('remote_backup_supabase_anon_key');
    final savedApiBase = await getMetaValue('remote_api_base_url');

    if (savedUrl != null && savedUrl.startsWith('http')) {
      _supabaseUrl = savedUrl;
    }
    if (savedKey != null && savedKey.isNotEmpty) {
      _apiKey = savedKey;
    }
    if (savedBackupUrl != null && savedBackupUrl.startsWith('http')) {
      _backupSupabaseUrl = savedBackupUrl;
    }
    if (savedBackupKey != null && savedBackupKey.isNotEmpty) {
      _backupSupabaseAnonKey = savedBackupKey;
    }
    if (savedApiBase != null && savedApiBase.startsWith('http')) {
      if (savedApiBase.contains('pointage-pro.vercel.app')) {
        _apiBaseUrl = _defaultApiBaseUrl;
        await setMetaValue('remote_api_base_url', _apiBaseUrl);
      } else {
        _apiBaseUrl = savedApiBase;
      }
    }
    final savedLb = await getMetaValue('leaderboard_enabled');
    if (savedLb != null) {
      leaderboardEnabledNotifier.value = savedLb != '0';
    }
  }

  Future<bool> _applyRemoteConfigMap(Map<String, dynamic> data) async {
    bool changed = false;
    final newUrl = data['supabase_url']?.toString().trim() ?? '';
    final newKey = data['supabase_anon_key']?.toString().trim() ?? '';
    final newBackupUrl = data['backup_supabase_url']?.toString().trim() ?? '';
    final newBackupKey = data['backup_supabase_anon_key']?.toString().trim() ?? '';
    final newApiBase = data['api_base_url']?.toString().trim() ?? '';

    if (newUrl.startsWith('http') && newKey.isNotEmpty) {
      if (newUrl != _supabaseUrl || newKey != _apiKey) {
        _supabaseUrl = newUrl;
        _apiKey = newKey;
        changed = true;
      }
      await setMetaValue('remote_supabase_url', newUrl);
      await setMetaValue('remote_supabase_anon_key', newKey);
    }

    if (newBackupUrl.startsWith('http') && newBackupKey.isNotEmpty) {
      _backupSupabaseUrl = newBackupUrl;
      _backupSupabaseAnonKey = newBackupKey;
      await setMetaValue('remote_backup_supabase_url', newBackupUrl);
      await setMetaValue('remote_backup_supabase_anon_key', newBackupKey);
    }

    if (newApiBase.startsWith('http')) {
      _apiBaseUrl = newApiBase.replaceAll(RegExp(r'/$'), '');
      await setMetaValue('remote_api_base_url', _apiBaseUrl);
    }

    return changed;
  }

  Future<bool> refreshRemoteConfig() async {
    final endpoints = <String>{
      "$_apiBaseUrl/api/config/remote",
      _githubBootstrapUrl,
    }.toList();

    for (final endpoint in endpoints) {
      try {
        final response = await http.get(Uri.parse(endpoint)).timeout(const Duration(seconds: 5));
        if (response.statusCode == 200) {
          final parsed = jsonDecode(response.body);
          if (parsed is Map<String, dynamic>) {
            await _applyRemoteConfigMap(parsed);
            return true;
          }
        }
      } catch (_) {
        // Essai sur le miroir suivant (GitHub Raw / Vercel)
      }
    }
    return false;
  }

  bool _shouldFailoverStatus(int statusCode) {
    return statusCode == 401 ||
        statusCode == 402 ||
        statusCode == 403 ||
        statusCode == 429 ||
        statusCode >= 500;
  }

  Future<bool> _tryFailoverSupabase() async {
    final prevUrl = _supabaseUrl;
    final prevKey = _apiKey;

    if (_backupSupabaseUrl.isNotEmpty &&
        _backupSupabaseAnonKey.isNotEmpty &&
        _supabaseUrl != _backupSupabaseUrl) {
      _supabaseUrl = _backupSupabaseUrl;
      _apiKey = _backupSupabaseAnonKey;
      await setMetaValue('remote_supabase_url', _supabaseUrl);
      await setMetaValue('remote_supabase_anon_key', _apiKey);
      return true;
    }

    await refreshRemoteConfig();
    return _supabaseUrl != prevUrl || _apiKey != prevKey;
  }

  Future<Map<String, dynamic>?> fetchUnseenBroadcast(String orgId, {String? employeeId}) async {
    if (orgId.trim().isEmpty) return null;
    try {
      final Uri url = Uri.parse(
        "$_supabaseUrl/rest/v1/pointage_organizations?id=eq.$orgId&select=security_config&limit=1"
      );
      var response = await http.get(url, headers: _headers).timeout(const Duration(seconds: 6));

      if (_shouldFailoverStatus(response.statusCode)) {
        final switched = await _tryFailoverSupabase();
        if (switched) {
          final retryUrl = Uri.parse(
            "$_supabaseUrl/rest/v1/pointage_organizations?id=eq.$orgId&select=security_config&limit=1"
          );
          response = await http.get(retryUrl, headers: _headers).timeout(const Duration(seconds: 6));
        }
      }

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        if (data.isNotEmpty && data.first['security_config'] is Map) {
          final sc = Map<String, dynamic>.from(data.first['security_config']);
          final latest = sc['latest_broadcast'];
          if (latest is Map) {
            final broadcast = Map<String, dynamic>.from(latest);
            final broadcastId = broadcast['id']?.toString() ?? '';
            if (broadcastId.isEmpty) return null;

            // Vérification de ciblage segmenté (ne jamais afficher aux collaborateurs non concernés)
            final targetList = broadcast['target_employee_ids'];
            if (targetList is List) {
              final empId = (employeeId ?? (await getStoredEmployeeSession())?.id ?? '').trim();
              final allowedIds = targetList.map((e) => e.toString().trim()).toSet();
              if (empId.isNotEmpty && !allowedIds.contains(empId)) {
                return null;
              }
            }

            final seenId = await getMetaValue('last_seen_broadcast_id');
            if (seenId != broadcastId) {
              return broadcast;
            }
          }
        }
      }
    } catch (_) {
      // Hors-ligne ou erreur réseau temporaire
    }
    return null;
  }

  Future<void> markBroadcastSeen(String broadcastId) async {
    if (broadcastId.trim().isEmpty) return;
    await setMetaValue('last_seen_broadcast_id', broadcastId.trim());
  }

  // ==================== PHOTO LOCALE & ANTI-FRAUDE 3 PALIERS ====================

  /// Copie la photo capturée en direct dans le stockage privé local (jamais envoyée sur le cloud).
  Future<String?> saveLocalProfilePhoto(String employeeId, String tempPhotoPath) async {
    try {
      final src = File(tempPhotoPath);
      if (!await src.exists()) return null;
      final dir = await getApplicationDocumentsDirectory();
      final cleanId = employeeId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final destPath = '${dir.path}/watillo_profile_$cleanId.jpg';
      await src.copy(destPath);
      await setMetaValue('local_profile_photo_$cleanId', destPath);
      localProfilePhotoNotifier.value = destPath;
      return destPath;
    } catch (e) {
      print("Erreur saveLocalProfilePhoto: $e");
      return null;
    }
  }

  Future<String?> getLocalProfilePhotoPath(String employeeId) async {
    try {
      final cleanId = employeeId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final saved = await getMetaValue('local_profile_photo_$cleanId');
      if (saved != null && saved.isNotEmpty && await File(saved).exists()) {
        if (localProfilePhotoNotifier.value != saved) {
          localProfilePhotoNotifier.value = saved;
        }
        return saved;
      }
      final dir = await getApplicationDocumentsDirectory();
      final fallback = '${dir.path}/watillo_profile_$cleanId.jpg';
      if (await File(fallback).exists()) {
        if (localProfilePhotoNotifier.value != fallback) {
          localProfilePhotoNotifier.value = fallback;
        }
        return fallback;
      }
    } catch (_) {}
    return null;
  }

  Future<void> saveDeviceLock(String employeeId, String orgId) async {
    await setMetaValue('device_locked_emp_org_$orgId', employeeId);
    await setMetaValue('device_locked_employee_id', employeeId);
    await setMetaValue('device_locked_org_id', orgId);
  }

  Future<String?> getDeviceLockedEmployeeId([String? orgId]) async {
    if (orgId != null && orgId.isNotEmpty) {
      return await getMetaValue('device_locked_emp_org_$orgId');
    }
    final active = await getStoredEmployeeSession();
    if (active != null) return active.id;
    return await getMetaValue('device_locked_employee_id');
  }

  /// Garde-fou Anti-Multi-Compte STRICTEMENT SCOPÉ PAR ORGANISATION :
  /// 1 smartphone = max 1 collaborateur dans une même entreprise, tout en permettant au même individu
  /// de rejoindre et pointer dans plusieurs entreprises différentes depuis son propre téléphone.
  Future<void> _enforceSingleAccountDeviceGuard({
    required String targetEmployeeId,
    required String targetEmployeeName,
    required String orgId,
    required String orgCode,
    required String deviceId,
  }) async {
    // 1. Vérification locale par organisation
    final lockedEmpIdInSameOrg = await getMetaValue('device_locked_emp_org_$orgId');
    if (lockedEmpIdInSameOrg != null &&
        lockedEmpIdInSameOrg.isNotEmpty &&
        lockedEmpIdInSameOrg != targetEmployeeId) {
      bool oldStillBoundInOrg = true;
      try {
        final checkResp = await http
            .get(
              Uri.parse(
                "$_supabaseUrl/rest/v1/pointage_employees?org_id=eq.$orgId&id=eq.$lockedEmpIdInSameOrg&select=bound_device_id,is_active&limit=1",
              ),
              headers: _headers,
            )
            .timeout(const Duration(seconds: 6));
        if (checkResp.statusCode == 200) {
          final rows = jsonDecode(checkResp.body) as List<dynamic>;
          if (rows.isEmpty) {
            oldStillBoundInOrg = false;
          } else {
            final bound = rows.first['bound_device_id']?.toString() ?? '';
            final active = rows.first['is_active'] != false;
            if (!active || bound != deviceId) {
              oldStillBoundInOrg = false;
            }
          }
        }
      } catch (_) {
        oldStillBoundInOrg = true;
      }

      if (oldStillBoundInOrg) {
        await reportFraudSuspicion(
          orgId: orgId,
          orgCode: orgCode,
          employeeId: targetEmployeeId,
          employeeName: targetEmployeeName,
          reasonCode: 'MULTI_ACCOUNT_DEVICE_ATTEMPT',
          deviceId: deviceId,
          details: {'locked_employee_id': lockedEmpIdInSameOrg, 'scope': 'per_org_local'},
        );
        throw Exception(
          "Ce téléphone est déjà lié à un autre profil dans cette organisation. Utilisez 'Aider un Collègue' ou demandez au Gérant de délier l'appareil.",
        );
      }
    }

    // 2. Vérification serveur dans la MÊME organisation (empêche le prêt de smartphone même après réinstallation)
    try {
      final encDev = Uri.encodeQueryComponent(deviceId);
      final serverCheck = await http
          .get(
            Uri.parse(
              "$_supabaseUrl/rest/v1/pointage_employees?org_id=eq.$orgId&bound_device_id=eq.$encDev&id=neq.$targetEmployeeId&is_active=eq.true&select=id,full_name&limit=1",
            ),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 6));
      if (serverCheck.statusCode == 200) {
        final conflicts = jsonDecode(serverCheck.body) as List<dynamic>;
        if (conflicts.isNotEmpty) {
          final other = Map<String, dynamic>.from(conflicts.first as Map);
          await reportFraudSuspicion(
            orgId: orgId,
            orgCode: orgCode,
            employeeId: targetEmployeeId,
            employeeName: targetEmployeeName,
            reasonCode: 'MULTI_ACCOUNT_DEVICE_ATTEMPT',
            deviceId: deviceId,
            details: {'locked_employee_id': other['id'], 'locked_employee_name': other['full_name'], 'scope': 'per_org_server'},
          );
          throw Exception(
            "Appareil déjà verrouillé sur un autre compte de cette entreprise (${other['full_name'] ?? 'collègue'}). Demandez au Gérant de délier cet appareil.",
          );
        }
      }
    } catch (e) {
      if (e.toString().contains('verrouillé sur un autre compte')) rethrow;
    }
  }

  Future<bool> _sendFraudLogDirectToSupabase({
    required String orgId,
    String? orgCode,
    required String employeeId,
    required String employeeName,
    required String reasonCode,
    String? deviceId,
    Map<String, dynamic>? details,
  }) async {
    try {
      const Map<String, int> riskPointsMap = {
        'MOCK_GPS_DETECTED': 60,
        'FAKE_GPS_APP_INSTALLED': 70,
        'ROOT_HOOK_DETECTED': 80,
        'EMULATOR_DETECTED': 70,
        'GPS_NETWORK_DIVERGENCE': 65,
        'GNSS_SPOOF_ANOMALY': 60,
        'TELEPORT_SPEED_ANOMALY': 65,
        'MULTI_ACCOUNT_DEVICE_ATTEMPT': 50,
        'FACE_DUPLICATE_ATTEMPT': 55,
        'FACE_MISMATCH_PUNCH': 55,
        'LATE_CHECKOUT_SUSPICION': 35,
        'FACE_MISMATCH_ASSISTED': 35,
        'WIFI_BSSID_MISMATCH': 25,
      };
      const Map<String, String> riskLabelsMap = {
        'MOCK_GPS_DETECTED': 'Position GPS simulée (Fake GPS / Mock Location)',
        'FAKE_GPS_APP_INSTALLED': 'Application Fake GPS / Spoofer détectée sur le téléphone',
        'ROOT_HOOK_DETECTED': 'Appareil rooté ou module de hook (Magisk/LSPosed/Frida)',
        'EMULATOR_DETECTED': 'Émulateur Android détecté',
        'GPS_NETWORK_DIVERGENCE': 'Incohérence majeure GPS satellite vs réseau GSM/Wi-Fi',
        'GNSS_SPOOF_ANOMALY': 'Anomalie matérielle GNSS (signal synthétique figé)',
        'TELEPORT_SPEED_ANOMALY': 'Téléportation GPS impossible détectée',
        'FACE_DUPLICATE_ATTEMPT': 'Tentative d\'enrôlement d\'un visage déjà lié à un autre compte',
        'FACE_MISMATCH_PUNCH': 'Échec vérification faciale directe au pointage (suspicion usurpation)',
        'LATE_CHECKOUT_SUSPICION': 'Départ anormalement tardif (> +30 min après fin prévue)',
        'FACE_MISMATCH_ASSISTED': 'Échec vérification faciale assistée',
        'WIFI_BSSID_MISMATCH': 'Wi-Fi entreprise requis non détecté',
      };
      final int delta = riskPointsMap[reasonCode] ?? 20;
      final String severity = delta >= 50 ? 'CRITICAL' : 'WARNING';
      final spooferList = (details?['spoofer_packages'] is List)
          ? (details!['spoofer_packages'] as List).map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
          : (details?['installed_mock_apps'] is List
              ? (details!['installed_mock_apps'] as List).map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
              : const <String>[]);
      final reasonsList = (details?['reasons'] is List)
          ? (details!['reasons'] as List).map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
          : const <String>[];
      final String suffix = spooferList.isNotEmpty
          ? ' [${spooferList.take(2).join(', ')}]'
          : (reasonsList.isNotEmpty ? ' [${reasonsList.take(2).join(', ')}]' : '');
      final String enrichedLabel = '${riskLabelsMap[reasonCode] ?? reasonCode}$suffix';

      // Chaîne SHA-256 obligatoire (prev_hash / entry_hash NOT NULL sur pointage_audit_logs)
      String prevHash = 'GENESIS';
      try {
        final latestResp = await http
            .get(
              Uri.parse("$_supabaseUrl/rest/v1/pointage_audit_logs?select=entry_hash&order=created_at.desc&limit=1"),
              headers: _headers,
            )
            .timeout(const Duration(seconds: 5));
        if (latestResp.statusCode == 200) {
          final rows = jsonDecode(latestResp.body);
          if (rows is List && rows.isNotEmpty) {
            final h = rows.first['entry_hash']?.toString();
            if (h != null && h.isNotEmpty) prevHash = h;
          }
        }
      } catch (_) {}

      final String createdAt = DateTime.now().toUtc().toIso8601String();
      const String ipAddress = 'Mobile App';
      const String userAgent = 'Watillo Employé Android';
      final Map<String, dynamic> eventDetails = {
        'employee_id': employeeId,
        'employee_name': employeeName,
        'reason_code': reasonCode,
        'reason_label': enrichedLabel,
        'score_delta': delta,
        'tier': severity == 'CRITICAL' ? 'CRITICAL' : 'MODERATE',
        if (deviceId != null) 'device_id': deviceId,
        if (details != null) ...details,
      };
      final String entryHash = sha256
          .convert(utf8.encode(jsonEncode({
            'prev_hash': prevHash,
            'org_id': orgId,
            'event_type': 'FRAUD_SUSPICION',
            'severity': severity,
            'actor_identifier': employeeId,
            'ip_address': ipAddress,
            'created_at': createdAt,
            'details': eventDetails,
          })))
          .toString();

      final postResp = await http
          .post(
            Uri.parse("$_supabaseUrl/rest/v1/pointage_audit_logs"),
            headers: _headers,
            body: jsonEncode({
              'org_id': orgId,
              if (orgCode != null) 'org_code': orgCode,
              'event_type': 'FRAUD_SUSPICION',
              'severity': severity,
              'actor_name': employeeName,
              'actor_identifier': employeeId,
              'ip_address': ipAddress,
              'user_agent': userAgent,
              'details': eventDetails,
              'prev_hash': prevHash,
              'entry_hash': entryHash,
              'created_at': createdAt,
            }),
          )
          .timeout(const Duration(seconds: 8));

      if (postResp.statusCode >= 200 && postResp.statusCode < 300) {
        return true;
      }
      debugPrint("Erreur Supabase FRAUD_SUSPICION (${postResp.statusCode}): ${postResp.body}");
    } catch (e) {
      debugPrint("Exception Supabase FRAUD_SUSPICION ($reasonCode): $e");
    }
    return false;
  }

  Future<void> _enqueuePendingFraudReport(Map<String, dynamic> entry) async {
    try {
      final raw = await getMetaValue('pending_fraud_reports');
      final List<dynamic> list = (raw != null && raw.isNotEmpty) ? (jsonDecode(raw) as List<dynamic>) : [];
      list.add(entry);
      final trimmed = list.length > 30 ? list.sublist(list.length - 30) : list;
      await setMetaValue('pending_fraud_reports', jsonEncode(trimmed));
    } catch (_) {}
  }

  Future<void> flushPendingFraudReports() async {
    try {
      final raw = await getMetaValue('pending_fraud_reports');
      if (raw == null || raw.isEmpty) return;
      final List<dynamic> list = jsonDecode(raw) as List<dynamic>;
      if (list.isEmpty) return;

      final List<dynamic> remaining = [];
      for (final item in list) {
        if (item is! Map) continue;
        final ok = await _sendFraudLogDirectToSupabase(
          orgId: item['org_id']?.toString() ?? '',
          orgCode: item['org_code']?.toString(),
          employeeId: item['employee_id']?.toString() ?? '',
          employeeName: item['employee_name']?.toString() ?? 'Collaborateur',
          reasonCode: item['reason_code']?.toString() ?? 'MOCK_GPS_DETECTED',
          deviceId: item['device_id']?.toString(),
          details: item['details'] is Map ? Map<String, dynamic>.from(item['details'] as Map) : null,
        );
        if (!ok) {
          remaining.add(item);
        }
      }
      await setMetaValue('pending_fraud_reports', jsonEncode(remaining));
    } catch (_) {}
  }

  /// Remonte un incident de suspicion (barème 3 paliers) vers /api/fraud/report avec fallback SHA-256 direct Supabase + file d'attente hors-ligne.
  Future<Map<String, dynamic>?> reportFraudSuspicion({
    required String orgId,
    String? orgCode,
    required String employeeId,
    required String employeeName,
    required String reasonCode,
    String? deviceId,
    Map<String, dynamic>? details,
  }) async {
    try {
      final url = Uri.parse("$_apiBaseUrl/api/fraud/report");
      final resp = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'org_id': orgId,
          if (orgCode != null) 'org_code': orgCode,
          'employee_id': employeeId,
          'employee_name': employeeName,
          'reason_code': reasonCode,
          if (deviceId != null) 'device_id': deviceId,
          if (details != null) 'details': details,
        }),
      ).timeout(const Duration(seconds: 6));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        return Map<String, dynamic>.from(jsonDecode(resp.body));
      }
    } catch (e) {
      debugPrint("Avertissement reportFraudSuspicion ($reasonCode): $e");
    }

    // Fallback direct Supabase avec chaîne SHA-256 complète
    final sentDirect = await _sendFraudLogDirectToSupabase(
      orgId: orgId,
      orgCode: orgCode,
      employeeId: employeeId,
      employeeName: employeeName,
      reasonCode: reasonCode,
      deviceId: deviceId,
      details: details,
    );

    if (!sentDirect) {
      await _enqueuePendingFraudReport({
        'org_id': orgId,
        if (orgCode != null) 'org_code': orgCode,
        'employee_id': employeeId,
        'employee_name': employeeName,
        'reason_code': reasonCode,
        if (deviceId != null) 'device_id': deviceId,
        if (details != null) 'details': details,
      });
    }
    return null;
  }

  List<String>? _cachedAllowedWifiBssids;

  static List<String> _extractNormalizedBssids(dynamic estData) {
    if (estData is! Map) return const [];
    final Set<String> out = <String>{};
    final dynamic single = estData['wifi_bssid'];
    if (single is String && single.trim().isNotEmpty) {
      out.add(single.trim().replaceAll('-', ':').toUpperCase());
    }
    final dynamic list = estData['wifi_bssids'];
    if (list is List) {
      for (final item in list) {
        if (item is String && item.trim().isNotEmpty) {
          out.add(item.trim().replaceAll('-', ':').toUpperCase());
        }
      }
    }
    return out.toList();
  }

  /// Retourne la liste normalisée (MAJUSCULES, format XX:XX:...) des BSSID Wi-Fi autorisés pour le site.
  Future<List<String>> getAllowedSiteWifiBssids() async {
    if (_cachedAllowedWifiBssids != null) {
      return _cachedAllowedWifiBssids!;
    }
    try {
      final raw = await getMetaValue('site_wifi_bssids');
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          _cachedAllowedWifiBssids = decoded
              .whereType<String>()
              .map((s) => s.trim().replaceAll('-', ':').toUpperCase())
              .where((s) => s.isNotEmpty)
              .toList();
          return _cachedAllowedWifiBssids!;
        }
      }
    } catch (_) {}
    return const [];
  }

  // ==================== RÉOUVERTURE EXCEPTIONNELLE (1 FOIS / JOUR) ====================

  String _reopenMetaKey(String employeeId, DateTime localDay) {
    final dk = '${localDay.year}-${localDay.month.toString().padLeft(2, '0')}-${localDay.day.toString().padLeft(2, '0')}';
    return 'day_reopen_at_${employeeId}_$dk';
  }

  String _reopenCountMetaKey(String employeeId, DateTime localDay) {
    final dk = '${localDay.year}-${localDay.month.toString().padLeft(2, '0')}-${localDay.day.toString().padLeft(2, '0')}';
    return 'day_reopen_punch_count_${employeeId}_$dk';
  }

  Future<DateTime?> getDailyReopenAtUtc(String employeeId, DateTime localDay) async {
    final raw = await getMetaValue(_reopenMetaKey(employeeId, localDay));
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }

  Future<int?> getDailyReopenPunchCount(String employeeId, DateTime localDay) async {
    final raw = await getMetaValue(_reopenCountMetaKey(employeeId, localDay));
    if (raw == null || raw.isEmpty) return null;
    return int.tryParse(raw);
  }

  Future<bool> hasUsedDailyReopenException(String employeeId, DateTime localDay) async {
    return (await getDailyReopenAtUtc(employeeId, localDay)) != null;
  }

  Future<DateTime> markDailyReopenExceptionUsed({
    required EmployeeSession session,
    required DateTime localDay,
    required int currentTodayPunchCount,
  }) async {
    final nowUtc = DateTime.now().toUtc();
    await setMetaValue(_reopenMetaKey(session.id, localDay), nowUtc.toIso8601String());
    await setMetaValue(_reopenCountMetaKey(session.id, localDay), currentTodayPunchCount.toString());
    // Tracer silencieusement côté audit (sans bloquer si hors-ligne)
    unawaited(
      _sendFraudLogDirectToSupabase(
        orgId: session.orgId,
        orgCode: session.orgCode,
        employeeId: session.id,
        employeeName: session.fullName,
        reasonCode: 'DAY_REOPENED_EXCEPTION',
        details: {
          'reopened_at_utc': nowUtc.toIso8601String(),
          'local_date': '${localDay.year}-${localDay.month.toString().padLeft(2, '0')}-${localDay.day.toString().padLeft(2, '0')}',
          'attempt': '1/1',
        },
      ),
    );
    return nowUtc;
  }

  // ==================== CLASSEMENT PONCTUALITÉ (GAMIFICATION) ====================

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
          final enabled = decoded['leaderboard_enabled'] != false;
          leaderboardEnabledNotifier.value = enabled;
          await setMetaValue('leaderboard_enabled', enabled ? '1' : '0');
          return Map<String, dynamic>.from(decoded);
        }
      }
    } catch (_) {}

    // Fallback direct Supabase REST si backend Vercel indisponible
    return _computeLeaderboardDirectFallback(
      orgId: orgId,
      period: period,
      customStart: customStart,
      customEnd: customEnd,
      siteId: siteId,
    );
  }

  Future<Map<String, dynamic>> _computeLeaderboardDirectFallback({
    required String orgId,
    required String period,
    String? customStart,
    String? customEnd,
    String siteId = 'ALL',
  }) async {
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
    final enabled = secCfg['leaderboard_enabled'] != false;
    leaderboardEnabledNotifier.value = enabled;
    await setMetaValue('leaderboard_enabled', enabled ? '1' : '0');

    final trackBreaks = secCfg['leaderboard_track_breaks'] == true;
    final trackDeparture = secCfg['leaderboard_track_departure'] == true;

    final employees = res[1].statusCode == 200 ? List<Map<String, dynamic>>.from(jsonDecode(res[1].body)) : <Map<String, dynamic>>[];
    final schedules = res[2].statusCode == 200 ? List<Map<String, dynamic>>.from(jsonDecode(res[2].body)) : <Map<String, dynamic>>[];
    final allLogs = res[3].statusCode == 200 ? List<Map<String, dynamic>>.from(jsonDecode(res[3].body)) : <Map<String, dynamic>>[];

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
    final schedMap = <String, Map<String, dynamic>>{
      for (final s in schedules) if (s['id'] != null) s['id'].toString(): s,
    };
    final scopedEmps = siteId != 'ALL'
        ? employees.where((e) => e['default_establishment_id']?.toString() == siteId).toList()
        : employees;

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
        final empId = l['employee_id']?.toString() ?? '';
        final dt = DateTime.tryParse(l['recorded_at_utc']?.toString() ?? '')?.toUtc();
        if (empId.isEmpty || dt == null) continue;
        final dk = '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
        byEmpDay.putIfAbsent(empId, () => {}).putIfAbsent(dk, () => []).add({...l, '_dt': dt, '_min': dt.hour * 60 + dt.minute});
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
        final baseStartMin = EmployeeSession.parseClockMinutes(sched?['morning_start']?.toString() ?? '08:00', 8 * 60);
        final baseTol = (sched?['tolerance_minutes'] as num?)?.toInt() ?? 15;
        final baseLunchStart = EmployeeSession.parseClockMinutes((sched?['lunch_start'] ?? sched?['morning_end'])?.toString() ?? '12:00', 12 * 60);
        final baseLunchEnd = EmployeeSession.parseClockMinutes((sched?['lunch_end'] ?? sched?['afternoon_start'])?.toString() ?? '14:00', 14 * 60);
        final baseEndMin = EmployeeSession.parseClockMinutes(sched?['afternoon_end']?.toString() ?? '17:00', 17 * 60);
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
          final startMin = EmployeeSession.parseClockMinutes(mission?['morning_start']?.toString() ?? '', baseStartMin);
          final tol = (mission?['tolerance_minutes'] as num?)?.toInt() ?? baseTol;
          final lunchStartMin = EmployeeSession.parseClockMinutes(mission?['lunch_start']?.toString() ?? '', baseLunchStart);
          final lunchEndMin = EmployeeSession.parseClockMinutes(mission?['lunch_end']?.toString() ?? '', baseLunchEnd);
          final endMin = EmployeeSession.parseClockMinutes(mission?['afternoon_end']?.toString() ?? '', baseEndMin);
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
      'leaderboard_enabled': enabled,
      'criteria': {
        'track_arrival': true,
        'track_breaks': trackBreaks,
        'track_departure': trackDeparture,
      },
      'period': period,
      'start_date': '${start.year}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}',
      'end_date': '${end.year}-${end.month.toString().padLeft(2, '0')}-${end.day.toString().padLeft(2, '0')}',
      'rankings': rankings,
    };
  }
}

extension SafeSlice on String {
  String sliceSafe(int start, int end) {
    if (length <= start) return this;
    if (length <= end) return substring(start);
    return substring(start, end);
  }
}
