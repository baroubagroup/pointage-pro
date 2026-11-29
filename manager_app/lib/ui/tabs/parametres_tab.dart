import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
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
  final VoidCallback onOpenSmartphoneQrModal;
  final Future<void> Function() onRefresh;
  final void Function(String msg) onToast;

  const ParametresTab({
    super.key,
    required this.session,
    required this.org,
    required this.onOpenSecurityDrawer,
    required this.onOpenAuditDrawer,
    required this.onOpenFlashKit,
    required this.onOpenSmartphoneQrModal,
    required this.onRefresh,
    required this.onToast,
  });

  @override
  State<ParametresTab> createState() => _ParametresTabState();
}

class _ParametresTabState extends State<ParametresTab> {
  final _api = ManagerApiService();
  late TextEditingController _nameCtrl;
  late TextEditingController _supportCtrl;
  String _sector = 'ENTREPRISE';
  String _timezone = 'Africa/Ouagadougou';
  String _currency = 'XOF';
  String? _orgLogo;

  bool _savingIdentity = false;
  bool _exportingBackup = false;
  bool _showAddHoliday = false;
  final _holDateCtrl = TextEditingController();
  final _holNameCtrl = TextEditingController();
  String _holCategory = 'FERIE_LEGAL';
  bool _holPaid = true;

  static const _defaultHolidays = [
    ('2026-01-01', "Jour de l'An"),
    ('2026-05-01', 'Fête du Travail'),
    ('2026-08-05', "Fête de l'Indépendance"),
    ('2026-11-01', 'Toussaint'),
    ('2026-12-25', 'Noël'),
  ];

  @override
  void initState() {
    super.initState();
    _syncFromOrg();
  }

  void _syncFromOrg() {
    final sc = _secConfig;
    _nameCtrl = TextEditingController(text: widget.org?['name']?.toString() ?? widget.session.orgName);
    _supportCtrl = TextEditingController(text: sc['support_contact']?.toString() ?? '');
    _sector = sc['sector_profile']?.toString() ?? 'ENTREPRISE';
    _timezone = sc['timezone']?.toString() ?? 'Africa/Ouagadougou';
    _currency = sc['currency']?.toString() ?? 'XOF';
    _orgLogo = sc['org_logo']?.toString();
  }

