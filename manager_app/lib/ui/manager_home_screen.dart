import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import '../services/manager_api_service.dart';
import 'manager_login_screen.dart';
import 'manager_qr_pdf_helper.dart';
import 'tabs/arbitrage_tab.dart';
import 'tabs/cockpit_tab.dart';
import 'tabs/couloirs_tab.dart';
import 'tabs/parametres_tab.dart';
import 'tabs/personnel_tab.dart';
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

  Map<String, dynamic>? _org;
  List<Map<String, dynamic>> _sites = [];
  List<Map<String, dynamic>> _employees = [];
  List<Map<String, dynamic>> _schedules = [];
  List<Map<String, dynamic>> _logs = [];
  List<Map<String, dynamic>> _justifications = [];
  List<Map<String, dynamic>> _auditLogs = [];
  Map<String, dynamic> _fraudSummary = {'suspects': [], 'critical_count': 0, 'moderate_count': 0, 'total_events': 0};
  Timer? _autoTimer;

  @override
  void initState() {
    super.initState();
    _session = widget.session;
    _loadData();
    _autoTimer = Timer.periodic(const Duration(seconds: 18), (_) => _loadData(silent: true));
  }

  @override
  void dispose() {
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
    } catch (e) {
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

  Future<void> _openBroadcastModal() async {
    final msgCtrl = TextEditingController();
    bool sending = false;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(18, 16, 18, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Diffuser Annonce Push (FCM)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, color: Color(0xFF1D4ED8))),
                ],
              ),
              const Text('Apparaît instantanément sur tous les smartphones de l\'entreprise.', style: TextStyle(color: Color(0xFF64748B), fontSize: 11.5)),
              const SizedBox(height: 12),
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
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton.icon(
                  onPressed: sending
                      ? null
                      : () async {
                          if (msgCtrl.text.trim().isEmpty) return;
                          setSheet(() => sending = true);
                          try {
                            final res = await _api.sendBroadcastPush(
                              orgId: _session.orgId,
                              message: msgCtrl.text,
                              sender: _session.managerName,
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                            _toast(res['fcm_sent'] == true ? '✓ Alerte Push FCM envoyée à toute l\'équipe !' : '✓ Annonce diffusée (polling actif).');
                          } catch (e) {
                            setSheet(() => sending = false);
                            _toast(e.toString());
                          }
                        },
                  icon: const Icon(Icons.send_rounded, size: 16),
                  label: Text(sending ? 'Envoi...' : 'Diffuser à toute l\'Équipe', style: const TextStyle(fontWeight: FontWeight.w800)),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openSecurityDrawer() async {
    final sc = _secConfig;
    bool reqBio = sc['require_biometrics'] != false;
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
          initialChildSize: 0.78,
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
                  const Text('Règles Anti-Triche & Suspicions', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, color: Color(0xFF1D4ED8))),
                ],
              ),
              SwitchListTile(
                title: const Text('Biométrie / PIN au pointage', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                value: reqBio,
                activeThumbColor: const Color(0xFF1D4ED8),
                onChanged: (v) => setSheet(() => reqBio = v),
              ),
              SwitchListTile(
                title: const Text('Blocage Mock GPS', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                value: blockMock,
                activeThumbColor: const Color(0xFF1D4ED8),
                onChanged: (v) => setSheet(() => blockMock = v),
              ),
              SwitchListTile(
                title: const Text('Liaison 1 Téléphone / Salarié', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                value: devBind,
                activeThumbColor: const Color(0xFF1D4ED8),
                onChanged: (v) => setSheet(() => devBind = v),
              ),
              SwitchListTile(
                title: const Text('Wi-Fi Obligatoire en Box', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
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
                            'hard_block_mock_gps': blockMock,
                            'require_device_binding': devBind,
                            'require_wifi_bssid': wifiReq,
                          },
                          auditEvent: 'SECURITY_MATRIX_UPDATED',
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _toast('✓ Règles anti-triche synchronisées !');
                        await _loadData();
                      },
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
                child: Text(saving ? 'Application...' : 'Appliquer les Règles', style: const TextStyle(fontWeight: FontWeight.w800)),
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
                  final tierBg = tier == 'CRITICAL'
                      ? const Color(0xFFE11D48)
                      : (tier == 'MODERATE' ? const Color(0xFFD97706) : const Color(0xFF475569));
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE2E8F0))),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(s['employee_name']?.toString() ?? 'Agent', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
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
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openAuditDrawer() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.78,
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
                const Text('Journal d\'Audit Inviolable SHA-256', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900)),
                IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, color: Color(0xFF1D4ED8))),
              ],
            ),
            if (_auditLogs.isEmpty)
              const Padding(padding: EdgeInsets.all(20), child: Center(child: Text('Aucune entrée d\'audit trouvée.')))
            else
              ..._auditLogs.map((a) {
                final sev = a['severity']?.toString() ?? 'INFO';
                final hash = (a['entry_hash']?.toString() ?? '').padRight(12).substring(0, 12);
                final dt = DateTime.tryParse(a['created_at']?.toString() ?? '')?.toLocal();
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE2E8F0))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(a['event_type']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                          Text(sev, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: sev == 'CRITICAL' ? const Color(0xFFE11D48) : const Color(0xFF1D4ED8))),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${dt != null ? DateFormat('dd/MM HH:mm').format(dt) : ''} • SHA256:$hash...',
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 10, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Future<void> _openFlashKitModal() async {
    final flashUrl = ManagerQrPdfHelper.buildOrgFlashJoinUrl(apiBaseUrl: _api.apiBaseUrl, orgCode: _session.orgCode);
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Kit Enrôlement Flash Entreprise', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text('Code Canonique : ${_session.orgCode}', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, color: Color(0xFF1D4ED8))),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFCBD5E1))),
              child: QrImageView(data: flashUrl, size: 190),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: flashUrl));
                      _toast('Lien Flash copié !');
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copier Lien'),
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
  }

  Future<void> _openRelevesDrawer() async {
    Future<void> exportCsv() async {
      final buf = StringBuffer('Collaborateur;Matricule;Type;Statut;Distance_m;Horodatage_Local\n');
      for (final l in _logs) {
        final emp = l['pointage_employees'] as Map<String, dynamic>?;
        final dt = DateTime.tryParse(l['recorded_at_utc']?.toString() ?? '')?.toLocal();
        buf.writeln(
          '${emp?['full_name'] ?? ''};${emp?['employee_matricule'] ?? ''};${l['punch_type'] ?? ''};${l['status'] ?? ''};${l['distance_to_site_meters'] ?? 0};${dt?.toIso8601String() ?? ''}',
        );
      }
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/Releve_Watillo_${_session.orgCode}.csv');
      await f.writeAsString(buf.toString());
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(f.path)],
          text: 'Relevé des pointages Watillo (${_session.orgName})',
        ),
      );
    }

    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Relevés & Exports de Présence', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Text('${_logs.length} pointage(s) sur la plage sélectionnée.', style: const TextStyle(color: Color(0xFF64748B), fontSize: 12)),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                onPressed: exportCsv,
                icon: const Icon(Icons.download_rounded),
                label: const Text('Exporter en CSV / Excel', style: TextStyle(fontWeight: FontWeight.w800)),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount = _justifications.where((j) => j['status'] == 'PENDING').length;
    final admPolicy = _secConfig['admission_policy']?.toString() ?? 'STRICT';

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: const Color(0xFFF8FAFC),
      drawer: _buildSandwichDrawer(pendingCount),
      body: Stack(
        children: [
          Column(
            children: [
              // EN-TÊTE FLOTTANT BLANC À BORDURES ARRONDIES VISIBLES (1-to-1 /maquette-gerant)
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      boxShadow: [
                        BoxShadow(color: const Color(0xFF0F172A).withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 4)),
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
                            decoration: BoxDecoration(color: const Color(0xFF1D4ED8), borderRadius: BorderRadius.circular(14)),
                            child: const Icon(Icons.menu_rounded, color: Colors.white, size: 18),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F172A),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: const Color(0xFFFBBF24).withValues(alpha: 0.4)),
                          ),
                          child: const Center(child: WatilloLogoMark(size: 22)),
                        ),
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
                                      style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w900, fontSize: 12.5),
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Container(width: 7, height: 7, decoration: const BoxDecoration(color: Color(0xFF10B981), shape: BoxShape.circle)),
                                ],
                              ),
                              const Text('Watillo Gérant • Dirigeant', style: TextStyle(color: Color(0xFF2563EB), fontSize: 10, fontWeight: FontWeight.w800)),
                            ],
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: _refreshing ? null : () => _loadData(),
                          icon: Icon(Icons.refresh_rounded, color: _refreshing ? const Color(0xFF1D4ED8) : const Color(0xFF475569), size: 20),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: _openBroadcastModal,
                          icon: const Icon(Icons.send_rounded, color: Color(0xFF1D4ED8), size: 19),
                        ),
                        Stack(
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setState(() => _activeTab = 'justifs'),
                              icon: const Icon(Icons.notifications_outlined, color: Color(0xFF475569), size: 20),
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
                            onOpenSecurityFraudDrawer: _openSecurityDrawer,
                            onOpenRelevesDrawer: _openRelevesDrawer,
                          ),
                        'sites' => SitesTab(
                            session: _session,
                            sites: _sites,
                            onRefresh: () => _loadData(),
                            onToast: _toast,
                          ),
                        'equipe' => PersonnelTab(
                            session: _session,
                            employees: _employees,
                            sites: _sites,
                            schedules: _schedules,
                            admissionPolicy: admPolicy,
                            onOpenFlashKit: _openFlashKitModal,
                            onRefresh: () => _loadData(),
                            onToast: _toast,
                          ),
                        'plannings' => CouloirsTab(
                            session: _session,
                            schedules: _schedules,
                            onRefresh: () => _loadData(),
                            onToast: _toast,
                          ),
                        'justifs' => ArbitrageTab(
                            session: _session,
                            justifications: _justifications,
                            onRefresh: () => _loadData(),
                            onToast: _toast,
                          ),
                        _ => ParametresTab(
                            session: _session,
                            org: _org,
                            onOpenSecurityDrawer: _openSecurityDrawer,
                            onOpenAuditDrawer: _openAuditDrawer,
                            onOpenFlashKit: _openFlashKitModal,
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
                    _navBtn('equipe', 'Personnel', Icons.people_alt_rounded, 0),
                    _navBtn('plannings', 'Couloirs', Icons.calendar_month_rounded, 0),
                    _navBtn('justifs', 'Arbitrage', Icons.check_circle_outline_rounded, pendingCount),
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

  Widget _buildSandwichDrawer(int pendingCount) {
    return Drawer(
      backgroundColor: Colors.white,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(14)),
                  child: const Center(child: WatilloLogoMark(size: 26)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_session.orgName, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5)),
                      const Text('Compte Direction', style: TextStyle(color: Color(0xFF059669), fontSize: 11, fontWeight: FontWeight.w700)),
                    ],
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
            _drawerTile('cockpit', 'Cockpit Supervision', Icons.show_chart_rounded, const Color(0xFF059669)),
            _drawerTile('sites', 'Sites & Géofencing (${_sites.length})', Icons.apartment_rounded, const Color(0xFF2563EB)),
            _drawerTile('equipe', 'Personnel & Enrôlement (${_employees.length})', Icons.people_alt_rounded, const Color(0xFF4F46E5)),
            _drawerTile('plannings', 'Couloirs Horaires (${_schedules.length})', Icons.calendar_month_rounded, const Color(0xFFD97706)),
            _drawerTile('justifs', 'Arbitrage ($pendingCount)', Icons.check_circle_outline_rounded, const Color(0xFFE11D48)),
            _drawerTile('parametres', 'Paramètres & Identité', Icons.settings_rounded, const Color(0xFF1D4ED8)),
            const Divider(height: 22),
            ListTile(
              leading: const Icon(Icons.shield_outlined, color: Color(0xFF1D4ED8)),
              title: const Text('Anti-Triche & Suspicions', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              onTap: () {
                Navigator.pop(context);
                _openSecurityDrawer();
              },
            ),
            ListTile(
              leading: const Icon(Icons.logout_rounded, color: Color(0xFFE11D48)),
              title: const Text('Changer d\'Entreprise', style: TextStyle(color: Color(0xFFE11D48), fontWeight: FontWeight.w800, fontSize: 13)),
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
    );
  }

  Widget _drawerTile(String tabId, String label, IconData icon, Color iconColor) {
    final active = _activeTab == tabId;
    return ListTile(
      selected: active,
      selectedTileColor: const Color(0xFF1D4ED8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      leading: Icon(icon, color: active ? Colors.white : iconColor, size: 20),
      title: Text(label, style: TextStyle(color: active ? Colors.white : const Color(0xFF1E293B), fontWeight: FontWeight.w800, fontSize: 13)),
      onTap: () {
        setState(() => _activeTab = tabId);
        Navigator.pop(context);
      },
    );
  }
}
