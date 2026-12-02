import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../models/employee_session.dart';
import '../services/face_recognition_service.dart';
import '../services/offline_sync_service.dart';
import '../services/update_service.dart';
import 'enrollment_screen.dart';
import 'watillo_svg_icons.dart';

class ProfileTab extends StatefulWidget {
  final EmployeeSession session;
  final Future<void> Function(EmployeeSession session)? onSwitchSession;

  const ProfileTab({super.key, required this.session, this.onSwitchSession});

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  late EmployeeSession _currentSession;
  String? _localPhotoPath;
  List<EmployeeSession> _memberships = [];
  bool _isUpdatingFace = false;
  bool _isCheckingUpdate = false;

  @override
  void initState() {
    super.initState();
    _currentSession = widget.session;
    _loadLocalPhoto();
    _loadMemberships();
  }

  Future<void> _loadMemberships() async {
    final list = await OfflineSyncService().getEmployeeMemberships();
    if (mounted) {
      setState(() {
        _memberships = list.isNotEmpty ? list : [_currentSession];
      });
    }
  }

  Future<void> _loadLocalPhoto() async {
    final path = await OfflineSyncService().getLocalProfilePhotoPath(_currentSession.id);
    if (mounted && path != null) {
      setState(() => _localPhotoPath = path);
    }
  }

  Future<void> _handleUpdateFaceSignature() async {
    if (_currentSession.faceUpdateCount >= 2) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Row(
            children: [
              Icon(Icons.lock_rounded, color: Color(0xFFEF4444)),
              SizedBox(width: 8),
              Text(
                "Quota Atteint",
                style: TextStyle(color: Color(0xFF0F172A), fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: const Text(
            "Vous avez utilisé la totalité de vos 2 modifications de signature faciale. Pour des motifs stricts de sécurité anti-usurpation, toute nouvelle mise à jour doit être débloquée par votre Responsable RH.",
            style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text("Compris"),
            ),
          ],
        ),
      );
      return;
    }

    // Ouvrir le modal caméra réel
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _FaceCaptureModal(
        onCaptureSuccess: (newVector, photoPath) async {
          setState(() => _isUpdatingFace = true);
          final res = await OfflineSyncService().updateFaceSignature(
            employeeId: _currentSession.id,
            newVector: newVector,
            currentUpdateCount: _currentSession.faceUpdateCount,
            orgId: _currentSession.orgId,
            orgCode: _currentSession.orgCode,
            employeeName: _currentSession.fullName,
          );
          String? savedPath;
          if (res['success'] == true) {
            savedPath = await OfflineSyncService().saveLocalProfilePhoto(_currentSession.id, photoPath);
          } else {
            try {
              await File(photoPath).delete();
            } catch (_) {}
          }
          if (mounted) {
            setState(() {
              _isUpdatingFace = false;
              if (savedPath != null) _localPhotoPath = savedPath;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(res['message'] ?? ''),
                backgroundColor: res['success'] == true ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            );
            if (res['success'] == true) {
              final updated = await OfflineSyncService().getStoredEmployeeSession();
              if (updated != null && mounted) {
                setState(() {
                  _currentSession = updated;
                });
              }
            }
          }
        },
      ),
    );
  }

