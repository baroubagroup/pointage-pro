import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/employee_session.dart';
import '../models/punch_model.dart';
import '../services/offline_sync_service.dart';
import 'watillo_svg_icons.dart';

class StatsTab extends StatefulWidget {
  final EmployeeSession session;

  const StatsTab({super.key, required this.session});

  @override
  State<StatsTab> createState() => _StatsTabState();
}

class _StatsTabState extends State<StatsTab> with SingleTickerProviderStateMixin {
  final OfflineSyncService _syncService = OfflineSyncService();
  bool _isLoading = true;
  bool _isSyncing = false;

  String _periodKey = 'day'; // 'day' | 'week' | 'month' | 'year'
  DateTime _anchorDate = DateTime.now();
  String _punchFilter = 'ALL'; // 'ALL' | 'CHECK_IN' | 'BREAK' | 'CHECK_OUT'

  Map<String, dynamic> _summary = const {};
  List<PunchModel> _periodLogs = [];
  List<Map<String, dynamic>> _justifications = [];

  late AnimationController _animController;
  late Animation<double> _gaugeAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _gaugeAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
    );
    _loadStats();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  Future<void> _loadStats({bool forceSync = false}) async {
    setState(() {
      _isLoading = true;
      if (forceSync) _isSyncing = true;
    });
    try {
      if (forceSync) {
        await _syncService.syncPendingPunches().catchError((_) {});
      }
      final results = await Future.wait([
        _syncService.getPeriodActivitySummary(
          widget.session,
          period: _periodKey,
          anchorDate: _anchorDate,
        ),
        _syncService.getEmployeeJustifications(widget.session.id),
      ]);
      final summary = results[0] as Map<String, dynamic>;
      final justifs = results[1] as List<Map<String, dynamic>>;
      final logs = (summary['logs'] is List)
          ? List<PunchModel>.from(summary['logs'] as List)
          : <PunchModel>[];
      if (mounted) {
        setState(() {
          _summary = summary;
          _periodLogs = logs;
          _justifications = justifs;
          _isLoading = false;
          _isSyncing = false;
        });
        _animController.forward(from: 0.0);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isSyncing = false;
        });
      }
    }
  }

  void _stepAnchor(int delta) {
    final now = DateTime.now();
    late DateTime next;
    switch (_periodKey) {
      case 'day':
        next = _anchorDate.add(Duration(days: delta));
        break;
      case 'week':
        next = _anchorDate.add(Duration(days: 7 * delta));
        break;
      case 'month':
        next = DateTime(_anchorDate.year, _anchorDate.month + delta, 1);
        break;
      case 'year':
      default:
        next = DateTime(_anchorDate.year + delta, 1, 1);
        break;
    }
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);
    if (next.isAfter(todayEnd)) {
      next = now;
    }
    setState(() => _anchorDate = next);
    _loadStats();
  }

  bool _canStepForward() {
    final now = DateTime.now();
    switch (_periodKey) {
      case 'day':
        return _anchorDate.year != now.year || _anchorDate.month != now.month || _anchorDate.day != now.day;
      case 'week':
        final curMon = now.subtract(Duration(days: now.weekday - 1));
        final ancMon = _anchorDate.subtract(Duration(days: _anchorDate.weekday - 1));
        return ancMon.isBefore(DateTime(curMon.year, curMon.month, curMon.day));
      case 'month':
        return _anchorDate.year < now.year || (_anchorDate.year == now.year && _anchorDate.month < now.month);
      case 'year':
      default:
        return _anchorDate.year < now.year;
    }
  }

  String _formatPeriodHeader() {
    switch (_periodKey) {
      case 'day':
        final now = DateTime.now();
        final isToday = _anchorDate.year == now.year && _anchorDate.month == now.month && _anchorDate.day == now.day;
        final formatted = DateFormat('EEE d MMM yyyy', 'fr_FR').format(_anchorDate);
        return isToday ? "Aujourd'hui • $formatted" : formatted;
      case 'week':
        final mon = _anchorDate.subtract(Duration(days: _anchorDate.weekday - 1));
        final sun = mon.add(const Duration(days: 6));
        return "${DateFormat('d MMM', 'fr_FR').format(mon)} → ${DateFormat('d MMM yyyy', 'fr_FR').format(sun)}";
      case 'month':
        final raw = DateFormat('MMMM yyyy', 'fr_FR').format(_anchorDate);
        return raw[0].toUpperCase() + raw.substring(1);
      case 'year':
      default:
        return "Année ${_anchorDate.year}";
    }
  }

  List<PunchModel> get _filteredLogs {
    switch (_punchFilter) {
      case 'CHECK_IN':
        return _periodLogs.where((p) => p.type == PunchType.checkIn).toList();
      case 'BREAK':
        return _periodLogs.where((p) => p.type == PunchType.breakStart || p.type == PunchType.breakEnd).toList();
      case 'CHECK_OUT':
        return _periodLogs.where((p) => p.type == PunchType.checkOut).toList();
      case 'ALL':
      default:
        return _periodLogs;
    }
  }

  @override
  Widget build(BuildContext context) {
    final int workedMinutes = (_summary['workedMinutes'] as num?)?.toInt() ?? 0;
    final int expectedMinutes = (_summary['expectedMinutes'] as num?)?.toInt() ?? 0;
    final String workedFormatted = _summary['workedFormatted']?.toString() ?? '0h 00m';
    final String expectedFormatted = expectedMinutes > 0
        ? (_summary['expectedFormatted']?.toString() ?? '0h 00m')
        : 'Repos / libre';
    final int totalPunches = (_summary['totalPunches'] as num?)?.toInt() ?? 0;
    final int lateMinutes = (_summary['lateMinutes'] as num?)?.toInt() ?? 0;
    final int lateCount = (_summary['lateCount'] as num?)?.toInt() ?? 0;
    final int checkInDays = (_summary['checkInDays'] as num?)?.toInt() ?? 0;
    final int expectedWorkDays = (_summary['expectedWorkDays'] as num?)?.toInt() ?? 0;
    final bool hasPunctualityData = _summary['hasPunctualityData'] == true;
    final double? punctualityRate = (_summary['punctualityRate'] as num?)?.toDouble();
    final int pendingSyncCount = (_summary['pendingSyncCount'] as num?)?.toInt() ?? 0;

    final double gaugeRatio = expectedMinutes > 0
        ? (workedMinutes / expectedMinutes).clamp(0.0, 1.0)
        : (workedMinutes > 0 ? 1.0 : 0.0);

    final dayCheckIns = _periodLogs.where((p) => p.type == PunchType.checkIn).toList();
    final dayCheckOuts = _periodLogs.where((p) => p.type == PunchType.checkOut).toList();
    final String firstIn = _periodKey == 'day' && dayCheckIns.isNotEmpty
        ? DateFormat('HH:mm').format(dayCheckIns.last.recordedAtUtc.toLocal())
        : '--:--';
    final String lastOut = _periodKey == 'day' && dayCheckOuts.isNotEmpty
        ? DateFormat('HH:mm').format(dayCheckOuts.first.recordedAtUtc.toLocal())
        : '--:--';

    final visibleLogs = _filteredLogs;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FD),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // En-tête Royal Blue Cobalt
            Container(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF1D4ED8), Color(0xFF2563EB)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(30),
                  bottomRight: Radius.circular(30),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                        ),
                        child: const Center(
                          child: WatilloSvg('activity', color: Colors.white, size: 20),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            const Text(
                              "Activité & Présence",
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 17.5,
                                letterSpacing: -0.3,
                              ),
                            ),
                            Text(
                              widget.session.orgName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.8),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      InkWell(
                        onTap: _isSyncing ? null : () => _loadStats(forceSync: true),
                        borderRadius: BorderRadius.circular(13),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                          ),
                          child: Center(
                            child: _isSyncing
                                ? const SizedBox(
                                    width: 17,
                                    height: 17,
                                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                  )
                                : const WatilloSvg('refresh', color: Colors.white, size: 18),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Onglets Jour / Semaine / Mois / Année
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        _buildPeriodTab('day', 'Jour'),
                        _buildPeriodTab('week', 'Semaine'),
                        _buildPeriodTab('month', 'Mois'),
                        _buildPeriodTab('year', 'Année'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Navigateur date fonctionnel < [Date] >
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          onPressed: () => _stepAnchor(-1),
                          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                          padding: EdgeInsets.zero,
                          icon: const WatilloSvg('chevron_left', size: 18, color: Colors.white),
                          tooltip: 'Période précédente',
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              setState(() => _anchorDate = DateTime.now());
                              _loadStats();
                            },
                            child: Center(
                              child: Text(
                                _formatPeriodHeader(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: _canStepForward() ? () => _stepAnchor(1) : null,
                          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                          padding: EdgeInsets.zero,
                          icon: WatilloSvg(
                            'chevron_right',
                            size: 18,
                            color: _canStepForward() ? Colors.white : Colors.white.withValues(alpha: 0.3),
                          ),
                          tooltip: 'Période suivante',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator(color: Color(0xFF2563EB)))
                  : RefreshIndicator(
                      onRefresh: () => _loadStats(forceSync: true),
                      color: const Color(0xFF2563EB),
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 120),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Carte jauge circulaire 100% réelle (0 valeur fictive)
                            Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(24),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF1E3A8A).withValues(alpha: 0.06),
                                    blurRadius: 18,
                                    offset: const Offset(0, 5),
                                  ),
                                ],
                              ),
                              child: Column(
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        _periodKey == 'day'
                                            ? "Temps de travail du jour"
                                            : _periodKey == 'week'
                                                ? "Cumul hebdomadaire"
                                                : _periodKey == 'month'
                                                    ? "Cumul mensuel"
                                                    : "Cumul annuel",
                                        style: const TextStyle(
                                          color: Color(0xFF0F172A),
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14.5,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                                        decoration: BoxDecoration(
                                          color: workedMinutes > 0
                                              ? const Color(0xFF10B981).withValues(alpha: 0.12)
                                              : const Color(0xFFF1F5F9),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          workedMinutes > 0 ? "Données Certifiées" : "En attente pointage",
                                          style: TextStyle(
                                            color: workedMinutes > 0 ? const Color(0xFF047857) : const Color(0xFF64748B),
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 18),
                                  SizedBox(
                                    width: 162,
                                    height: 162,
                                    child: AnimatedBuilder(
                                      animation: _gaugeAnimation,
                                      builder: (context, _) {
                                        return CustomPaint(
                                          painter: _CircularScorePainter(
                                            percentage: gaugeRatio * _gaugeAnimation.value,
                                            trackColor: const Color(0xFFEFF6FF),
                                            progressGradient: const LinearGradient(
                                              colors: [Color(0xFF2563EB), Color(0xFF10B981)],
                                            ),
                                          ),
                                          child: Center(
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  workedFormatted,
                                                  style: const TextStyle(
                                                    color: Color(0xFF0F172A),
                                                    fontSize: 25,
                                                    fontWeight: FontWeight.w900,
                                                    letterSpacing: -0.8,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  expectedMinutes > 0 ? "sur $expectedFormatted prévus" : expectedFormatted,
                                                  style: const TextStyle(
                                                    color: Color(0xFF64748B),
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  if (_periodKey == 'day')
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                                      children: [
                                        _buildTimeSummaryCol("Arrivée", firstIn, const Color(0xFF10B981)),
                                        Container(width: 1, height: 24, color: const Color(0xFFE2E8F0)),
                                        _buildTimeSummaryCol("Départ", lastOut, const Color(0xFF2563EB)),
                                        Container(width: 1, height: 24, color: const Color(0xFFE2E8F0)),
                                        _buildTimeSummaryCol("Objectif", expectedFormatted, const Color(0xFF64748B)),
                                      ],
                                    )
                                  else
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                                      children: [
                                        _buildTimeSummaryCol("Jours pointés", "$checkInDays j", const Color(0xFF10B981)),
                                        Container(width: 1, height: 24, color: const Color(0xFFE2E8F0)),
                                        _buildTimeSummaryCol("Jours ouvrés", "$expectedWorkDays j", const Color(0xFF2563EB)),
                                        Container(width: 1, height: 24, color: const Color(0xFFE2E8F0)),
                                        _buildTimeSummaryCol("Volume prévu", expectedFormatted, const Color(0xFF64748B)),
                                      ],
                                    ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 16),

                            // Grille Bento 2x2 métriques réelles avec icônes SVG
                            GridView.count(
                              crossAxisCount: 2,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 12,
                              childAspectRatio: 1.5,
                              children: [
                                _buildMiniBentoCard(
                                  svgName: 'clock',
                                  iconColor: const Color(0xFF10B981),
                                  iconBg: const Color(0xFFECFDF5),
                                  title: "Ponctualité",
                                  value: hasPunctualityData && punctualityRate != null
                                      ? "${punctualityRate.toInt()}%"
                                      : "—",
                                  statusBadge: !hasPunctualityData
                                      ? "Aucune donnée"
                                      : (punctualityRate! >= 90 ? "Excellent" : "À suivre"),
                                  badgeColor: !hasPunctualityData
                                      ? const Color(0xFF64748B)
                                      : (punctualityRate! >= 90 ? const Color(0xFF10B981) : const Color(0xFFF59E0B)),
                                ),
                                _buildMiniBentoCard(
                                  svgName: 'fingerprint',
                                  iconColor: const Color(0xFF2563EB),
                                  iconBg: const Color(0xFFEFF6FF),
                                  title: "Pointages",
                                  value: "$totalPunches",
                                  statusBadge: "$checkInDays / $expectedWorkDays j",
                                  badgeColor: const Color(0xFF2563EB),
                                ),
                                _buildMiniBentoCard(
                                  svgName: 'timer',
                                  iconColor: lateMinutes > 0 ? const Color(0xFFE11D48) : const Color(0xFFF59E0B),
                                  iconBg: lateMinutes > 0 ? const Color(0xFFFFF1F2) : const Color(0xFFFFFBEB),
                                  title: "Cumul Retards",
                                  value: "$lateMinutes min",
                                  statusBadge: lateCount == 0 ? "0 retard" : "$lateCount fois",
                                  badgeColor: lateCount == 0 ? const Color(0xFF10B981) : const Color(0xFFE11D48),
                                ),
                                _buildMiniBentoCard(
                                  svgName: pendingSyncCount == 0 ? 'check' : 'refresh',
                                  iconColor: const Color(0xFF8B5CF6),
                                  iconBg: const Color(0xFFF3E8FF),
                                  title: "Synchronisation",
                                  value: pendingSyncCount == 0 ? "À jour" : "$pendingSyncCount en attente",
                                  statusBadge: pendingSyncCount == 0 ? "Cloud synced" : "Hors-ligne",
                                  badgeColor: pendingSyncCount == 0 ? const Color(0xFF10B981) : const Color(0xFFD97706),
                                ),
                              ],
                            ),

                            const SizedBox(height: 22),

                            // En-tête Journal & Filtres
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  "Journal de Pointage",
                                  style: TextStyle(
                                    color: Color(0xFF0F172A),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: Text(
                                    "${visibleLogs.length} / ${_periodLogs.length}",
                                    style: const TextStyle(
                                      color: Color(0xFF1D4ED8),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  _buildLogFilterChip('ALL', 'Tous'),
                                  _buildLogFilterChip('CHECK_IN', 'Arrivées'),
                                  _buildLogFilterChip('BREAK', 'Pauses'),
                                  _buildLogFilterChip('CHECK_OUT', 'Départs'),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),

                            if (visibleLogs.isEmpty)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(24),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                ),
                                child: const Column(
                                  children: [
                                    WatilloSvg('clock', color: Color(0xFF94A3B8), size: 34),
                                    SizedBox(height: 10),
                                    Text(
                                      "Aucun pointage sur cette période",
                                      style: TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.bold, fontSize: 14),
                                    ),
                                    SizedBox(height: 4),
                                    Text(
                                      "Vos pointages certifiés par GPS et Wi-Fi apparaîtront ici.",
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                                    ),
                                  ],
                                ),
                              )
                            else
                              ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: visibleLogs.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 10),
                                itemBuilder: (context, index) => _buildBentoPunchTile(visibleLogs[index]),
                              ),

                            const SizedBox(height: 22),

                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  "Mes Demandes & Justifications",
                                  style: TextStyle(
                                    color: Color(0xFF0F172A),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    "${_justifications.length}",
                                    style: const TextStyle(
                                      color: Color(0xFF1D4ED8),
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (_justifications.isEmpty)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: const Text(
                                  "Aucune justification soumise récemment.",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                                ),
                              )
                            else
                              ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: _justifications.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 8),
                                itemBuilder: (context, idx) {
                                  final item = _justifications[idx];
                                  final status = item['status']?.toString() ?? 'PENDING';
                                  final reason = item['reason_text']?.toString() ??
                                      item['reason_category']?.toString() ??
                                      'Justificatif';
                                  final isApproved = status == 'APPROVED';
                                  final isRejected = status == 'REJECTED';
                                  final badgeColor = isApproved
                                      ? const Color(0xFF10B981)
                                      : (isRejected ? const Color(0xFFEF4444) : const Color(0xFFF59E0B));
                                  final badgeText = isApproved
                                      ? "Approuvé"
                                      : (isRejected ? "Refusé" : "En attente");
                                  return Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(color: const Color(0xFFE2E8F0)),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            reason,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Color(0xFF0F172A),
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: badgeColor.withValues(alpha: 0.12),
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            badgeText,
                                            style: TextStyle(
                                              color: badgeColor,
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogFilterChip(String key, String label) {
    final active = _punchFilter == key;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
        selected: active,
        selectedColor: const Color(0xFF1D4ED8),
        backgroundColor: Colors.white,
        labelStyle: TextStyle(color: active ? Colors.white : const Color(0xFF475569)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
          side: BorderSide(color: active ? const Color(0xFF1D4ED8) : const Color(0xFFCBD5E1)),
        ),
        onSelected: (_) => setState(() => _punchFilter = key),
      ),
    );
  }

  Widget _buildTimeSummaryCol(String label, String value, Color accent) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(color: Color(0xFF64748B), fontSize: 10.5, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(color: accent, fontSize: 13, fontWeight: FontWeight.w900),
        ),
      ],
    );
  }

  Widget _buildPeriodTab(String key, String label) {
    final bool isSelected = _periodKey == key;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _periodKey = key;
            _anchorDate = DateTime.now();
          });
          _loadStats();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: isSelected ? const Color(0xFF1D4ED8) : Colors.white.withValues(alpha: 0.82),
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMiniBentoCard({
    required String svgName,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String value,
    required String statusBadge,
    required Color badgeColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1E3A8A).withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Center(child: WatilloSvg(svgName, color: iconColor, size: 17)),
              ),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    statusBadge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: badgeColor,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF0F172A),
                  fontSize: 16.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                title,
                style: const TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBentoPunchTile(PunchModel punch) {
    Color accentColor;
    Color lightBg;
    String svgName;
    String actionTitle;

    switch (punch.type) {
      case PunchType.checkIn:
        accentColor = const Color(0xFF10B981);
        lightBg = const Color(0xFFECFDF5);
        svgName = 'login';
        actionTitle = "Prise de Poste (Arrivée)";
        break;
      case PunchType.breakStart:
        accentColor = const Color(0xFFF59E0B);
        lightBg = const Color(0xFFFFFBEB);
        svgName = 'coffee';
        actionTitle = "Départ en Pause Déjeuner";
        break;
      case PunchType.breakEnd:
        accentColor = const Color(0xFF2563EB);
        lightBg = const Color(0xFFEFF6FF);
        svgName = 'zap';
        actionTitle = "Reprise de Poste";
        break;
      case PunchType.checkOut:
        accentColor = const Color(0xFF64748B);
        lightBg = const Color(0xFFF1F5F9);
        svgName = 'logout';
        actionTitle = "Fin de Journée (Départ)";
        break;
    }

    final timeStr = DateFormat('HH:mm').format(punch.recordedAtUtc.toLocal());
    final dateStr = DateFormat('dd/MM/yyyy').format(punch.recordedAtUtc.toLocal());
    final isSynced = punch.syncStatus == SyncStatus.synced;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1E3A8A).withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: lightBg,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Center(child: WatilloSvg(svgName, color: accentColor, size: 19)),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  actionTitle,
                  style: const TextStyle(
                    color: Color(0xFF0F172A),
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const WatilloSvg('map_pin', color: Color(0xFF10B981), size: 10),
                          const SizedBox(width: 3),
                          Text(
                            "${punch.distanceToSiteMeters.toStringAsFixed(0)}m",
                            style: const TextStyle(
                              color: Color(0xFF475569),
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (punch.wifiBssid != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEEF2FF),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            WatilloSvg('wifi', color: Color(0xFF4F46E5), size: 10),
                            SizedBox(width: 3),
                            Text(
                              "Wi-Fi Box",
                              style: TextStyle(
                                color: Color(0xFF4F46E5),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: isSynced ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        isSynced ? "Synchronisé" : "En attente",
                        style: TextStyle(
                          color: isSynced ? const Color(0xFF047857) : const Color(0xFFB45309),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                timeStr,
                style: const TextStyle(
                  color: Color(0xFF0F172A),
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(height: 2),
              Text(
                dateStr,
                style: const TextStyle(
                  color: Color(0xFF94A3B8),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Peintre personnalisé pour l'anneau de progression circulaire
class _CircularScorePainter extends CustomPainter {
  final double percentage; // entre 0.0 et 1.0
  final Color trackColor;
  final Gradient progressGradient;

  _CircularScorePainter({
    required this.percentage,
    required this.trackColor,
    required this.progressGradient,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 18) / 2;
    const strokeWidth = 14.0;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    if (percentage > 0) {
      final rect = Rect.fromCircle(center: center, radius: radius);
      final progressPaint = Paint()
        ..shader = progressGradient.createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      const startAngle = -math.pi / 2;
      final sweepAngle = 2 * math.pi * percentage.clamp(0.0, 1.0);

      canvas.drawArc(rect, startAngle, sweepAngle, false, progressPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _CircularScorePainter oldDelegate) {
    return oldDelegate.percentage != percentage;
  }
}
