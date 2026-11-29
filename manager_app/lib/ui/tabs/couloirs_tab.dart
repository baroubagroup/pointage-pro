import 'package:flutter/material.dart';
import '../../services/manager_api_service.dart';

class CouloirsTab extends StatefulWidget {
  final ManagerSession session;
  final List<Map<String, dynamic>> schedules;
  final Future<void> Function() onRefresh;
  final void Function(String msg) onToast;

  const CouloirsTab({
    super.key,
    required this.session,
    required this.schedules,
    required this.onRefresh,
    required this.onToast,
  });

  @override
  State<CouloirsTab> createState() => _CouloirsTabState();
}

class _CouloirsTabState extends State<CouloirsTab> {
  final _api = ManagerApiService();
  static const _dayLabels = {1: 'Lun', 2: 'Mar', 3: 'Mer', 4: 'Jeu', 5: 'Ven', 6: 'Sam', 7: 'Dim'};

  Future<void> _openScheduleModal([Map<String, dynamic>? sched]) async {
    final nameCtrl = TextEditingController(text: sched?['name']?.toString() ?? '');
    final morningCtrl = TextEditingController(text: (sched?['morning_start']?.toString() ?? '07:30').substring(0, 5));
    final endCtrl = TextEditingController(text: (sched?['afternoon_end']?.toString() ?? '17:30').substring(0, 5));
    final lunchStartCtrl = TextEditingController(text: (sched?['lunch_start']?.toString() ?? '12:00').substring(0, 5));
    final lunchEndCtrl = TextEditingController(text: (sched?['lunch_end']?.toString() ?? '13:30').substring(0, 5));
    int tolerance = (sched?['tolerance_minutes'] as num?)?.toInt() ?? 15;
    bool hasBreak = sched?['lunch_start'] != null;
    final days = Set<int>.from((sched?['working_days'] as List<dynamic>? ?? [1, 2, 3, 4, 5]).map((e) => (e as num).toInt()));
    bool saving = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(18, 14, 18, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      sched != null ? 'Modifier Couloir Horaire' : 'Créer un Couloir Horaire',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                    ),
                    IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, color: Color(0xFF1D4ED8))),
                  ],
                ),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nom du couloir *',
                    hintText: 'Ex: Équipe Jour Standard',
                    filled: true,
                    fillColor: Color(0xFFF8FAFC),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('JOURS TRAVAILLÉS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF64748B))),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: _dayLabels.entries.map((e) {
                    final active = days.contains(e.key);
                    return ChoiceChip(
                      label: Text(e.value, style: TextStyle(color: active ? Colors.white : const Color(0xFF334155), fontWeight: FontWeight.w800, fontSize: 11)),
                      selected: active,
                      selectedColor: const Color(0xFF1D4ED8),
                      onSelected: (v) {
                        setSheet(() {
                          if (v) {
                            days.add(e.key);
                          } else if (days.length > 1) {
                            days.remove(e.key);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: morningCtrl,
                        decoration: const InputDecoration(labelText: 'Début (HH:mm)', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: endCtrl,
                        decoration: const InputDecoration(labelText: 'Fin (HH:mm)', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Pause déjeuner incluse', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                  value: hasBreak,
                  activeThumbColor: const Color(0xFF1D4ED8),
                  onChanged: (v) => setSheet(() => hasBreak = v),
                ),
                if (hasBreak)
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: lunchStartCtrl,
                          decoration: const InputDecoration(labelText: 'Début pause', filled: true, fillColor: Color(0xFFF8FAFC), isDense: true, border: OutlineInputBorder()),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: lunchEndCtrl,
                          decoration: const InputDecoration(labelText: 'Fin pause', filled: true, fillColor: Color(0xFFF8FAFC), isDense: true, border: OutlineInputBorder()),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: [5, 10, 15, 20, 30].contains(tolerance) ? tolerance : 15,
                  decoration: const InputDecoration(labelText: 'Tolérance retard (minutes)', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                  items: const [5, 10, 15, 20, 30].map((m) => DropdownMenuItem(value: m, child: Text('$m minutes'))).toList(),
                  onChanged: (v) {
                    if (v != null) setSheet(() => tolerance = v);
                  },
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                    onPressed: saving
                        ? null
                        : () async {
                            if (nameCtrl.text.trim().isEmpty) return;
                            setSheet(() => saving = true);
                            try {
                              await _api.saveSchedule(
                                orgId: widget.session.orgId,
                                scheduleId: sched?['id']?.toString(),
                                name: nameCtrl.text,
                                workingDays: days.toList()..sort(),
                                morningStart: morningCtrl.text.trim(),
                                afternoonEnd: endCtrl.text.trim(),
                                lunchStart: hasBreak ? lunchStartCtrl.text.trim() : null,
                                lunchEnd: hasBreak ? lunchEndCtrl.text.trim() : null,
                                toleranceMinutes: tolerance,
                              );
                              if (ctx.mounted) Navigator.pop(ctx);
                              widget.onToast('✓ Couloir horaire enregistré !');
                              await widget.onRefresh();
                            } catch (e) {
                              setSheet(() => saving = false);
                              widget.onToast(e.toString());
                            }
                          },
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
                    child: Text(saving ? 'Sauvegarde...' : 'Enregistrer le Couloir', style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      physics: const BouncingScrollPhysics(),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Couloirs Horaires (${widget.schedules.length})',
                  style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14, fontWeight: FontWeight.w900),
                ),
                const Text('Shifts, pauses et tolérance de retard', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
              ],
            ),
            ElevatedButton.icon(
              onPressed: () => _openScheduleModal(),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Nouveau', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1D4ED8),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ...widget.schedules.map((sc) {
          final days = (sc['working_days'] as List<dynamic>? ?? [1, 2, 3, 4, 5])
              .map((d) => _dayLabels[(d as num).toInt()] ?? '')
              .where((s) => s.isNotEmpty)
              .join(' • ');
          final start = (sc['morning_start']?.toString() ?? '07:30').substring(0, 5);
          final end = (sc['afternoon_end']?.toString() ?? '17:30').substring(0, 5);
          final tol = sc['tolerance_minutes'] ?? 15;

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(sc['name']?.toString() ?? 'Horaire', style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w900, fontSize: 13.5)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(10)),
                      child: Text('$start – $end', style: const TextStyle(color: Color(0xFF1D4ED8), fontFamily: 'monospace', fontWeight: FontWeight.w900, fontSize: 11)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text('$days  •  Tolérance +$tol min', style: const TextStyle(color: Color(0xFF64748B), fontSize: 11, fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _openScheduleModal(sc),
                        icon: const Icon(Icons.edit_rounded, size: 14),
                        label: const Text('Modifier', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await _api.deleteSchedule(widget.session.orgId, sc['id'].toString(), sc['name']?.toString() ?? 'Couloir');
                        widget.onToast('Couloir archivé.');
                        await widget.onRefresh();
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 14, color: Color(0xFFE11D48)),
                      label: const Text('Retirer', style: TextStyle(color: Color(0xFFE11D48), fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}