  Future<void> _handleLeaveCurrentWorkspace(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Row(
          children: [
            WatilloSvg('alert', color: Color(0xFFF59E0B), size: 22),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                "Quitter cet espace ?",
                style: TextStyle(color: Color(0xFF0F172A), fontSize: 16.5, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Text(
          "Voulez-vous retirer ${_currentSession.orgName} de ce téléphone ? Vos autres entreprises resteront actives.",
          style: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Annuler", style: TextStyle(color: Color(0xFF64748B))),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text("Retirer cet espace"),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final next = await OfflineSyncService().leaveCompanyMembership(_currentSession.id);
      if (!context.mounted) return;
      if (next != null) {
        await _loadMemberships();
        await widget.onSwitchSession?.call(next);
      } else {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const EnrollmentScreen()),
          (route) => false,
        );
      }
    }
  }

  Future<void> _handleLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Row(
          children: [
            WatilloSvg('alert', color: Color(0xFFF59E0B), size: 22),
            SizedBox(width: 8),
            Text(
              "Tout déconnecter ?",
              style: TextStyle(color: Color(0xFF0F172A), fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: const Text(
          "Cette action réinitialisera toutes vos sessions locales d'entreprises sur cet appareil.",
          style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Annuler", style: TextStyle(color: Color(0xFF64748B))),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text("Confirmer la Déconnexion"),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await OfflineSyncService().clearEmployeeSession();
      if (context.mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const EnrollmentScreen()),
          (route) => false,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FD), // Soft Bento background
      appBar: AppBar(
        backgroundColor: const Color(0xFFF4F7FD),
        elevation: 0,
        title: const Text(
          "Mon Profil Collaborateur",
          style: TextStyle(
            color: Color(0xFF0F172A),
            fontWeight: FontWeight.w800,
            fontSize: 18,
            letterSpacing: -0.4,
          ),
        ),
        centerTitle: false,
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 120), // 120 bottom for floating pill nav
        child: Column(
          children: [
            // Carte Héros Collaborateur (Cobalt / Bento)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF1D4ED8), Color(0xFF2563EB), Color(0xFF3B82F6)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(26),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF2563EB).withValues(alpha: 0.28),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: _isUpdatingFace ? null : _handleUpdateFaceSignature,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 62,
                          height: 62,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.14),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: ClipOval(
                            child: (_localPhotoPath != null && File(_localPhotoPath!).existsSync())
                                ? Image.file(
                                    File(_localPhotoPath!),
                                    fit: BoxFit.cover,
                                    width: 62,
                                    height: 62,
                                  )
                                : Center(
                                    child: Text(
                                      _currentSession.initials,
                                      style: const TextStyle(
                                        color: Color(0xFF1D4ED8),
                                        fontWeight: FontWeight.w900,
                                        fontSize: 20,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                        Positioned(
                          right: -2,
                          bottom: -2,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 1.8),
                            ),
                            child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 11),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _currentSession.fullName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 17,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _currentSession.role,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            "Matricule : ${_currentSession.matricule}",
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            // Carte Multi-Entreprises (Switcher + Rejoindre une autre entreprise)
            _buildBentoSectionCard(
              title: "Mes Entreprises (${_memberships.length})",
              svgName: 'building',
              iconColor: const Color(0xFF1D4ED8),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Vous pouvez être rattaché à plusieurs entreprises avec ce même smartphone et basculer en 1 clic.",
                        style: TextStyle(color: Color(0xFF64748B), fontSize: 11.5, height: 1.35),
                      ),
                      const SizedBox(height: 12),
                      ..._memberships.map((m) {
                        final isCurrent = m.id == _currentSession.id;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: isCurrent ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isCurrent ? const Color(0xFF2563EB) : const Color(0xFFE2E8F0),
                              width: isCurrent ? 1.5 : 1,
                            ),
                          ),
                          child: ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                            leading: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: isCurrent ? const Color(0xFF1D4ED8) : const Color(0xFFE2E8F0),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Center(
                                child: WatilloSvg(
                                  'building',
                                  size: 17,
                                  color: isCurrent ? Colors.white : const Color(0xFF475569),
                                ),
                              ),
                            ),
                            title: Text(
                              m.orgName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w900, fontSize: 13),
                            ),
                            subtitle: Text(
                              "${m.establishmentName} • ${m.matricule}",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Color(0xFF64748B), fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                            trailing: isCurrent
                                ? Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF10B981).withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Text(
                                      "Actif",
                                      style: TextStyle(color: Color(0xFF047857), fontSize: 10, fontWeight: FontWeight.w900),
                                    ),
                                  )
                                : Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFBFDBFE)),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        WatilloSvg('switch_org', size: 13, color: Color(0xFF1D4ED8)),
                                        SizedBox(width: 4),
                                        Text(
                                          "Basculer",
                                          style: TextStyle(color: Color(0xFF1D4ED8), fontSize: 10.5, fontWeight: FontWeight.w800),
                                        ),
                                      ],
                                    ),
                                  ),
                            onTap: isCurrent
                                ? null
                                : () async {
                                    await widget.onSwitchSession?.call(m);
                                  },
                          ),
                        );
                      }),
                      const SizedBox(height: 6),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => EnrollmentScreen(
                                  isAddingWorkspace: true,
                                  onWorkspaceAdded: (newSession) async {
                                    await _loadMemberships();
                                    await widget.onSwitchSession?.call(newSession);
                                  },
                                ),
                              ),
                            );
                          },
                          icon: const WatilloSvg('plus', size: 15, color: Color(0xFF1D4ED8)),
                          label: const Text(
                            "Rejoindre une nouvelle entreprise",
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF1D4ED8),
                            side: const BorderSide(color: Color(0xFF93C5FD)),
                            backgroundColor: const Color(0xFFF8FAFC),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Carte Établissement de Rattachement
            _buildBentoSectionCard(
              title: "Établissement & Géofencing",
              svgName: 'building',
              iconColor: const Color(0xFF2563EB),
              children: [
                if (_currentSession.activeMissionForDate(DateTime.now()) != null) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFFDE68A)),
                      ),
                      child: Text(
                        "Mission active aujourd'hui : ${_currentSession.activeMissionForDate(DateTime.now())!['title']} à ${_currentSession.effectiveSiteNameToday} (${_currentSession.effectiveRadiusToday.toStringAsFixed(0)}m)",
                        style: const TextStyle(color: Color(0xFF92400E), fontSize: 11, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
                _buildDetailRow(
                  svgName: 'map_pin',
                  label: "Site Principal",
                  value: _currentSession.establishmentName,
                  accentColor: const Color(0xFF10B981),
                ),
                _buildDetailRow(
                  svgName: 'target',
                  label: "Rayon Géofence Autorisé",
                  value: "${(_currentSession.establishmentRadius ?? 120.0).toStringAsFixed(0)} mètres",
                  accentColor: const Color(0xFF3B82F6),
                ),
                _buildDetailRow(
                  svgName: 'smartphone',
                  label: "Smartphone Lié",
                  value: _currentSession.deviceModel ?? 'Smartphone Lié',
                  accentColor: const Color(0xFF8B5CF6),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Carte Horaires & Planning Personnalisé (Adaptatif)
            _buildBentoSectionCard(
              title: "Planning & Horaires",
              svgName: 'clock',
              iconColor: const Color(0xFFF59E0B),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _currentSession.scheduleName,
                              style: const TextStyle(
                                color: Color(0xFF0F172A),
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFFBFDBFE)),
                            ),
                            child: Text(
                              '${_currentSession.scheduleCategory} • ${_currentSession.weeklyHours.toStringAsFixed(0)}h/sem',
                              style: const TextStyle(
                                color: Color(0xFF1D4ED8),
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Jours d'activité
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _buildDayChip(1, "Lun"),
                          _buildDayChip(2, "Mar"),
                          _buildDayChip(3, "Mer"),
                          _buildDayChip(4, "Jeu"),
                          _buildDayChip(5, "Ven"),
                          _buildDayChip(6, "Sam"),
                          _buildDayChip(7, "Dim"),
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(height: 16, indent: 16, endIndent: 16),
                ...(() {
                  final eff = _currentSession.effectiveScheduleForDate(DateTime.now());
                  if (eff.isArrivalOnly) {
                    return [
                      _buildDetailRow(
                        svgName: 'login',
                        label: "Arrivée attendue",
                        value: eff.morningStart,
                        accentColor: const Color(0xFF10B981),
                      ),
                    ];
                  }
                  if (eff.isDepartureOnly) {
                    return [
                      _buildDetailRow(
                        svgName: 'logout',
                        label: "Départ attendu",
                        value: eff.afternoonEnd,
                        accentColor: const Color(0xFF6366F1),
                      ),
                    ];
                  }
                  if (!eff.hasBreak) {
                    return [
                      _buildDetailRow(
                        svgName: 'clock',
                        label: "Journée continue",
                        value: "${eff.morningStart} → ${eff.afternoonEnd} (Sans pause)",
                        accentColor: const Color(0xFF1D4ED8),
                      ),
                    ];
                  }
                  return [
                    _buildDetailRow(
                      svgName: 'clock',
                      label: "Créneau Matin",
                      value: "${eff.morningStart} → ${eff.lunchStart}",
                      accentColor: const Color(0xFFF59E0B),
                    ),
                    _buildDetailRow(
                      svgName: 'coffee',
                      label: "Pause Déjeuner",
                      value: "${eff.lunchStart} → ${eff.lunchEnd}",
                      accentColor: const Color(0xFF3B82F6),
                    ),
                    _buildDetailRow(
                      svgName: 'timer',
                      label: "Créneau Après-midi",
                      value: "${eff.lunchEnd} → ${eff.afternoonEnd}",
                      accentColor: const Color(0xFF6366F1),
                    ),
                  ];
                })(),
                if (_currentSession.scheduleDayOverrides.isNotEmpty) ...[
                  const Divider(height: 14, indent: 16, endIndent: 16),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Jours Spéciaux",
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 11, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: _currentSession.scheduleDayOverrides.entries.map((entry) {
                            const dayNames = {'1': 'Lun', '2': 'Mar', '3': 'Mer', '4': 'Jeu', '5': 'Ven', '6': 'Sam', '7': 'Dim'};
                            final dName = dayNames[entry.key.toString()] ?? 'Jour ${entry.key}';
                            final ov = entry.value is Map ? Map<String, dynamic>.from(entry.value) : <String, dynamic>{};
                            final label = "$dName : ${ov['morning_start'] ?? _currentSession.morningStart}→${ov['afternoon_end'] ?? _currentSession.afternoonEnd}";
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFFBEB),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFFDE68A)),
                              ),
                              child: Text(
                                label,
                                style: const TextStyle(color: Color(0xFF92400E), fontSize: 10.5, fontWeight: FontWeight.w700),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ],
                _buildDetailRow(
                  svgName: 'timer',
                  label: "Tolérance Retard",
                  value: "+${_currentSession.toleranceMinutes} minutes accordées",
                  accentColor: const Color(0xFF10B981),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Carte Biométrie Faciale & Quota
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF1E3A8A).withValues(alpha: 0.05),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.face_retouching_natural_rounded, color: Color(0xFF2563EB), size: 20),
                          SizedBox(width: 8),
                          Text(
                            "Signature Faciale Biométrique",
                            style: TextStyle(
                              color: Color(0xFF0F172A),
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _currentSession.faceEmbeddingVector != null ? "Actif & Certifié" : "Non configuré",
                          style: const TextStyle(
                            color: Color(0xFF10B981),
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    "Votre signature faciale est calculée en mémoire vive (RAM) et permet de vous authentifier sans mot de passe si vous utilisez l'appareil d'un collègue.",
                    style: TextStyle(color: Color(0xFF64748B), fontSize: 11.5, height: 1.4),
                  ),
                  const SizedBox(height: 14),

                  // Quota anti-fraude
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          "Quota anti-usurpation :",
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          "${_currentSession.faceUpdateCount}/2 modifications",
                          style: TextStyle(
                            color: _currentSession.faceUpdateCount >= 2 ? const Color(0xFFEF4444) : const Color(0xFF2563EB),
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Bouton Mettre à jour avec Caméra
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton.icon(
                      onPressed: _isUpdatingFace ? null : _handleUpdateFaceSignature,
                      icon: const Icon(Icons.camera_alt_outlined, size: 17),
                      label: Text(
                        _currentSession.faceUpdateCount >= 2
                            ? "Quota de modifications épuisé"
                            : "Prendre mon selfie biométrique",
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _currentSession.faceUpdateCount >= 2 ? const Color(0xFF94A3B8) : const Color(0xFF2563EB),
                        side: BorderSide(
                          color: _currentSession.faceUpdateCount >= 2 ? const Color(0xFFE2E8F0) : const Color(0xFF2563EB),
                        ),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Carte Protections Cryptographiques
            _buildBentoSectionCard(
              title: "Protections Cryptographiques Actives",
              svgName: 'shield',
              iconColor: const Color(0xFF10B981),
              children: const [
                Padding(
                  padding: EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _SecurityTile(
                        title: "Horloge Satellite Atomique UTC",
                        desc: "Inaltérable même en cas de modification manuelle de l'heure du smartphone.",
                      ),
                      SizedBox(height: 12),
                      _SecurityTile(
                        title: "Bouclier Anti-Faux GPS",
                        desc: "Détection active et blocage systématique des faux emplacements (Mock Locations).",
                      ),
                      SizedBox(height: 12),
                      _SecurityTile(
                        title: "Liaison Isolée par Entreprise",
                        desc: "1 téléphone = 1 profil par organisation, tout en permettant de basculer entre vos entreprises.",
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Carte Mises à Jour & Maintenance Logicielle
            _buildBentoSectionCard(
              title: "Mises à Jour & Maintenance Logicielle",
              svgName: 'refresh',
              iconColor: const Color(0xFF2563EB),
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                "Version Logiciel",
                                style: TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                "v${UpdateService.currentAppVersion} • Build ${UpdateService.currentVersionCode}",
                                style: const TextStyle(
                                  color: Color(0xFF0F172A),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFFA7F3D0)),
                            ),
                            child: const Text(
                              "STABLE",
                              style: TextStyle(
                                color: Color(0xFF059669),
                                fontWeight: FontWeight.w900,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Icon(Icons.business_rounded, color: Color(0xFF64748B), size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              "Établissement : ${_currentSession.orgName} (${_currentSession.orgCode})",
                              style: const TextStyle(
                                color: Color(0xFF475569),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: _isCheckingUpdate
                              ? null
                              : () async {
                                  setState(() => _isCheckingUpdate = true);
                                  await UpdateService().checkForUpdate(
                                    context: context,
                                    showFeedbackIfLatest: true,
                                  );
                                  if (mounted) setState(() => _isCheckingUpdate = false);
                                },
                          icon: _isCheckingUpdate
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.sync_rounded, size: 18),
                          label: Text(
                            _isCheckingUpdate ? "Recherche en cours..." : "Rechercher une mise à jour",
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2563EB),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            if (_memberships.length > 1) ...[
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: () => _handleLeaveCurrentWorkspace(context),
                  icon: const WatilloSvg('switch_org', color: Color(0xFFD97706), size: 17),
                  label: Text(
                    "Quitter ${_currentSession.orgName}",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFFB45309), fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFFFDE68A), width: 1.2),
                    backgroundColor: const Color(0xFFFFFBEB),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],

            // Bouton Déconnexion / Dissociation
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton.icon(
                onPressed: () => _handleLogout(context),
                icon: const WatilloSvg('logout', color: Color(0xFFEF4444), size: 18),
                label: Text(
                  _memberships.length > 1 ? "Tout déconnecter" : "Dissocier ce Téléphone / Déconnexion",
                  style: const TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.w800, fontSize: 13),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFFFCA5A5), width: 1.2),
                  backgroundColor: const Color(0xFFFEF2F2),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBentoSectionCard({
    required String title,
    required String svgName,
    required Color iconColor,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1E3A8A).withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
            child: Row(
              children: [
                WatilloSvg(svgName, color: iconColor, size: 19),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    color: Color(0xFF0F172A),
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ),
          ),
          ...children,
        ],
      ),
    );
  }

  Widget _buildDayChip(int dayNumber, String label) {
    final bool isActive = _currentSession.workingDays.contains(dayNumber);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isActive ? const Color(0xFF2563EB) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: isActive ? Colors.white : const Color(0xFF94A3B8),
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildDetailRow({
    required String svgName,
    required String label,
    required String value,
    required Color accentColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(child: WatilloSvg(svgName, color: accentColor, size: 17)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: Color(0xFF64748B), fontSize: 11, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  style: const TextStyle(
                    color: Color(0xFF0F172A),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SecurityTile extends StatelessWidget {
  final String title;
  final String desc;

  const _SecurityTile({
    required this.title,
    required this.desc,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child: WatilloSvg('check', color: Color(0xFF10B981), size: 17),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(color: Color(0xFF0F172A), fontSize: 12.5, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 2),
              Text(
                desc,
                style: const TextStyle(color: Color(0xFF64748B), fontSize: 11, height: 1.3),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FaceCaptureModal extends StatefulWidget {
  final Function(String biometricVector, String photoPath) onCaptureSuccess;

  const _FaceCaptureModal({required this.onCaptureSuccess});

  @override
  State<_FaceCaptureModal> createState() => _FaceCaptureModalState();
}

class _FaceCaptureModalState extends State<_FaceCaptureModal> {
  CameraController? _cameraController;
  bool _isInit = false;
  bool _isProcessing = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _initCam();
  }

  Future<void> _initCam() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isNotEmpty) {
        final front = cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.front,
          orElse: () => cameras.first,
        );
        _cameraController = CameraController(front, ResolutionPreset.medium, enableAudio: false);
        await _cameraController!.initialize();
        if (mounted) setState(() => _isInit = true);
      }
    } catch (e) {
      if (mounted) setState(() => _errorMessage = "Erreur caméra : $e");
    }
  }

  @override
  void dispose() {
    _cameraController?.dispose();
    super.dispose();
  }

  Future<void> _captureAndAnalyze() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized) return;
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });

    try {
      final photo = await _cameraController!.takePicture();
      final bytes = await photo.readAsBytes();
      final result = await FaceRecognitionService().analyzeFaceCapture(
        imagePath: photo.path,
        imageBytes: bytes,
      );

      if (!result.isValidFace) {
        setState(() {
          _isProcessing = false;
          _errorMessage = result.errorMessage ?? "Visage non détecté.";
        });
        return;
      }

      widget.onCaptureSuccess(result.biometricVector, photo.path);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() {
        _isProcessing = false;
        _errorMessage = "Erreur capture : $e";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              "Enrôlement Biométrique Facial",
              style: TextStyle(
                color: Color(0xFF0F172A),
                fontWeight: FontWeight.w900,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              "Placez votre visage au centre du cadre pour enregistrer votre signature en RAM",
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
            ),
            const SizedBox(height: 18),
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(
                width: 220,
                height: 220,
                child: _isInit && _cameraController != null
                    ? CameraPreview(_cameraController!)
                    : const Center(child: CircularProgressIndicator(color: Color(0xFF2563EB))),
              ),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFCA5A5)),
                ),
                child: Text(
                  _errorMessage!,
                  style: const TextStyle(color: Color(0xFFDC2626), fontSize: 11.5, fontWeight: FontWeight.w600),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text("Annuler", style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 10),
                ElevatedButton.icon(
                  onPressed: _isInit && !_isProcessing ? _captureAndAnalyze : null,
                  icon: _isProcessing
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.camera_alt, size: 16),
                  label: Text(_isProcessing ? "Analyse..." : "Prendre mon selfie"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    elevation: 0,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
