import 'dart:io';
import 'package:excel/excel.dart' as xls;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../services/manager_api_service.dart';

class RelevesRhDrawer extends StatefulWidget {
  final ManagerSession session;
  final List<Map<String, dynamic>> employees;
  final List<Map<String, dynamic>> schedules;
  final Map<String, dynamic> scheduleOverridesMap;

  const RelevesRhDrawer({
    super.key,
    required this.session,
    required this.employees,
    required this.schedules,
    required this.scheduleOverridesMap,
  });

  static Future<void> show(
    BuildContext context, {
    required ManagerSession session,
    required List<Map<String, dynamic>> employees,
    required List<Map<String, dynamic>> schedules,
    required Map<String, dynamic> scheduleOverridesMap,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => RelevesRhDrawer(
        session: session,
        employees: employees,
        schedules: schedules,
        scheduleOverridesMap: scheduleOverridesMap,
      ),
    );
  }

  @override
  State<RelevesRhDrawer> createState() => _RelevesRhDrawerState();
}

class _DaySummary {
  final String dateKey;
  final String dateLabel;
  final String firstTime;
  final String? lastTime;
  final int workedMinutes;
  final int lateMinutes;
  final String siteName;
  final bool hasAlert;

  _DaySummary({
    required this.dateKey,
    required this.dateLabel,
    required this.firstTime,
    this.lastTime,
    required this.workedMinutes,
    required this.lateMinutes,
    required this.siteName,
    required this.hasAlert,
  });
}

class _EmployeeHrSummary {
  final Map<String, dynamic> employee;
  final int presentDays;
  final int lateDays;
  final int totalLateMinutes;
  final int totalWorkedMinutes;
  final int punctualityRate;
  final List<_DaySummary> days;

  _EmployeeHrSummary({
    required this.employee,
    required this.presentDays,
    required this.lateDays,
    required this.totalLateMinutes,
    required this.totalWorkedMinutes,
    required this.punctualityRate,
    required this.days,
  });
}

class _RelevesRhDrawerState extends State<RelevesRhDrawer> {
  final _api = ManagerApiService();
  String _preset = '7d'; // '7d' | '30d' | 'custom'
  DateTime _startDate = DateTime.now().subtract(const Duration(days: 6));
  DateTime _endDate = DateTime.now();
  bool _loading = true;
  List<Map<String, dynamic>> _logs = [];
  String? _selectedEmpId;
  String _detailFilter = 'ALL'; // 'ALL' | 'LATE'

  @override
  void initState() {
    super.initState();
    _fetchLogs();
  }

  Future<void> _fetchLogs() async {
    setState(() => _loading = true);
    final rows = await _api.loadLogsForRange(
      orgId: widget.session.orgId,
      startDate: _startDate,
      endDate: _endDate,
    );
    if (mounted) {
      setState(() {
        _logs = rows;
        _loading = false;
      });
    }
  }

  int? _parseMin(String? hhmm) {
    if (hhmm == null || hhmm.isEmpty) return null;
    final parts = hhmm.split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return h * 60 + m;
  }

  String _formatHours(int totalMin) {
    final m = totalMin < 0 ? 0 : totalMin;
    final h = m ~/ 60;
    final rem = m % 60;
    return '${h}h ${rem.toString().padLeft(2, '0')}m';
  }

  String _formatLate(int totalMin) {
    if (totalMin < 60) return '$totalMin min';
    final h = totalMin ~/ 60;
    final m = totalMin % 60;
    return '${h}h${m.toString().padLeft(2, '0')}';
  }

