import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../services/manager_api_service.dart';

class ParametresTab extends StatefulWidget {
  final ManagerSession session;
  final Map<String, dynamic>? org;
  final VoidCallback onOpenSecurityDrawer;
  final VoidCallback onOpenAuditDrawer;
  final VoidCallback onOpenFlashKit;
  final Future<void> Function() onRefresh;
  final void Function(String msg) onToast;

  const ParametresTab({
    super.key,
    required this.session,
    required this.org,
    required this.onOpenSecurityDrawer,
    required this.onOpenAuditDrawer,
    required this.onOpenFlashKit,
    required this.onRefresh,
    required this.onToast,
  });

  @override
  State<ParametresTab> createState() => _ParametresTabState();
}

class _ParametresTabState extends State<ParametresTab> {
  final _api = ManagerApiService();
  late TextEditingController _nameCtrl;
  late TextEditingController _codeCtrl;
  bool _savingIdentity = false;
  bool _exportingBackup = false;
  bool _showAddHoliday = false;
  final _holDateCtrl = TextEditingController();
  final _holNameCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.org?['name']?.toString() ?? widget.session.orgName);
    _codeCtrl = TextEditingController(text: widget.org?['org_code']?.toString() ?? widget.session.orgCode);
  }

  @override
  void didUpdateWidget(covariant ParametresTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.org != widget.org && widget.org != null) {
      _nameCtrl.text = widget.org!['name']?.toString() ?? widget.session.orgName;
      _codeCtrl.text = widget.org!['org_code']?.toString() ?? widget.session.orgCode;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _holDateCtrl.dispose();
    _holNameCtrl.dispose();
    super.dispose();
  }

  Map<String, dynamic> get _secConfig =>
      widget.org?['security_config'] is Map ? Map<String, dynamic>.from(widget.org!['security_config']) : {};

  List<Map<String, dynamic>> get _holidays {
    final raw = _secConfig['holidays'];
    if (raw is List) {
      return raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return [];
  }

  Future<void> _saveIdentity() async {
    setState(() => _savingIdentity = true);
    try {
      await _api.updateSecurityConfig(
        orgId: widget.session.orgId,
        newName: _nameCtrl.text,
        newOrgCode: _codeCtrl.text,
        securityConfig: _secConfig,
        auditEvent: 'ORG_SETTINGS_UPDATED',
      );
      await _api.saveSession(ManagerSession(
        orgId: widget.session.orgId,
        orgName: _nameCtrl.text.trim(),
        orgCode: _codeCtrl.text.trim().toUpperCase(),
        managerName: widget.session.managerName,
      ));
      widget.onToast('✓ Identité entreprise mise à jour !');
      await widget.onRefresh();
    } catch (e) {
      widget.onToast(e.toString());
    } finally {
      if (mounted) setState(() => _savingIdentity = false);
    }
  }

  Future<void> _saveHolidays(List<Map<String, dynamic>> next) async {
    next.sort((a, b) => (a['date']?.toString() ?? '').compareTo(b['date']?.toString() ?? ''));
    final updated = {..._secConfig, 'holidays': next};
    await _api.updateSecurityConfig(
      orgId: widget.session.orgId,
      securityConfig: updated,
      auditEvent: 'HOLIDAYS_UPDATED',
    );
    await widget.onRefresh();
  }

  Future<void> _saveAdmissionPolicy(String policy) async {
    final updated = {..._secConfig, 'admission_policy': policy};
    await _api.updateSecurityConfig(
      orgId: widget.session.orgId,
      securityConfig: updated,
      auditEvent: 'ADMISSION_POLICY_$policy',
    );
    widget.onToast('✓ Politique d\'admission mise à jour ($policy).');
    await widget.onRefresh();
  }

  Future<void> _exportBackup() async {
    setState(() => _exportingBackup = true);
    try {
      final jsonStr = await _api.downloadBackupJson(widget.session.orgId);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/Backup_Watillo_${widget.session.orgCode}.json');
      await file.writeAsString(jsonStr);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'Sauvegarde Cloud Watillo (${widget.session.orgCode})',
        ),
      );
      widget.onToast('✓ Sauvegarde JSON générée.');
    } catch (e) {
      widget.onToast('Erreur sauvegarde : $e');
    } finally {
      if (mounted) setState(() => _exportingBackup = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final admPolicy = _secConfig['admission_policy']?.toString() ?? 'STRICT';
    final holidays = _holidays;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      physics: const BouncingScrollPhysics(),
      children: [
        const Text('Paramètres Entreprise', style: TextStyle(color: Color(0xFF0F172A), fontSize: 14, fontWeight: FontWeight.w900)),
        const Text('Identité, jours fériés, admission et anti-fraude', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
        const SizedBox(height: 12),

        // 1. Identité Entreprise
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE2E8F0))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Identité Organisation', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
              const SizedBox(height: 10),
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Nom de l\'entreprise', filled: true, fillColor: Color(0xFFF8FAFC), isDense: true, border: OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _codeCtrl,
                      decoration: const InputDecoration(labelText: 'Code Canonique', filled: true, fillColor: Color(0xFFF8FAFC), isDense: true, border: OutlineInputBorder()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _codeCtrl.text));
                      widget.onToast('Code copié !');
                    },
                    icon: const Icon(Icons.copy_rounded, color: Color(0xFF1D4ED8)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _savingIdentity ? null : _saveIdentity,
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
                  child: Text(_savingIdentity ? 'Enregistrement...' : 'Sauvegarder Identité', style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Kit Enrôlement Flash & Politique d'Admission
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE2E8F0))),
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
                        Text('Kit Enrôlement Flash & Admission', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                        Text('Code canonique, QR global et contrôle d\'accès', style: TextStyle(color: Color(0xFF64748B), fontSize: 10.5)),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: widget.onOpenFlashKit,
                    icon: const Icon(Icons.qr_code_rounded, size: 14),
                    label: const Text('Ouvrir Kit', style: TextStyle(fontSize: 11)),
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _policyCard('STRICT', 'Strict', 'Matricule requis', admPolicy == 'STRICT'),
                  const SizedBox(width: 6),
                  _policyCard('MODERATE', 'Approbation', 'Validation RH', admPolicy == 'MODERATE'),
                  const SizedBox(width: 6),
                  _policyCard('OPEN', 'Ouvert', 'Événements', admPolicy == 'OPEN'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. Jours Fériés & Exemptions
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE2E8F0))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Jours Fériés & Exemptions (${holidays.length})', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                  TextButton(
                    onPressed: () => setState(() => _showAddHoliday = !_showAddHoliday),
                    child: Text(_showAddHoliday ? 'Fermer' : '+ Ajouter'),
                  ),
                ],
              ),
              if (_showAddHoliday) ...[
                TextField(
                  controller: _holDateCtrl,
                  decoration: const InputDecoration(labelText: 'Date (AAAA-MM-JJ)', filled: true, fillColor: Color(0xFFF8FAFC), isDense: true, border: OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _holNameCtrl,
                  decoration: const InputDecoration(labelText: 'Libellé', filled: true, fillColor: Color(0xFFF8FAFC), isDense: true, border: OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                ElevatedButton(
                  onPressed: () async {
                    if (_holDateCtrl.text.trim().isEmpty || _holNameCtrl.text.trim().isEmpty) return;
                    final next = [
                      ...holidays,
                      {
                        'id': 'hol-${DateTime.now().millisecondsSinceEpoch}',
                        'date': _holDateCtrl.text.trim(),
                        'name': _holNameCtrl.text.trim(),
                        'category': 'FERIE_LEGAL',
                        'is_paid': true,
                      }
                    ];
                    await _saveHolidays(next);
                    _holDateCtrl.clear();
                    _holNameCtrl.clear();
                    setState(() => _showAddHoliday = false);
                    widget.onToast('✓ Jour férié enregistré !');
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                  child: const Text('Valider ce Jour Férié'),
                ),
                const SizedBox(height: 8),
              ],
              if (holidays.isEmpty)
                const Text('Aucun jour férié enregistré.', style: TextStyle(color: Color(0xFF64748B), fontSize: 11.5))
              else
                ...holidays.map((h) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(h['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                      subtitle: Text(h['date']?.toString() ?? '', style: const TextStyle(fontFamily: 'monospace', fontSize: 10.5)),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline, color: Color(0xFFE11D48), size: 18),
                        onPressed: () async {
                          final next = holidays.where((x) => x['id'] != h['id']).toList();
                          await _saveHolidays(next);
                          widget.onToast('Jour férié retiré.');
                        },
                      ),
                    )),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 4. Règles Anti-Triche, Audit SHA-256 & Sauvegarde JSON
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE2E8F0))),
          child: Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.shield_outlined, color: Color(0xFF1D4ED8)),
                title: const Text('Règles Anti-Triche & Suspicions (3 Paliers)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: widget.onOpenSecurityDrawer,
              ),
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.verified_user_outlined, color: Color(0xFF7C3AED)),
                title: const Text('Journal d\'Audit Inviolable (SHA-256)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: widget.onOpenAuditDrawer,
              ),
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.cloud_download_outlined, color: Color(0xFF059669)),
                title: Text(_exportingBackup ? 'Export JSON en cours...' : 'Télécharger Sauvegarde Cloud (JSON)', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _exportingBackup ? null : _exportBackup,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _policyCard(String id, String title, String desc, bool active) {
    return Expanded(
      child: GestureDetector(
        onTap: () => _saveAdmissionPolicy(id),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: active ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: active ? const Color(0xFF1D4ED8) : const Color(0xFFE2E8F0), width: active ? 1.5 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(color: active ? const Color(0xFF1D4ED8) : const Color(0xFF0F172A), fontWeight: FontWeight.w900, fontSize: 11)),
              Text(desc, style: const TextStyle(color: Color(0xFF64748B), fontSize: 9.5)),
            ],
          ),
        ),
      ),
    );
  }
}
