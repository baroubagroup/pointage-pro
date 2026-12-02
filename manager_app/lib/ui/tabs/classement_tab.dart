import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/manager_api_service.dart';
import '../watillo_svg_icons.dart';

class ClassementTab extends StatefulWidget {
  final ManagerSession session;
  final Map<String, dynamic> securityConfig;
  final List<Map<String, dynamic>> sites;
  final Future<void> Function() onConfigUpdated;
  final void Function(String msg) onToast;
  final bool inModal;

  const ClassementTab({
    super.key,
    required this.session,
    required this.securityConfig,
    this.sites = const [],
    required this.onConfigUpdated,
    required this.onToast,
    this.inModal = false,
  });

  @override
  State<ClassementTab> createState() => _ClassementTabState();
}

class _ClassementTabState extends State<ClassementTab> {
  final _api = ManagerApiService();
  String _period = 'month'; // 'week' | 'month' | 'year' | 'custom'
  String _gradeFilter = 'ALL'; // 'ALL' | 'Irréprochable' | 'Exemplaire' | 'Régulier' | 'Hors cadence'
  String _siteFilter = 'ALL';
  DateTime _customStart = DateTime.now().subtract(const Duration(days: 7));
  DateTime _customEnd = DateTime.now();

  bool _loading = true;
  bool _savingCfg = false;
  late bool _enabled;
  late bool _trackBreaks;
  late bool _trackDeparture;
  List<Map<String, dynamic>> _rankings = [];

  @override
  void initState() {
    super.initState();
    _syncFromProps();
    _load();
  }

