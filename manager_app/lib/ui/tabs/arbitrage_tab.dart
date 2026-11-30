import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/manager_api_service.dart';

class ArbitrageTab extends StatefulWidget {
  final ManagerSession session;
  final List<Map<String, dynamic>> justifications;
  final List<Map<String, dynamic>> employees;
  final Map<String, dynamic> securityConfig;
  final Future<void> Function() onRefresh;
  final void Function(String msg) onToast;

  const ArbitrageTab({
    super.key,
    required this.session,
    required this.justifications,
    this.employees = const [],
    this.securityConfig = const {},
    required this.onRefresh,
    required this.onToast,
  });

  @override
  State<ArbitrageTab> createState() => _ArbitrageTabState();
}

class _ArbitrageTabState extends State<ArbitrageTab> {
  final _api = ManagerApiService();
  String _filter = 'PENDING'; // 'PENDING' | 'HISTORY' | 'LEAVES'

  List<Map<String, dynamic>> get _leaves {
    final raw = widget.securityConfig['approved_leaves'];
    if (raw is! List) return [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((e) => (e['status']?.toString() ?? 'APPROVED').toUpperCase() != 'CANCELLED')
        .toList();
  }

  Future<void> _decide(Map<String, dynamic> justif, String status) async {
    final noteCtrl = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          status == 'APPROVED' ? 'Excusé / Approuver' : 'Refuser la justification',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              justif['reason_text']?.toString() ?? justif['reason_category']?.toString() ?? '',
              style: const TextStyle(color: Color(0xFF475569), fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Observation RH (facultatif)',
                filled: true,
                fillColor: Color(0xFFF8FAFC),
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: status == 'APPROVED' ? const Color(0xFF059669) : const Color(0xFFE11D48),
              foregroundColor: Colors.white,
            ),
            child: Text(status == 'APPROVED' ? 'Approuver' : 'Refuser'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await _api.reviewJustification(
        orgId: widget.session.orgId,
        justifId: justif['id'].toString(),
        status: status,
        reviewedBy: '${widget.session.managerName} (Watillo Gérant)',
        notes: noteCtrl.text,
      );
      widget.onToast(status == 'APPROVED' ? '✓ Justification approuvée (note : minutes réelles préservées).' : 'Justification refusée.');
      await widget.onRefresh();
    } catch (e) {
      widget.onToast(e.toString().replaceAll('Exception: ', ''));
    }
  }

  Future<void> _showAddLeaveDialog() async {
    if (widget.employees.isEmpty) {
      widget.onToast('Aucun collaborateur disponible pour planifier un congé.');
      return;
    }
    String empId = widget.employees.first['id'].toString();
    String category = 'CONGE_ANNUEL';
    DateTime start = DateTime.now();
    DateTime end = DateTime.now().add(const Duration(days: 4));
    final reasonCtrl = TextEditingController();
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Text('Planifier un Congé / Permission', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Ces jours validés seront soustraits des jours attendus du collaborateur pour préserver son classement.',
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 11.5),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: empId,
                  isDense: true,
                  decoration: const InputDecoration(labelText: 'Collaborateur', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                  items: widget.employees
                      .map((e) => DropdownMenuItem(value: e['id'].toString(), child: Text(e['full_name']?.toString() ?? 'Agent', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModal(() => empId = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  isDense: true,
                  decoration: const InputDecoration(labelText: 'Type d\'autorisation', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'CONGE_ANNUEL', child: Text('🏖️ Congé officiel / annuel', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: 'PERMISSION', child: Text('📝 Permission exceptionnelle', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: 'MALADIE', child: Text('🏥 Arrêt maladie justifié', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: 'MISSION_EXTERIEURE', child: Text('🚗 Déplacement / Course pro', style: TextStyle(fontSize: 12))),
                  ],
                  onChanged: (v) {
                    if (v != null) setModal(() => category = v);
                  },
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final range = await showDateRangePicker(
                      context: ctx,
                      firstDate: DateTime(DateTime.now().year - 1),
                      lastDate: DateTime(DateTime.now().year + 2),
                      initialDateRange: DateTimeRange(start: start, end: end),
                    );
                    if (range != null) {
                      setModal(() {
                        start = range.start;
                        end = range.end;
                      });
                    }
                  },
                  icon: const Icon(Icons.date_range_rounded, size: 17),
                  label: Text(
                    'Du ${DateFormat('dd/MM/yyyy').format(start)} au ${DateFormat('dd/MM/yyyy').format(end)}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: reasonCtrl,
                  decoration: const InputDecoration(labelText: 'Motif / Référence RH (optionnel)', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: const Text('Annuler')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setModal(() => saving = true);
                      final empName = widget.employees.firstWhere((e) => e['id'].toString() == empId, orElse: () => {})['full_name']?.toString() ?? 'Collaborateur';
                      final newLeave = {
                        'id': 'lv-${DateTime.now().millisecondsSinceEpoch}',
                        'employee_id': empId,
                        'employee_name': empName,
                        'category': category,
                        'start_date': DateFormat('yyyy-MM-dd').format(start),
                        'end_date': DateFormat('yyyy-MM-dd').format(end),
                        'reason': reasonCtrl.text.trim(),
                        'status': 'APPROVED',
                        'approved_by': widget.session.managerName,
                        'created_at': DateTime.now().toUtc().toIso8601String(),
                      };
                      final nextLeaves = [newLeave, ..._leaves];
                      try {
                        await _api.updateSecurityConfig(
                          orgId: widget.session.orgId,
                          securityConfig: {...widget.securityConfig, 'approved_leaves': nextLeaves},
                          auditEvent: 'SECURITY_MATRIX_UPDATED',
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        widget.onToast('✓ Congé / Permission validé pour $empName !');
                        await widget.onRefresh();
                      } catch (e) {
                        setModal(() => saving = false);
                        widget.onToast('Erreur : $e');
                      }
                    },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _removeLeave(String leaveId) async {
    final nextLeaves = _leaves.where((l) => l['id'].toString() != leaveId).toList();
    try {
      await _api.updateSecurityConfig(
        orgId: widget.session.orgId,
        securityConfig: {...widget.securityConfig, 'approved_leaves': nextLeaves},
        auditEvent: 'SECURITY_MATRIX_UPDATED',
      );
      widget.onToast('Autorisation d\'absence retirée.');
      await widget.onRefresh();
    } catch (e) {
      widget.onToast('Erreur : $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = widget.justifications.where((j) => j['status'] == 'PENDING').toList();
    final history = widget.justifications.where((j) => j['status'] != 'PENDING').toList();
    final leaves = _leaves;
    final shown = _filter == 'PENDING' ? pending : history;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      physics: const BouncingScrollPhysics(),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Arbitrage Retards & Congés', style: TextStyle(color: Color(0xFF0F172A), fontSize: 14, fontWeight: FontWeight.w900)),
                  Text('Les retards gardent leur trace RH ; les congés validés ne pénalisent pas le classement', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                ],
              ),
            ),
            ElevatedButton.icon(
              onPressed: _showAddLeaveDialog,
              icon: const Icon(Icons.beach_access_rounded, size: 15),
              label: const Text('+ Congé', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE2E8F0))),
          child: Row(
            children: [
              _segBtn('PENDING', 'À arbitrer (${pending.length})'),
              _segBtn('LEAVES', 'Congés (${leaves.length})'),
              _segBtn('HISTORY', 'Historique (${history.length})'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_filter == 'LEAVES') ...[
          if (leaves.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFE2E8F0))),
              child: const Text(
                'Aucun congé ni permission planifiée. Appuyez sur « + Congé » pour autoriser une absence sans impact négatif sur le score.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.w600),
              ),
            )
          else
            ...leaves.map((lv) {
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFBAE6FD))),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(color: const Color(0xFFE0F2FE), borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.beach_access_rounded, color: Color(0xFF0284C7), size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(lv['employee_name']?.toString() ?? 'Collaborateur', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                          Text('${lv['category']} • ${lv['start_date']} → ${lv['end_date']}', style: const TextStyle(color: Color(0xFF0369A1), fontSize: 11, fontWeight: FontWeight.w700)),
                          if ((lv['reason']?.toString() ?? '').isNotEmpty)
                            Text(lv['reason'].toString(), style: const TextStyle(color: Color(0xFF475569), fontSize: 11)),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => _removeLeave(lv['id'].toString()),
                      icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFE11D48)),
                      tooltip: 'Supprimer ce congé',
                    ),
                  ],
                ),
              );
            }),
        ] else if (shown.isEmpty)
          Container(
            padding: const EdgeInsets.all(26),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0xFFE2E8F0))),
            child: Center(
              child: Text(
                _filter == 'PENDING' ? 'Aucune demande en attente d\'arbitrage.' : 'Aucun historique d\'arbitrage.',
                style: const TextStyle(color: Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          )
        else
          ...shown.map((j) {
            final emp = j['pointage_employees'] as Map<String, dynamic>?;
            final empName = emp?['full_name']?.toString() ?? 'Collaborateur';
            final mat = emp?['employee_matricule']?.toString() ?? 'N/A';
            final status = j['status']?.toString() ?? 'PENDING';
            final cat = j['reason_category']?.toString() ?? 'Retard';
            final text = j['reason_text']?.toString() ?? '';
            final dt = DateTime.tryParse(j['created_at']?.toString() ?? '')?.toLocal();
            final dateStr = dt != null ? DateFormat('dd/MM HH:mm').format(dt) : '';
            final isPending = status == 'PENDING';
            final badgeColor = status == 'APPROVED' ? const Color(0xFF059669) : (status == 'REJECTED' ? const Color(0xFFE11D48) : const Color(0xFFD97706));

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFE2E8F0))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text('$empName • $mat', style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w900, fontSize: 13)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: badgeColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                        child: Text(status == 'APPROVED' ? 'Excusé' : (status == 'REJECTED' ? 'Refusé' : 'En attente'), style: TextStyle(color: badgeColor, fontSize: 10, fontWeight: FontWeight.w900)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('$cat • $dateStr', style: const TextStyle(color: Color(0xFF1D4ED8), fontSize: 11, fontWeight: FontWeight.w700)),
                  if (text.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(text, style: const TextStyle(color: Color(0xFF334155), fontSize: 12)),
                  ],
                  if ((j['review_notes']?.toString() ?? '').trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Text(
                        'Observation RH : ${j['review_notes']}',
                        style: const TextStyle(color: Color(0xFF475569), fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                  if (isPending) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => _decide(j, 'APPROVED'),
                            icon: const Icon(Icons.check_rounded, size: 16),
                            label: const Text('Accepter', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _decide(j, 'REJECTED'),
                            icon: const Icon(Icons.close_rounded, size: 16, color: Color(0xFFE11D48)),
                            label: const Text('Refuser', style: TextStyle(color: Color(0xFFE11D48), fontSize: 12, fontWeight: FontWeight.w800)),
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
    );
  }

  Widget _segBtn(String id, String label) {
    final active = _filter == id;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _filter = id),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF1D4ED8) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: active ? Colors.white : const Color(0xFF475569), fontWeight: FontWeight.w800, fontSize: 11.5),
            ),
          ),
        ),
      ),
    );
  }
}
