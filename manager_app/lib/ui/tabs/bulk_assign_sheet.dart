import 'package:flutter/material.dart';
import '../../services/manager_api_service.dart';

class BulkAssignSheet {
  static Future<void> show(
    BuildContext context, {
    required ManagerSession session,
    required List<Map<String, dynamic>> employees,
    required List<Map<String, dynamic>> sites,
    required List<Map<String, dynamic>> schedules,
    String? preselectedSiteId,
    required Future<void> Function() onRefresh,
    required void Function(String msg) onToast,
  }) async {
    String? targetSiteId = preselectedSiteId ?? (sites.isNotEmpty ? sites.first['id'].toString() : null);
    String? targetSchedId;
    final selectedEmpIds = <String>{};
    String search = '';
    String filterCurrentSite = 'ALL'; // 'ALL' | 'UNASSIGNED' | siteId
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final visibleEmployees = employees.where((e) {
            final empSite = e['default_establishment_id']?.toString() ?? '';
            if (filterCurrentSite == 'UNASSIGNED' && empSite.isNotEmpty) return false;
            if (filterCurrentSite != 'ALL' && filterCurrentSite != 'UNASSIGNED' && empSite != filterCurrentSite) {
              return false;
            }
            if (search.trim().isNotEmpty) {
              final q = search.toLowerCase();
              final nameMatch = (e['full_name']?.toString().toLowerCase().contains(q) ?? false);
              final matMatch = (e['employee_matricule']?.toString().toLowerCase().contains(q) ?? false);
              final roleMatch = (e['role']?.toString().toLowerCase().contains(q) ?? false);
              if (!nameMatch && !matMatch && !roleMatch) return false;
            }
            return true;
          }).toList();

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
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Affectation en Masse (Site & Couloir)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                            Text('Affectez 10, 50 ou 500 personnes d\'un seul coup', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                          ],
                        ),
                      ),
                      IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, color: Color(0xFF1D4ED8))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (sites.isNotEmpty)
                    DropdownButtonFormField<String?>(
                      initialValue: targetSiteId,
                      decoration: const InputDecoration(
                        labelText: 'Nouveau Site de rattachement',
                        filled: true,
                        fillColor: Color(0xFFF8FAFC),
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('— Ne pas modifier le site —')),
                        ...sites.map((s) => DropdownMenuItem<String?>(value: s['id'].toString(), child: Text(s['name']?.toString() ?? 'Site'))),
                      ],
                      onChanged: (v) => setSheet(() => targetSiteId = v),
                    ),
                  const SizedBox(height: 8),
                  if (schedules.isNotEmpty)
                    DropdownButtonFormField<String?>(
                      initialValue: targetSchedId,
                      decoration: const InputDecoration(
                        labelText: 'Nouveau Couloir horaire (optionnel)',
                        filled: true,
                        fillColor: Color(0xFFF8FAFC),
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('— Conserver leur couloir actuel —')),
                        ...schedules.map((s) => DropdownMenuItem<String?>(value: s['id'].toString(), child: Text(s['name']?.toString() ?? 'Planning'))),
                      ],
                      onChanged: (v) => setSheet(() => targetSchedId = v),
                    ),
                  const SizedBox(height: 10),
                  TextField(
                    onChanged: (v) => setSheet(() => search = v),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded, size: 18),
                      hintText: 'Filtrer par nom, matricule ou service...',
                      filled: true,
                      fillColor: Color(0xFFF8FAFC),
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ChoiceChip(
                          label: Text('Tous (${employees.length})', style: const TextStyle(fontSize: 10.5)),
                          selected: filterCurrentSite == 'ALL',
                          onSelected: (_) => setSheet(() => filterCurrentSite = 'ALL'),
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          label: const Text('Sans site', style: TextStyle(fontSize: 10.5)),
                          selected: filterCurrentSite == 'UNASSIGNED',
                          onSelected: (_) => setSheet(() => filterCurrentSite = 'UNASSIGNED'),
                        ),
                        ...sites.map((s) => Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: ChoiceChip(
                                label: Text(s['name']?.toString() ?? 'Site', style: const TextStyle(fontSize: 10.5)),
                                selected: filterCurrentSite == s['id'].toString(),
                                onSelected: (_) => setSheet(() => filterCurrentSite = s['id'].toString()),
                              ),
                            )),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('${selectedEmpIds.length} sélectionné(s)', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF1D4ED8))),
                      Row(
                        children: [
                          TextButton(
                            onPressed: () => setSheet(() {
                              for (final e in visibleEmployees) {
                                selectedEmpIds.add(e['id'].toString());
                              }
                            }),
                            child: const Text('Tout cocher', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                          ),
                          TextButton(
                            onPressed: () => setSheet(() {
                              for (final e in visibleEmployees) {
                                selectedEmpIds.remove(e['id'].toString());
                              }
                            }),
                            child: const Text('Décocher', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF64748B))),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 220),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: visibleEmployees.length,
                      itemBuilder: (_, idx) {
                        final emp = visibleEmployees[idx];
                        final eid = emp['id'].toString();
                        final checked = selectedEmpIds.contains(eid);
                        final siteName = (emp['pointage_establishments'] as Map<String, dynamic>?)?['name']?.toString() ?? 'Aucun site';
                        return CheckboxListTile(
                          dense: true,
                          value: checked,
                          activeColor: const Color(0xFF1D4ED8),
                          onChanged: (v) => setSheet(() {
                            if (v == true) {
                              selectedEmpIds.add(eid);
                            } else {
                              selectedEmpIds.remove(eid);
                            }
                          }),
                          title: Text(emp['full_name']?.toString() ?? 'Agent', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                          subtitle: Text('${emp['employee_matricule'] ?? ''} • $siteName', style: const TextStyle(fontSize: 10, color: Color(0xFF64748B))),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton.icon(
                      onPressed: (saving || selectedEmpIds.isEmpty || (targetSiteId == null && targetSchedId == null))
                          ? null
                          : () async {
                              setSheet(() => saving = true);
                              try {
                                final count = await ManagerApiService().assignEmployeesBulk(
                                  orgId: session.orgId,
                                  employeeIds: selectedEmpIds.toList(),
                                  establishmentId: targetSiteId,
                                  scheduleId: targetSchedId,
                                );
                                if (ctx.mounted) Navigator.pop(ctx);
                                onToast('✓ $count collaborateur(s) affecté(s) avec succès !');
                                await onRefresh();
                              } catch (e) {
                                setSheet(() => saving = false);
                                onToast(e.toString().replaceAll('Exception: ', ''));
                              }
                            },
                      icon: const Icon(Icons.group_add_rounded, size: 18),
                      label: Text(
                        saving ? 'Affectation en cours...' : 'Appliquer à ${selectedEmpIds.length} collaborateur(s)',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1D4ED8),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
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
}
