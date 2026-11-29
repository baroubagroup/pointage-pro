import 'package:flutter/material.dart';
import '../../services/manager_api_service.dart';

class CouloirsTab extends StatefulWidget {
  final ManagerSession session;
  final List<Map<String, dynamic>> schedules;
  final Map<String, dynamic> orgSecurityConfig;
  final Map<String, dynamic> scheduleOverridesMap;
  final Future<void> Function() onRefresh;
  final void Function(String msg) onToast;

  const CouloirsTab({
    super.key,
    required this.session,
    required this.schedules,
    required this.orgSecurityConfig,
    required this.scheduleOverridesMap,
    required this.onRefresh,
    required this.onToast,
  });

  @override
  State<CouloirsTab> createState() => _CouloirsTabState();
}

class _CouloirsTabState extends State<CouloirsTab> {
  final _api = ManagerApiService();
  static const _dayLabels = [
    (id: 1, short: 'L', full: 'Lun'),
    (id: 2, short: 'M', full: 'Mar'),
    (id: 3, short: 'M', full: 'Mer'),
    (id: 4, short: 'J', full: 'Jeu'),
    (id: 5, short: 'V', full: 'Ven'),
    (id: 6, short: 'S', full: 'Sam'),
    (id: 7, short: 'D', full: 'Dim'),
  ];

  int? _parseMin(String hhmm) {
    final p = hhmm.split(':');
    if (p.length < 2) return null;
    final h = int.tryParse(p[0]);
    final m = int.tryParse(p[1]);
    if (h == null || m == null) return null;
    return h * 60 + m;
  }

