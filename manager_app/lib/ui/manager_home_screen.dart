import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/manager_api_service.dart';
import '../services/manager_push_service.dart';
import '../services/manager_realtime_service.dart';
import '../services/manager_reminder_service.dart';
import '../services/manager_update_service.dart';
import 'manager_login_screen.dart';
import 'manager_qr_pdf_helper.dart';
import 'releves_rh_drawer.dart';
import 'tabs/arbitrage_tab.dart';
import 'tabs/classement_tab.dart';
import 'tabs/cockpit_tab.dart';
import 'tabs/couloirs_tab.dart';
import 'tabs/manager_leaderboard_modal.dart';
import 'tabs/parametres_tab.dart';
import 'tabs/personnel_tab.dart';
import 'tabs/securite_tab.dart';
import 'tabs/sites_tab.dart';
import 'watillo_logo.dart';

class ManagerHomeScreen extends StatefulWidget {
  final ManagerSession session;

  const ManagerHomeScreen({super.key, required this.session});

  @override
  State<ManagerHomeScreen> createState() => _ManagerHomeScreenState();
}

class _ManagerHomeScreenState extends State<ManagerHomeScreen> {
  final _api = ManagerApiService();
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  late ManagerSession _session;

  String _activeTab = 'cockpit'; // 'cockpit' | 'sites' | 'equipe' | 'plannings' | 'justifs' | 'parametres'
  String _selectedSiteId = 'ALL';
  String _dateMode = 'today';
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now();

  bool _loading = true;
  bool _refreshing = false;
  int _quickAddEmpTrigger = 0;
  int _quickAddSiteTrigger = 0;
  int _missionsTabTrigger = 0;

  Map<String, dynamic>? _org;
  List<Map<String, dynamic>> _sites = [];
  List<Map<String, dynamic>> _employees = [];
  List<Map<String, dynamic>> _schedules = [];
  List<Map<String, dynamic>> _logs = [];
  List<Map<String, dynamic>> _justifications = [];
  List<Map<String, dynamic>> _auditLogs = [];
  Map<String, dynamic> _fraudSummary = {'suspects': [], 'critical_count': 0, 'moderate_count': 0, 'total_events': 0};
  Timer? _autoTimer;
  StreamSubscription<Map<String, dynamic>>? _fcmSub;
  StreamSubscription<String>? _realtimeSub;

