import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/employee_session.dart';
import '../services/offline_sync_service.dart';
import '../services/supabase_realtime_service.dart';
import 'watillo_svg_icons.dart';

class _GradeVisual {
  final String label;
  final String badgeLabel;
  final String editionTag;
  final String svgIcon;
  final List<Color> cardGradient;
  final List<Color> chipMetalGradient;
  final Color borderColor;
  final Color accentColor;
  final Color chipBg;
  final Color chipText;
  final String? nextGradeLabel;
  final int nextMinPct;

  const _GradeVisual({
    required this.label,
    required this.badgeLabel,
    required this.editionTag,
    required this.svgIcon,
    required this.cardGradient,
    required this.chipMetalGradient,
    required this.borderColor,
    required this.accentColor,
    required this.chipBg,
    required this.chipText,
    required this.nextGradeLabel,
    required this.nextMinPct,
  });

  static _GradeVisual of(String grade) {
    switch (grade) {
      case 'Irréprochable':
        return const _GradeVisual(
          label: 'Irréprochable',
          badgeLabel: 'Irréprochable',
          editionTag: 'BLACK EDITION VIP',
          svgIcon: 'crown',
          cardGradient: [Color(0xFF070A12), Color(0xFF151C2C), Color(0xFF282012)],
          chipMetalGradient: [Color(0xFFFDE68A), Color(0xFFF59E0B), Color(0xFFB45309)],
          borderColor: Color(0xFFF59E0B),
          accentColor: Color(0xFFFBBF24),
          chipBg: Color(0xFFFEF3C7),
          chipText: Color(0xFFB45309),
          nextGradeLabel: null,
          nextMinPct: 100,
        );
      case 'Exemplaire':
        return const _GradeVisual(
          label: 'Exemplaire',
          badgeLabel: 'Exemplaire',
          editionTag: 'PLATINUM SAPHIR',
          svgIcon: 'zap',
          cardGradient: [Color(0xFF0B132B), Color(0xFF1E3A8A), Color(0xFF0369A1)],
          chipMetalGradient: [Color(0xFFE0F2FE), Color(0xFF94A3B8), Color(0xFF38BDF8)],
          borderColor: Color(0xFF38BDF8),
          accentColor: Color(0xFF7DD3FC),
          chipBg: Color(0xFFE0F2FE),
          chipText: Color(0xFF0369A1),
          nextGradeLabel: 'Irréprochable',
          nextMinPct: 100,
        );
      case 'Régulier':
        return const _GradeVisual(
          label: 'Régulier',
          badgeLabel: 'Régulier',
          editionTag: 'CARTE ÉMERAUDE',
          svgIcon: 'check',
          cardGradient: [Color(0xFF064E3B), Color(0xFF047857), Color(0xFF059669)],
          chipMetalGradient: [Color(0xFFD1FAE5), Color(0xFF34D399), Color(0xFF059669)],
          borderColor: Color(0xFF34D399),
          accentColor: Color(0xFF6EE7B7),
          chipBg: Color(0xFFD1FAE5),
          chipText: Color(0xFF047857),
          nextGradeLabel: 'Exemplaire',
          nextMinPct: 90,
        );
      default:
        return const _GradeVisual(
          label: 'Hors cadence',
          badgeLabel: 'Hors cadence',
          editionTag: 'ALERTE CADENCE',
          svgIcon: 'alert',
          cardGradient: [Color(0xFF2B0912), Color(0xFF7F1D1D), Color(0xFF9F1239)],
          chipMetalGradient: [Color(0xFFFECDD3), Color(0xFFFB7185), Color(0xFFBE123C)],
          borderColor: Color(0xFFFB7185),
          accentColor: Color(0xFFFDA4AF),
          chipBg: Color(0xFFFFE4E6),
          chipText: Color(0xFFBE123C),
          nextGradeLabel: 'Régulier',
          nextMinPct: 75,
        );
    }
  }
}

class LeaderboardTab extends StatefulWidget {
  final EmployeeSession session;

  const LeaderboardTab({super.key, required this.session});

  @override
  State<LeaderboardTab> createState() => _LeaderboardTabState();
}

class _LeaderboardTabState extends State<LeaderboardTab> {
  final _sync = OfflineSyncService();