  List<_EmployeeHrSummary> _computeSummaries() {
    return widget.employees.map((emp) {
      final empId = emp['id'].toString();
      final schedId = emp['schedule_id']?.toString();
      final sched = widget.schedules.firstWhere(
        (s) => s['id']?.toString() == schedId,
        orElse: () => widget.schedules.isNotEmpty ? widget.schedules.first : <String, dynamic>{},
      );
      final schedCategory = sched['category']?.toString() ?? 'Continu';
      final defaultStartMin = _parseMin(sched['morning_start']?.toString()) ?? 8 * 60;
      final tolerance = (sched['tolerance_minutes'] as num?)?.toInt() ?? 15;
      final lStart = _parseMin(sched['lunch_start']?.toString());
      final lEnd = _parseMin(sched['lunch_end']?.toString());
      final defaultBreakMin = (lStart != null && lEnd != null && lEnd > lStart) ? (lEnd - lStart) : 0;

      final rawOv = sched['id'] != null ? widget.scheduleOverridesMap[sched['id'].toString()] : null;
      final ovMap = rawOv is Map ? rawOv : const {};

      final empLogs = _logs.where((l) => l['employee_id']?.toString() == empId).toList();
      final Map<String, List<Map<String, dynamic>>> byDay = {};
      for (final log in empLogs) {
        final dt = DateTime.tryParse(log['recorded_at_utc']?.toString() ?? '')?.toLocal();
        if (dt == null) continue;
        final key = DateFormat('yyyy-MM-dd').format(dt);
        byDay.putIfAbsent(key, () => []).add(log);
      }

      final dayKeys = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
      final days = <_DaySummary>[];
      int totalWorked = 0;
      int totalLate = 0;
      int lateDays = 0;

      for (final dk in dayKeys) {
        final list = byDay[dk]!
          ..sort((a, b) => DateTime.parse(a['recorded_at_utc'].toString()).compareTo(DateTime.parse(b['recorded_at_utc'].toString())));
        final firstDt = DateTime.parse(list.first['recorded_at_utc'].toString()).toLocal();
        final firstMin = firstDt.hour * 60 + firstDt.minute;
        final firstTime = DateFormat('HH:mm').format(firstDt);

        final ovRaw = ovMap[firstDt.weekday.toString()] ?? ovMap[firstDt.weekday];
        int expectedStart = defaultStartMin;
        int breakMin = defaultBreakMin;
        if (ovRaw is Map) {
          expectedStart = _parseMin(ovRaw['morning_start']?.toString()) ?? defaultStartMin;
          if (ovRaw['has_break'] == true) {
            final os = _parseMin(ovRaw['lunch_start']?.toString());
            final oe = _parseMin(ovRaw['lunch_end']?.toString());
            if (os != null && oe != null && oe > os) breakMin = oe - os;
          } else {
            breakMin = 0;
          }
        }

        String? lastTime;
        int worked = 0;
        if (list.length > 1) {
          final lastDt = DateTime.parse(list.last['recorded_at_utc'].toString()).toLocal();
          lastTime = DateFormat('HH:mm').format(lastDt);
          final lastMin = lastDt.hour * 60 + lastDt.minute;
          if (lastMin > firstMin) {
            final rawDur = lastMin - firstMin;
            worked = (rawDur > 240 && breakMin > 0) ? (rawDur - breakMin).clamp(0, 1440) : rawDur;
          }
        }

        int lateMin = 0;
        if (schedCategory != 'Départ seul') {
          final diff = firstMin - expectedStart;
          final explicitLate = list.any((l) => l['status'] == 'LATE');
          if (diff > tolerance) {
            lateMin = diff;
          } else if (explicitLate) {
            lateMin = diff > 0 ? diff : 15;
          }
        }

        if (lateMin > 0) {
          lateDays++;
          totalLate += lateMin;
        }
        totalWorked += worked;

        days.add(_DaySummary(
          dateKey: dk,
          dateLabel: DateFormat('EEE d MMM', 'fr_FR').format(firstDt),
          firstTime: firstTime,
          lastTime: lastTime,
          workedMinutes: worked,
          lateMinutes: lateMin,
          siteName: (list.first['pointage_establishments'] as Map?)?['name']?.toString() ?? 'Site',
          hasAlert: list.any((l) => l['status'] == 'FLAGGED'),
        ));
      }

      final present = days.length;
      final punctuality = present == 0 ? 100 : (((present - lateDays) / present) * 100).round().clamp(0, 100);
      return _EmployeeHrSummary(
        employee: emp,
        presentDays: present,
        lateDays: lateDays,
        totalLateMinutes: totalLate,
        totalWorkedMinutes: totalWorked,
        punctualityRate: punctuality,
        days: days,
      );
    }).toList();
  }

