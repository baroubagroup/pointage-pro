import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/manager_api_service.dart';

class SecuriteTab extends StatefulWidget {
  final ManagerSession session;
  final Map<String, dynamic> securityConfig;
  final Map<String, dynamic> fraudSummary;
  final List<Map<String, dynamic>> auditLogs;
  final (String, String) Function(Map<String, dynamic>) humanizeAudit;
  final VoidCallback onOpenLeaderboard;
  final Future<void> Function() onRefresh;
  final void Function(String msg) onToast;

  const SecuriteTab({
    super.key,
    required this.session,
    required this.securityConfig,
    required this.fraudSummary,
    required this.auditLogs,
    required this.humanizeAudit,
    required this.onOpenLeaderboard,
    required this.onRefresh,
    required this.onToast,
  });

  @override
  State<SecuriteTab> createState() => _SecuriteTabState();
}

class _SecuriteTabState extends State<SecuriteTab> {
  final _api = ManagerApiService();
  final _auditSearchCtrl = TextEditingController();

  bool _showDismissedHistory = false;
  bool _busyDismiss = false;
  bool _savingRules = false;
  String _auditQuery = '';
  String _auditSevFilter = 'ALL'; // 'ALL' | 'CRITICAL' | 'WARNING' | 'INFO'

  late bool _reqBio;
  late bool _reqFaceOnPunch;
  late bool _blockMock;
  late bool _devBind;
  late bool _wifiReq;
  late bool _leaderboardEnabled;

  @override
  void initState() {
    super.initState();
    _syncFlagsFromConfig();
  }

  void _syncFlagsFromConfig() {
    final sc = widget.securityConfig;
    _reqBio = sc['require_biometrics'] ?? true;
    _reqFaceOnPunch = sc['require_face_on_punch'] != false;
    _blockMock = sc['hard_block_mock_gps'] ?? true;
    _devBind = sc['require_device_binding'] ?? true;
    _wifiReq = sc['require_wifi_bssid'] ?? false;
    _leaderboardEnabled = sc['leaderboard_enabled'] != false;
  }