  String _period = 'month'; // 'week' | 'month' | 'year' | 'custom'
  DateTime _customStart = DateTime.now().subtract(const Duration(days: 7));
  DateTime _customEnd = DateTime.now();
  bool _loading = true;
  bool _enabled = true;
  Map<String, dynamic> _criteria = const {'track_arrival': true, 'track_breaks': false, 'track_departure': false};
  List<Map<String, dynamic>> _rankings = [];
  StreamSubscription<String>? _realtimeSub;

  @override
  void initState() {
    super.initState();
    _enabled = _sync.leaderboardEnabledNotifier.value;
    _sync.leaderboardEnabledNotifier.addListener(_onEnabledChanged);
    _realtimeSub = SupabaseRealtimeService().eventsStream.listen((table) {
      if (!mounted) return;
      if (table == 'pointage_logs' || table == 'pointage_organizations' || table == 'pointage_schedules') {
        _load(silent: true);
      }
    });
    _load();
  }

  void _onEnabledChanged() {
    if (!mounted) return;
    final val = _sync.leaderboardEnabledNotifier.value;
    if (val != _enabled) {
      setState(() => _enabled = val);
      if (val) _load(silent: true);
    }
  }

  @override
  void dispose() {
    _sync.leaderboardEnabledNotifier.removeListener(_onEnabledChanged);
    _realtimeSub?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    final res = await _sync.fetchLeaderboard(
      orgId: widget.session.orgId,
      period: _period,
      customStart: DateFormat('yyyy-MM-dd').format(_customStart),
      customEnd: DateFormat('yyyy-MM-dd').format(_customEnd),
    );
    if (!mounted) return;
    final raw = res['rankings'];
    final crit = res['criteria'];
    setState(() {
      _enabled = res['leaderboard_enabled'] != false;
      if (crit is Map) _criteria = Map<String, dynamic>.from(crit);
      _rankings = raw is List ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
      _loading = false;
    });
  }