  @override
  void didUpdateWidget(covariant ClassementTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.securityConfig != widget.securityConfig && !_savingCfg) {
      _syncFromProps();
    }
  }

  void _syncFromProps() {
    _enabled = widget.securityConfig['leaderboard_enabled'] != false;
    _trackBreaks = widget.securityConfig['leaderboard_track_breaks'] == true;
    _trackDeparture = widget.securityConfig['leaderboard_track_departure'] == true;
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    final res = await _api.fetchLeaderboard(
      orgId: widget.session.orgId,
      period: _period,
      customStart: DateFormat('yyyy-MM-dd').format(_customStart),
      customEnd: DateFormat('yyyy-MM-dd').format(_customEnd),
      siteId: _siteFilter,
    );
    if (!mounted) return;
    final raw = res['rankings'];
    final crit = res['criteria'];
    setState(() {
      _enabled = res['leaderboard_enabled'] != false;
      if (crit is Map) {
        _trackBreaks = crit['track_breaks'] == true;
        _trackDeparture = crit['track_departure'] == true;
      }
      _rankings = raw is List ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
      _loading = false;
    });
  }

  Future<void> _saveCriteria({bool? enabled, bool? trackBreaks, bool? trackDeparture}) async {
    final nextEnabled = enabled ?? _enabled;
    final nextBreaks = trackBreaks ?? _trackBreaks;
    final nextDep = trackDeparture ?? _trackDeparture;
    setState(() {
      _savingCfg = true;
      _enabled = nextEnabled;
      _trackBreaks = nextBreaks;
      _trackDeparture = nextDep;
    });
    try {
      await _api.updateSecurityConfig(
        orgId: widget.session.orgId,
        securityConfig: {
          ...widget.securityConfig,
          'leaderboard_enabled': nextEnabled,
          'leaderboard_track_breaks': nextBreaks,
          'leaderboard_track_departure': nextDep,
        },
        auditEvent: 'SECURITY_MATRIX_UPDATED',
      );
      await widget.onConfigUpdated();
      await _load(silent: true);
      if (mounted) {
        widget.onToast(nextEnabled
            ? 'Critères du classement enregistrés et recalculés.'
            : 'Classement verrouillé côté employés (cadenas activé).');
      }
    } catch (e) {
      if (mounted) widget.onToast('Erreur sauvegarde : $e');
    } finally {
      if (mounted) setState(() => _savingCfg = false);
    }
  }

  Future<void> _showBaremeDialog() async {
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
                    decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.info_outline_rounded, color: Color(0xFF1D4ED8), size: 22),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Règles & Barème Classement', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, color: Color(0xFF0F172A))),
                        Text('Algorithme dynamique sur 100 trophées', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF64748B))),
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
              _baremeTile('target', const Color(0xFF1D4ED8), 'Score sur 100 trophées (malus sans plafond)', '• 85 pts Ponctualité sur les créneaux activés + 15 pts Présence.\n• Les retards, absences non excusées ou oublis de pointage peuvent faire chuter le score sous 0.'),
              const SizedBox(height: 8),
              _baremeTile('timer', const Color(0xFF059669), '3 zones le matin', '• Avant / à l\'heure exacte = 100 % des points + départage ex-æquo par avance moyenne.\n• Dans la tolérance = 80 % des points (aucun retard RH).\n• Après tolérance = 0 pt + malus par minute de retard.'),
              const SizedBox(height: 8),
              _baremeTile('sliders', const Color(0xFF0284C7), 'Critères dynamiques', 'Mode actif : ${_activeCriteriaSummary()}.\nActivez ou coupez Pauses et Départ soir à tout moment ci-dessus.'),
              const SizedBox(height: 8),
              _baremeTile('palm', const Color(0xFFD97706), 'Congés & Intégrité RH', '• Les congés/permissions validés sont retirés des jours attendus.\n• Les justificatifs de retard gardent la traçabilité des minutes réelles.'),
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
                  child: const Text('Fermer', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _baremeTile(String iconName, Color iconColor, String title, String body) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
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
          Text(body, style: const TextStyle(fontSize: 11.2, height: 1.4, color: Color(0xFF334155))),
        ],
      ),
    );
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

  (String, Color, Color, String) _gradeStyle(String grade) {
    switch (grade) {
      case 'Irréprochable':
        return ('Irréprochable', const Color(0xFFB45309), const Color(0xFFFEF3C7), 'crown');
      case 'Exemplaire':
        return ('Exemplaire', const Color(0xFF0369A1), const Color(0xFFE0F2FE), 'zap');
      case 'Régulier':
        return ('Régulier', const Color(0xFF047857), const Color(0xFFD1FAE5), 'check');
      default:
        return ('Hors cadence', const Color(0xFFBE123C), const Color(0xFFFFE4E6), 'alert');
    }
  }

  Widget _deltaPill(int delta) {
    if (delta > 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: const Color(0xFFD1FAE5), borderRadius: BorderRadius.circular(6)),
        child: Text('▲ +$delta', style: const TextStyle(color: Color(0xFF047857), fontSize: 10, fontWeight: FontWeight.w900)),
      );
    }
    if (delta < 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: const Color(0xFFFFE4E6), borderRadius: BorderRadius.circular(6)),
        child: Text('▼ $delta', style: const TextStyle(color: Color(0xFFBE123C), fontSize: 10, fontWeight: FontWeight.w900)),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(6)),
      child: const Text('=', style: TextStyle(color: Color(0xFF64748B), fontSize: 10, fontWeight: FontWeight.w900)),
    );
  }

  String _activeCriteriaSummary() {
    final parts = ['Arrivée'];
    if (_trackBreaks) parts.add('Pauses');
    if (_trackDeparture) parts.add('Départ soir');
    return parts.join(' + ');
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _gradeFilter == 'ALL'
        ? _rankings
        : _rankings.where((e) => (e['league']?.toString() ?? '') == _gradeFilter).toList();

    final countByGrade = <String, int>{
      'ALL': _rankings.length,
      'Irréprochable': _rankings.where((e) => e['league'] == 'Irréprochable').length,
      'Exemplaire': _rankings.where((e) => e['league'] == 'Exemplaire').length,
      'Régulier': _rankings.where((e) => e['league'] == 'Régulier').length,
      'Hors cadence': _rankings.where((e) => e['league'] == 'Hors cadence').length,
    };

    return RefreshIndicator(
      onRefresh: () => _load(),
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, widget.inModal ? 6 : 12, 16, widget.inModal ? 28 : 112),
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        children: [
          // Panneau de Contrôle Exclusif Gérant (remplace la carte personnelle)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0xFF334155)),
              boxShadow: [
                BoxShadow(color: const Color(0xFF0F172A).withValues(alpha: 0.22), blurRadius: 18, offset: const Offset(0, 8)),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.45)),
                      ),
                      child: const Icon(Icons.tune_rounded, color: Color(0xFFFBBF24), size: 22),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'CONSOLE CLASSEMENT GÉRANT',
                            style: TextStyle(color: Color(0xFFFBBF24), fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.0),
                          ),
                          Text(
                            'Mode actif : ${_activeCriteriaSummary()}',
                            style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w900),
                          ),
                        ],
                      ),
                    ),
                    if (_savingCfg)
                      const Padding(
                        padding: EdgeInsets.only(right: 8),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFFBBF24)),
                        ),
                      ),
                    Tooltip(
                      message: 'Détails du barème',
                      child: Material(
                        color: Colors.white.withValues(alpha: 0.12),
                        shape: CircleBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.3))),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _showBaremeDialog,
                          child: const SizedBox(
                            width: 30,
                            height: 30,
                            child: Icon(Icons.info_outline_rounded, color: Colors.white, size: 17),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  decoration: BoxDecoration(
                    color: _enabled ? const Color(0xFF10B981).withValues(alpha: 0.14) : const Color(0xFFEF4444).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _enabled ? const Color(0xFF34D399).withValues(alpha: 0.4) : const Color(0xFFFB7185).withValues(alpha: 0.45),
                    ),
                  ),
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Row(
                      children: [
                        WatilloSvg(_enabled ? 'unlock' : 'lock', size: 15, color: _enabled ? const Color(0xFF34D399) : const Color(0xFFFB7185)),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            _enabled ? 'Classement ouvert aux employés' : 'Verrouillé côté employés',
                            style: const TextStyle(color: Colors.white, fontSize: 12.2, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                    value: _enabled,
                    activeThumbColor: const Color(0xFF34D399),
                    onChanged: _savingCfg ? null : (v) => _saveCriteria(enabled: v),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'CRITÈRES PRIS EN COMPTE PAR L\'ALGORITHME',
                  style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.7),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1D4ED8).withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF60A5FA).withValues(alpha: 0.5)),
                      ),
                      child: const Text('✓ Arrivée (Socle)', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Avant l\'heure = 100% • Tolérance = 80% • Retard = malus illimité',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 10, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Row(
                    children: [
                      WatilloSvg('coffee', size: 15, color: Color(0xFF38BDF8)),
                      SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          'Inclure les Pauses (départ / retour à l\'heure)',
                          style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  subtitle: Text(
                    'Appliqué aux plannings fractionnés avec pause déjeuner',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 10.5),
                  ),
                  value: _trackBreaks,
                  activeThumbColor: const Color(0xFF38BDF8),
                  onChanged: _savingCfg ? null : (v) => _saveCriteria(trackBreaks: v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Row(
                    children: [
                      WatilloSvg('flag', size: 15, color: Color(0xFF38BDF8)),
                      SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          'Inclure l\'Heure de départ (fin de journée)',
                          style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  subtitle: Text(
                    'Pénalise les départs anticipés et les oublis de pointage le soir',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 10.5),
                  ),
                  value: _trackDeparture,
                  activeThumbColor: const Color(0xFF38BDF8),
                  onChanged: _savingCfg ? null : (v) => _saveCriteria(trackDeparture: v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Filtres temporels
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _periodChip('week', 'Cette semaine'),
                _periodChip('month', 'Ce mois'),
                _periodChip('year', 'Année'),
                _periodChip('custom', 'Période', iconName: 'calendar'),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Filtres par Site (si plusieurs établissements)
          if (widget.sites.length > 1) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _siteFilterChip('ALL', 'Tous les sites'),
                  ...widget.sites.map((s) => _siteFilterChip(s['id'].toString(), s['name']?.toString() ?? 'Site')),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],

          // Filtres par Grade (Irréprochable, Exemplaire, Régulier, Hors cadence)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _gradeFilterChip('ALL', 'Tous (${countByGrade['ALL']})', const Color(0xFF0F172A)),
                _gradeFilterChip('Irréprochable', 'Irréprochable (${countByGrade['Irréprochable']})', const Color(0xFFB45309), iconName: 'crown'),
                _gradeFilterChip('Exemplaire', 'Exemplaire (${countByGrade['Exemplaire']})', const Color(0xFF0369A1), iconName: 'zap'),
                _gradeFilterChip('Régulier', 'Régulier (${countByGrade['Régulier']})', const Color(0xFF047857), iconName: 'check'),
                _gradeFilterChip('Hors cadence', 'Hors cadence (${countByGrade['Hors cadence']})', const Color(0xFFBE123C), iconName: 'alert'),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (_loading)
            const Padding(padding: EdgeInsets.all(36), child: Center(child: CircularProgressIndicator(color: Color(0xFF1D4ED8))))
          else if (filtered.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Text(
                'Aucun collaborateur dans cette catégorie sur cette période.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w600),
              ),
            )
          else ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'CLASSEMENT ÉQUIPE (${filtered.length})',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.7, color: Color(0xFF64748B)),
                ),
                const Text(
                  'SCORE /100 • GRADE',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF94A3B8)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...filtered.map(_buildEmployeeRow),
          ],
        ],
      ),
    );
  }

  Widget _periodChip(String key, String label, {String? iconName}) {
    final active = _period == key;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (iconName != null) ...[
              WatilloSvg(iconName, size: 13, color: active ? Colors.white : const Color(0xFF334155)),
              const SizedBox(width: 5),
            ],
            Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
          ],
        ),
        selected: active,
        selectedColor: const Color(0xFF1D4ED8),
        backgroundColor: Colors.white,
        labelStyle: TextStyle(color: active ? Colors.white : const Color(0xFF334155)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: active ? const Color(0xFF1D4ED8) : const Color(0xFFCBD5E1)),
        ),
        onSelected: (_) {
          if (key == 'custom') {
            _pickCustomRange();
          } else {
            setState(() => _period = key);
            _load();
          }
        },
      ),
    );
  }

  Widget _siteFilterChip(String siteId, String label) {
    final active = _siteFilter == siteId;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            WatilloSvg('building', size: 13, color: active ? Colors.white : const Color(0xFF334155)),
            const SizedBox(width: 5),
            Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
          ],
        ),
        selected: active,
        selectedColor: const Color(0xFF0F172A),
        backgroundColor: Colors.white,
        labelStyle: TextStyle(color: active ? Colors.white : const Color(0xFF334155)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: active ? const Color(0xFF0F172A) : const Color(0xFFCBD5E1)),
        ),
        onSelected: (_) {
          setState(() => _siteFilter = siteId);
          _load();
        },
      ),
    );
  }

  Widget _gradeFilterChip(String key, String label, Color activeColor, {String? iconName}) {
    final active = _gradeFilter == key;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: FilterChip(
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (iconName != null) ...[
              WatilloSvg(iconName, size: 13, color: active ? Colors.white : activeColor),
              const SizedBox(width: 5),
            ],
            Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
          ],
        ),
        selected: active,
        selectedColor: activeColor,
        backgroundColor: Colors.white,
        checkmarkColor: Colors.white,
        labelStyle: TextStyle(color: active ? Colors.white : const Color(0xFF334155)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: active ? activeColor : const Color(0xFFCBD5E1)),
        ),
        onSelected: (_) => setState(() => _gradeFilter = key),
      ),
    );
  }

  Widget _buildEmployeeRow(Map<String, dynamic> e) {
    final rank = (e['rank'] as num?)?.toInt() ?? 0;
    final delta = (e['rank_delta'] as num?)?.toInt() ?? 0;
    final trophies = (e['trophies'] as num?)?.toInt() ?? 0;
    final grade = e['league']?.toString() ?? 'Régulier';
    final gs = _gradeStyle(grade);
    final missingOut = (e['missing_checkout_count'] as num?)?.toInt() ?? 0;
    final earlyOut = (e['early_departure_count'] as num?)?.toInt() ?? 0;
    final brkIssues = ((e['break_issue_count'] as num?)?.toInt() ?? 0) + ((e['missing_break_count'] as num?)?.toInt() ?? 0);
    final avgEarly = (e['avg_early_minutes'] as num?)?.toInt() ?? 0;
    final leaveDays = (e['excused_leave_days'] as num?)?.toInt() ?? 0;
    final justifLates = (e['justified_late_count'] as num?)?.toInt() ?? 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: rank == 1 ? const Color(0xFFFFFBEB) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: rank == 1 ? const Color(0xFFFCD34D) : const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 42,
            child: Column(
              children: [
                CircleAvatar(
                  radius: 15,
                  backgroundColor: rank <= 3 ? const Color(0xFFF59E0B) : const Color(0xFFE2E8F0),
                  child: Text(
                    '#$rank',
                    style: TextStyle(
                      color: rank <= 3 ? Colors.white : const Color(0xFF475569),
                      fontWeight: FontWeight.w900,
                      fontSize: 11,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                _deltaPill(delta),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e['full_name']?.toString() ?? 'Collaborateur',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: Color(0xFF0F172A)),
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  children: [
                    Text(
                      '${e['punctuality_rate']}% ponctuel',
                      style: const TextStyle(color: Color(0xFF047857), fontSize: 11, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '• ${e['late_count']} ret.${justifLates > 0 ? " ($justifLates exc.)" : ""} (${e['late_minutes']}m)',
                      style: const TextStyle(color: Color(0xFF64748B), fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      '• ${e['absence_hours']}h abs.',
                      style: const TextStyle(color: Color(0xFF64748B), fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                    if (avgEarly > 0)
                      Text(
                        '• +${avgEarly}m tôt',
                        style: const TextStyle(color: Color(0xFF1D4ED8), fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    if (leaveDays > 0)
                      Text(
                        '• ${leaveDays}j congé',
                        style: const TextStyle(color: Color(0xFF0284C7), fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    if (_trackDeparture && (missingOut > 0 || earlyOut > 0))
                      Text(
                        '• ${missingOut + earlyOut} dép. irrég.',
                        style: const TextStyle(color: Color(0xFFDC2626), fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    if (_trackBreaks && brkIssues > 0)
                      Text(
                        '• $brkIssues pause irrég.',
                        style: const TextStyle(color: Color(0xFFD97706), fontSize: 11, fontWeight: FontWeight.w700),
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
                  const SizedBox(width: 4),
                  const WatilloSvg('trophy', size: 13, color: Color(0xFFD97706)),
                ],
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(color: gs.$3, borderRadius: BorderRadius.circular(7)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    WatilloSvg(gs.$4, size: 11, color: gs.$2),
                    const SizedBox(width: 4),
                    Text(gs.$1, style: TextStyle(color: gs.$2, fontSize: 9.8, fontWeight: FontWeight.w900)),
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
