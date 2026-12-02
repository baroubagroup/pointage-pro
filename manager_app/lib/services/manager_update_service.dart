import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'manager_api_service.dart';

class ManagerUpdateService {
  static final ManagerUpdateService _instance = ManagerUpdateService._internal();
  factory ManagerUpdateService() => _instance;
  ManagerUpdateService._internal();

  static const String currentAppVersion = '1.2.4';
  static const int currentVersionCode = 7;
  static const String githubBootstrapUrl =
      'https://raw.githubusercontent.com/baroubagroup/pointage-pro/master/remote_bootstrap.json';

  Future<void> checkForUpdate({
    required BuildContext context,
    bool showFeedbackIfLatest = false,
  }) async {
    final dynamicBase = ManagerApiService().apiBaseUrl;
    final ts = DateTime.now().millisecondsSinceEpoch;
    final candidates = <String>{
      '$dynamicBase/api/app/version',
      '$githubBootstrapUrl?t=$ts',
    }.toList();

    Map<String, dynamic>? mgrApp;
    for (final url in candidates) {
      try {
        final resp = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 5));
        if (resp.statusCode == 200) {
          final decoded = jsonDecode(resp.body);
          if (decoded is Map && decoded['managerApp'] is Map) {
            mgrApp = Map<String, dynamic>.from(decoded['managerApp'] as Map);
            break;
          }
        }
      } catch (_) {}
    }

    if (!context.mounted || mgrApp == null) return;
    final int remoteCode = (mgrApp['versionCode'] as num?)?.toInt() ?? currentVersionCode;
    final String remoteVer = mgrApp['currentVersion']?.toString() ?? currentAppVersion;
    final String apkUrl = mgrApp['apkDirectUrl']?.toString() ??
        mgrApp['apkDownloadUrl']?.toString() ??
        '$dynamicBase/apk/watillo-gerant.apk';
    final List<String> changelog =
        (mgrApp['changelog'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();

    final bool hasNew = remoteCode > currentVersionCode || remoteVer != currentAppVersion;
    if (!hasNew) {
      if (showFeedbackIfLatest) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Watillo Gérant est à jour (v$currentAppVersion).'),
            backgroundColor: const Color(0xFF059669),
          ),
        );
      }
      return;
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: const Color(0xFF1D4ED8), borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.system_update_rounded, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('MISE À JOUR WATILLO GÉRANT', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF1D4ED8))),
                      Text('Version $remoteVer disponible', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                    ],
                  ),
                ),
              ],
            ),
            if (changelog.isNotEmpty) ...[
              const SizedBox(height: 12),
              ...changelog.take(4).map((c) => Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Text('• $c', style: const TextStyle(fontSize: 12, color: Color(0xFF334155))),
                  )),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                onPressed: () async {
                  Navigator.pop(ctx);
                  final uri = Uri.tryParse(apkUrl);
                  if (uri != null) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                icon: const Icon(Icons.download_rounded),
                label: Text('Télécharger APK v$remoteVer', style: const TextStyle(fontWeight: FontWeight.w800)),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