  Future<void> _pickCustomRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(DateTime.now().year - 1),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: _customStart, end: _customEnd),
    );
    if (picked != null) {
      setState(() {
        _period = 'custom';
        _customStart = picked.start;
        _customEnd = picked.end;
      });
      await _load();
    }
  }

  String _periodLabel() {
    switch (_period) {
      case 'week':
        return 'Cette semaine (Lun → Auj.)';
      case 'year':
        return 'Année ${DateTime.now().year}';
      case 'custom':
        return '${DateFormat('dd/MM').format(_customStart)} → ${DateFormat('dd/MM/yyyy').format(_customEnd)}';
      case 'month':
      default:
        return 'Ce mois-ci';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_enabled && !_loading) {
      return _buildLockedState();
    }

    final myEntry = _rankings.cast<Map<String, dynamic>?>().firstWhere(
          (r) => r?['employee_id']?.toString() == widget.session.id,
          orElse: () => null,
        );

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FD),
      body: RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 48, 16, 118),
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          children: [
            _buildPassportCard(myEntry),
            const SizedBox(height: 12),
            _buildGradeLegend(),
            const SizedBox(height: 12),
            _buildPeriodSelector(),
            const SizedBox(height: 14),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator(color: Color(0xFF1D4ED8))),
              )
            else if (_rankings.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: const Text(
                  'Aucune donnée sur cette période.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                ),
              )
            else ...[
              _buildPodium(_rankings.take(3).toList()),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'CLASSEMENT COMPLET (${_rankings.length})',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  const Text(
                    'ÉVOLUTION • GRADE',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ..._rankings.map(_buildRosterTile),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLockedState() {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 90, 24, 120),
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          children: [
            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: const Color(0xFF334155), width: 1.5),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 28, offset: const Offset(0, 12)),
                ],
              ),
              child: Column(
                children: [
                  Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1D4ED8).withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFF60A5FA).withValues(alpha: 0.45), width: 2),
                    ),
                    child: const Center(child: WatilloSvg('lock', size: 46, color: Color(0xFFFBBF24))),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Classement verrouillé',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Le classement de ponctualité n\'a pas encore été activé par votre responsable.\n\nDès qu\'il ouvrira l\'accès, votre Carte de Ponctualité et celle de l\'équipe apparaîtront automatiquement ici.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13.5, height: 1.5, fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: () => _load(),
                    icon: const WatilloSvg('refresh', size: 17, color: Colors.white),
                    label: const Text('Vérifier maintenant', style: TextStyle(fontWeight: FontWeight.w800)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1D4ED8),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmvChip(_GradeVisual g) {
    return Container(
      width: 44,
      height: 32,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: g.chipMetalGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 1.1),
        boxShadow: [
          BoxShadow(color: g.accentColor.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: CustomPaint(
        painter: _EmvChipLinesPainter(),
      ),
    );
  }

  Future<void> _showBaremeDialog() async {
    final bool trackBreaks = _criteria['track_breaks'] == true;
    final bool trackDep = _criteria['track_departure'] == true;

    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const WatilloSvg('info', color: Color(0xFF1D4ED8), size: 22),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Comment fonctionne le Barème ?', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, color: Color(0xFF0F172A))),
                        Text('Notation claire sur 100 trophées max', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF64748B))),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B), size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _baremeRuleCard(
                iconName: 'target',
                iconColor: const Color(0xFF1D4ED8),
                title: 'Base de calcul (100 trophées max)',
                body: '• 85 pts liés à votre ponctualité aux créneaux suivis.\n• 15 pts liés à votre présence effective.\n• Malus illimité en cas de retards répétés ou d\'absences (peut descendre sous 0).',
                bg: const Color(0xFFF8FAFC),
                border: const Color(0xFFE2E8F0),
              ),
              const SizedBox(height: 8),
              _baremeRuleCard(
                iconName: 'timer',
                iconColor: const Color(0xFF059669),
                title: 'Les 3 zones le matin',
                body: '• Avant ou à l\'heure pile → 100 % des points du jour (+ départage aux ex-æquo selon l\'avance).\n• Dans la fenêtre de tolérance → 80 % des points (aucun retard RH, mais plafonne sous 90).\n• Après la tolérance → 0 pt le matin + retrait proportionnel aux minutes de retard.',
                bg: const Color(0xFFECFDF5),
                border: const Color(0xFFA7F3D0),
              ),
              if (trackBreaks || trackDep) ...[
                const SizedBox(height: 8),
                _baremeRuleCard(
                  iconName: 'sliders',
                  iconColor: const Color(0xFF1D4ED8),
                  title: 'Critères activés par la Direction',
                  body: [
                    if (trackBreaks) '• Pauses : respecter l\'heure de départ et de retour en pause protège votre score.',
                    if (trackDep) '• Départ soir : pointer à ou après l\'heure de fin ; un départ anticipé ou oubli le soir retire des points.',
                  ].join('\n'),
                  bg: const Color(0xFFEFF6FF),
                  border: const Color(0xFFBFDBFE),
                ),
              ],
              const SizedBox(height: 8),
              _baremeRuleCard(
                iconName: 'palm',
                iconColor: const Color(0xFF0284C7),
                title: 'Congés & Justificatifs',
                body: '• Les congés et permissions validés par le Gérant ne vous pénalisent jamais.\n• Un justificatif approuvé note le retard comme excusé tout en gardant la transparence des minutes.',
                bg: const Color(0xFFF0F9FF),
                border: const Color(0xFFBAE6FD),
              ),
              const SizedBox(height: 8),
              _baremeRuleCard(
                iconName: 'award',
                iconColor: const Color(0xFFB45309),
                title: 'Les 4 Cartes de Niveau',
                body: '• Irréprochable (100 % & 100) → Black Edition VIP\n• Exemplaire (≥ 90 % & ≥ 90) → Platinum Saphir\n• Régulier (≥ 75 % & ≥ 75) → Carte Émeraude\n• Hors cadence (< 75 % ou < 75) → Alerte Cadence',
                bg: const Color(0xFFFFFBEB),
                border: const Color(0xFFFDE68A),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1D4ED8),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('J\'ai compris', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _baremeRuleCard({
    required String iconName,
    required Color iconColor,
    required String title,
    required String body,
    required Color bg,
    required Color border,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              WatilloSvg(iconName, size: 15, color: iconColor),
              const SizedBox(width: 7),
              Expanded(
                child: Text(title, style: const TextStyle(fontSize: 12.2, fontWeight: FontWeight.w900, color: Color(0xFF0F172A))),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(body, style: const TextStyle(fontSize: 11.2, height: 1.42, color: Color(0xFF334155), fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _buildPassportCard(Map<String, dynamic>? myEntry) {
    final String myLeague = myEntry?['league']?.toString() ?? 'Régulier';
    final g = _GradeVisual.of(myLeague);
    final int myTrophies = (myEntry?['trophies'] as num?)?.toInt() ?? 0;
    final int myRank = (myEntry?['rank'] as num?)?.toInt() ?? 0;
    final int myDelta = (myEntry?['rank_delta'] as num?)?.toInt() ?? 0;
    final int myPunc = (myEntry?['punctuality_rate'] as num?)?.toInt() ?? 0;
    final int avgEarly = (myEntry?['avg_early_minutes'] as num?)?.toInt() ?? 0;
    final int leaveDays = (myEntry?['excused_leave_days'] as num?)?.toInt() ?? 0;
    final String matCode = (widget.session.employeeMatricule ?? '').trim().isNotEmpty
        ? widget.session.employeeMatricule!.trim()
        : 'WAT-MEMBER';

    final bool trackBreaks = _criteria['track_breaks'] == true;
    final bool trackDep = _criteria['track_departure'] == true;

    final String goalText = g.nextGradeLabel == null
        ? '100 / 100 • Niveau Black VIP atteint'
        : '${(g.nextMinPct - myPunc).clamp(1, 100)} % restant pour ${g.nextGradeLabel}';

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: g.cardGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: g.borderColor.withValues(alpha: 0.9), width: 1.8),
        boxShadow: [
          BoxShadow(color: g.cardGradient.first.withValues(alpha: 0.44), blurRadius: 24, offset: const Offset(0, 10)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22.5),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _VipCardTexturePainter(accentColor: g.accentColor),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // En-tête carte bancaire VIP (Puce EMV 3D + Contactless SVG + Édition + Score + Bouton Info SVG)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            _buildEmvChip(g),
                            const SizedBox(width: 8),
                            WatilloSvg('contactless', color: g.accentColor.withValues(alpha: 0.9), size: 19),
                            const SizedBox(width: 7),
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                                decoration: BoxDecoration(
                                  color: g.accentColor.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(color: g.accentColor.withValues(alpha: 0.55)),
                                ),
                                child: Text(
                                  g.editionTag,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: g.accentColor, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 0.8),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: g.accentColor.withValues(alpha: 0.65)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                WatilloSvg('trophy', color: g.accentColor, size: 14),
                                const SizedBox(width: 4),
                                Text(
                                  '$myTrophies / 100',
                                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w900),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Tooltip(
                            message: 'Comprendre le barème',
                            child: Material(
                              color: Colors.white.withValues(alpha: 0.14),
                              shape: CircleBorder(side: BorderSide(color: g.accentColor.withValues(alpha: 0.55))),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: _showBaremeDialog,
                                child: const SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: Center(child: WatilloSvg('info', color: Colors.white, size: 15)),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'CARTE DE PONCTUALITÉ',
                              style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 1.2),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.session.fullName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'WATILLO • $matCode • ${_periodLabel()}',
                              style: TextStyle(color: g.accentColor.withValues(alpha: 0.9), fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.4),
                            ),
                          ],
                        ),
                      ),
                      if (myRank > 0)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'Rang #$myRank',
                              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 4),
                            _buildDeltaPill(myDelta, darkBg: true),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // Critères actifs & infos contextuelles
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _criteriaBadge('Arrivée', true),
                      _criteriaBadge('Pauses', trackBreaks),
                      _criteriaBadge('Départ soir', trackDep),
                      if (avgEarly > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: g.accentColor.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: g.accentColor.withValues(alpha: 0.5)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              WatilloSvg('clock', size: 11, color: g.accentColor),
                              const SizedBox(width: 4),
                              Text(
                                '+${avgEarly}m avance moy.',
                                style: TextStyle(color: g.accentColor, fontSize: 10.5, fontWeight: FontWeight.w900),
                              ),
                            ],
                          ),
                        ),
                      if (leaveDays > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const WatilloSvg('palm', size: 11, color: Color(0xFFBAE6FD)),
                              const SizedBox(width: 4),
                              Text(
                                '$leaveDays j congé exclu(s)',
                                style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  if (myEntry != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  WatilloSvg(g.svgIcon, size: 14, color: g.accentColor),
                                  const SizedBox(width: 6),
                                  Text(g.badgeLabel, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900)),
                                ],
                              ),
                              Flexible(
                                child: Text(
                                  goalText,
                                  textAlign: TextAlign.right,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: g.accentColor, fontSize: 11, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 7),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: (myPunc.clamp(4, 100)) / 100.0,
                              minHeight: 7,
                              backgroundColor: Colors.white.withValues(alpha: 0.14),
                              valueColor: AlwaysStoppedAnimation<Color>(g.accentColor),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _criteriaBadge(String label, bool active) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: active ? Colors.white.withValues(alpha: 0.18) : Colors.black.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: active ? Colors.white.withValues(alpha: 0.45) : Colors.white.withValues(alpha: 0.12),
        ),
      ),
      child: Text(
        '${active ? "✓" : "–"} $label',
        style: TextStyle(
          color: active ? Colors.white : Colors.white.withValues(alpha: 0.55),
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _buildGradeLegend() {
    const items = [
      ('crown', '100% Irréprochable', Color(0xFFB45309), Color(0xFFFEF3C7)),
      ('zap', '90%+ Exemplaire', Color(0xFF0369A1), Color(0xFFE0F2FE)),
      ('check', '75%+ Régulier', Color(0xFF047857), Color(0xFFD1FAE5)),
      ('alert', '<75% Hors cadence', Color(0xFFBE123C), Color(0xFFFFE4E6)),
    ];
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      childAspectRatio: 4.5,
      children: items
          .map(
            (e) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: e.$4,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: e.$3.withValues(alpha: 0.25)),
              ),
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  WatilloSvg(e.$1, size: 13, color: e.$3),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      e.$2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: e.$3, fontSize: 11, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(),
    );
  }

  Widget _buildPeriodSelector() {
    const periods = [
      ('week', 'Cette semaine', null),
      ('month', 'Ce mois', null),
      ('year', 'Année', null),
      ('custom', 'Période', 'calendar'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: periods.map((p) {
          final active = _period == p.$1;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (p.$3 != null) ...[
                    WatilloSvg(p.$3!, size: 13, color: active ? Colors.white : const Color(0xFF334155)),
                    const SizedBox(width: 5),
                  ],
                  Text(p.$2),
                ],
              ),
              selected: active,
              onSelected: (_) {
                if (p.$1 == 'custom') {
                  _pickCustomRange();
                } else {
                  setState(() => _period = p.$1);
                  _load();
                }
              },
              selectedColor: const Color(0xFF1D4ED8),
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                color: active ? Colors.white : const Color(0xFF334155),
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: active ? const Color(0xFF1D4ED8) : const Color(0xFFCBD5E1)),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildDeltaPill(int delta, {bool darkBg = false}) {
    if (delta > 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: darkBg ? const Color(0xFF10B981).withValues(alpha: 0.25) : const Color(0xFFD1FAE5),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          '▲ +$delta',
          style: TextStyle(
            color: darkBg ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
            fontSize: 10,
            fontWeight: FontWeight.w900,
          ),
        ),
      );
    }
    if (delta < 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: darkBg ? const Color(0xFFEF4444).withValues(alpha: 0.28) : const Color(0xFFFFE4E6),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          '▼ $delta',
          style: TextStyle(
            color: darkBg ? const Color(0xFFFDA4AF) : const Color(0xFFBE123C),
            fontSize: 10,
            fontWeight: FontWeight.w900,
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: darkBg ? Colors.white.withValues(alpha: 0.14) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '=',
        style: TextStyle(
          color: darkBg ? Colors.white70 : const Color(0xFF64748B),
          fontSize: 10,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  Widget _buildPodium(List<Map<String, dynamic>> top3) {
    final slots = <(Map<String, dynamic>, double, List<Color>, Color, String)>[];
    if (top3.length >= 2) slots.add((top3[1], 74, const [Color(0xFFE2E8F0), Color(0xFF94A3B8)], const Color(0xFF64748B), 'award'));
    if (top3.isNotEmpty) slots.add((top3[0], 102, const [Color(0xFFFDE68A), Color(0xFFF59E0B)], const Color(0xFFD97706), 'crown'));
    if (top3.length >= 3) slots.add((top3[2], 58, const [Color(0xFFFDBA74), Color(0xFFEA580C)], const Color(0xFFC2410C), 'trophy'));

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(color: const Color(0xFF0F172A).withValues(alpha: 0.05), blurRadius: 16, offset: const Offset(0, 6)),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: slots.map((s) {
          final emp = s.$1;
          final name = (emp['full_name']?.toString() ?? '').split(' ').first;
          final rank = emp['rank'] ?? 1;
          final delta = (emp['rank_delta'] as num?)?.toInt() ?? 0;
          final trophies = emp['trophies'] ?? 0;
          final punc = emp['punctuality_rate'] ?? 0;
          final initials = (emp['full_name']?.toString() ?? 'C')
              .split(' ')
              .where((w) => w.isNotEmpty)
              .take(2)
              .map((w) => w[0].toUpperCase())
              .join();
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      WatilloSvg(s.$5, size: 15, color: s.$4),
                      const SizedBox(width: 4),
                      _buildDeltaPill(delta),
                    ],
                  ),
                  const SizedBox(height: 4),
                  CircleAvatar(
                    radius: rank == 1 ? 24 : 20,
                    backgroundColor: s.$4,
                    child: Text(initials, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
                  ),
                  const SizedBox(height: 5),
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('$trophies/100', style: TextStyle(color: s.$4, fontWeight: FontWeight.w800, fontSize: 11)),
                      const SizedBox(width: 3),
                      WatilloSvg('trophy', size: 11, color: s.$4),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Container(
                    height: s.$2,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: s.$3, begin: Alignment.topCenter, end: Alignment.bottomCenter),
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('#$rank', style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w900, fontSize: 15)),
                        Text('$punc%', style: const TextStyle(color: Color(0xFF1E293B), fontWeight: FontWeight.w800, fontSize: 10.5)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildRosterTile(Map<String, dynamic> emp) {
    final bool isMe = emp['employee_id']?.toString() == widget.session.id;
    final int rank = (emp['rank'] as num?)?.toInt() ?? 0;
    final int delta = (emp['rank_delta'] as num?)?.toInt() ?? 0;
    final String league = emp['league']?.toString() ?? 'Régulier';
    final g = _GradeVisual.of(league);
    final int trophies = (emp['trophies'] as num?)?.toInt() ?? 0;
    final int lateCount = (emp['late_count'] as num?)?.toInt() ?? 0;
    final int lateMins = (emp['late_minutes'] as num?)?.toInt() ?? 0;
    final double absHours = (emp['absence_hours'] as num?)?.toDouble() ?? 0.0;
    final int missingOut = (emp['missing_checkout_count'] as num?)?.toInt() ?? 0;
    final int earlyOut = (emp['early_departure_count'] as num?)?.toInt() ?? 0;
    final int avgEarly = (emp['avg_early_minutes'] as num?)?.toInt() ?? 0;
    final int leaveDays = (emp['excused_leave_days'] as num?)?.toInt() ?? 0;
    final int justifLates = (emp['justified_late_count'] as num?)?.toInt() ?? 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: isMe ? const Color(0xFFEFF6FF) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isMe ? const Color(0xFF2563EB) : const Color(0xFFE2E8F0),
          width: isMe ? 1.6 : 1.0,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Column(
              children: [
                Container(
                  width: 34,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: rank <= 3 ? const Color(0xFFFEF3C7) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '#$rank',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                      color: rank <= 3 ? const Color(0xFFB45309) : const Color(0xFF475569),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                _buildDeltaPill(delta),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        emp['full_name']?.toString() ?? 'Collaborateur',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: Color(0xFF0F172A)),
                      ),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(color: const Color(0xFF2563EB), borderRadius: BorderRadius.circular(6)),
                        child: const Text('MOI', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  children: [
                    Text(
                      '${emp['punctuality_rate']}% ponctuel',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF047857)),
                    ),
                    Text(
                      '• $lateCount ret.${justifLates > 0 ? " ($justifLates exc.)" : ""} (${lateMins}m)',
                      style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                    ),
                    Text(
                      '• ${absHours}h abs.',
                      style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                    ),
                    if (avgEarly > 0)
                      Text(
                        '• +${avgEarly}m tôt',
                        style: const TextStyle(fontSize: 11, color: Color(0xFF1D4ED8), fontWeight: FontWeight.w700),
                      ),
                    if (leaveDays > 0)
                      Text(
                        '• ${leaveDays}j congé',
                        style: const TextStyle(fontSize: 11, color: Color(0xFF0284C7), fontWeight: FontWeight.w700),
                      ),
                    if (missingOut > 0 || earlyOut > 0)
                      Text(
                        '• ${missingOut + earlyOut} dép. irrég.',
                        style: const TextStyle(fontSize: 11, color: Color(0xFFDC2626), fontWeight: FontWeight.w700),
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$trophies/100',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 12.5,
                      color: trophies < 0 ? const Color(0xFFDC2626) : const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(width: 3),
                  const WatilloSvg('trophy', size: 12, color: Color(0xFFD97706)),
                ],
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(color: g.chipBg, borderRadius: BorderRadius.circular(7)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    WatilloSvg(g.svgIcon, size: 10.5, color: g.chipText),
                    const SizedBox(width: 4),
                    Text(
                      g.badgeLabel,
                      style: TextStyle(color: g.chipText, fontSize: 9.8, fontWeight: FontWeight.w900),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VipCardTexturePainter extends CustomPainter {
  final Color accentColor;

  _VipCardTexturePainter({required this.accentColor});

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Trame diagonale carbon / métal brossé
    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.045)
      ..strokeWidth = 0.9;
    final darkPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.16)
      ..strokeWidth = 1.0;

    final maxDim = size.width + size.height;
    for (double d = -size.height; d < maxDim; d += 9.0) {
      canvas.drawLine(Offset(d, 0), Offset(d - size.height * 0.65, size.height), linePaint);
      canvas.drawLine(Offset(d + 3.5, 0), Offset(d + 3.5 - size.height * 0.65, size.height), darkPaint);
    }

    // 2. Reflet radial métallique en haut à gauche
    final glareRect = Rect.fromCenter(
      center: Offset(size.width * 0.22, size.height * 0.14),
      width: size.width * 0.95,
      height: size.height * 0.95,
    );
    final glarePaint = Paint()
      ..shader = RadialGradient(
        colors: [
          accentColor.withValues(alpha: 0.22),
          Colors.white.withValues(alpha: 0.05),
          Colors.transparent,
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(glareRect);
    canvas.drawRect(Offset.zero & size, glarePaint);

    // 3. Filigrane guilloché Watillo sur le flanc droit
    final watermarkCenter = Offset(size.width * 0.87, size.height * 0.72);
    for (int i = 0; i < 4; i++) {
      final r = 24.0 + i * 13.0;
      final wp = Paint()
        ..color = accentColor.withValues(alpha: 0.13 - i * 0.022)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.35
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: watermarkCenter, radius: r),
        math.pi * 0.92,
        math.pi * 1.15,
        false,
        wp,
      );
    }

    // 4. Liseré intérieur métallique encastré
    final innerRRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(5, 5, size.width - 10, size.height - 10),
      const Radius.circular(18),
    );
    canvas.drawRRect(
      innerRRect,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.11)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );
  }

  @override
  bool shouldRepaint(covariant _VipCardTexturePainter oldDelegate) =>
      oldDelegate.accentColor != accentColor;
}

class _EmvChipLinesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFF0F172A).withValues(alpha: 0.42)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(0, size.height * 0.34), Offset(size.width, size.height * 0.34), p);
    canvas.drawLine(Offset(0, size.height * 0.68), Offset(size.width, size.height * 0.68), p);
    canvas.drawLine(Offset(size.width * 0.34, 0), Offset(size.width * 0.34, size.height), p);
    canvas.drawLine(Offset(size.width * 0.66, 0), Offset(size.width * 0.66, size.height), p);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(size.width * 0.5, size.height * 0.5),
          width: size.width * 0.32,
          height: size.height * 0.34,
        ),
        const Radius.circular(2.5),
      ),
      p,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
