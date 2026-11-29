import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/manager_api_service.dart';

class ArbitrageTab extends StatefulWidget {
  final ManagerSession session;
  final List<Map<String, dynamic>> justifications;
  final Future<void> Function() onRefresh;
  final void Function(String msg) onToast;

  const ArbitrageTab({
    super.key,
    required this.session,
    required this.justifications,
    required this.onRefresh,
    required this.onToast,
  });

  @override
  State<ArbitrageTab> createState() => _ArbitrageTabState();
}

class _ArbitrageTabState extends State<ArbitrageTab> {
  final _api = ManagerApiService();
  String _filter = 'PENDING'; // 'PENDING' | 'HISTORY'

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
      widget.onToast(status == 'APPROVED' ? '✓ Justification approuvée.' : 'Justification refusée.');
      await widget.onRefresh();
    } catch (e) {
      widget.onToast(e.toString().replaceAll('Exception: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = widget.justifications.where((j) => j['status'] == 'PENDING').toList();
    final history = widget.justifications.where((j) => j['status'] != 'PENDING').toList();
    final shown = _filter == 'PENDING' ? pending : history;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      physics: const BouncingScrollPhysics(),
      children: [
        const Text('Arbitrage Retards & Imprévus', style: TextStyle(color: Color(0xFF0F172A), fontSize: 14, fontWeight: FontWeight.w900)),
        const Text('Décidez en un tap : Excusé (payé) ou Non excusé', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE2E8F0))),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _filter = 'PENDING'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: _filter == 'PENDING' ? const Color(0xFF1D4ED8) : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: Text(
                        'À arbitrer (${pending.length})',
                        style: TextStyle(color: _filter == 'PENDING' ? Colors.white : const Color(0xFF475569), fontWeight: FontWeight.w800, fontSize: 12),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _filter = 'HISTORY'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: _filter == 'HISTORY' ? const Color(0xFF1D4ED8) : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: Text(
                        'Historique (${history.length})',
                        style: TextStyle(color: _filter == 'HISTORY' ? Colors.white : const Color(0xFF475569), fontWeight: FontWeight.w800, fontSize: 12),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (shown.isEmpty)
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
}