  Future<void> _exportExcel(List<_EmployeeHrSummary> summaries) async {
    final wb = xls.Excel.createExcel();
    final sheet = wb['Synthese_RH'];
    wb.setDefaultSheet('Synthese_RH');
    sheet.appendRow([
      xls.TextCellValue('Collaborateur'),
      xls.TextCellValue('Matricule'),
      xls.TextCellValue('Jours Présents'),
      xls.TextCellValue('Heures Travaillées'),
      xls.TextCellValue('Jours Retard'),
      xls.TextCellValue('Cumul Retard (min)'),
      xls.TextCellValue('Ponctualité (%)'),
    ]);
    for (final s in summaries) {
      sheet.appendRow([
        xls.TextCellValue(s.employee['full_name']?.toString() ?? ''),
        xls.TextCellValue(s.employee['employee_matricule']?.toString() ?? ''),
        xls.IntCellValue(s.presentDays),
        xls.TextCellValue(_formatHours(s.totalWorkedMinutes)),
        xls.IntCellValue(s.lateDays),
        xls.IntCellValue(s.totalLateMinutes),
        xls.IntCellValue(s.punctualityRate),
      ]);
    }
    final bytes = wb.encode();
    if (bytes == null) return;
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/Releve_RH_${widget.session.orgCode}.xlsx';
    final f = File(path);
    await f.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(path)], text: 'Relevé & Synthèse RH Watillo (${widget.session.orgName})'),
    );
  }

  Future<void> _exportPdf(List<_EmployeeHrSummary> summaries) async {
    final doc = pw.Document();
    final periodLabel =
        'Du ${DateFormat('dd/MM/yyyy').format(_startDate)} au ${DateFormat('dd/MM/yyyy').format(_endDate)}';
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (ctx) => [
          pw.Text('WATILLO GÉRANT — RELEVÉ & SYNTHÈSE RH', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#1D4ED8'))),
          pw.SizedBox(height: 4),
          pw.Text('${widget.session.orgName} • $periodLabel', style: const pw.TextStyle(fontSize: 11)),
          pw.SizedBox(height: 16),
          pw.TableHelper.fromTextArray(
            headers: ['Collaborateur', 'Matricule', 'Présents', 'Heures', 'Retards', 'Ponctualité'],
            data: summaries
                .map((s) => [
                      s.employee['full_name']?.toString() ?? '',
                      s.employee['employee_matricule']?.toString() ?? 'N/A',
                      '${s.presentDays} j',
                      _formatHours(s.totalWorkedMinutes),
                      '${s.lateDays} j (${s.totalLateMinutes}m)',
                      '${s.punctualityRate}%',
                    ])
                .toList(),
          ),
        ],
      ),
    );
    await Printing.sharePdf(
      bytes: await doc.save(),
      filename: 'Synthese_RH_${widget.session.orgCode}.pdf',
    );
  }

  @override
  Widget build(BuildContext context) {
    final summaries = _computeSummaries();
    final selectedSummary = _selectedEmpId == null
        ? null
        : summaries.cast<_EmployeeHrSummary?>().firstWhere(
              (s) => s?.employee['id']?.toString() == _selectedEmpId,
              orElse: () => null,
            );

    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      maxChildSize: 0.95,
      minChildSize: 0.55,
      expand: false,
      builder: (ctx, scrollCtrl) => Column(
        children: [
          const SizedBox(height: 8),
          Container(width: 40, height: 4, decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(4))),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 10, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (selectedSummary != null)
                  TextButton.icon(
                    onPressed: () => setState(() {
                      _selectedEmpId = null;
                      _detailFilter = 'ALL';
                    }),
                    icon: const Icon(Icons.chevron_left_rounded, color: Color(0xFF1D4ED8)),
                    label: const Text('Retour Synthèse', style: TextStyle(color: Color(0xFF1D4ED8), fontWeight: FontWeight.w800)),
                  )
                else
                  const Row(
                    children: [
                      Icon(Icons.table_chart_rounded, color: Color(0xFF059669), size: 18),
                      SizedBox(width: 8),
                      Text('Relevés & Synthèse RH', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                    ],
                  ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: Color(0xFF1D4ED8)),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: selectedSummary == null
                ? _buildGlobalView(scrollCtrl, summaries)
                : _buildDetailView(scrollCtrl, selectedSummary),
          ),
        ],
      ),
    );
  }

  Widget _buildGlobalView(ScrollController scrollCtrl, List<_EmployeeHrSummary> summaries) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Column(
            children: [
              Row(
                children: [
                  _presetBtn('7d', '7 jours'),
                  const SizedBox(width: 6),
                  _presetBtn('30d', '1 mois'),
                  const SizedBox(width: 6),
                  _presetBtn('custom', 'Personnalisé'),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE2E8F0))),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Du ${DateFormat('dd/MM/yyyy').format(_startDate)}', style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, fontWeight: FontWeight.w700)),
                    const Text('→', style: TextStyle(color: Color(0xFF94A3B8))),
                    Text('Au ${DateFormat('dd/MM/yyyy').format(_endDate)}', style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: Color(0xFF1D4ED8)))
              : ListView.builder(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  itemCount: summaries.length,
                  itemBuilder: (_, idx) {
                    final s = summaries[idx];
                    return InkWell(
                      onTap: () => setState(() => _selectedEmpId = s.employee['id'].toString()),
                      borderRadius: BorderRadius.circular(18),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFE2E8F0))),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(s.employee['full_name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
                                  Text(
                                    '${s.employee['employee_matricule'] ?? 'N/A'} • ${s.presentDays} j. présent${s.presentDays > 1 ? 's' : ''}',
                                    style: const TextStyle(color: Color(0xFF64748B), fontSize: 10.5),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(_formatHours(s.totalWorkedMinutes), style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w900, color: Color(0xFF047857), fontSize: 12)),
                                Text(
                                  s.lateDays > 0 ? '${s.lateDays} j. retard (${_formatLate(s.totalLateMinutes)})' : '✓ 0 retard',
                                  style: TextStyle(color: s.lateDays > 0 ? const Color(0xFFB45309) : const Color(0xFF059669), fontSize: 10, fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8), size: 18),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
          child: Row(
            children: [
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  onPressed: () => _exportExcel(summaries),
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: const Text('Exporter Excel (.xlsx)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _exportPdf(summaries),
                  icon: const Icon(Icons.print_rounded, size: 16),
                  label: const Text('PDF', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F172A), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDetailView(ScrollController scrollCtrl, _EmployeeHrSummary s) {
    final days = _detailFilter == 'ALL' ? s.days : s.days.where((d) => d.lateMinutes > 0).toList();
    return ListView(
      controller: scrollCtrl,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.employee['full_name']?.toString() ?? '', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                  Text('${s.employee['employee_matricule'] ?? 'N/A'} • ${DateFormat('dd/MM').format(_startDate)} au ${DateFormat('dd/MM').format(_endDate)}', style: const TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(14)),
              child: Text('${s.punctualityRate}% Ponctuel', style: const TextStyle(color: Color(0xFF047857), fontWeight: FontWeight.w900, fontSize: 10.5)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _kpiCard('Heures Travaillées', _formatHours(s.totalWorkedMinutes), const Color(0xFFECFDF5), const Color(0xFF047857)),
            const SizedBox(width: 8),
            _kpiCard('Jours Présents', '${s.presentDays} j', const Color(0xFFEFF6FF), const Color(0xFF1D4ED8)),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _kpiCard('Jours de Retard', '${s.lateDays} j', const Color(0xFFFFFBEB), const Color(0xFFB45309)),
            const SizedBox(width: 8),
            _kpiCard('Cumul Retards', _formatLate(s.totalLateMinutes), const Color(0xFFFFF1F2), const Color(0xFFBE123C)),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Détail par Jour', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
            Row(
              children: [
                ChoiceChip(
                  label: Text('Tous (${s.days.length})', style: const TextStyle(fontSize: 10.5)),
                  selected: _detailFilter == 'ALL',
                  onSelected: (_) => setState(() => _detailFilter = 'ALL'),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: Text('Retards (${s.lateDays})', style: const TextStyle(fontSize: 10.5)),
                  selected: _detailFilter == 'LATE',
                  onSelected: (_) => setState(() => _detailFilter = 'LATE'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (days.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: Text('Aucun enregistrement sur ce filtre.', style: TextStyle(color: Color(0xFF64748B), fontSize: 12))),
          )
        else
          ...days.map((d) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: d.lateMinutes > 0 ? const Color(0xFFFFFBEB) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: d.lateMinutes > 0 ? const Color(0xFFFDE68A) : const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(d.dateLabel, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                        Text(
                          d.lateMinutes > 0 ? '⏰ Retard +${_formatLate(d.lateMinutes)}' : '✓ À l\'heure',
                          style: TextStyle(
                            color: d.lateMinutes > 0 ? const Color(0xFFB45309) : const Color(0xFF047857),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Entrée ${d.firstTime}${d.lastTime != null ? ' → Sortie ${d.lastTime}' : ''} • ${_formatHours(d.workedMinutes)} • ${d.siteName}',
                      style: const TextStyle(color: Color(0xFF475569), fontSize: 11),
                    ),
                  ],
                ),
              )),
      ],
    );
  }

  Widget _kpiCard(String label, String val, Color bg, Color fg) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label.toUpperCase(), style: TextStyle(color: fg, fontSize: 9, fontWeight: FontWeight.w900)),
              const SizedBox(height: 3),
              Text(val, style: const TextStyle(color: Color(0xFF0F172A), fontFamily: 'monospace', fontWeight: FontWeight.w900, fontSize: 14)),
            ],
          ),
        ),
      );

  Widget _presetBtn(String id, String label) {
    final active = _preset == id;
    return Expanded(
      child: GestureDetector(
        onTap: () async {
          final now = DateTime.now();
          if (id == 'custom') {
            final range = await showDateRangePicker(
              context: context,
              firstDate: DateTime(2024),
              lastDate: now.add(const Duration(days: 1)),
              initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
            );
            if (range != null) {
              setState(() {
                _preset = 'custom';
                _startDate = range.start;
                _endDate = range.end;
              });
              await _fetchLogs();
            }
          } else {
            setState(() {
              _preset = id;
              _endDate = now;
              _startDate = now.subtract(Duration(days: id == '7d' ? 6 : 29));
            });
            await _fetchLogs();
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF1D4ED8) : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(color: active ? Colors.white : const Color(0xFF475569), fontSize: 11, fontWeight: FontWeight.w800),
            ),
          ),
        ),
      ),
    );
  }
}