  @override
  void initState() {
    super.initState();
    _session = widget.session;
    ManagerPushService().syncManagerSubscription(_session.orgId);
    _fcmSub = ManagerPushService().foregroundEventStream.listen((evt) {
      if (!mounted) return;
      _loadData(silent: true);
      if (evt['opened'] == true && evt['type'] == 'NEW_JUSTIFICATION') {
        setState(() => _activeTab = 'justifs');
      } else if (evt['opened'] == true && evt['type'] == 'FRAUD_SUSPICION') {
        setState(() => _activeTab = 'securite');
      }
    });
    ManagerRealtimeService().start(
      supabaseUrl: _api.supabaseUrl,
      anonKey: _api.supabaseAnonKey,
      orgId: _session.orgId,
    );
    _realtimeSub = ManagerRealtimeService().eventsStream.listen((_) {
      if (mounted) _loadData(silent: true);
    });
    _loadData();
    _autoTimer = Timer.periodic(const Duration(seconds: 25), (_) => _loadData(silent: true));
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) ManagerUpdateService().checkForUpdate(context: context);
    });
  }

  @override
  void dispose() {
    _realtimeSub?.cancel();
    _fcmSub?.cancel();
    _autoTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadData({bool silent = false}) async {
    if (!silent && mounted) setState(() => _refreshing = true);
    try {
      final snap = await _api.loadDashboardSnapshot(
        orgId: _session.orgId,
        startDate: _startDate,
        endDate: _endDate,
      );
      if (!mounted) return;
      final org = snap['org'] as Map<String, dynamic>?;
      if (org != null) {
        _session = ManagerSession(
          orgId: org['id']?.toString() ?? _session.orgId,
          orgName: org['name']?.toString() ?? _session.orgName,
          orgCode: org['org_code']?.toString() ?? _session.orgCode,
          managerName: _session.managerName,
        );
      }
      setState(() {
        _org = org;
        _sites = List<Map<String, dynamic>>.from(snap['sites'] ?? []);
        _employees = List<Map<String, dynamic>>.from(snap['employees'] ?? []);
        _schedules = List<Map<String, dynamic>>.from(snap['schedules'] ?? []);
        _logs = List<Map<String, dynamic>>.from(snap['logs'] ?? []);
        _justifications = List<Map<String, dynamic>>.from(snap['justifications'] ?? []);
        _auditLogs = List<Map<String, dynamic>>.from(snap['auditLogs'] ?? []);
        _fraudSummary = Map<String, dynamic>.from(snap['fraudSummary'] ?? {});
        _loading = false;
        _refreshing = false;
      });
      ManagerReminderService().checkLiveUpdates(
        justifications: _justifications,
        auditLogs: _auditLogs,
      );
      if (!silent) {
        ManagerReminderService().scheduleDailyMorningSummary(
          schedules: _schedules,
          employees: _employees,
          logs: _logs,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w700)),
        backgroundColor: const Color(0xFF0F172A),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  Map<String, dynamic> get _secConfig =>
      _org?['security_config'] is Map ? Map<String, dynamic>.from(_org!['security_config']) : {};

  Map<String, dynamic> get _scheduleOverridesMap =>
      _secConfig['schedule_day_overrides'] is Map ? Map<String, dynamic>.from(_secConfig['schedule_day_overrides']) : {};

  Widget _buildOrgBrandAvatar(double size) {
    final rawLogo = _secConfig['org_logo']?.toString();
    if (rawLogo != null && rawLogo.startsWith('data:image')) {
      try {
        final bytes = base64Decode(rawLogo.split(',').last);
        return ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: Image.memory(bytes, width: size, height: size, fit: BoxFit.cover),
        );
      } catch (_) {}
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: const Color(0xFFFBBF24).withValues(alpha: 0.4)),
      ),
      child: Center(child: WatilloLogoMark(size: size * 0.65)),
    );
  }

  Future<void> _openRelevesDrawer() async {
    await RelevesRhDrawer.show(
      context,
      session: _session,
      employees: _employees,
      schedules: _schedules,
      scheduleOverridesMap: _scheduleOverridesMap,
    );
  }

  Future<void> _openBroadcastModal() async {
    final msgCtrl = TextEditingController();
    bool sending = false;
    String targetMode = 'ALL'; // 'ALL' | 'SITES' | 'CUSTOM'
    final selectedSiteIds = <String>{};
    final selectedEmpIds = _employees.map((e) => e['id'].toString()).toSet();
    String empSearch = '';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final visibleEmps = _employees.where((e) {
            if (empSearch.trim().isEmpty) return true;
            final q = empSearch.toLowerCase();
            return (e['full_name']?.toString().toLowerCase().contains(q) ?? false) ||
                (e['employee_matricule']?.toString().toLowerCase().contains(q) ?? false);
          }).toList();

          final bool missingTarget = (targetMode == 'SITES' && selectedSiteIds.isEmpty) ||
              (targetMode == 'CUSTOM' && selectedEmpIds.isEmpty);

          return Padding(
            padding: EdgeInsets.fromLTRB(18, 16, 18, MediaQuery.of(ctx).viewInsets.bottom + 24),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Diffuser une Alerte Push (FCM)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                      IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, color: Color(0xFF1D4ED8))),
                    ],
                  ),
                  const Text('Décidez précisément qui reçoit cette notification (même app fermée).', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                  const SizedBox(height: 10),

                  // Sélecteur de segmentation (Tout le monde / Par Site(s) / Personnalisé "Tous sauf...")
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: ChoiceChip(
                                label: const Center(child: Text('Tous', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                                selected: targetMode == 'ALL',
                                onSelected: (_) => setSheet(() => targetMode = 'ALL'),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: ChoiceChip(
                                label: const Center(child: Text('Par Site(s)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                                selected: targetMode == 'SITES',
                                onSelected: (_) => setSheet(() => targetMode = 'SITES'),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: ChoiceChip(
                                label: const Center(child: Text('Tous sauf…', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                                selected: targetMode == 'CUSTOM',
                                onSelected: (_) => setSheet(() => targetMode = 'CUSTOM'),
                              ),
                            ),
                          ],
                        ),
                        if (targetMode == 'SITES') ...[
                          const SizedBox(height: 8),
                          if (_sites.isEmpty)
                            const Text('Aucun site configuré.', style: TextStyle(fontSize: 11, color: Color(0xFF64748B)))
                          else
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: _sites.map((s) {
                                final sid = s['id'].toString();
                                final count = _employees.where((e) => e['default_establishment_id']?.toString() == sid).length;
                                final checked = selectedSiteIds.contains(sid);
                                return FilterChip(
                                  label: Text('${s['name']} ($count)', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                  selected: checked,
                                  selectedColor: const Color(0xFFDBEAFE),
                                  onSelected: (v) => setSheet(() {
                                    if (v) {
                                      selectedSiteIds.add(sid);
                                    } else {
                                      selectedSiteIds.remove(sid);
                                    }
                                  }),
                                );
                              }).toList(),
                            ),
                        ],
                        if (targetMode == 'CUSTOM') ...[
                          const SizedBox(height: 8),
                          TextField(
                            onChanged: (v) => setSheet(() => empSearch = v),
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.search_rounded, size: 17),
                              hintText: 'Chercher ou décocher les personnes exclues...',
                              isDense: true,
                              filled: true,
                              fillColor: Colors.white,
                              border: OutlineInputBorder(),
                            ),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('${selectedEmpIds.length}/${_employees.length} destinataire(s)', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF1D4ED8))),
                              Row(
                                children: [
                                  TextButton(
                                    onPressed: () => setSheet(() => selectedEmpIds.addAll(_employees.map((e) => e['id'].toString()))),
                                    child: const Text('Tout cocher', style: TextStyle(fontSize: 10.5)),
                                  ),
                                  TextButton(
                                    onPressed: () => setSheet(() => selectedEmpIds.clear()),
                                    child: const Text('Aucun', style: TextStyle(fontSize: 10.5, color: Color(0xFF64748B))),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Container(
                            constraints: const BoxConstraints(maxHeight: 165),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE2E8F0))),
                            child: ListView.builder(
                              shrinkWrap: true,
                              itemCount: visibleEmps.length,
                              itemBuilder: (_, idx) {
                                final e = visibleEmps[idx];
                                final eid = e['id'].toString();
                                return CheckboxListTile(
                                  dense: true,
                                  value: selectedEmpIds.contains(eid),
                                  onChanged: (v) => setSheet(() {
                                    if (v == true) {
                                      selectedEmpIds.add(eid);
                                    } else {
                                      selectedEmpIds.remove(eid);
                                    }
                                  }),
                                  title: Text(e['full_name']?.toString() ?? 'Agent', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                                  subtitle: Text(e['employee_matricule']?.toString() ?? '', style: const TextStyle(fontSize: 10)),
                                );
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  if (_secConfig['latest_broadcast'] is Map) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Dernière alerte (${(_secConfig['latest_broadcast'] as Map)['target_summary'] ?? 'Équipe'})',
                            style: const TextStyle(color: Color(0xFF1D4ED8), fontWeight: FontWeight.w900, fontSize: 10.5),
                          ),
                          const SizedBox(height: 2),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 110),
                            child: SingleChildScrollView(
                              child: Text(
                                '« ${(_secConfig['latest_broadcast'] as Map)['message'] ?? ''} »',
                                style: const TextStyle(color: Color(0xFF1E293B), fontSize: 11.5, fontWeight: FontWeight.w600, height: 1.35),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: msgCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText: 'Ex: Réunion générale à 08h30 dans le hall principal...',
                      filled: true,
                      fillColor: Color(0xFFF8FAFC),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton.icon(
                      onPressed: (sending || missingTarget)
                          ? null
                          : () async {
                              if (msgCtrl.text.trim().isEmpty) return;
                              setSheet(() => sending = true);
                              try {
                                final targetSummary = targetMode == 'ALL'
                                    ? 'Toute l\'entreprise'
                                    : (targetMode == 'SITES'
                                        ? '${selectedSiteIds.length} site(s) sélectionné(s)'
                                        : '${selectedEmpIds.length}/${_employees.length} collaborateur(s)');
                                final res = await _api.sendBroadcastPush(
                                  orgId: _session.orgId,
                                  message: msgCtrl.text,
                                  sender: _session.managerName,
                                  targetMode: targetMode,
                                  targetSiteIds: selectedSiteIds.toList(),
                                  targetEmployeeIds: selectedEmpIds.toList(),
                                  targetSummary: targetSummary,
                                );
                                if (ctx.mounted) Navigator.pop(ctx);
                                _toast(
                                  res['fcm_sent'] == true
                                      ? '✓ Alerte Push FCM envoyée ($targetSummary) !'
                                      : '✓ Annonce enregistrée ($targetSummary). Remarque : le relais Push FCM Vercel (/api/broadcast) est inactif — les téléphones fermés ne recevront la notification qu\'après déploiement du backend Vercel.',
                                );
                                await _loadData(silent: true);
                              } catch (e) {
                                setSheet(() => sending = false);
                                _toast(e.toString());
                              }
                            },
                      icon: const Icon(Icons.send_rounded, size: 16),
                      label: Text(sending ? 'Envoi...' : 'Diffuser aux destinataires choisis', style: const TextStyle(fontWeight: FontWeight.w800)),
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openSecurityDrawer() async {
    final sc = _secConfig;
    bool reqBio = sc['require_biometrics'] != false;
    bool reqFaceOnPunch = sc['require_face_on_punch'] != false;
    bool blockMock = sc['hard_block_mock_gps'] != false;
    bool devBind = sc['require_device_binding'] != false;
    bool wifiReq = sc['require_wifi_bssid'] == true;
    bool saving = false;
    final suspects = (_fraudSummary['suspects'] as List<dynamic>? ?? []);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => DraggableScrollableSheet(
          initialChildSize: 0.82,
          maxChildSize: 0.94,
          minChildSize: 0.45,
          expand: false,
          builder: (ctx, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Règles Anti-Triche & Sécurité', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, color: Color(0xFF1D4ED8))),
                ],
              ),
              SwitchListTile(
                title: const Text('Biométrie / Code PIN au pointage', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                subtitle: const Text('Exige Empreinte / Face ID ou PIN à chaque scan', style: TextStyle(fontSize: 11)),
                value: reqBio,
                activeThumbColor: const Color(0xFF1D4ED8),
                onChanged: (v) => setSheet(() => reqBio = v),
              ),
              SwitchListTile(
                title: const Text('Scan Visage (Face ID) obligatoire au pointage', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                subtitle: const Text('Prouve la présence physique réelle en comparant le visage au profil', style: TextStyle(fontSize: 11)),
                value: reqFaceOnPunch,
                activeThumbColor: const Color(0xFF1D4ED8),
                onChanged: (v) => setSheet(() => reqFaceOnPunch = v),
              ),
              SwitchListTile(
                title: const Text('Bouclier Anti-Fraude GPS 6 Couches', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                subtitle: const Text(
                  'Bloque Fake GPS, apps spoofer, Root/Magisk/Frida, émulateurs et divergence GNSS/Réseau',
                  style: TextStyle(fontSize: 11),
                ),
                value: blockMock,
                activeThumbColor: const Color(0xFF1D4ED8),
                onChanged: (v) => setSheet(() => blockMock = v),
              ),
              SwitchListTile(
                title: const Text('Liaison 1 Téléphone / Salarié', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                subtitle: const Text('Empêche de pointer pour autrui', style: TextStyle(fontSize: 11)),
                value: devBind,
                activeThumbColor: const Color(0xFF1D4ED8),
                onChanged: (v) => setSheet(() => devBind = v),
              ),
              SwitchListTile(
                title: const Text('Wi-Fi Obligatoire en Box', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                subtitle: const Text('Exige la présence d\'un Wi-Fi autorisé', style: TextStyle(fontSize: 11)),
                value: wifiReq,
                activeThumbColor: const Color(0xFF1D4ED8),
                onChanged: (v) => setSheet(() => wifiReq = v),
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        setSheet(() => saving = true);
                        await _api.updateSecurityConfig(
                          orgId: _session.orgId,
                          securityConfig: {
                            ...sc,
                            'require_biometrics': reqBio,
                            'require_face_on_punch': reqFaceOnPunch,
                            'hard_block_mock_gps': blockMock,
                            'require_device_binding': devBind,
                            'require_wifi_bssid': wifiReq,
                          },
                          auditEvent: 'SECURITY_MATRIX_UPDATED',
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _toast('✓ Règles anti-triche appliquées en direct !');
                        await _loadData();
                      },
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
                child: Text(saving ? 'Application...' : 'Appliquer les Règles de Sécurité', style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _openAuditDrawer();
                },
                icon: const Icon(Icons.radar_rounded, size: 16, color: Color(0xFF7C3AED)),
                label: const Text('Consulter le Journal d\'Audit Inviolable', style: TextStyle(color: Color(0xFF7C3AED), fontWeight: FontWeight.w800, fontSize: 12)),
              ),
              const Divider(height: 26),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('SUSPICIONS DE FRAUDE (3 PALIERS • 30J)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF0F172A))),
                  Text('${suspects.length} profil(s)', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF64748B))),
                ],
              ),
              const SizedBox(height: 8),
              if (suspects.isEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(14)),
                  child: const Text('Aucune suspicion détectée sur les 30 derniers jours.', style: TextStyle(color: Color(0xFF047857), fontSize: 12, fontWeight: FontWeight.w700)),
                )
              else
                ...suspects.map((s) {
                  final tier = s['tier']?.toString() ?? 'LOW';
                  final empId = s['employee_id']?.toString() ?? '';
                  final empName = s['employee_name']?.toString() ?? 'Agent';
                  final tierBg = tier == 'CRITICAL'
                      ? const Color(0xFFE11D48)
                      : (tier == 'MODERATE' ? const Color(0xFFD97706) : const Color(0xFF475569));
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE2E8F0))),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(empName, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
                                  Text('${s['occurrences']} incident(s) • ${s['total_score']} pts • ${s['last_reason']}', style: const TextStyle(color: Color(0xFF64748B), fontSize: 10.5)),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: tierBg, borderRadius: BorderRadius.circular(10)),
                              child: Text(
                                tier == 'CRITICAL' ? 'CRITIQUE' : (tier == 'MODERATE' ? 'MODÉRÉ' : 'FAIBLE'),
                                style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w900),
                              ),
                            ),
                          ],
                        ),
                        if (empId.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () async {
                                    await _api.sendBroadcastPush(
                                      orgId: _session.orgId,
                                      message:
                                          'Avertissement Direction : anomalie de géolocalisation détectée sur votre appareil (${s['last_reason']}). Merci de désactiver tout outil de simulation GPS.',
                                      sender: _session.managerName,
                                      targetMode: 'CUSTOM',
                                      targetEmployeeIds: [empId],
                                      targetSummary: 'Avertissement ($empName)',
                                    );
                                    _toast('Avertissement envoyé à $empName.');
                                  },
                                  icon: const Icon(Icons.notifications_active_outlined, size: 13),
                                  label: const Text('Avertir (Push)', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFFD97706),
                                    side: const BorderSide(color: Color(0xFFFDE68A)),
                                    padding: const EdgeInsets.symmetric(vertical: 4),
                                    minimumSize: const Size(0, 30),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () async {
                                    await _api.unbindDevice(_session.orgId, empId, empName);
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    _toast('Téléphone de $empName dissocié.');
                                    await _loadData();
                                  },
                                  icon: const Icon(Icons.phonelink_erase_rounded, size: 13),
                                  label: const Text('Dissocier', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFFE11D48),
                                    side: const BorderSide(color: Color(0xFFFECDD3)),
                                    padding: const EdgeInsets.symmetric(vertical: 4),
                                    minimumSize: const Size(0, 30),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }

  (String, String) _humanizeAuditLog(Map<String, dynamic> a) {
    final evt = a['event_type']?.toString() ?? '';
    final details = a['details'] is Map ? Map<String, dynamic>.from(a['details']) : <String, dynamic>{};
    final actor = a['actor_name']?.toString().trim().isNotEmpty == true
        ? a['actor_name'].toString().trim()
        : (details['reviewed_by']?.toString() ?? 'Gérance');
    final targetName = details['full_name']?.toString() ??
        details['employee_name']?.toString() ??
        details['name']?.toString() ??
        '';

    switch (evt) {
      case 'SECURITY_MATRIX_UPDATED':
        return ('Règles de sécurité mises à jour', '$actor a ajusté les contrôles anti-triche de l\'organisation.');
      case 'SITE_CREATED':
        return ('Nouveau site créé', '$actor a créé le site « $targetName » (rayon ${details['radius_meters'] ?? '?'}m).');
      case 'SITE_UPDATED':
        return ('Site recalibré', '$actor a mis à jour le site « $targetName » (rayon ${details['radius_meters'] ?? '?'}m).');
      case 'SITE_ARCHIVED':
        return ('Site archivé', '$actor a archivé le site « $targetName ».');
      case 'EMPLOYEE_CREATED':
        return ('Collaborateur ajouté', '$actor a inscrit $targetName dans l\'équipe.');
      case 'EMPLOYEE_UPDATED':
        return ('Fiche collaborateur modifiée', '$actor a mis à jour le profil de $targetName.');
      case 'EMPLOYEE_ARCHIVED':
        return ('Collaborateur archivé', '$actor a archivé le profil de $targetName.');
      case 'DEVICE_UNBOUND':
        return ('Téléphone dissocié', '$actor a délié l\'appareil de $targetName.');
      case 'FACE_QUOTA_RESET':
        return ('Quota Face ID débloqué', '$actor a réinitialisé les essais faciaux de $targetName.');
      case 'REVERSE_QR_BOUND':
        return ('Enrôlement par scan caméra', '$actor a lié un smartphone par QR code inversé.');
      case 'SCHEDULE_CREATED':
        return ('Couloir horaire créé', '$actor a créé le planning « $targetName » (${details['category'] ?? 'Standard'}).');
      case 'SCHEDULE_UPDATED':
        return ('Couloir horaire modifié', '$actor a modifié le planning « $targetName ».');
      case 'SCHEDULE_ARCHIVED':
        return ('Couloir horaire archivé', '$actor a supprimé le planning « $targetName ».');
      case 'SCHEDULE_OVERRIDES_SAVED':
        return ('Jours spéciaux enregistrés', '$actor a mis à jour les exceptions par jour de la semaine.');
      case 'JUSTIFICATION_APPROVED':
        return ('Justificatif accepté', '$actor a validé et excusé une demande de retard/absence.');
      case 'JUSTIFICATION_REJECTED':
        return ('Justificatif refusé', '$actor a refusé une demande de justificatif.');
      case 'BROADCAST_SENT':
      case 'EMERGENCY_BROADCAST_SENT':
        return ('Annonce diffusée', '$actor a envoyé une alerte push (${details['target_summary'] ?? 'Équipe'}).');
      case 'EMPLOYEES_BULK_ASSIGNED':
        return ('Affectation en masse', '$actor a affecté ${details['count'] ?? 0} collaborateur(s) à un nouveau site/couloir.');
      case 'MISSION_SAVED':
        return ('Mission terrain enregistrée', '$actor a déployé une mission / activité ponctuelle.');
      case 'MISSION_DELETED':
        return ('Mission terrain supprimée', '$actor a archivé une mission ponctuelle.');
      case 'ORG_CANONICAL_CODE_GENERATED':
        return ('Code entreprise régénéré', '$actor a généré un nouveau code d\'enrôlement canonique.');
      case 'ADMISSION_POLICY_UPDATED':
        return ('Politique d\'admission modifiée', '$actor a activé le mode ${details['policy'] ?? 'Standard'}.');
      case 'FRAUD_SUSPICION':
        return (
          'Alerte anti-fraude : ${targetName.isNotEmpty ? targetName : 'Agent'}',
          ManagerApiService.translateFraudReason(
            details['reason_code']?.toString(),
            details['reason_label']?.toString(),
          ),
        );
      default:
        return (evt.replaceAll('_', ' '), '$actor — Action enregistrée');
    }
  }

  Future<void> _openAuditDrawer() async {
    String query = '';
    String sevFilter = 'ALL';
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final filtered = _auditLogs.where((a) {
            final sev = a['severity']?.toString() ?? 'INFO';
            if (sevFilter != 'ALL' && sev != sevFilter) return false;
            if (query.trim().isEmpty) return true;
            final q = query.trim().toLowerCase();
            final (title, summary) = _humanizeAuditLog(a);
            final rawEvt = a['event_type']?.toString().toLowerCase() ?? '';
            final actor = a['actor_name']?.toString().toLowerCase() ?? '';
            final hash = a['entry_hash']?.toString().toLowerCase() ?? '';
            return title.toLowerCase().contains(q) ||
                summary.toLowerCase().contains(q) ||
                rawEvt.contains(q) ||
                actor.contains(q) ||
                hash.contains(q);
          }).toList();

          return DraggableScrollableSheet(
            initialChildSize: 0.85,
            maxChildSize: 0.95,
            minChildSize: 0.45,
            expand: false,
            builder: (ctx, scrollCtrl) => ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Journal d\'Audit (${filtered.length})', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                    IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, color: Color(0xFF1D4ED8))),
                  ],
                ),
                TextField(
                  onChanged: (v) => setSheet(() => query = v),
                  decoration: InputDecoration(
                    hintText: 'Rechercher nom, événement, motif, hash...',
                    hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                    prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF64748B)),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final opt in [('ALL', 'Tous'), ('CRITICAL', 'Critique'), ('WARNING', 'Attention'), ('INFO', 'Info')])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(opt.$2, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                            selected: sevFilter == opt.$1,
                            selectedColor: const Color(0xFF7C3AED),
                            labelStyle: TextStyle(color: sevFilter == opt.$1 ? Colors.white : const Color(0xFF475569)),
                            onSelected: (_) => setSheet(() => sevFilter = opt.$1),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (filtered.isEmpty)
                  const Padding(padding: EdgeInsets.all(20), child: Center(child: Text('Aucune entrée d\'audit trouvée.')))
                else
                  ...filtered.map((a) {
                    final sev = a['severity']?.toString() ?? 'INFO';
                    final rawHash = a['entry_hash']?.toString() ?? '';
                    final hashShort = rawHash.length >= 10 ? rawHash.substring(0, 10) : rawHash;
                    final dt = DateTime.tryParse(a['created_at']?.toString() ?? '')?.toLocal();
                    final (title, summary) = _humanizeAuditLog(a);
                    final sevColor = sev == 'CRITICAL'
                        ? const Color(0xFFE11D48)
                        : (sev == 'WARNING' ? const Color(0xFFD97706) : const Color(0xFF059669));
                    final sevLabel = sev == 'CRITICAL' ? 'Critique' : (sev == 'WARNING' ? 'Attention' : 'Info');

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE2E8F0))),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: Color(0xFF0F172A)))),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(color: sevColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                                child: Text(sevLabel, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: sevColor)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(summary, style: const TextStyle(fontSize: 11.5, color: Color(0xFF334155), fontWeight: FontWeight.w600)),
                          const SizedBox(height: 4),
                          Text(
                            '${dt != null ? DateFormat('dd/MM/yyyy à HH:mm').format(dt) : ''}${hashShort.isNotEmpty ? ' • Empreinte $hashShort…' : ''}',
                            style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8), fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          );
        },
      ),
    );
  }

  String? _codeRegenCooldownRemaining() {
    final lastIso = _secConfig['last_code_regenerated_at']?.toString();
    if (lastIso == null || lastIso.isEmpty) return null;
    final last = DateTime.tryParse(lastIso);
    if (last == null) return null;
    const cooldown = Duration(hours: 24);
    final elapsed = DateTime.now().toUtc().difference(last.toUtc());
    if (elapsed >= cooldown) return null;
    final rem = cooldown - elapsed;
    final h = rem.inHours;
    final m = rem.inMinutes % 60;
    return '${h}h ${m.toString().padLeft(2, '0')}m';
  }

  Future<void> _openFlashKitModal() async {
    bool showRegenConfirm = false;
    bool regenerating = false;
    String selectedPolicy = _secConfig['admission_policy']?.toString() ?? 'STRICT';
    bool savingPolicy = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final flashUrl = ManagerQrPdfHelper.buildOrgFlashJoinUrl(apiBaseUrl: _api.apiBaseUrl, orgCode: _session.orgCode);
          final cooldownRem = _codeRegenCooldownRemaining();

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Kit d\'Enrôlement Flash & Admission', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                      IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, color: Color(0xFF1D4ED8))),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFBFDBFE))),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('CODE CANONIQUE UNIQUE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF1D4ED8))),
                            if (cooldownRem != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(12)),
                                child: Text('⏳ Limite : $cooldownRem', style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF92400E))),
                              )
                            else
                              InkWell(
                                onTap: () => setSheet(() => showRegenConfirm = !showRegenConfirm),
                                child: const Text('↻ Régénérer code', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF1D4ED8))),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFBFDBFE))),
                                child: Text(_session.orgCode, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w900, fontSize: 13)),
                              ),
                            ),
                            const SizedBox(width: 6),
                            IconButton(
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: _session.orgCode));
                                _toast('Code canonique copié !');
                              },
                              icon: const Icon(Icons.copy_rounded, color: Color(0xFF1D4ED8)),
                            ),
                          ],
                        ),
                        if (showRegenConfirm) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFCD34D))),
                            child: Column(
                              children: [
                                Text(
                                  'Attention : régénérer ce code désactivera immédiatement "${_session.orgCode}" sur toutes les anciennes affiches (limite 1× / 24h).',
                                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF78350F)),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: () => setSheet(() => showRegenConfirm = false),
                                        child: const Text('Annuler', style: TextStyle(fontSize: 11)),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: ElevatedButton(
                                        onPressed: regenerating
                                            ? null
                                            : () async {
                                                setSheet(() => regenerating = true);
                                                final newCode = ManagerApiService.generateCanonicalOrgCode(_session.orgName);
                                                await _api.updateSecurityConfig(
                                                  orgId: _session.orgId,
                                                  newOrgCode: newCode,
                                                  securityConfig: {
                                                    ..._secConfig,
                                                    'last_code_regenerated_at': DateTime.now().toUtc().toIso8601String(),
                                                  },
                                                  auditEvent: 'ORG_CANONICAL_CODE_GENERATED',
                                                );
                                                _session = ManagerSession(
                                                  orgId: _session.orgId,
                                                  orgName: _session.orgName,
                                                  orgCode: newCode,
                                                  managerName: _session.managerName,
                                                );
                                                await _api.saveSession(_session);
                                                setSheet(() {
                                                  showRegenConfirm = false;
                                                  regenerating = false;
                                                });
                                                _toast('✓ Nouveau Code Canonique : $newCode');
                                                await _loadData();
                                              },
                                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE11D48), foregroundColor: Colors.white),
                                        child: const Text('Confirmer', style: TextStyle(fontSize: 11)),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFCBD5E1))),
                    child: QrImageView(data: flashUrl, size: 175),
                  ),
                  const SizedBox(height: 8),
                  Text(flashUrl, textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'monospace', fontSize: 10, color: Color(0xFF64748B))),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('POLITIQUE D\'ADMISSION PAR CODE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF0F172A))),
                            if (savingPolicy)
                              const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ...[
                          ('STRICT', 'Mode Strict (Entreprise)', 'Matricule officiel ou QR personnel exigé.'),
                          ('MODERATE', 'Approbation Manuelle', 'Nouvelle recrue en attente de votre validation.'),
                          ('OPEN', 'Mode Ouvert (Événement / Salon)', 'Admission instantanée libre avec le code.'),
                        ].map((opt) {
                          final active = selectedPolicy == opt.$1;
                          return GestureDetector(
                            onTap: savingPolicy
                                ? null
                                : () async {
                                    setSheet(() {
                                      selectedPolicy = opt.$1;
                                      savingPolicy = true;
                                    });
                                    await _api.updateSecurityConfig(
                                      orgId: _session.orgId,
                                      securityConfig: {
                                        ..._secConfig,
                                        'admission_policy': opt.$1,
                                      },
                                      auditEvent: 'ADMISSION_POLICY_UPDATED',
                                    );
                                    setSheet(() => savingPolicy = false);
                                    _toast('✓ Admission définie sur : ${opt.$2}');
                                    await _loadData(silent: true);
                                  },
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: active ? const Color(0xFFEFF6FF) : Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: active ? const Color(0xFF1D4ED8) : const Color(0xFFE2E8F0),
                                  width: active ? 1.6 : 1.0,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    active ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                                    color: active ? const Color(0xFF1D4ED8) : const Color(0xFF94A3B8),
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(opt.$2, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: active ? const Color(0xFF1D4ED8) : const Color(0xFF0F172A))),
                                        Text(opt.$3, style: const TextStyle(fontSize: 10, color: Color(0xFF64748B))),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            final msg =
                                'Bonjour l\'équipe ${_session.orgName} !\n\nRejoignez Watillo sur votre téléphone :\n1. Ouvrez : $flashUrl\n2. Code Entreprise : ${_session.orgCode}';
                            launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(msg)}'), mode: LaunchMode.externalApplication);
                          },
                          icon: const Icon(Icons.chat_rounded, size: 16, color: Color(0xFF059669)),
                          label: const Text('WhatsApp'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => ManagerQrPdfHelper.shareA4PosterPdf(
                            context: context,
                            orgName: _session.orgName,
                            orgCode: _session.orgCode,
                            qrPayload: flashUrl,
                          ),
                          icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                          label: const Text('Affiche A4 PDF'),
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openSmartphoneQrModal() async {
    final apkUrl = '${_api.apiBaseUrl}/apk';
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Installer Watillo sur un autre Smartphone', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 12),
            QrImageView(data: apkUrl, size: 170),
            const SizedBox(height: 10),
            Text(apkUrl, style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Color(0xFF1D4ED8))),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () => launchUrl(Uri.parse(apkUrl), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: const Text('Ouvrir Page APK'),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount = _justifications.where((j) => j['status'] == 'PENDING').length;
    final activeFraudCount = (_fraudSummary['active_count'] as num?)?.toInt() ??
        ((_fraudSummary['active_suspects'] as List?)?.length ?? 0);
    final admPolicy = _secConfig['admission_policy']?.toString() ?? 'STRICT';

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: const Color(0xFFF8FAFC),
      drawer: _buildSandwichDrawer(pendingCount, activeFraudCount),
      body: Stack(
        children: [
          Column(
            children: [
              // EN-TÊTE FLOTTANT BLEU ROYAL À BORDURES ARRONDIES VISIBLES (HARMONISÉ AVEC NAVBAR BASSE)
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1D4ED8),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFF60A5FA).withValues(alpha: 0.7), width: 1.8),
                      boxShadow: [
                        BoxShadow(color: const Color(0xFF1D4ED8).withValues(alpha: 0.30), blurRadius: 20, offset: const Offset(0, 8)),
                      ],
                    ),
                    child: Row(
                      children: [
                        InkWell(
                          onTap: () => _scaffoldKey.currentState?.openDrawer(),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                            ),
                            child: const Icon(Icons.menu_rounded, color: Colors.white, size: 18),
                          ),
                        ),
                        const SizedBox(width: 9),
                        _buildOrgBrandAvatar(34),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      _session.orgName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12.5),
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Container(width: 7, height: 7, decoration: const BoxDecoration(color: Color(0xFF34D399), shape: BoxShape.circle)),
                                ],
                              ),
                              const Text('Watillo Gérant • Dirigeant', style: TextStyle(color: Color(0xFFDBEAFE), fontSize: 10, fontWeight: FontWeight.w800)),
                            ],
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: _refreshing ? null : () => _loadData(),
                          icon: Icon(Icons.refresh_rounded, color: _refreshing ? const Color(0xFF93C5FD) : Colors.white, size: 20),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: _openBroadcastModal,
                          icon: const Icon(Icons.send_rounded, color: Colors.white, size: 19),
                        ),
                        Stack(
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setState(() => _activeTab = 'justifs'),
                              icon: const Icon(Icons.notifications_outlined, color: Colors.white, size: 20),
                            ),
                            if (pendingCount > 0)
                              Positioned(
                                right: 6,
                                top: 6,
                                child: Container(
                                  width: 14,
                                  height: 14,
                                  decoration: const BoxDecoration(color: Color(0xFFE11D48), shape: BoxShape.circle),
                                  child: Center(
                                    child: Text('$pendingCount', style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w900)),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // CORPS DE L'ONGLET ACTIF
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: Color(0xFF1D4ED8)))
                    : switch (_activeTab) {
                        'cockpit' => CockpitTab(
                            sites: _sites,
                            employees: _employees,
                            logs: _logs,
                            fraudSummary: _fraudSummary,
                            selectedSiteId: _selectedSiteId,
                            dateMode: _dateMode,
                            startDate: _startDate,
                            endDate: _endDate,
                            onSiteChanged: (id) => setState(() => _selectedSiteId = id),
                            onDateModeChanged: (m) {
                              final now = DateTime.now();
                              setState(() {
                                _dateMode = m;
                                if (m == 'today') {
                                  _startDate = now;
                                  _endDate = now;
                                } else if (m == 'yesterday') {
                                  final y = now.subtract(const Duration(days: 1));
                                  _startDate = y;
                                  _endDate = y;
                                }
                              });
                              _loadData();
                            },
                            onCustomRangeChanged: (s, e) {
                              setState(() {
                                _dateMode = 'custom';
                                _startDate = s;
                                _endDate = e;
                              });
                              _loadData();
                            },
                            onOpenSecurityFraudDrawer: () => setState(() => _activeTab = 'securite'),
                            onDismissAllFraudAlerts: () async {
                              await _api.dismissFraudAlert(
                                orgId: _session.orgId,
                                dismissAll: true,
                                managerName: _session.managerName,
                              );
                              _toast('Alertes anti-fraude marquées comme traitées.');
                              await _loadData();
                            },
                            onOpenRelevesDrawer: _openRelevesDrawer,
                            onQuickAddEmployee: () => setState(() {
                              _activeTab = 'equipe';
                              _quickAddEmpTrigger++;
                            }),
                            onQuickAddSite: () => setState(() {
                              _activeTab = 'sites';
                              _quickAddSiteTrigger++;
                            }),
                            onQuickBroadcast: _openBroadcastModal,
                            pendingJustifCount: pendingCount,
                            onOpenArbitrage: () => setState(() => _activeTab = 'justifs'),
                          ),
                        'sites' => SitesTab(
                            session: _session,
                            sites: _sites,
                            employees: _employees,
                            schedules: _schedules,
                            orgSecurityConfig: _secConfig,
                            quickAddTrigger: _quickAddSiteTrigger,
                            missionsTabTrigger: _missionsTabTrigger,
                            onRefresh: () => _loadData(),
                            onToast: _toast,
                          ),
                        'equipe' => PersonnelTab(
                            session: _session,
                            employees: _employees,
                            sites: _sites,
                            schedules: _schedules,
                            admissionPolicy: admPolicy,
                            quickAddTrigger: _quickAddEmpTrigger,
                            onOpenFlashKit: _openFlashKitModal,
                            onRefresh: () => _loadData(),
                            onToast: _toast,
                          ),
                        'plannings' => CouloirsTab(
                            session: _session,
                            schedules: _schedules,
                            orgSecurityConfig: _secConfig,
                            scheduleOverridesMap: _scheduleOverridesMap,
                            onRefresh: () => _loadData(),
                            onToast: _toast,
                          ),
                        'justifs' => ArbitrageTab(
                            session: _session,
                            justifications: _justifications,
                            employees: _employees,
                            securityConfig: _secConfig,
                            onRefresh: () => _loadData(),
                            onToast: _toast,
                          ),
                        'classement' => ClassementTab(
                            session: _session,
                            securityConfig: _secConfig,
                            sites: _sites,
                            onConfigUpdated: () => _loadData(),
                            onToast: _toast,
                          ),
                        'securite' => SecuriteTab(
                            session: _session,
                            securityConfig: _secConfig,
                            fraudSummary: _fraudSummary,
                            auditLogs: _auditLogs,
                            humanizeAudit: _humanizeAuditLog,
                            onOpenLeaderboard: () => ManagerLeaderboardModal.show(
                              context,
                              session: _session,
                              securityConfig: _secConfig,
                              onConfigUpdated: () => _loadData(),
                            ),
                            onRefresh: () => _loadData(),
                            onToast: _toast,
                          ),
                        _ => ParametresTab(
                            session: _session,
                            org: _org,
                            onOpenSecurityDrawer: _openSecurityDrawer,
                            onOpenAuditDrawer: _openAuditDrawer,
                            onOpenFlashKit: _openFlashKitModal,
                            onOpenSmartphoneQrModal: _openSmartphoneQrModal,
                            onRefresh: () => _loadData(),
                            onToast: _toast,
                          ),
                      },
              ),
            ],
          ),

          // BARRE DE NAVIGATION INFÉRIEURE FLOTTANTE BLEUE UNIE 5 ONGLETS (1-to-1 /maquette-gerant)
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF1D4ED8),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: const Color(0xFF60A5FA).withValues(alpha: 0.7), width: 1.8),
                  boxShadow: [
                    BoxShadow(color: const Color(0xFF1D4ED8).withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 10)),
                  ],
                ),
                child: Row(
                  children: [
                    _navBtn('cockpit', 'Cockpit', Icons.show_chart_rounded, 0),
                    _navBtn('sites', 'Sites', Icons.apartment_rounded, 0),
                    _navBtn('equipe', 'Équipe', Icons.people_alt_rounded, 0),
                    _navBtn('plannings', 'Couloirs', Icons.calendar_month_rounded, 0),
                    _navBtn('securite', 'Sécurité', Icons.shield_outlined, activeFraudCount),
                    _navBtn('classement', 'Classement', Icons.emoji_events_rounded, 0),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _navBtn(String id, String label, IconData icon, int badge) {
    final active = _activeTab == id;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _activeTab = id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18, color: active ? const Color(0xFF1D4ED8) : const Color(0xFFDBEAFE)),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: active ? const Color(0xFF1D4ED8) : const Color(0xFFDBEAFE),
                      fontSize: 9.5,
                      fontWeight: active ? FontWeight.w900 : FontWeight.w600,
                    ),
                  ),
                ],
              ),
              if (badge > 0)
                Positioned(
                  right: 6,
                  top: -2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: const BoxDecoration(color: Color(0xFFE11D48), shape: BoxShape.circle),
                    child: Text('$badge', style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.w900)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSandwichDrawer(int pendingCount, int activeFraudCount) {
    return Drawer(
      backgroundColor: Colors.white,
      child: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          _buildOrgBrandAvatar(38),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_session.orgName, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5)),
                              const Text('Compte Direction', style: TextStyle(color: Color(0xFF059669), fontSize: 11, fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ],
                      ),
                      InkWell(
                        onTap: () => Navigator.pop(context),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(color: const Color(0xFF1D4ED8), borderRadius: BorderRadius.circular(12)),
                          child: const Icon(Icons.close_rounded, color: Colors.white, size: 17),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFBFDBFE))),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('CODE ENTREPRISE', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFF1D4ED8))),
                            Text(_session.orgCode, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w900, fontSize: 13)),
                          ],
                        ),
                        TextButton(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: _session.orgCode));
                            _toast('Code copié !');
                          },
                          child: const Text('Copier'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Text('MODULES OPÉRATIONNELS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF94A3B8))),
                  ),
                  _drawerTabTile('cockpit', 'Cockpit Supervision', Icons.show_chart_rounded, const Color(0xFF059669)),
                  _drawerTabTile('sites', 'Sites & Géofencing (${_sites.length})', Icons.apartment_rounded, const Color(0xFF2563EB)),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.flag_rounded, color: Color(0xFFD97706), size: 20),
                    title: const Text('Missions & Activités Terrain', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    onTap: () {
                      Navigator.pop(context);
                      setState(() {
                        _activeTab = 'sites';
                        _missionsTabTrigger++;
                      });
                    },
                  ),
                  _drawerTabTile('equipe', 'Personnel & Enrôlement (${_employees.length})', Icons.people_alt_rounded, const Color(0xFF4F46E5)),
                  _drawerTabTile('plannings', 'Couloirs Horaires (${_schedules.length})', Icons.calendar_month_rounded, const Color(0xFFD97706)),
                  _drawerTabTile('justifs', 'Retards & Arbitrage', Icons.check_circle_outline_rounded, const Color(0xFFE11D48), badge: pendingCount),
                  _drawerTabTile('securite', 'Sécurité & Anti-Fraude', Icons.shield_outlined, const Color(0xFFE11D48), badge: activeFraudCount),
                  _drawerTabTile('classement', 'Classement Ponctualité', Icons.emoji_events_rounded, const Color(0xFFD97706)),
                  const Divider(height: 22),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Text('OUTILS & RAPPORTS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF94A3B8))),
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.table_chart_rounded, color: Color(0xFF059669), size: 20),
                    title: const Text('Relevés & Synthèse RH', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    onTap: () {
                      Navigator.pop(context);
                      _openRelevesDrawer();
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.shield_outlined, color: Color(0xFF1D4ED8), size: 20),
                    title: const Text('Sécurité & Règles Anti-Triche', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    onTap: () {
                      Navigator.pop(context);
                      _openSecurityDrawer();
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.radar_rounded, color: Color(0xFF7C3AED), size: 20),
                    title: const Text('Journal d\'Audit Inviolable', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    onTap: () {
                      Navigator.pop(context);
                      _openAuditDrawer();
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.send_rounded, color: Color(0xFFD97706), size: 20),
                    title: const Text('Diffuser une Alerte Push', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    onTap: () {
                      Navigator.pop(context);
                      _openBroadcastModal();
                    },
                  ),
                  _drawerTabTile('parametres', 'Paramètres Entreprise', Icons.settings_rounded, const Color(0xFF1D4ED8)),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFF1F5F9)))),
              child: Column(
                children: [
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('● WGS84 ±1m Satellite Actif', style: TextStyle(color: Color(0xFF059669), fontSize: 10.5, fontWeight: FontWeight.w800)),
                      Text('v3.1 Premium', style: TextStyle(color: Color(0xFF94A3B8), fontFamily: 'monospace', fontSize: 10)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.logout_rounded, color: Color(0xFFE11D48), size: 20),
                    title: const Text('Déconnexion Gérant', style: TextStyle(color: Color(0xFFE11D48), fontWeight: FontWeight.w800, fontSize: 13)),
                    onTap: () async {
                      await _api.clearSession();
                      if (!mounted) return;
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(builder: (_) => const ManagerLoginScreen()),
                        (_) => false,
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _drawerTabTile(String tabId, String label, IconData icon, Color iconColor, {int badge = 0}) {
    final active = _activeTab == tabId;
    return ListTile(
      dense: true,
      selected: active,
      selectedTileColor: const Color(0xFF1D4ED8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      leading: Icon(icon, color: active ? Colors.white : iconColor, size: 20),
      title: Text(label, style: TextStyle(color: active ? Colors.white : const Color(0xFF1E293B), fontWeight: FontWeight.w800, fontSize: 13)),
      trailing: badge > 0
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: const BoxDecoration(color: Color(0xFFE11D48), shape: BoxShape.circle),
              child: Text('$badge', style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w900)),
            )
          : null,
      onTap: () {
        setState(() => _activeTab = tabId);
        Navigator.pop(context);
      },
    );
  }
}
