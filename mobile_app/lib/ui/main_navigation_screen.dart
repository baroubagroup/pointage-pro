import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/employee_session.dart';
import '../services/offline_sync_service.dart';
import '../services/push_notification_service.dart';
import '../services/smart_reminder_service.dart';
import '../services/supabase_realtime_service.dart';
import '../services/update_service.dart';
import 'clock_in_screen.dart';
import 'leaderboard_tab.dart';
import 'stats_tab.dart';
import 'profile_tab.dart';
import 'watillo_svg_icons.dart';

class MainNavigationScreen extends StatefulWidget {
  final EmployeeSession session;

  const MainNavigationScreen({super.key, required this.session});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentIndex = 0;
  late EmployeeSession _session;
  late List<Widget> _pages;
  Timer? _broadcastPollTimer;
  Timer? _sessionSyncTimer;
  StreamSubscription<Map<String, dynamic>>? _fcmSub;
  StreamSubscription<String>? _realtimeSub;
  bool _isShowingBroadcastDialog = false;
  Map<String, dynamic>? _activeBroadcastBanner;
  bool _leaderboardEnabled = true;

  @override
  void initState() {
    super.initState();
    _session = widget.session;
    _leaderboardEnabled = OfflineSyncService().leaderboardEnabledNotifier.value;
    OfflineSyncService().leaderboardEnabledNotifier.addListener(_onLeaderboardPrefChanged);
    _rebuildPages();
    _syncLatestSession();

    // Connexion WebSocket temps réel type WhatsApp (annonces, pointages, justificatifs, classement)
    SupabaseRealtimeService().start(
      supabaseUrl: OfflineSyncService().supabaseUrl,
      anonKey: OfflineSyncService().supabaseAnonKey,
      orgId: widget.session.orgId,
    );
    _realtimeSub = SupabaseRealtimeService().eventsStream.listen((table) {
      if (!mounted) return;
      _syncLatestSession();
      _checkForEmergencyBroadcast();
    });

    // Abonnement FCM au canal de l'organisation + canal personnel pour les messages segmentés et missions
    PushNotificationService().syncOrganizationSubscription(widget.session.orgId, employeeId: widget.session.id);
    _fcmSub = PushNotificationService().foregroundBroadcastStream.listen((broadcast) {
      if (mounted) {
        _presentBroadcastAlert(broadcast);
        _syncLatestSession();
      }
    });

    // Vérification discrète des mises à jour en arrière-plan au lancement
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) {
        UpdateService().checkForUpdate(context: context, showFeedbackIfLatest: false);
      }
    });

    // Vérification immédiate puis périodique des alertes push de la direction (Supabase fallback)
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (mounted) {
        _checkForEmergencyBroadcast();
      }
    });
    _broadcastPollTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (mounted) {
        _checkForEmergencyBroadcast();
      }
    });
    _sessionSyncTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) {
        _syncLatestSession();
      }
    });
  }

  void _onLeaderboardPrefChanged() {
    if (!mounted) return;
    final enabled = OfflineSyncService().leaderboardEnabledNotifier.value;
    if (enabled != _leaderboardEnabled) {
      setState(() {
        _leaderboardEnabled = enabled;
      });
    }
  }

  void _rebuildPages() {
    final mSig = _session.activeMissions.map((m) => '${m['id']}:${m['start_date']}:${m['end_date']}:${m['morning_start']}').join(',');
    final keyStr =
        '${_session.orgId}_${_session.id}_${_session.scheduleCategory}_${_session.morningStart}_${_session.afternoonEnd}_${_session.hasBreakToday}_${_session.scheduleDayOverrides.length}_${_session.faceUpdateCount}_$mSig';
    _pages = [
      ClockInScreen(
        key: ValueKey('clk_$keyStr'),
        session: _session,
        onSwitchSession: _switchSession,
      ),
      StatsTab(key: ValueKey('sts_$keyStr'), session: _session),
      LeaderboardTab(key: ValueKey('lb_${_session.orgId}_${_session.id}'), session: _session),
      ProfileTab(
        key: ValueKey('prf_$keyStr'),
        session: _session,
        onSwitchSession: _switchSession,
      ),
    ];
  }

  Future<void> _switchSession(EmployeeSession newSession) async {
    final active = await OfflineSyncService().switchActiveMembership(newSession.id) ?? newSession;
    if (!mounted) return;
    setState(() {
      _session = active;
      _activeBroadcastBanner = null;
      _rebuildPages();
    });
    SupabaseRealtimeService().start(
      supabaseUrl: OfflineSyncService().supabaseUrl,
      anonKey: OfflineSyncService().supabaseAnonKey,
      orgId: active.orgId,
    );
    PushNotificationService().syncOrganizationSubscription(active.orgId, employeeId: active.id);
    await SmartReminderService().scheduleForSession(active);
    _syncLatestSession();
    _checkForEmergencyBroadcast();
  }

  Future<void> _syncLatestSession() async {
    final updated = await OfflineSyncService().refreshSessionFromCloud(_session);
    if (updated != null && mounted) {
      setState(() {
        _session = updated;
        _rebuildPages();
      });
      await SmartReminderService().scheduleForSession(updated);
    }
  }

  @override
  void dispose() {
    OfflineSyncService().leaderboardEnabledNotifier.removeListener(_onLeaderboardPrefChanged);
    _realtimeSub?.cancel();
    _broadcastPollTimer?.cancel();
    _sessionSyncTimer?.cancel();
    _fcmSub?.cancel();
    super.dispose();
  }

  Future<void> _checkForEmergencyBroadcast() async {
    if (_isShowingBroadcastDialog) return;
    final broadcast = await OfflineSyncService().fetchUnseenBroadcast(
      _session.orgId,
      employeeId: _session.id,
    );
    if (!mounted || broadcast == null) return;
    await _presentBroadcastAlert(broadcast);
  }

  Future<void> _presentBroadcastAlert(Map<String, dynamic> broadcast, {bool forceShow = false}) async {
    if (!mounted || _isShowingBroadcastDialog) return;

    final broadcastId = broadcast['id']?.toString() ?? '';
    final message = broadcast['message']?.toString() ?? '';
    final sender = broadcast['sender']?.toString() ?? 'Direction / Gérant';
    final sentAtRaw = broadcast['sent_at']?.toString();

    if (message.isEmpty) return;

    if (!forceShow && broadcastId.isNotEmpty) {
      final seenId = await OfflineSyncService().getMetaValue('last_seen_broadcast_id');
      if (!mounted || seenId == broadcastId) return;
    }

    HapticFeedback.heavyImpact();
    setState(() {
      _activeBroadcastBanner = broadcast;
    });

    _isShowingBroadcastDialog = true;
    String formattedTime = '';
    if (sentAtRaw != null) {
      final parsed = DateTime.tryParse(sentAtRaw)?.toLocal();
      if (parsed != null) {
        formattedTime =
            '${parsed.day.toString().padLeft(2, '0')}/${parsed.month.toString().padLeft(2, '0')} à ${parsed.hour.toString().padLeft(2, '0')}:${parsed.minute.toString().padLeft(2, '0')}';
      }
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        backgroundColor: Colors.white,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFDBEAFE),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.campaign_rounded, color: Color(0xFF1D4ED8), size: 22),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Annonce Direction',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.55,
          ),
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    message,
                    style: const TextStyle(fontSize: 14, height: 1.45, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'De : $sender${formattedTime.isNotEmpty ? ' • $formattedTime' : ''}',
                  style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () async {
                if (broadcastId.isNotEmpty) {
                  await OfflineSyncService().markBroadcastSeen(broadcastId);
                }
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1D4ED8),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text("J'ai pris connaissance", style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );

    _isShowingBroadcastDialog = false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FD),
      body: Stack(
        children: [
          IndexedStack(
            index: _currentIndex,
            children: _pages,
          ),
          if (_activeBroadcastBanner != null)
            Positioned(
              top: MediaQuery.of(context).padding.top + 8,
              left: 16,
              right: 16,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _presentBroadcastAlert(_activeBroadcastBanner!, forceShow: true),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1D4ED8),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF1D4ED8).withValues(alpha: 0.28),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.campaign_rounded, color: Colors.white, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _activeBroadcastBanner!['message']?.toString() ?? '',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                        IconButton(
                          onPressed: () async {
                            final bid = _activeBroadcastBanner?['id']?.toString() ?? '';
                            if (bid.isNotEmpty) {
                              await OfflineSyncService().markBroadcastSeen(bid);
                            }
                            if (mounted) {
                              setState(() => _activeBroadcastBanner = null);
                            }
                          },
                          icon: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 20,
            child: _buildFloatingPillNavBar(),
          ),
        ],
      ),
    );
  }

  Widget _buildFloatingPillNavBar() {
    return Container(
      height: 66,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF1D4ED8),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: const Color(0xFF60A5FA).withValues(alpha: 0.7),
          width: 1.8,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1D4ED8).withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(child: _buildNavItem(0, 'fingerprint', "Pointage")),
          const SizedBox(width: 4),
          Expanded(child: _buildNavItem(1, 'activity', "Activité")),
          const SizedBox(width: 4),
          Expanded(
            child: _buildNavItem(
              2,
              _leaderboardEnabled ? 'trophy' : 'lock',
              "Classement",
            ),
          ),
          const SizedBox(width: 4),
          Expanded(child: _buildNavItem(3, 'user', "Profil")),
        ],
      ),
    );
  }

  Widget _buildNavItem(int index, String svgName, String label) {
    final bool isSelected = _currentIndex == index;
    return GestureDetector(
      onTap: () => setState(() => _currentIndex = index),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: const Color(0xFF0F172A).withValues(alpha: 0.18),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            WatilloSvg(
              svgName,
              color: isSelected ? const Color(0xFF1D4ED8) : Colors.white.withValues(alpha: 0.85),
              size: 19,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isSelected ? const Color(0xFF1D4ED8) : Colors.white.withValues(alpha: 0.88),
                fontWeight: FontWeight.w800,
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
