import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

class CockpitTab extends StatefulWidget {
  final List<Map<String, dynamic>> sites;
  final List<Map<String, dynamic>> employees;
  final List<Map<String, dynamic>> logs;
  final Map<String, dynamic> fraudSummary;
  final String selectedSiteId;
  final String dateMode; // 'today' | 'yesterday' | 'custom'
  final DateTime startDate;
  final DateTime endDate;
  final ValueChanged<String> onSiteChanged;
  final ValueChanged<String> onDateModeChanged;
  final void Function(DateTime start, DateTime end) onCustomRangeChanged;
  final VoidCallback onOpenSecurityFraudDrawer;
  final Future<void> Function()? onDismissAllFraudAlerts;
  final VoidCallback onOpenRelevesDrawer;
  final VoidCallback onQuickAddEmployee;
  final VoidCallback onQuickAddSite;
  final VoidCallback onQuickBroadcast;
  final int pendingJustifCount;
  final VoidCallback? onOpenArbitrage;

  const CockpitTab({
    super.key,
    required this.sites,
    required this.employees,
    required this.logs,
    required this.fraudSummary,
    required this.selectedSiteId,
    required this.dateMode,
    required this.startDate,
    required this.endDate,
    required this.onSiteChanged,
    required this.onDateModeChanged,
    required this.onCustomRangeChanged,
    required this.onOpenSecurityFraudDrawer,
    this.onDismissAllFraudAlerts,
    required this.onOpenRelevesDrawer,
    required this.onQuickAddEmployee,
    required this.onQuickAddSite,
    required this.onQuickBroadcast,
    this.pendingJustifCount = 0,
    this.onOpenArbitrage,
  });

  @override
  State<CockpitTab> createState() => _CockpitTabState();
}

class _CockpitTabState extends State<CockpitTab> {
  String _statusFilter = 'ALL'; // 'ALL' | 'VALIDATED' | 'LATE' | 'ALERT'