  Future<void> _openScheduleModal([Map<String, dynamic>? sched]) async {
    final schedId = sched?['id']?.toString();
    final cat = sched?['category']?.toString() ?? 'Continu';
    bool trackArrival = cat != 'Départ seul';
    bool trackDeparture = cat != 'Arrivée seule';
    final existingLunchS = sched?['lunch_start']?.toString();
    final existingLunchE = sched?['lunch_end']?.toString();
    bool hasBreak = existingLunchS != null && existingLunchE != null && existingLunchS != existingLunchE;

    final nameCtrl = TextEditingController(text: sched?['name']?.toString() ?? '');
    final morningCtrl = TextEditingController(text: (sched?['morning_start']?.toString() ?? '08:00').substring(0, 5));
    final endCtrl = TextEditingController(text: (sched?['afternoon_end']?.toString() ?? '17:00').substring(0, 5));
    final breakStartCtrl = TextEditingController(text: (hasBreak ? existingLunchS : '12:00').substring(0, 5));
    final breakEndCtrl = TextEditingController(text: (hasBreak ? existingLunchE : '13:30').substring(0, 5));
    final tolCtrl = TextEditingController(text: '${(sched?['tolerance_minutes'] as num?)?.toInt() ?? 15}');

    final workingDays = Set<int>.from(
      (sched?['working_days'] as List<dynamic>? ?? [1, 2, 3, 4, 5]).map((e) => (e as num).toInt()),
    );

    final Map<int, Map<String, dynamic>> dayOverrides = {};
    if (schedId != null && widget.scheduleOverridesMap[schedId] is Map) {
      final rawOv = widget.scheduleOverridesMap[schedId] as Map;
      rawOv.forEach((k, v) {
        final dId = int.tryParse(k.toString());
        if (dId != null && v is Map) {
          dayOverrides[dId] = Map<String, dynamic>.from(v);
        }
      });
    }

    bool showOverrideEditor = false;
    int overrideDayId = 6; // Samedi par défaut
    final ovStartCtrl = TextEditingController(text: '07:30');
    final ovEndCtrl = TextEditingController(text: '14:00');
    bool ovHasBreak = false;
    final ovBreakStartCtrl = TextEditingController(text: '12:00');
    final ovBreakEndCtrl = TextEditingController(text: '13:00');
    bool saving = false;

    String buildPreviewText() {
      if (!trackArrival && trackDeparture) return 'Départ seul contrôlé à ${endCtrl.text}';
      if (trackArrival && !trackDeparture) return 'Arrivée seule contrôlée à ${morningCtrl.text} (+${tolCtrl.text}m tol.)';
      final a = _parseMin(morningCtrl.text);
      final d = _parseMin(endCtrl.text);
      if (a == null || d == null || d <= a) return 'Plage horaire personnalisée';
      int net = d - a;
      if (hasBreak) {
        final bs = _parseMin(breakStartCtrl.text);
        final be = _parseMin(breakEndCtrl.text);
        if (bs != null && be != null && be > bs) net = (net - (be - bs)).clamp(0, 1440);
      }
      return 'Temps de travail effectif : ${net ~/ 60}h ${(net % 60).toString().padLeft(2, '0')}m / jour';
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(18, 12, 18, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      schedId != null ? 'Modifier le Couloir Horaire' : 'Nouveau Couloir Horaire',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
                    ),
                    IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, color: Color(0xFF1D4ED8))),
                  ],
                ),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Intitulé du Planning / Événement *',
                    hintText: 'Ex: Bureau Standard, Équipe Chantier...',
                    filled: true,
                    fillColor: Color(0xFFF8FAFC),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),

                // Heure d'Arrivée (Activable / Désactivable)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE2E8F0))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Contrôler l\'Heure d\'Arrivée', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                          Switch(
                            value: trackArrival,
                            activeThumbColor: const Color(0xFF059669),
                            onChanged: (v) {
                              if (!v && !trackDeparture) {
                                widget.onToast('Gardez au moins l\'arrivée ou le départ activé.');
                                return;
                              }
                              setSheet(() => trackArrival = v);
                            },
                          ),
                        ],
                      ),
                      if (trackArrival)
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: morningCtrl,
                                onChanged: (_) => setSheet(() {}),
                                decoration: const InputDecoration(labelText: 'Arrivée prévue', isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: tolCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Tolérance (min)', isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                              ),
                            ),
                          ],
                        )
                      else
                        const Text('Arrivée libre : le système vérifie uniquement le départ.', style: TextStyle(color: Color(0xFF64748B), fontSize: 10.5, fontStyle: FontStyle.italic)),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // Option Pause Déjeuner / Coupure
                if (trackArrival && trackDeparture) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: hasBreak ? const Color(0xFFFFFBEB) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: hasBreak ? const Color(0xFFFDE68A) : const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.coffee_rounded, size: 15, color: Color(0xFFD97706)),
                                SizedBox(width: 6),
                                Text('Ajouter une Plage de Pause', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                              ],
                            ),
                            Switch(
                              value: hasBreak,
                              activeThumbColor: const Color(0xFFD97706),
                              onChanged: (v) => setSheet(() => hasBreak = v),
                            ),
                          ],
                        ),
                        if (hasBreak)
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: breakStartCtrl,
                                  onChanged: (_) => setSheet(() {}),
                                  decoration: const InputDecoration(labelText: 'Début pause', isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: breakEndCtrl,
                                  onChanged: (_) => setSheet(() {}),
                                  decoration: const InputDecoration(labelText: 'Reprise', isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],

                // Heure de Départ (Activable / Désactivable)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE2E8F0))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Contrôler l\'Heure de Départ', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                          Switch(
                            value: trackDeparture,
                            activeThumbColor: const Color(0xFF1D4ED8),
                            onChanged: (v) {
                              if (!v && !trackArrival) {
                                widget.onToast('Gardez au moins l\'arrivée ou le départ activé.');
                                return;
                              }
                              setSheet(() => trackDeparture = v);
                            },
                          ),
                        ],
                      ),
                      if (trackDeparture)
                        TextField(
                          controller: endCtrl,
                          onChanged: (_) => setSheet(() {}),
                          decoration: const InputDecoration(labelText: 'Départ prévu (HH:mm)', isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                        )
                      else
                        const Text('Départ libre : utile pour un événement ou un pointage à l\'entrée uniquement.', style: TextStyle(color: Color(0xFF64748B), fontSize: 10.5, fontStyle: FontStyle.italic)),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Jours Actifs (L M M J V S D)
                const Text('JOURS CONCERNÉS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF64748B))),
                const SizedBox(height: 6),
                Row(
                  children: _dayLabels.map((d) {
                    final active = workingDays.contains(d.id);
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: GestureDetector(
                          onTap: () => setSheet(() {
                            if (active && workingDays.length > 1) {
                              workingDays.remove(d.id);
                            } else {
                              workingDays.add(d.id);
                            }
                          }),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: active ? const Color(0xFF1D4ED8) : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Center(
                              child: Text(d.short, style: TextStyle(color: active ? Colors.white : const Color(0xFF64748B), fontWeight: FontWeight.w900, fontSize: 11.5)),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),

                // JOURS SPÉCIAUX / EXCEPTIONS PAR JOUR DE LA SEMAINE
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFFDE68A))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Jours Spéciaux (ex: Samedi / Jeudi)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5)),
                                Text('Horaires différents pour un jour précis', style: TextStyle(color: Color(0xFF64748B), fontSize: 10)),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            onPressed: () => setSheet(() => showOverrideEditor = !showOverrideEditor),
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white, minimumSize: const Size(0, 30), padding: const EdgeInsets.symmetric(horizontal: 10)),
                            child: Text(showOverrideEditor ? 'Fermer' : '+ Jour spécial', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ),
                      if (dayOverrides.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: dayOverrides.entries.map((entry) {
                            final lbl = _dayLabels.firstWhere((d) => d.id == entry.key).full;
                            final ov = entry.value;
                            return Chip(
                              backgroundColor: Colors.white,
                              label: Text(
                                '$lbl : ${ov['morning_start']}-${ov['afternoon_end']} ${ov['has_break'] == true ? '(Pause ${ov['lunch_start']}-${ov['lunch_end']})' : '• Sans pause'}',
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
                              ),
                              deleteIcon: const Icon(Icons.close, size: 14, color: Color(0xFFE11D48)),
                              onDeleted: () => setSheet(() => dayOverrides.remove(entry.key)),
                            );
                          }).toList(),
                        ),
                      ],
                      if (showOverrideEditor) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFDE68A))),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: DropdownButtonFormField<int>(
                                      initialValue: overrideDayId,
                                      isDense: true,
                                      decoration: const InputDecoration(labelText: 'Jour', border: OutlineInputBorder()),
                                      items: _dayLabels.map((d) => DropdownMenuItem(value: d.id, child: Text(d.full, style: const TextStyle(fontSize: 11.5)))).toList(),
                                      onChanged: (v) {
                                        if (v != null) setSheet(() => overrideDayId = v);
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: TextField(
                                      controller: ovStartCtrl,
                                      decoration: const InputDecoration(labelText: 'Arrivée', isDense: true, border: OutlineInputBorder()),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: TextField(
                                      controller: ovEndCtrl,
                                      decoration: const InputDecoration(labelText: 'Départ', isDense: true, border: OutlineInputBorder()),
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      Checkbox(value: ovHasBreak, onChanged: (v) => setSheet(() => ovHasBreak = v ?? false)),
                                      const Text('Pause incluse', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                    ],
                                  ),
                                  ElevatedButton(
                                    onPressed: () {
                                      setSheet(() {
                                        dayOverrides[overrideDayId] = {
                                          'dayId': overrideDayId,
                                          'morning_start': ovStartCtrl.text.trim(),
                                          'afternoon_end': ovEndCtrl.text.trim(),
                                          'has_break': ovHasBreak,
                                          if (ovHasBreak) 'lunch_start': ovBreakStartCtrl.text.trim(),
                                          if (ovHasBreak) 'lunch_end': ovBreakEndCtrl.text.trim(),
                                        };
                                        workingDays.add(overrideDayId);
                                        showOverrideEditor = false;
                                      });
                                    },
                                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD97706), foregroundColor: Colors.white, minimumSize: const Size(0, 32)),
                                    child: const Text('Appliquer ce jour', style: TextStyle(fontSize: 10.5)),
                                  ),
                                ],
                              ),
                              if (ovHasBreak)
                                Row(
                                  children: [
                                    Expanded(child: TextField(controller: ovBreakStartCtrl, decoration: const InputDecoration(labelText: 'Début pause', isDense: true, border: OutlineInputBorder()))),
                                    const SizedBox(width: 6),
                                    Expanded(child: TextField(controller: ovBreakEndCtrl, decoration: const InputDecoration(labelText: 'Fin pause', isDense: true, border: OutlineInputBorder()))),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 8),
                Text(buildPreviewText(), style: const TextStyle(color: Color(0xFF1D4ED8), fontSize: 11, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),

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
                              String category = 'Continu';
                              String mStart = morningCtrl.text.trim();
                              String mEnd = endCtrl.text.trim();
                              String lStart = mStart;
                              String lEnd = mStart;
                              String aStart = mStart;
                              String aEnd = endCtrl.text.trim();
                              int dailyNet = 480;

                              if (trackArrival && !trackDeparture) {
                                category = 'Arrivée seule';
                                mEnd = mStart;
                                aStart = mStart;
                                aEnd = mStart;
                                dailyNet = 0;
                              } else if (!trackArrival && trackDeparture) {
                                category = 'Départ seul';
                                mStart = aEnd;
                                mEnd = aEnd;
                                lStart = aEnd;
                                lEnd = aEnd;
                                aStart = aEnd;
                                dailyNet = 0;
                              } else if (hasBreak) {
                                category = 'Avec pause';
                                mEnd = breakStartCtrl.text.trim();
                                lStart = breakStartCtrl.text.trim();
                                lEnd = breakEndCtrl.text.trim();
                                aStart = breakEndCtrl.text.trim();
                                final am = _parseMin(mStart) ?? 480;
                                final dm = _parseMin(aEnd) ?? 1020;
                                final bs = _parseMin(lStart) ?? 720;
                                final be = _parseMin(lEnd) ?? 810;
                                dailyNet = ((dm - am) - (be - bs).clamp(0, 600)).clamp(0, 1440);
                              } else {
                                final am = _parseMin(mStart) ?? 480;
                                final dm = _parseMin(aEnd) ?? 1020;
                                dailyNet = (dm - am).clamp(0, 1440);
                              }

                              final sortedDays = workingDays.toList()..sort();
                              final weeklyHours = ((dailyNet * sortedDays.length) / 60.0 * 10).round() / 10.0;

                              final saved = await _api.saveSchedule(
                                orgId: widget.session.orgId,
                                scheduleId: schedId,
                                name: nameCtrl.text,
                                category: category,
                                workingDays: sortedDays,
                                morningStart: mStart,
                                morningEnd: mEnd,
                                lunchStart: lStart,
                                lunchEnd: lEnd,
                                afternoonStart: aStart,
                                afternoonEnd: aEnd,
                                toleranceMinutes: trackArrival ? (int.tryParse(tolCtrl.text) ?? 15) : 0,
                                weeklyHours: weeklyHours,
                              );

                              final targetSchedId = schedId ?? saved?['id']?.toString();
                              if (targetSchedId != null) {
                                final nextMap = Map<String, dynamic>.from(widget.scheduleOverridesMap);
                                if (dayOverrides.isNotEmpty) {
                                  nextMap[targetSchedId] = {
                                    for (final e in dayOverrides.entries) e.key.toString(): e.value,
                                  };
                                } else {
                                  nextMap.remove(targetSchedId);
                                }
                                await _api.updateSecurityConfig(
                                  orgId: widget.session.orgId,
                                  securityConfig: {
                                    ...widget.orgSecurityConfig,
                                    'schedule_day_overrides': nextMap,
                                  },
                                  auditEvent: 'SCHEDULE_OVERRIDES_SAVED',
                                );
                              }

                              if (ctx.mounted) Navigator.pop(ctx);
                              widget.onToast('✓ Couloir "${nameCtrl.text.trim()}" ($category) enregistré !');
                              await widget.onRefresh();
                            } catch (e) {
                              setSheet(() => saving = false);
                              widget.onToast(e.toString());
                            }
                          },
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
                    child: Text(saving ? 'Sauvegarde...' : 'Enregistrer ce Couloir', style: const TextStyle(fontWeight: FontWeight.w800)),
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
                Text('Couloirs Horaires (${widget.schedules.length})', style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14, fontWeight: FontWeight.w900)),
                const Text('Arrivée, départ, pauses et jours spéciaux', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
              ],
            ),
            ElevatedButton.icon(
              onPressed: () => _openScheduleModal(),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Créer Couloir', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (widget.schedules.isEmpty)
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE2E8F0))),
            child: const Column(
              children: [
                Icon(Icons.access_time_rounded, color: Color(0xFFD97706), size: 36),
                SizedBox(height: 8),
                Text('Aucun couloir horaire configuré', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                SizedBox(height: 4),
                Text('Créez vos horaires flexibles (avec ou sans pause, arrivée seule ou départ seul, jours spéciaux).', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
              ],
            ),
          )
        else
          ...widget.schedules.map((sc) {
            final scId = sc['id'].toString();
            final cat = sc['category']?.toString() ?? 'Standard';
            final isArrOnly = cat == 'Arrivée seule';
            final isDepOnly = cat == 'Départ seul';
            final hasBreak = sc['lunch_start'] != null && sc['lunch_end'] != null && sc['lunch_start'] != sc['lunch_end'];
            final daysList = (sc['working_days'] as List<dynamic>? ?? [1, 2, 3, 4, 5]).map((e) => (e as num).toInt()).toList();
            final daysText = _dayLabels.where((d) => daysList.contains(d.id)).map((d) => d.full).join(', ');
            final start = (sc['morning_start']?.toString() ?? '08:00').substring(0, 5);
            final end = (sc['afternoon_end']?.toString() ?? '17:00').substring(0, 5);
            final tol = sc['tolerance_minutes'] ?? 15;
            final weeklyH = sc['weekly_hours'];
            final rawOverrides = widget.scheduleOverridesMap[scId];
            final ovEntries = rawOverrides is Map ? rawOverrides.entries.toList() : const <MapEntry>[];

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE2E8F0))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(12)),
                        child: const Icon(Icons.access_time_rounded, color: Color(0xFFD97706), size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(sc['name']?.toString() ?? 'Horaire', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                            Text(
                              isDepOnly ? 'Contrôle au départ uniquement' : 'Tolérance retard : +$tol min',
                              style: const TextStyle(color: Color(0xFF64748B), fontSize: 10.5),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(10)),
                        child: Text(cat, style: const TextStyle(color: Color(0xFF1D4ED8), fontWeight: FontWeight.w900, fontSize: 10)),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _openScheduleModal(sc),
                        icon: const Icon(Icons.edit_rounded, size: 17, color: Color(0xFF475569)),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () async {
                          await _api.deleteSchedule(widget.session.orgId, scId, sc['name']?.toString() ?? 'Couloir');
                          widget.onToast('Couloir retiré.');
                          await widget.onRefresh();
                        },
                        icon: const Icon(Icons.delete_outline_rounded, size: 17, color: Color(0xFFE11D48)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE2E8F0))),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            children: [
                              const Text('ARRIVÉE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFF94A3B8))),
                              Text(isDepOnly ? 'Libre' : start, style: TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w900, fontSize: 13, color: isDepOnly ? const Color(0xFF94A3B8) : const Color(0xFF0F172A))),
                            ],
                          ),
                        ),
                        if (hasBreak)
                          Expanded(
                            child: Column(
                              children: [
                                const Text('PAUSE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFFD97706))),
                                Text(
                                  '${sc['lunch_start'].toString().substring(0, 5)}-${sc['lunch_end'].toString().substring(0, 5)}',
                                  style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w900, fontSize: 11.5, color: Color(0xFFB45309)),
                                ),
                              ],
                            ),
                          ),
                        Expanded(
                          child: Column(
                            children: [
                              const Text('DÉPART', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFF94A3B8))),
                              Text(isArrOnly ? 'Libre' : end, style: TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w900, fontSize: 13, color: isArrOnly ? const Color(0xFF94A3B8) : const Color(0xFF0F172A))),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: Text('Jours : $daysText', overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF64748B), fontSize: 10.5, fontWeight: FontWeight.w600))),
                      Text(weeklyH != null ? '${weeklyH}h / sem' : '✓ Actif', style: const TextStyle(color: Color(0xFF047857), fontSize: 11, fontWeight: FontWeight.w800)),
                    ],
                  ),
                  if (ovEntries.isNotEmpty) ...[
                    const Divider(height: 16),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: ovEntries.map((e) {
                        final ov = e.value as Map;
                        final dId = int.tryParse(e.key.toString()) ?? (ov['dayId'] as int? ?? 6);
                        final dName = _dayLabels.firstWhere((d) => d.id == dId, orElse: () => (id: dId, short: 'J', full: 'J$dId')).full;
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFFDE68A))),
                          child: Text(
                            '$dName : ${ov['morning_start']}-${ov['afternoon_end']} ${ov['has_break'] == true ? '(Pause ${ov['lunch_start']}-${ov['lunch_end']})' : '(Sans pause)'}',
                            style: const TextStyle(color: Color(0xFF92400E), fontSize: 10, fontWeight: FontWeight.w800),
                          ),
                        );
                      }).toList(),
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