  @override
  void didUpdateWidget(covariant SecuriteTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.securityConfig != widget.securityConfig) {
      _syncFlagsFromConfig();
    }
  }

  @override
  void dispose() {
    _auditSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _toggleLeaderboard(bool val) async {
    setState(() => _leaderboardEnabled = val);
    await _api.updateSecurityConfig(
      orgId: widget.session.orgId,
      securityConfig: {...widget.securityConfig, 'leaderboard_enabled': val},
      auditEvent: 'SECURITY_MATRIX_UPDATED',
    );
    widget.onToast(val
        ? '✓ Onglet Classement activé sur les téléphones employés.'
        : 'Onglet Classement masqué côté employés.');
    await widget.onRefresh();
  }

  Future<void> _saveSecurityRules() async {
    setState(() => _savingRules = true);
    await _api.updateSecurityConfig(
      orgId: widget.session.orgId,
      securityConfig: {
        ...widget.securityConfig,
        'require_biometrics': _reqBio,
        'require_face_on_punch': _reqFaceOnPunch,
        'hard_block_mock_gps': _blockMock,
        'require_device_binding': _devBind,
        'require_wifi_bssid': _wifiReq,
        'leaderboard_enabled': _leaderboardEnabled,
      },
      auditEvent: 'SECURITY_MATRIX_UPDATED',
    );
    if (mounted) setState(() => _savingRules = false);
    widget.onToast('✓ Règles anti-triche appliquées en direct !');
    await widget.onRefresh();
  }

  @override
  Widget build(BuildContext context) {
    final allSuspects = (widget.fraudSummary['suspects'] as List<dynamic>?)
            ?.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList() ??
        <Map<String, dynamic>>[];
    final activeSuspects = allSuspects.where((s) => s['is_acknowledged'] != true).toList();
    final dismissedSuspects = allSuspects.where((s) => s['is_acknowledged'] == true).toList();
    final displayedSuspects = _showDismissedHistory ? dismissedSuspects : activeSuspects;

    final filteredAudit = widget.auditLogs.where((a) {
      final sev = a['severity']?.toString() ?? 'INFO';
      if (_auditSevFilter != 'ALL' && sev != _auditSevFilter) return false;
      if (_auditQuery.trim().isEmpty) return true;
      final q = _auditQuery.trim().toLowerCase();
      final (title, summary) = widget.humanizeAudit(a);
      final rawEvt = a['event_type']?.toString().toLowerCase() ?? '';
      final actor = a['actor_name']?.toString().toLowerCase() ?? '';
      final hash = a['entry_hash']?.toString().toLowerCase() ?? '';
      return title.toLowerCase().contains(q) ||
          summary.toLowerCase().contains(q) ||
          rawEvt.contains(q) ||
          actor.contains(q) ||
          hash.contains(q);
    }).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 115),
      physics: const BouncingScrollPhysics(),
      children: [
        // 1. ALERTES ANTI-FRAUDE ACQUITTABLES
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: activeSuspects.isNotEmpty ? const Color(0xFFFECDD3) : const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.shield_outlined, color: Color(0xFFE11D48), size: 20),
                      SizedBox(width: 8),
                      Text(
                        'Centre Anti-Fraude (30j)',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                      ),
                    ],
                  ),
                  if (!_showDismissedHistory && activeSuspects.isNotEmpty)
                    TextButton.icon(
                      onPressed: _busyDismiss
                          ? null
                          : () async {
                              setState(() => _busyDismiss = true);
                              await _api.dismissFraudAlert(
                                orgId: widget.session.orgId,
                                dismissAll: true,
                                managerName: widget.session.managerName,
                              );
                              if (mounted) setState(() => _busyDismiss = false);
                              widget.onToast('Toutes les alertes ont été classées.');
                              await widget.onRefresh();
                            },
                      icon: const Icon(Icons.done_all_rounded, size: 15),
                      label: const Text('Tout classer', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                      style: TextButton.styleFrom(foregroundColor: const Color(0xFF059669)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: Center(
                        child: Text(
                          'Actives (${activeSuspects.length})',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
                        ),
                      ),
                      selected: !_showDismissedHistory,
                      selectedColor: const Color(0xFFE11D48),
                      labelStyle: TextStyle(color: !_showDismissedHistory ? Colors.white : const Color(0xFF334155)),
                      onSelected: (_) => setState(() => _showDismissedHistory = false),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: Center(
                        child: Text(
                          'Traitées (${dismissedSuspects.length})',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
                        ),
                      ),
                      selected: _showDismissedHistory,
                      selectedColor: const Color(0xFF0F172A),
                      labelStyle: TextStyle(color: _showDismissedHistory ? Colors.white : const Color(0xFF334155)),
                      onSelected: (_) => setState(() => _showDismissedHistory = true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (displayedSuspects.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(14)),
                  child: Text(
                    _showDismissedHistory
                        ? 'Aucune alerte classée sur les 30 derniers jours.'
                        : 'Aucune alerte anti-fraude en attente de traitement.',
                    style: const TextStyle(color: Color(0xFF047857), fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                )
              else
                ...displayedSuspects.map((s) => _buildSuspectCard(s)),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 2. GAMIFICATION & CLASSEMENT PONCTUALITÉ
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFFDE68A)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.emoji_events_rounded, color: Color(0xFFD97706), size: 20),
                  SizedBox(width: 8),
                  Text('Classement & Gamification', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900)),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Activer l\'onglet Classement chez les employés', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                subtitle: const Text('Affiche les trophées et le podium de ponctualité en direct.', style: TextStyle(fontSize: 11)),
                value: _leaderboardEnabled,
                activeThumbColor: const Color(0xFFD97706),
                onChanged: _toggleLeaderboard,
              ),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: widget.onOpenLeaderboard,
                  icon: const Icon(Icons.leaderboard_rounded, size: 17),
                  label: const Text('Consulter le Classement de l\'Équipe', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F172A),
                    foregroundColor: const Color(0xFFFDE68A),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 3. RÈGLES ANTI-TRICHE & SÉCURITÉ
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.security_rounded, color: Color(0xFF1D4ED8), size: 20),
                  SizedBox(width: 8),
                  Text('Règles Anti-Triche & Sécurité', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900)),
                ],
              ),
              const SizedBox(height: 4),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Biométrie / Code PIN au pointage', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                subtitle: const Text('Exige Empreinte / Face ID ou PIN à chaque scan', style: TextStyle(fontSize: 11)),
                value: _reqBio,
                activeThumbColor: const Color(0xFF1D4ED8),
                onChanged: (v) => setState(() => _reqBio = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Scan Visage (Face ID) obligatoire au pointage', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                subtitle: const Text('Enrôlement requis à l\'ouverture + comparaison en direct au profil à chaque pointage', style: TextStyle(fontSize: 11)),
                value: _reqFaceOnPunch,
                activeThumbColor: const Color(0xFF1D4ED8),
                onChanged: (v) => setState(() => _reqFaceOnPunch = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Bouclier Anti-Fraude GPS 6 Couches', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                subtitle: const Text('Bloque Fake GPS, apps spoofer, Root/Magisk/Frida et divergence GNSS', style: TextStyle(fontSize: 11)),
                value: _blockMock,
                activeThumbColor: const Color(0xFF1D4ED8),
                onChanged: (v) => setState(() => _blockMock = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Liaison 1 Téléphone / Salarié', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                subtitle: const Text('Empêche de pointer pour autrui hors dépannage Face ID V3', style: TextStyle(fontSize: 11)),
                value: _devBind,
                activeThumbColor: const Color(0xFF1D4ED8),
                onChanged: (v) => setState(() => _devBind = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Wi-Fi Obligatoire en Box', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                subtitle: const Text('Exige la présence d\'un Wi-Fi autorisé', style: TextStyle(fontSize: 11)),
                value: _wifiReq,
                activeThumbColor: const Color(0xFF1D4ED8),
                onChanged: (v) => setState(() => _wifiReq = v),
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _savingRules ? null : _saveSecurityRules,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1D4ED8),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text(
                    _savingRules ? 'Application...' : 'Appliquer les Règles de Sécurité',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 4. JOURNAL D'AUDIT INVIOLABLE AVEC RECHERCHE
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.radar_rounded, color: Color(0xFF7C3AED), size: 20),
                      SizedBox(width: 8),
                      Text('Journal d\'Audit Inviolable', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900)),
                    ],
                  ),
                  Text('${filteredAudit.length} entrée(s)', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF64748B))),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _auditSearchCtrl,
                onChanged: (v) => setState(() => _auditQuery = v),
                decoration: InputDecoration(
                  hintText: 'Rechercher nom, événement, motif, hash...',
                  hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                  prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF64748B)),
                  suffixIcon: _auditQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 16),
                          onPressed: () {
                            _auditSearchCtrl.clear();
                            setState(() => _auditQuery = '');
                          },
                        )
                      : null,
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
                    _sevChip('ALL', 'Tous'),
                    _sevChip('CRITICAL', 'Critique'),
                    _sevChip('WARNING', 'Attention'),
                    _sevChip('INFO', 'Info'),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (filteredAudit.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: Text('Aucune entrée d\'audit ne correspond à la recherche.', style: TextStyle(color: Color(0xFF64748B), fontSize: 12))),
                )
              else
                ...filteredAudit.take(60).map((a) {
                  final sev = a['severity']?.toString() ?? 'INFO';
                  final rawHash = a['entry_hash']?.toString() ?? '';
                  final hashShort = rawHash.length >= 10 ? rawHash.substring(0, 10) : rawHash;
                  final dt = DateTime.tryParse(a['created_at']?.toString() ?? '')?.toLocal();
                  final (title, summary) = widget.humanizeAudit(a);
                  final sevColor = sev == 'CRITICAL'
                      ? const Color(0xFFE11D48)
                      : (sev == 'WARNING' ? const Color(0xFFD97706) : const Color(0xFF059669));
                  final sevLabel = sev == 'CRITICAL' ? 'Critique' : (sev == 'WARNING' ? 'Attention' : 'Info');

                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Color(0xFF0F172A)))),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(color: sevColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                              child: Text(sevLabel, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: sevColor)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(summary, style: const TextStyle(fontSize: 11, color: Color(0xFF334155), fontWeight: FontWeight.w600)),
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
        ),
      ],
    );
  }

  Widget _sevChip(String key, String label) {
    final active = _auditSevFilter == key;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
        selected: active,
        selectedColor: const Color(0xFF7C3AED),
        labelStyle: TextStyle(color: active ? Colors.white : const Color(0xFF475569)),
        onSelected: (_) => setState(() => _auditSevFilter = key),
      ),
    );
  }

  Widget _buildSuspectCard(Map<String, dynamic> s) {
    final tier = s['tier']?.toString() ?? 'LOW';
    final empId = s['employee_id']?.toString() ?? '';
    final empName = s['employee_name']?.toString() ?? 'Agent';
    final isDismissed = s['is_acknowledged'] == true;
    final tierBg = tier == 'CRITICAL'
        ? const Color(0xFFE11D48)
        : (tier == 'MODERATE' ? const Color(0xFFD97706) : const Color(0xFF475569));

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDismissed ? const Color(0xFFF8FAFC) : const Color(0xFFFFF1F2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDismissed ? const Color(0xFFE2E8F0) : const Color(0xFFFECDD3)),
      ),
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
                    Text(
                      '${s['occurrences']} incident(s) • ${s['total_score']} pts • ${s['last_reason']}',
                      style: const TextStyle(color: Color(0xFF64748B), fontSize: 10.5),
                    ),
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
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    await _api.sendBroadcastPush(
                      orgId: widget.session.orgId,
                      message:
                          'Avertissement Direction : anomalie de géolocalisation détectée sur votre appareil (${s['last_reason']}). Merci de désactiver tout outil de simulation GPS.',
                      sender: widget.session.managerName,
                      targetMode: 'CUSTOM',
                      targetEmployeeIds: [empId],
                      targetSummary: 'Avertissement ($empName)',
                    );
                    widget.onToast('Avertissement push envoyé à $empName.');
                  },
                  icon: const Icon(Icons.notifications_active_outlined, size: 13),
                  label: const Text('Avertir (Push)', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFD97706),
                    side: const BorderSide(color: Color(0xFFFDE68A)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    minimumSize: const Size(0, 30),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await _api.unbindDevice(widget.session.orgId, empId, empName);
                    widget.onToast('Téléphone de $empName dissocié.');
                    await widget.onRefresh();
                  },
                  icon: const Icon(Icons.phonelink_erase_rounded, size: 13),
                  label: const Text('Dissocier', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFE11D48),
                    side: const BorderSide(color: Color(0xFFFECDD3)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    minimumSize: const Size(0, 30),
                  ),
                ),
                if (!isDismissed)
                  ElevatedButton.icon(
                    onPressed: _busyDismiss
                        ? null
                        : () async {
                            setState(() => _busyDismiss = true);
                            await _api.dismissFraudAlert(
                              orgId: widget.session.orgId,
                              employeeId: empId,
                              managerName: widget.session.managerName,
                            );
                            if (mounted) setState(() => _busyDismiss = false);
                            widget.onToast('Alerte de $empName classée (fermée).');
                            await widget.onRefresh();
                          },
                    icon: const Icon(Icons.check_circle_outline_rounded, size: 13),
                    label: const Text('Fermer / Traiter', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: const Size(0, 30),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