  @override
  void didUpdateWidget(covariant ParametresTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.org != widget.org && widget.org != null) {
      final sc = _secConfig;
      _nameCtrl.text = widget.org!['name']?.toString() ?? widget.session.orgName;
      _supportCtrl.text = sc['support_contact']?.toString() ?? '';
      _sector = sc['sector_profile']?.toString() ?? 'ENTREPRISE';
      _timezone = sc['timezone']?.toString() ?? 'Africa/Ouagadougou';
      _currency = sc['currency']?.toString() ?? 'XOF';
      _orgLogo = sc['org_logo']?.toString();
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _supportCtrl.dispose();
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

  Widget _buildLogoAvatar() {
    if (_orgLogo != null && _orgLogo!.startsWith('data:image')) {
      try {
        final b64 = _orgLogo!.split(',').last;
        final bytes = base64Decode(b64);
        return ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.memory(bytes, width: 56, height: 56, fit: BoxFit.cover),
        );
      } catch (_) {}
    }
    final name = _nameCtrl.text.trim().isNotEmpty ? _nameCtrl.text.trim() : widget.session.orgName;
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(color: const Color(0xFF1D4ED8), borderRadius: BorderRadius.circular(16)),
      child: Center(
        child: Text(
          name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase(),
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18),
        ),
      ),
    );
  }

  Future<void> _pickLogo() async {
    final picked = await FilePicker.pickFile(type: FileType.image);
    if (picked == null || picked.path == null) return;
    final file = File(picked.path!);
    final bytes = await file.readAsBytes();
    if (bytes.length > 550 * 1024) {
      widget.onToast('Image trop lourde (max 500 Ko).');
      return;
    }
    final ext = (picked.extension ?? 'png').toLowerCase();
    final mime = ext == 'jpg' || ext == 'jpeg' ? 'image/jpeg' : (ext == 'webp' ? 'image/webp' : 'image/png');
    setState(() => _orgLogo = 'data:$mime;base64,${base64Encode(bytes)}');
    widget.onToast('Logo importé ! Cliquez sur "Enregistrer les Informations".');
  }

  Future<void> _saveIdentity() async {
    setState(() => _savingIdentity = true);
    try {
      final updatedConfig = {
        ..._secConfig,
        'sector_profile': _sector,
        'support_contact': _supportCtrl.text.trim(),
        'timezone': _timezone,
        'currency': _currency,
        if (_orgLogo != null && _orgLogo!.isNotEmpty) 'org_logo': _orgLogo else 'org_logo': null,
      };
      if (_orgLogo == null) updatedConfig.remove('org_logo');

      await _api.updateSecurityConfig(
        orgId: widget.session.orgId,
        newName: _nameCtrl.text.trim(),
        securityConfig: updatedConfig,
        auditEvent: 'ORG_SETTINGS_UPDATED',
      );
      await _api.saveSession(ManagerSession(
        orgId: widget.session.orgId,
        orgName: _nameCtrl.text.trim(),
        orgCode: widget.session.orgCode,
        managerName: widget.session.managerName,
      ));
      widget.onToast('✓ Paramètres entreprise synchronisés avec Supabase !');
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

  Future<void> _importDefaultHolidays() async {
    final map = <String, Map<String, dynamic>>{};
    for (var i = 0; i < _defaultHolidays.length; i++) {
      final (date, label) = _defaultHolidays[i];
      map[date] = {
        'id': 'preset-$i-${DateTime.now().millisecondsSinceEpoch}',
        'date': date,
        'name': label,
        'category': 'FERIE_LEGAL',
        'is_paid': true,
        'applies_to_all': true,
        'created_at': DateTime.now().toIso8601String(),
      };
    }
    for (final existing in _holidays) {
      map[existing['date']?.toString() ?? ''] = existing;
    }
    await _saveHolidays(map.values.toList());
    widget.onToast('✓ 5 jours fériés officiels importés !');
  }

  Future<void> _saveAdmissionPolicy(String policy) async {
    final updated = {..._secConfig, 'admission_policy': policy};
    await _api.updateSecurityConfig(
      orgId: widget.session.orgId,
      securityConfig: updated,
      auditEvent: 'ADMISSION_POLICY_$policy',
    );
    widget.onToast('✓ Politique d\'admission ($policy) appliquée !');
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
      widget.onToast('✓ Sauvegarde JSON téléchargée.');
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
    final orgCode = widget.org?['org_code']?.toString() ?? widget.session.orgCode;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      physics: const BouncingScrollPhysics(),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Paramètres de l\'Entreprise', style: TextStyle(color: Color(0xFF0F172A), fontSize: 14, fontWeight: FontWeight.w900)),
                Text('Identité, logo et gouvernance synchronisés', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFBFDBFE))),
              child: const Text('Cloud Live', style: TextStyle(color: Color(0xFF1D4ED8), fontSize: 10, fontWeight: FontWeight.w900)),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 1. Formulaire Identité & Coordonnées Entreprise
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE2E8F0))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Logo officiel + Import / Retirer
              Row(
                children: [
                  _buildLogoAvatar(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('LOGO OFFICIEL', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF64748B))),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _pickLogo,
                              icon: const Icon(Icons.upload_rounded, size: 14),
                              label: Text(_orgLogo != null ? 'Changer le logo' : 'Importer un logo', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: const Color(0xFFEFF6FF),
                                foregroundColor: const Color(0xFF1D4ED8),
                                side: const BorderSide(color: Color(0xFFBFDBFE)),
                                minimumSize: const Size(0, 32),
                              ),
                            ),
                            if (_orgLogo != null)
                              OutlinedButton(
                                onPressed: () {
                                  setState(() => _orgLogo = null);
                                  widget.onToast('Logo retiré (enregistrez pour confirmer).');
                                },
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: const Color(0xFFFFF1F2),
                                  foregroundColor: const Color(0xFFE11D48),
                                  side: const BorderSide(color: Color(0xFFFECDD3)),
                                  minimumSize: const Size(0, 32),
                                ),
                                child: const Text('Retirer', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 22),

              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Raison Sociale / Nom de l\'Entreprise',
                  filled: true,
                  fillColor: Color(0xFFF8FAFC),
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),

              // Code Entreprise Canonique (Lecture seule + Copier)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('CODE CANONIQUE (VERROUILLÉ)', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF64748B))),
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: orgCode));
                      widget.onToast('Code entreprise copié !');
                    },
                    child: const Text('Copier', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF1D4ED8))),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFE2E8F0))),
                child: Text(orgCode, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w900, fontSize: 12.5, color: Color(0xFF334155))),
              ),
              const SizedBox(height: 3),
              const Text(
                'Régénération sécurisée limitée à 1× / 24h via Kit Flash.',
                style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
              ),
              const SizedBox(height: 10),

              // Secteur & Téléphone Direction
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: const ['ENTREPRISE', 'CHANTIER', 'SANTE', 'COMMERCE', 'EDUCATION', 'SECURITE'].contains(_sector) ? _sector : 'ENTREPRISE',
                      isDense: true,
                      decoration: const InputDecoration(labelText: 'Secteur', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                      items: const [
                        DropdownMenuItem(value: 'ENTREPRISE', child: Text('Entreprise / Bureau', style: TextStyle(fontSize: 11.5))),
                        DropdownMenuItem(value: 'CHANTIER', child: Text('Chantier / BTP', style: TextStyle(fontSize: 11.5))),
                        DropdownMenuItem(value: 'SANTE', child: Text('Clinique / Santé', style: TextStyle(fontSize: 11.5))),
                        DropdownMenuItem(value: 'COMMERCE', child: Text('Commerce', style: TextStyle(fontSize: 11.5))),
                        DropdownMenuItem(value: 'EDUCATION', child: Text('École / Univ.', style: TextStyle(fontSize: 11.5))),
                        DropdownMenuItem(value: 'SECURITE', child: Text('Sécurité', style: TextStyle(fontSize: 11.5))),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _sector = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _supportCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Téléphone Direction',
                        hintText: '+226 70 00 00 00',
                        filled: true,
                        fillColor: Color(0xFFF8FAFC),
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Fuseau Horaire & Devise Paie
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: const ['Africa/Ouagadougou', 'Africa/Abidjan', 'Africa/Dakar', 'Africa/Bamako', 'Europe/Paris'].contains(_timezone)
                          ? _timezone
                          : 'Africa/Ouagadougou',
                      isDense: true,
                      decoration: const InputDecoration(labelText: 'Fuseau Horaire', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                      items: const [
                        DropdownMenuItem(value: 'Africa/Ouagadougou', child: Text('Ouagadougou', style: TextStyle(fontSize: 11.5))),
                        DropdownMenuItem(value: 'Africa/Abidjan', child: Text('Abidjan', style: TextStyle(fontSize: 11.5))),
                        DropdownMenuItem(value: 'Africa/Dakar', child: Text('Dakar', style: TextStyle(fontSize: 11.5))),
                        DropdownMenuItem(value: 'Africa/Bamako', child: Text('Bamako', style: TextStyle(fontSize: 11.5))),
                        DropdownMenuItem(value: 'Europe/Paris', child: Text('Paris', style: TextStyle(fontSize: 11.5))),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _timezone = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: const ['XOF', 'XAF', 'EUR', 'USD'].contains(_currency) ? _currency : 'XOF',
                      isDense: true,
                      decoration: const InputDecoration(labelText: 'Devise Paie', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                      items: const [
                        DropdownMenuItem(value: 'XOF', child: Text('FCFA (XOF)', style: TextStyle(fontSize: 11.5))),
                        DropdownMenuItem(value: 'XAF', child: Text('FCFA (XAF)', style: TextStyle(fontSize: 11.5))),
                        DropdownMenuItem(value: 'EUR', child: Text('Euro (€)', style: TextStyle(fontSize: 11.5))),
                        DropdownMenuItem(value: 'USD', child: Text('Dollar (\$)', style: TextStyle(fontSize: 11.5))),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _currency = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton(
                  onPressed: _savingIdentity ? null : _saveIdentity,
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
                  child: Text(_savingIdentity ? 'Enregistrement dans Supabase...' : 'Enregistrer les Informations', style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Jours Fériés & Exemptions
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE2E8F0))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Jours Fériés & Exemptions (${holidays.length})', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                        const Text('Neutralise automatiquement retards et absences', style: TextStyle(color: Color(0xFF64748B), fontSize: 10.5)),
                      ],
                    ),
                  ),
                  ElevatedButton(
                    onPressed: () => setState(() => _showAddHoliday = !_showAddHoliday),
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white, minimumSize: const Size(0, 32), padding: const EdgeInsets.symmetric(horizontal: 10)),
                    child: Text(_showAddHoliday ? 'Fermer' : '+ Ajouter', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
              if (_showAddHoliday) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _holDateCtrl,
                        decoration: const InputDecoration(labelText: 'Date (AAAA-MM-JJ)', filled: true, fillColor: Color(0xFFF8FAFC), isDense: true, border: OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _holCategory,
                        isDense: true,
                        decoration: const InputDecoration(labelText: 'Catégorie', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                        items: const [
                          DropdownMenuItem(value: 'FERIE_LEGAL', child: Text('Férié légal', style: TextStyle(fontSize: 11))),
                          DropdownMenuItem(value: 'CONGE_ENTREPRISE', child: Text('Congé entreprise', style: TextStyle(fontSize: 11))),
                          DropdownMenuItem(value: 'EVENEMENT_SPECIAL', child: Text('Événement', style: TextStyle(fontSize: 11))),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _holCategory = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _holNameCtrl,
                  decoration: const InputDecoration(labelText: 'Libellé (ex: Tabaski)', filled: true, fillColor: Color(0xFFF8FAFC), isDense: true, border: OutlineInputBorder()),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Checkbox(value: _holPaid, onChanged: (v) => setState(() => _holPaid = v ?? true)),
                        const Text('Jour chômé & payé', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                      ],
                    ),
                    ElevatedButton(
                      onPressed: () async {
                        if (_holDateCtrl.text.trim().isEmpty || _holNameCtrl.text.trim().isEmpty) return;
                        final next = [
                          ...holidays.where((h) => h['date'] != _holDateCtrl.text.trim()),
                          {
                            'id': 'hol-${DateTime.now().millisecondsSinceEpoch}',
                            'date': _holDateCtrl.text.trim(),
                            'name': _holNameCtrl.text.trim(),
                            'category': _holCategory,
                            'is_paid': _holPaid,
                            'applies_to_all': true,
                            'created_at': DateTime.now().toIso8601String(),
                          }
                        ];
                        await _saveHolidays(next);
                        _holDateCtrl.clear();
                        _holNameCtrl.clear();
                        setState(() => _showAddHoliday = false);
                        widget.onToast('✓ Jour férié enregistré !');
                      },
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                      child: const Text('Valider'),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              if (holidays.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(14)),
                  child: Column(
                    children: [
                      const Text('Aucun jour férié enregistré pour cette organisation.', style: TextStyle(color: Color(0xFF64748B), fontSize: 11.5)),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _importDefaultHolidays,
                        style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF1D4ED8)),
                        child: const Text('Importer Jours Fériés Officiels', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                )
              else
                ...holidays.map((h) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(h['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                      subtitle: Text('${h['date'] ?? ''} • ${h['is_paid'] == false ? 'Non payé' : 'Payé'}', style: const TextStyle(fontFamily: 'monospace', fontSize: 10.5)),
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

        // 3. Kit Enrôlement Flash & Politique d'Admission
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
                        Text('Code canonique, QR global et filtrage d\'accès', style: TextStyle(color: Color(0xFF64748B), fontSize: 10.5)),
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

        // 4. Raccourcis Gouvernance & Sécurité (Parité exacte /maquette-gerant)
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE2E8F0))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('SÉCURITÉ, AUDIT & OUTILS SYSTÈME', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF94A3B8))),
              const SizedBox(height: 6),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.shield_outlined, color: Color(0xFF1D4ED8)),
                title: const Text('Règles Anti-Triche & Biométrie', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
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
                leading: const Icon(Icons.qr_code_2_rounded, color: Color(0xFF059669)),
                title: const Text('Ouvrir sur Smartphone (QR & APK)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: widget.onOpenSmartphoneQrModal,
              ),
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.cloud_download_outlined, color: Color(0xFFD97706)),
                title: Text(_exportingBackup ? 'Génération JSON...' : 'Sauvegarde Cloud JSON (Anti-Blocage)', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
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
