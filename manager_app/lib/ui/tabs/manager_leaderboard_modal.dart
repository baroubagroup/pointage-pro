import 'package:flutter/material.dart';
import '../../services/manager_api_service.dart';
import 'classement_tab.dart';

class ManagerLeaderboardModal extends StatelessWidget {
  final ManagerSession session;
  final Map<String, dynamic> securityConfig;
  final Future<void> Function() onConfigUpdated;

  const ManagerLeaderboardModal({
    super.key,
    required this.session,
    required this.securityConfig,
    required this.onConfigUpdated,
  });

  static Future<void> show(
    BuildContext context, {
    required ManagerSession session,
    required Map<String, dynamic> securityConfig,
    required Future<void> Function() onConfigUpdated,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFFF4F7FD),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => ManagerLeaderboardModal(
        session: session,
        securityConfig: securityConfig,
        onConfigUpdated: onConfigUpdated,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      heightFactor: 0.9,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 8, 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.emoji_events_rounded, color: Color(0xFFD97706), size: 22),
                    SizedBox(width: 8),
                    Text('Classement Ponctualité', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                  ],
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: Color(0xFF1D4ED8)),
                ),
              ],
            ),
          ),
          Expanded(
            child: ClassementTab(
              session: session,
              securityConfig: securityConfig,
              onConfigUpdated: onConfigUpdated,
              inModal: true,
              onToast: (msg) {
                ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                  SnackBar(
                    content: Text(msg),
                    backgroundColor: msg.startsWith('Erreur') ? const Color(0xFFDC2626) : const Color(0xFF047857),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