  @override
  Widget build(BuildContext context) {
    final scopedEmployees = widget.selectedSiteId == 'ALL'
        ? widget.employees
        : widget.employees.where((e) => e['default_establishment_id'] == widget.selectedSiteId).toList();

    final scopedLogs = widget.selectedSiteId == 'ALL'
        ? widget.logs
        : widget.logs.where((l) => l['establishment_id'] == widget.selectedSiteId).toList();

    const onTimeStatuses = {'VALIDATED', 'VERIFIED', 'ASSISTED_VERIFIED'};
    const alertStatuses = {'ALERT', 'FLAGGED'};

    final onTimeLogs = scopedLogs.where((l) => onTimeStatuses.contains(l['status'])).toList();
    final lateLogs = scopedLogs.where((l) => l['status'] == 'LATE').toList();
    final alertLogs = scopedLogs.where((l) => alertStatuses.contains(l['status'])).toList();

    final activeSuspects = (widget.fraudSummary['active_suspects'] as List<dynamic>?)
            ?.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList() ??
        ((widget.fraudSummary['suspects'] as List<dynamic>?)
                ?.whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .where((s) => s['is_acknowledged'] != true)
                .toList() ??
            <Map<String, dynamic>>[]);

    // Compter les collaborateurs distincts présents sur la période (À l'heure ou Retard inclus dans présents sur site)
    final presentEmpIds = scopedLogs.map((l) => l['employee_id']?.toString() ?? '').where((id) => id.isNotEmpty).toSet();
    final presentCount = onTimeLogs.isEmpty && lateLogs.isNotEmpty ? lateLogs.length : onTimeLogs.length;
    final lateCount = lateLogs.length;
    final alertCount = alertLogs.length + activeSuspects.length;
    final totalEmployees = math.max(scopedEmployees.length, presentEmpIds.length);
    final totalPresentEmployees = math.max(presentEmpIds.length, presentCount);
    final attendanceRate = totalEmployees > 0 ? math.min(100, ((totalPresentEmployees / totalEmployees) * 100).round()) : 100;

    final filteredLogs = scopedLogs.where((l) {
      if (_statusFilter == 'ALL') return true;
      if (_statusFilter == 'VALIDATED') return onTimeStatuses.contains(l['status']);
      if (_statusFilter == 'ALERT') return alertStatuses.contains(l['status']);
      return l['status'] == _statusFilter;
    }).toList();

    final absentEmployees = scopedEmployees.where((e) => !presentEmpIds.contains(e['id']?.toString())).toList();

    final totalFraud = (widget.fraudSummary['active_count'] as int?) ?? activeSuspects.length;
    final criticalFraud = (widget.fraudSummary['critical_count'] as int?) ?? 0;
    final moderateFraud = (widget.fraudSummary['moderate_count'] as int?) ?? 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      physics: const BouncingScrollPhysics(),
      children: [
        if (widget.pendingJustifCount > 0 && widget.onOpenArbitrage != null) ...[
          InkWell(
            onTap: widget.onOpenArbitrage,
            borderRadius: BorderRadius.circular(18),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFF59E0B), width: 1.3),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.gavel_rounded, color: Color(0xFFD97706), size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${widget.pendingJustifCount} justificatif(s) de retard en attente d\'arbitrage',
                      style: const TextStyle(color: Color(0xFF92400E), fontSize: 12, fontWeight: FontWeight.w900),
                    ),
                  ),
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Arbitrer', style: TextStyle(color: Color(0xFFB45309), fontSize: 11, fontWeight: FontWeight.w900)),
                      SizedBox(width: 2),
                      Icon(Icons.chevron_right_rounded, color: Color(0xFFB45309), size: 18),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (totalFraud > 0) ...[
          InkWell(
            onTap: widget.onOpenSecurityFraudDrawer,
            borderRadius: BorderRadius.circular(18),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1F2),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFFECDD3)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(color: const Color(0xFFE11D48), borderRadius: BorderRadius.circular(11)),
                    child: const Icon(Icons.shield_outlined, color: Colors.white, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$totalFraud alerte(s) anti-fraude active(s)',
                          style: const TextStyle(color: Color(0xFF881337), fontSize: 12, fontWeight: FontWeight.w900),
                        ),
                        Text(
                          '$criticalFraud critique(s) • $moderateFraud modéré(s) — Appuyez pour traiter',
                          style: const TextStyle(color: Color(0xFFBE123C), fontSize: 10.5, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  if (widget.onDismissAllFraudAlerts != null)
                    TextButton(
                      onPressed: () => widget.onDismissAllFraudAlerts!(),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF9F1239),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: const Size(0, 28),
                      ),
                      child: const Text('Fermer', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900)),
                    )
                  else
                    const Icon(Icons.chevron_right_rounded, color: Color(0xFFE11D48)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Carte Hero Bleue Unie Sans Dégradé (Parité 100% /maquette-gerant)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF1D4ED8),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: const Color(0xFF60A5FA).withValues(alpha: 0.7), width: 1.8),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF1D4ED8).withValues(alpha: 0.28),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const Icon(Icons.apartment_rounded, color: Color(0xFFDBEAFE), size: 15),
                        const SizedBox(width: 6),
                        if (widget.sites.length > 1)
                          Flexible(
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: widget.selectedSiteId,
                                dropdownColor: const Color(0xFF1E3A8A),
                                isDense: true,
                                iconEnabledColor: Colors.white,
                                style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800),
                                items: [
                                  DropdownMenuItem(value: 'ALL', child: Text('Tous les sites (${widget.sites.length})')),
                                  ...widget.sites.map(
                                    (s) => DropdownMenuItem(value: s['id'].toString(), child: Text(s['name']?.toString() ?? 'Site')),
                                  ),
                                ],
                                onChanged: (val) {
                                  if (val != null) widget.onSiteChanged(val);
                                },
                              ),
                            ),
                          )
                        else
                          Text(
                            widget.sites.isNotEmpty ? (widget.sites.first['name']?.toString() ?? 'Siège Principal') : 'Siège Principal',
                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                          ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: widget.dateMode == 'today' ? const Color(0xFF6EE7B7) : const Color(0xFFBFDBFE),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          widget.dateMode == 'today'
                              ? 'En direct Live'
                              : (widget.dateMode == 'yesterday'
                                  ? 'Hier'
                                  : DateFormat('dd/MM').format(widget.startDate)),
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  SizedBox(
                    width: 66,
                    height: 66,
                    child: CustomPaint(
                      painter: _RingPainter(rate: attendanceRate / 100.0),
                      child: Center(
                        child: Text(
                          '$attendanceRate%',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14.5),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Taux de Présence', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 2),
                        Text(
                          '$totalPresentEmployees sur $totalEmployees collaborateurs sur site',
                          style: const TextStyle(color: Color(0xFFDBEAFE), fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _statusFilter = 'VALIDATED'),
                      child: _heroStatTile('$presentCount', 'À l\'heure', Colors.white, const Color(0xFFA7F3D0)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _statusFilter = 'LATE'),
                      child: _heroStatTile('$lateCount', 'Retards', const Color(0xFFFDE68A), const Color(0xFFFEF3C7)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _statusFilter = 'ALERT'),
                      child: _heroStatTile('$alertCount', 'Alertes', const Color(0xFFFECDD3), const Color(0xFFFFE4E6)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Actions Rapides 4 cartes (Parité 100% /maquette-gerant)
        Row(
          children: [
            Expanded(
              child: _quickActionCard(
                icon: Icons.people_alt_outlined,
                iconBg: const Color(0xFFEFF6FF),
                iconColor: const Color(0xFF1D4ED8),
                label: '+ Employé',
                onTap: widget.onQuickAddEmployee,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _quickActionCard(
                icon: Icons.apartment_rounded,
                iconBg: const Color(0xFFECFDF5),
                iconColor: const Color(0xFF059669),
                label: '+ Site',
                onTap: widget.onQuickAddSite,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _quickActionCard(
                icon: Icons.send_rounded,
                iconBg: const Color(0xFFFFFBEB),
                iconColor: const Color(0xFFD97706),
                label: 'Alerte Push',
                onTap: widget.onQuickBroadcast,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _quickActionCard(
                icon: Icons.assessment_outlined,
                iconBg: const Color(0xFFEEF2FF),
                iconColor: const Color(0xFF4F46E5),
                label: 'Relevés RH',
                onTap: widget.onOpenRelevesDrawer,
              ),
            ),
          ],
        ),

        const SizedBox(height: 12),

        // Sélecteur Date Mode + Bouton Relevés
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    _dateModeBtn('today', "Aujourd'hui"),
                    _dateModeBtn('yesterday', 'Hier'),
                    _dateModeBtn('custom', 'Plage'),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: widget.onOpenRelevesDrawer,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.assessment_rounded, color: Color(0xFFFBBF24), size: 16),
                    SizedBox(width: 5),
                    Text('Relevés', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 10),

        // Filtres statut
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _filterChip('ALL', 'Tous (${scopedLogs.length})', const Color(0xFF0F172A)),
              const SizedBox(width: 6),
              _filterChip('VALIDATED', "À l'heure ($presentCount)", const Color(0xFF059669)),
              const SizedBox(width: 6),
              _filterChip('LATE', 'Retards ($lateCount)', const Color(0xFFD97706)),
              const SizedBox(width: 6),
              _filterChip('ALERT', 'Alertes ($alertCount)', const Color(0xFFE11D48)),
              const SizedBox(width: 6),
              _filterChip('ABSENT', 'Non pointés (${absentEmployees.length})', const Color(0xFF4F46E5)),
            ],
          ),
        ),

        const SizedBox(height: 12),

        if (_statusFilter == 'ALERT') ...[
          if (activeSuspects.isEmpty && filteredLogs.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE2E8F0))),
              child: const Column(
                children: [
                  Icon(Icons.verified_user_rounded, color: Color(0xFF059669), size: 34),
                  SizedBox(height: 8),
                  Text('Aucune alerte active', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                ],
              ),
            )
          else ...[
            ...activeSuspects.map((s) => InkWell(
                  onTap: widget.onOpenSecurityFraudDrawer,
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF1F2),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFFECDD3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.gpp_maybe_rounded, color: Color(0xFFE11D48), size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${s['employee_name'] ?? 'Agent'} • ${s['tier'] == 'CRITICAL' ? 'CRITIQUE' : 'ALERTE'}',
                                style: const TextStyle(color: Color(0xFF881337), fontWeight: FontWeight.w900, fontSize: 12.5),
                              ),
                              Text(
                                '${s['occurrences']} incident(s) • ${s['total_score']} pts — ${s['last_reason']}',
                                style: const TextStyle(color: Color(0xFFBE123C), fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: Color(0xFFE11D48)),
                      ],
                    ),
                  ),
                )),
            ...filteredLogs.map((log) => _buildPunchCard(context, log)),
          ],
        ] else if (_statusFilter == 'ABSENT') ...[
          if (absentEmployees.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE2E8F0))),
              child: const Column(
                children: [
                  Icon(Icons.check_circle_rounded, color: Color(0xFF059669), size: 34),
                  SizedBox(height: 8),
                  Text('Tout le personnel a pointé sur cette période !', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                ],
              ),
            )
          else
            ...absentEmployees.map((emp) => _buildAbsentCard(emp)),
        ] else if (filteredLogs.isEmpty)
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: const Column(
              children: [
                Icon(Icons.schedule_rounded, color: Color(0xFF94A3B8), size: 36),
                SizedBox(height: 8),
                Text('Aucun pointage sur cette période', style: TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w800, fontSize: 13)),
                SizedBox(height: 2),
                Text('Les arrivées et départs des collaborateurs apparaissent ici en direct.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
              ],
            ),
          )
        else
          ...filteredLogs.map((log) => _buildPunchCard(context, log)),
      ],
    );
  }

  Widget _quickActionCard({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(11)),
              child: Icon(icon, color: iconColor, size: 17),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFF1E293B), fontSize: 10, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heroStatTile(String val, String label, Color valColor, Color labelColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Column(
        children: [
          Text(val, style: TextStyle(color: valColor, fontSize: 18, fontWeight: FontWeight.w900, height: 1.0)),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(color: labelColor, fontSize: 10.5, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  Widget _dateModeBtn(String mode, String label) {
    final active = widget.dateMode == mode;
    return Expanded(
      child: GestureDetector(
        onTap: () async {
          if (mode == 'custom') {
            final range = await showDateRangePicker(
              context: context,
              firstDate: DateTime(2024),
              lastDate: DateTime.now().add(const Duration(days: 1)),
              initialDateRange: DateTimeRange(start: widget.startDate, end: widget.endDate),
            );
            if (range != null) {
              widget.onCustomRangeChanged(range.start, range.end);
            }
          } else {
            widget.onDateModeChanged(mode);
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF1D4ED8) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: active ? Colors.white : const Color(0xFF475569),
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _filterChip(String id, String label, Color activeBg) {
    final active = _statusFilter == id;
    return GestureDetector(
      onTap: () => setState(() => _statusFilter = id),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: active ? activeBg : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? activeBg : const Color(0xFFE2E8F0)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : const Color(0xFF475569),
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  Widget _buildAbsentCard(Map<String, dynamic> emp) {
    final name = emp['full_name']?.toString() ?? 'Collaborateur';
    final mat = emp['employee_matricule']?.toString() ?? 'N/A';
    final phone = emp['phone']?.toString() ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFE0E7FF))),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: const Color(0xFFEEF2FF), borderRadius: BorderRadius.circular(14)),
            child: Center(
              child: Text(name.isNotEmpty ? name[0].toUpperCase() : 'C', style: const TextStyle(color: Color(0xFF4338CA), fontWeight: FontWeight.w900, fontSize: 15)),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w800, fontSize: 13)),
                Text('$mat • Pas encore pointé', style: const TextStyle(color: Color(0xFF64748B), fontSize: 11)),
              ],
            ),
          ),
          if (phone.isNotEmpty)
            IconButton(
              onPressed: () => launchUrl(Uri.parse('tel:$phone')),
              icon: const Icon(Icons.phone_rounded, color: Color(0xFF1D4ED8), size: 19),
            ),
          IconButton(
            onPressed: () {
              final clean = phone.replaceAll(RegExp(r'[^0-9]'), '');
              final msg = 'Bonjour $name, merci de valider votre pointage dès que possible sur Watillo.';
              final url = clean.length >= 6
                  ? Uri.parse('https://wa.me/$clean?text=${Uri.encodeComponent(msg)}')
                  : Uri.parse('https://wa.me/?text=${Uri.encodeComponent(msg)}');
              launchUrl(url, mode: LaunchMode.externalApplication);
            },
            icon: const Icon(Icons.chat_rounded, color: Color(0xFF059669), size: 19),
          ),
        ],
      ),
    );
  }

  Widget _buildPunchCard(BuildContext context, Map<String, dynamic> log) {
    final emp = log['pointage_employees'] as Map<String, dynamic>?;
    final est = log['pointage_establishments'] as Map<String, dynamic>?;
    final name = emp?['full_name']?.toString() ?? 'Collaborateur';
    final matricule = emp?['employee_matricule']?.toString() ?? 'N/A';
    final siteName = est?['name']?.toString() ?? 'Site';
    final status = log['status']?.toString() ?? 'VALIDATED';
    final pType = log['punch_type']?.toString() ?? 'CHECK_IN';
    final dist = (log['distance_to_site_meters'] as num?)?.round() ?? 0;
    final dt = DateTime.tryParse(log['recorded_at_utc']?.toString() ?? '')?.toLocal();
    final timeStr = dt != null ? DateFormat('HH:mm').format(dt) : '--:--';

    final Color badgeColor = status == 'LATE'
        ? const Color(0xFFD97706)
        : ((status == 'ALERT' || status == 'FLAGGED') ? const Color(0xFFE11D48) : const Color(0xFF059669));
    final String statusLabel = status == 'LATE'
        ? 'Retard'
        : ((status == 'ALERT' || status == 'FLAGGED') ? 'Alerte' : 'Certifié');
    final String typeLabel = switch (pType) {
      'CHECK_IN' || 'checkIn' => 'Arrivée',
      'BREAK_START' || 'breakStart' => 'Pause',
      'BREAK_END' || 'breakEnd' => 'Reprise',
      'CHECK_OUT' || 'checkOut' => 'Départ',
      _ => pType,
    };

    return InkWell(
      onTap: () => _showPunchDetails(context, log, name, matricule, siteName, timeStr, typeLabel, statusLabel, badgeColor),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(14)),
              child: Center(
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : 'C',
                  style: const TextStyle(color: Color(0xFF1D4ED8), fontWeight: FontWeight.w900, fontSize: 15),
                ),
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w800, fontSize: 13)),
                  Text(
                    '$typeLabel • $siteName • ${dist}m',
                    style: const TextStyle(color: Color(0xFF64748B), fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(timeStr, style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w900, fontFamily: 'monospace', fontSize: 13.5)),
                const SizedBox(height: 3),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: badgeColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                  child: Text(statusLabel, style: TextStyle(color: badgeColor, fontSize: 9.5, fontWeight: FontWeight.w900)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showPunchDetails(
    BuildContext context,
    Map<String, dynamic> log,
    String name,
    String matricule,
    String siteName,
    String timeStr,
    String typeLabel,
    String statusLabel,
    Color badgeColor,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF0F172A))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(color: badgeColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                  child: Text(statusLabel, style: TextStyle(color: badgeColor, fontWeight: FontWeight.w900, fontSize: 11)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text('Matricule : $matricule • $siteName', style: const TextStyle(color: Color(0xFF64748B), fontSize: 12)),
            const Divider(height: 22),
            _detailRow('Action', '$typeLabel à $timeStr'),
            _detailRow('Distance GPS au site', '${log['distance_to_site_meters'] ?? 0} m'),
            _detailRow('Coordonnées WGS84', '${log['latitude'] ?? '-'}, ${log['longitude'] ?? '-'}'),
            _detailRow('Appareil déclaré', log['device_model']?.toString() ?? 'Android'),
            _detailRow('Wi-Fi BSSID', log['wifi_bssid']?.toString() ?? 'GPS seul'),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k, style: const TextStyle(color: Color(0xFF64748B), fontSize: 12)),
            Text(v, style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w800, fontSize: 12)),
          ],
        ),
      );
}

class _RingPainter extends CustomPainter {
  final double rate;
  _RingPainter({required this.rate});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 8) / 2;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * rate.clamp(0.0, 1.0),
      false,
      Paint()
        ..color = const Color(0xFF6EE7B7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) => oldDelegate.rate != rate;
}
