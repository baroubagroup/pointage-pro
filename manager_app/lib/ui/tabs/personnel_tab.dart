import 'dart:convert';
import 'dart:io';
import 'package:excel/excel.dart' as xls;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../manager_qr_pdf_helper.dart';
import '../../services/manager_api_service.dart';
import 'bulk_assign_sheet.dart';

class PersonnelTab extends StatefulWidget {
  final ManagerSession session;
  final List<Map<String, dynamic>> employees;
  final List<Map<String, dynamic>> sites;
  final List<Map<String, dynamic>> schedules;
  final String admissionPolicy;
  final VoidCallback onOpenFlashKit;
  final Future<void> Function() onRefresh;
  final void Function(String msg) onToast;
  final int quickAddTrigger;

  const PersonnelTab({
    super.key,
    required this.session,
    required this.employees,
    required this.sites,
    required this.schedules,
    required this.admissionPolicy,
    required this.onOpenFlashKit,
    required this.onRefresh,
    required this.onToast,
    this.quickAddTrigger = 0,
  });

  @override
  State<PersonnelTab> createState() => _PersonnelTabState();
}

class _PersonnelTabState extends State<PersonnelTab> {
  final _api = ManagerApiService();
  String _searchQuery = '';
  int _handledTrigger = 0;

  @override
  void initState() {
    super.initState();
    _checkQuickAdd();
  }

  @override
  void didUpdateWidget(covariant PersonnelTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    _checkQuickAdd();
  }

  void _checkQuickAdd() {
    if (widget.quickAddTrigger > _handledTrigger) {
      _handledTrigger = widget.quickAddTrigger;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openEmployeeModal();
      });
    }
  }

  Future<void> _openEmployeeModal([Map<String, dynamic>? emp]) async {
    final nameCtrl = TextEditingController(text: emp?['full_name']?.toString() ?? '');
    final phoneCtrl = TextEditingController(text: emp?['phone']?.toString() ?? '');
    final matCtrl = TextEditingController(
      text: emp?['employee_matricule']?.toString() ?? 'MAT-${DateTime.now().year}-${(100 + widget.employees.length + 1)}',
    );
    String role = emp?['role']?.toString() ?? 'Collaborateur';
    String? siteId = emp?['default_establishment_id']?.toString() ??
        (widget.sites.isNotEmpty ? widget.sites.first['id'].toString() : null);
    String? schedId = emp?['schedule_id']?.toString() ??
        (widget.schedules.isNotEmpty ? widget.schedules.first['id'].toString() : null);
    bool saving = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(18, 14, 18, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      emp != null ? 'Modifier le Collaborateur' : 'Ajouter un Collaborateur',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                    ),
                    IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, color: Color(0xFF1D4ED8))),
                  ],
                ),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nom & Prénoms *', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: matCtrl,
                        decoration: const InputDecoration(labelText: 'Matricule *', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(labelText: 'Téléphone / WhatsApp', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: ['Collaborateur', 'Superviseur', 'Cadre', 'Technicien'].contains(role) ? role : 'Collaborateur',
                  decoration: const InputDecoration(labelText: 'Rôle', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                  items: const ['Collaborateur', 'Superviseur', 'Cadre', 'Technicien']
                      .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setSheet(() => role = v);
                  },
                ),
                if (widget.sites.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: widget.sites.any((s) => s['id'].toString() == siteId) ? siteId : widget.sites.first['id'].toString(),
                    decoration: const InputDecoration(labelText: 'Site assigné', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                    items: widget.sites
                        .map((s) => DropdownMenuItem(value: s['id'].toString(), child: Text(s['name']?.toString() ?? 'Site')))
                        .toList(),
                    onChanged: (v) => setSheet(() => siteId = v),
                  ),
                ],
                if (widget.schedules.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: widget.schedules.any((s) => s['id'].toString() == schedId) ? schedId : widget.schedules.first['id'].toString(),
                    decoration: const InputDecoration(labelText: 'Couloir Horaire', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                    items: widget.schedules
                        .map((s) => DropdownMenuItem(value: s['id'].toString(), child: Text(s['name']?.toString() ?? 'Couloir')))
                        .toList(),
                    onChanged: (v) => setSheet(() => schedId = v),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                    onPressed: saving
                        ? null
                        : () async {
                            if (nameCtrl.text.trim().isEmpty || matCtrl.text.trim().isEmpty) return;
                            setSheet(() => saving = true);
                            try {
                              await _api.saveEmployee(
                                orgId: widget.session.orgId,
                                employeeId: emp?['id']?.toString(),
                                fullName: nameCtrl.text,
                                phone: phoneCtrl.text,
                                role: role,
                                matricule: matCtrl.text,
                                establishmentId: siteId,
                                scheduleId: schedId,
                              );
                              if (ctx.mounted) Navigator.pop(ctx);
                              widget.onToast(emp != null ? '✓ Collaborateur modifié.' : '✓ Collaborateur créé avec QR & jeton !');
                              await widget.onRefresh();
                            } catch (e) {
                              setSheet(() => saving = false);
                              widget.onToast(e.toString());
                            }
                          },
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
                    child: Text(saving ? 'Enregistrement...' : 'Enregistrer', style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openQrModal(Map<String, dynamic> emp) async {
    final token = emp['enrollment_token']?.toString() ?? '';
    final fullName = emp['full_name']?.toString() ?? 'Collaborateur';
    final mat = emp['employee_matricule']?.toString() ?? '';
    final siteName = (emp['pointage_establishments'] as Map<String, dynamic>?)?['name']?.toString() ?? 'Site Principal';
    final joinUrl = ManagerQrPdfHelper.buildEmployeeJoinUrl(
      apiBaseUrl: _api.apiBaseUrl,
      orgCode: widget.session.orgCode,
      token: token,
    );

    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Badge & QR Code — $fullName', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text('Matricule : $mat • Code : $token', style: const TextStyle(color: Color(0xFF64748B), fontSize: 11.5, fontFamily: 'monospace')),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: QrImageView(data: joinUrl, size: 210),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => ManagerQrPdfHelper.openWhatsAppInvite(
                      phone: emp['phone']?.toString(),
                      orgName: widget.session.orgName,
                      orgCode: widget.session.orgCode,
                      fullName: fullName,
                      matricule: mat,
                      siteName: siteName,
                      token: token,
                      joinUrl: joinUrl,
                    ),
                    icon: const Icon(Icons.chat_rounded, size: 16),
                    label: const Text('WhatsApp'),
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => ManagerQrPdfHelper.shareA4PosterPdf(
                      context: context,
                      orgName: widget.session.orgName,
                      orgCode: widget.session.orgCode,
                      qrPayload: joinUrl,
                      employeeName: fullName,
                      matricule: mat,
                      token: token,
                    ),
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                    label: const Text('Affiche PDF'),
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openReverseScanModal() async {
    String? selectedEmpId = widget.employees.isNotEmpty ? widget.employees.first['id'].toString() : null;
    final devIdCtrl = TextEditingController();
    final devModelCtrl = TextEditingController();
    bool binding = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(18, 14, 18, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Scanner Smartphone (Mode Inversé)', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900)),
                    IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, color: Color(0xFF1D4ED8))),
                  ],
                ),
                const Text('Visez le QR affiché sur le téléphone du salarié (Watillo → Mode Inversé).', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    height: 190,
                    width: double.infinity,
                    child: MobileScanner(
                      onDetect: (cap) {
                        for (final barcode in cap.barcodes) {
                          final raw = barcode.rawValue;
                          if (raw != null && raw.isNotEmpty) {
                            try {
                              final parsed = jsonDecode(raw);
                              if (parsed is Map && parsed['device_id'] != null) {
                                devIdCtrl.text = parsed['device_id'].toString();
                                devModelCtrl.text = parsed['model']?.toString() ?? 'Smartphone Android';
                                widget.onToast('✓ Appareil détecté : ${devModelCtrl.text}');
                                return;
                              }
                            } catch (_) {
                              devIdCtrl.text = raw;
                            }
                          }
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (widget.employees.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: selectedEmpId,
                    decoration: const InputDecoration(labelText: 'Collaborateur à lier', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                    items: widget.employees
                        .map((e) => DropdownMenuItem(value: e['id'].toString(), child: Text('${e['full_name']} (${e['employee_matricule'] ?? ''})')))
                        .toList(),
                    onChanged: (v) => setSheet(() => selectedEmpId = v),
                  ),
                const SizedBox(height: 10),
                TextField(
                  controller: devIdCtrl,
                  decoration: const InputDecoration(labelText: 'Device ID scanné *', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: devModelCtrl,
                  decoration: const InputDecoration(labelText: 'Modèle (optionnel)', filled: true, fillColor: Color(0xFFF8FAFC), border: OutlineInputBorder()),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                    onPressed: binding
                        ? null
                        : () async {
                            if (selectedEmpId == null || devIdCtrl.text.trim().isEmpty) return;
                            setSheet(() => binding = true);
                            try {
                              await _api.reverseBindDevice(
                                orgId: widget.session.orgId,
                                employeeId: selectedEmpId!,
                                deviceId: devIdCtrl.text,
                                deviceModel: devModelCtrl.text,
                              );
                              if (ctx.mounted) Navigator.pop(ctx);
                              widget.onToast('✓ Smartphone lié et activé !');
                              await widget.onRefresh();
                            } catch (e) {
                              setSheet(() => binding = false);
                              widget.onToast(e.toString());
                            }
                          },
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
                    child: Text(binding ? 'Liaison...' : 'Lier & Activer ce Smartphone', style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  int? _guessColumnIndex(List<String> headers, List<String> keywords, {Set<int> exclude = const {}}) {
    for (int i = 0; i < headers.length; i++) {
      if (exclude.contains(i)) continue;
      final h = headers[i].toLowerCase().trim();
      for (final kw in keywords) {
        if (h == kw || h.contains(kw)) return i;
      }
    }
    return null;
  }

  Future<void> _openImportExcelModal() async {
    try {
      // Sur Android (OEM / SAF), FileType.custom échoue souvent sur les filtres MIME Excel/CSV :
      // on utilise FileType.any puis on vérifie l'extension et l'en-tête binaire (PK / BIFF).
      final picked = await FilePicker.pickFile(
        type: FileType.any,
      );
      if (picked == null) return;

      Uint8List bytes;
      try {
        bytes = await picked.readAsBytes();
      } catch (_) {
        if (picked.path == null || picked.path!.isEmpty) {
          widget.onToast('Impossible d\'accéder au contenu du fichier sélectionné.');
          return;
        }
        bytes = await File(picked.path!).readAsBytes();
      }
      if (bytes.isEmpty && picked.path != null && picked.path!.isNotEmpty) {
        bytes = await File(picked.path!).readAsBytes();
      }
      if (bytes.isEmpty) {
        widget.onToast('Le fichier sélectionné est vide.');
        return;
      }

      final fileName = picked.name;
      final dotIdx = fileName.lastIndexOf('.');
      final extFromName = dotIdx >= 0 ? fileName.substring(dotIdx + 1).toLowerCase().trim() : '';
      final ext = extFromName.isNotEmpty ? extFromName : (picked.extension ?? '').toLowerCase().trim();

      final bool isLegacyXls = bytes.length >= 4 &&
          bytes[0] == 0xD0 &&
          bytes[1] == 0xCF &&
          bytes[2] == 0x11 &&
          bytes[3] == 0xE0;
      if (isLegacyXls || ext == 'xls') {
        widget.onToast('Ancien format .xls (Excel 97-2003) non supporté : enregistrez-le en .xlsx ou .csv.');
        return;
      }

      final bool isXlsxZip = bytes.length >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4B;
      final List<List<String>> allRows = [];

      if (ext == 'csv' || ext == 'txt' || (!isXlsxZip && ext != 'xlsx')) {
        if (ext != 'csv' && ext != 'txt' && ext.isNotEmpty && ext != 'xlsx') {
          widget.onToast('Format ".$ext" non pris en charge. Choisissez un fichier .xlsx ou .csv.');
          return;
        }
        final content = utf8.decode(bytes, allowMalformed: true);
        final lines = const LineSplitter().convert(content);
        for (final line in lines) {
          if (line.trim().isEmpty) continue;
          final sep = line.contains(';') ? ';' : (line.contains('\t') ? '\t' : ',');
          allRows.add(line.split(sep).map((c) => c.trim().replaceAll('"', '')).toList());
        }
      } else {
        final workbook = xls.Excel.decodeBytes(bytes);
        if (workbook.tables.isNotEmpty) {
          final sheet = workbook.tables[workbook.tables.keys.first]!;
          for (int r = 0; r < sheet.maxRows; r++) {
            final vals = sheet.rows[r].map((c) => (c?.value?.toString() ?? '').trim()).toList();
            if (vals.any((v) => v.isNotEmpty)) {
              allRows.add(vals);
            }
          }
        }
      }

      if (allRows.length < 2) {
        widget.onToast('Fichier vide ou ne contenant qu\'une ligne d\'en-tête.');
        return;
      }

      int maxCols = 0;
      for (final r in allRows) {
        if (r.length > maxCols) maxCols = r.length;
      }
      if (maxCols == 0) {
        widget.onToast('Aucune colonne exploitable détectée.');
        return;
      }

      final rawHeaders = allRows.first;
      final headers = List<String>.generate(
        maxCols,
        (i) => (i < rawHeaders.length && rawHeaders[i].trim().isNotEmpty)
            ? rawHeaders[i].trim()
            : 'Colonne ${i + 1}',
      );
      final dataRows = allRows.skip(1).map((r) {
        return List<String>.generate(maxCols, (i) => i < r.length ? r[i] : '');
      }).where((r) => r.any((cell) => cell.isNotEmpty)).toList();

      if (dataRows.isEmpty) {
        widget.onToast('Aucune donnée collaborateur trouvée sous l\'en-tête.');
        return;
      }

      // Auto-détection intelligente des colonnes
      int? colNom = _guessColumnIndex(headers, ['nom complet', 'full_name', 'nom & prénom', 'nom et prénom', 'employé', 'collaborateur', 'nom']);
      int? colPrenom = _guessColumnIndex(headers, ['prénom', 'prenom', 'first_name', 'firstname'], exclude: {?colNom});
      if (colNom != null && headers[colNom].toLowerCase().contains('complet')) {
        colPrenom = null;
      }
      int? colMat = _guessColumnIndex(headers, ['matricule', 'mat', 'code', 'identifiant', 'id'], exclude: {?colNom, ?colPrenom});
      int? colPhone = _guessColumnIndex(headers, ['tél', 'tel', 'phone', 'mobile', 'whatsapp', 'contact', 'numéro', 'numero'], exclude: {?colNom, ?colPrenom, ?colMat});
      int? colRole = _guessColumnIndex(headers, ['rôle', 'role', 'poste', 'fonction', 'service', 'département'], exclude: {?colNom, ?colPrenom, ?colMat, ?colPhone});
      int? colSite = _guessColumnIndex(headers, ['site', 'agence', 'lieu', 'bureau', 'établissement', 'etablissement', 'ville'], exclude: {?colNom, ?colPrenom, ?colMat, ?colPhone, ?colRole});
      int? colSched = _guessColumnIndex(headers, ['couloir', 'horaire', 'planning', 'shift'], exclude: {?colNom, ?colPrenom, ?colMat, ?colPhone, ?colRole, ?colSite});

      String? selectedSiteId = widget.sites.isNotEmpty ? widget.sites.first['id'].toString() : null;
      String? selectedSchedId = widget.schedules.isNotEmpty ? widget.schedules.first['id'].toString() : null;
      bool importing = false;

      String? resolveSiteIdByName(String raw) {
        final q = raw.trim().toLowerCase();
        if (q.isEmpty) return null;
        for (final s in widget.sites) {
          final name = (s['name']?.toString() ?? '').toLowerCase();
          final city = (s['city']?.toString() ?? '').toLowerCase();
          if (name == q || city == q || name.contains(q) || (name.isNotEmpty && q.contains(name))) {
            return s['id'].toString();
          }
        }
        return null;
      }

      String? resolveSchedIdByName(String raw) {
        final q = raw.trim().toLowerCase();
        if (q.isEmpty) return null;
        for (final sc in widget.schedules) {
          final name = (sc['name']?.toString() ?? '').toLowerCase();
          if (name == q || name.contains(q) || (name.isNotEmpty && q.contains(name))) {
            return sc['id'].toString();
          }
        }
        return null;
      }

      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setSheet) {
            List<Map<String, dynamic>> buildMappedRows() {
              final out = <Map<String, dynamic>>[];
              for (int idx = 0; idx < dataRows.length; idx++) {
                final r = dataRows[idx];
                final nom = (colNom != null && colNom! < r.length) ? r[colNom!].trim() : '';
                final prenom = (colPrenom != null && colPrenom! < r.length) ? r[colPrenom!].trim() : '';
                final fullName = [nom, prenom].where((s) => s.isNotEmpty).join(' ').trim();
                if (fullName.isEmpty) continue;
                final mat = (colMat != null && colMat! < r.length && r[colMat!].trim().isNotEmpty)
                    ? r[colMat!].trim()
                    : 'MAT-${DateTime.now().year}-${101 + widget.employees.length + idx}';
                final phone = (colPhone != null && colPhone! < r.length) ? r[colPhone!].trim() : '';
                final role = (colRole != null && colRole! < r.length && r[colRole!].trim().isNotEmpty)
                    ? r[colRole!].trim()
                    : 'Collaborateur';
                final rawSiteText = (colSite != null && colSite! < r.length) ? r[colSite!].trim() : '';
                final rawSchedText = (colSched != null && colSched! < r.length) ? r[colSched!].trim() : '';
                final matchedSiteId = resolveSiteIdByName(rawSiteText) ?? selectedSiteId;
                final matchedSchedId = resolveSchedIdByName(rawSchedText) ?? selectedSchedId;
                final matchedSiteName = widget.sites.firstWhere(
                  (s) => s['id'].toString() == matchedSiteId,
                  orElse: () => {'name': 'Défaut'},
                )['name'];

                out.add({
                  'full_name': fullName,
                  'matricule': mat,
                  'phone': phone,
                  'role': role,
                  if (matchedSiteId != null) 'establishment_id': matchedSiteId,
                  if (matchedSchedId != null) 'schedule_id': matchedSchedId,
                  '_site_label': matchedSiteName,
                });
              }
              return out;
            }

            final mapped = buildMappedRows();
            final preview = mapped.take(3).toList();

            Widget colSelector(String label, int? value, ValueChanged<int?> onChanged, {bool required = false}) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: DropdownButtonFormField<int?>(
                  initialValue: value,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: required ? '$label *' : '$label (optionnel)',
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    if (!required) const DropdownMenuItem<int?>(value: null, child: Text('— Ignorer / Auto —')),
                    ...List.generate(
                      headers.length,
                      (i) => DropdownMenuItem<int?>(
                        value: i,
                        child: Text(
                          '${headers[i]} (ex: ${dataRows.first[i].isEmpty ? "vide" : dataRows.first[i]})',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                  onChanged: onChanged,
                ),
              );
            }

            return Padding(
              padding: EdgeInsets.fromLTRB(18, 16, 18, MediaQuery.of(ctx).viewInsets.bottom + 24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Mappage Intelligent Excel / CSV', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                              Text(
                                '${picked.name} • ${headers.length} colonnes, ${dataRows.length} lignes',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Color(0xFF64748B), fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, color: Color(0xFF1D4ED8))),
                      ],
                    ),
                    const SizedBox(height: 10),
                    colSelector('Nom / Nom complet', colNom, (v) => setSheet(() => colNom = v), required: true),
                    colSelector('Prénom (si colonne séparée)', colPrenom, (v) => setSheet(() => colPrenom = v)),
                    colSelector('Matricule', colMat, (v) => setSheet(() => colMat = v)),
                    colSelector('Téléphone / WhatsApp', colPhone, (v) => setSheet(() => colPhone = v)),
                    colSelector('Rôle / Poste', colRole, (v) => setSheet(() => colRole = v)),
                    if (widget.sites.isNotEmpty)
                      colSelector('Site / Affectation (par ligne)', colSite, (v) => setSheet(() => colSite = v)),
                    if (widget.schedules.isNotEmpty)
                      colSelector('Couloir horaire (par ligne)', colSched, (v) => setSheet(() => colSched = v)),
                    if (widget.sites.isNotEmpty) ...[
                      DropdownButtonFormField<String>(
                        initialValue: selectedSiteId,
                        decoration: const InputDecoration(labelText: 'Site d\'affectation par défaut', filled: true, fillColor: Color(0xFFF8FAFC), isDense: true, border: OutlineInputBorder()),
                        items: widget.sites.map((s) => DropdownMenuItem(value: s['id'].toString(), child: Text(s['name']?.toString() ?? 'Site'))).toList(),
                        onChanged: (v) => setSheet(() => selectedSiteId = v),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (widget.schedules.isNotEmpty) ...[
                      DropdownButtonFormField<String>(
                        initialValue: selectedSchedId,
                        decoration: const InputDecoration(labelText: 'Couloir horaire par défaut', filled: true, fillColor: Color(0xFFF8FAFC), isDense: true, border: OutlineInputBorder()),
                        items: widget.schedules.map((s) => DropdownMenuItem(value: s['id'].toString(), child: Text(s['name']?.toString() ?? 'Planning'))).toList(),
                        onChanged: (v) => setSheet(() => selectedSchedId = v),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFBFDBFE))),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('APERÇU (${mapped.length} PRÊT(S) À IMPORTER)', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF1D4ED8))),
                          const SizedBox(height: 4),
                          if (preview.isEmpty)
                            const Text('Sélectionnez la colonne contenant les noms.', style: TextStyle(fontSize: 11, color: Color(0xFF64748B)))
                          else
                            ...preview.map((p) => Text(
                                  '• ${p['full_name']}  |  ${p['matricule']}  |  ${p['_site_label'] ?? 'Site défaut'} (${p['role']})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                                )),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton.icon(
                        onPressed: (importing || mapped.isEmpty)
                            ? null
                            : () async {
                                setSheet(() => importing = true);
                                try {
                                  final count = await _api.bulkImportEmployees(
                                    orgId: widget.session.orgId,
                                    rows: mapped,
                                    establishmentId: selectedSiteId,
                                    scheduleId: selectedSchedId,
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  widget.onToast('✓ $count collaborateur(s) importé(s) avec succès !');
                                  await widget.onRefresh();
                                } catch (e) {
                                  setSheet(() => importing = false);
                                  widget.onToast('Erreur import : $e');
                                }
                              },
                        icon: const Icon(Icons.upload_file_rounded, size: 18),
                        label: Text(
                          importing ? 'Importation en cours...' : 'Importer ${mapped.length} collaborateur(s)',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    } catch (e) {
      widget.onToast('Erreur lecture fichier : $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = widget.employees.where((e) {
      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return (e['full_name']?.toString().toLowerCase().contains(q) ?? false) ||
          (e['employee_matricule']?.toString().toLowerCase().contains(q) ?? false) ||
          (e['phone']?.toString().contains(q) ?? false);
    }).toList();

    final admLabel = widget.admissionPolicy == 'OPEN'
        ? 'Mode Ouvert'
        : (widget.admissionPolicy == 'MODERATE' ? 'Approbation Manuelle' : 'Mode Strict');

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      physics: const BouncingScrollPhysics(),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Collaborateurs (${filtered.length})', style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14, fontWeight: FontWeight.w900)),
                const Text('Ajout, QR codes et liaison de smartphones', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
              ],
            ),
            ElevatedButton.icon(
              onPressed: () => _openEmployeeModal(),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Ajouter', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1D4ED8),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          onChanged: (v) => setState(() => _searchQuery = v),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search_rounded, size: 18),
            hintText: 'Rechercher par nom, matricule ou téléphone...',
            filled: true,
            fillColor: Colors.white,
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
          ),
        ),
        const SizedBox(height: 10),

        // Barre Import Excel / Scan Caméra / Kit Flash (Parité /maquette-gerant)
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _openImportExcelModal,
                icon: const Icon(Icons.table_view_rounded, size: 15),
                label: const Text('Import Excel', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 10)),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _openReverseScanModal,
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 15),
                label: const Text('Scan Caméra', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 10)),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: widget.onOpenFlashKit,
                icon: const Icon(Icons.flash_on_rounded, size: 15),
                label: const Text('Kit Flash', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD97706), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 10)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => BulkAssignSheet.show(
                  context,
                  session: widget.session,
                  employees: widget.employees,
                  sites: widget.sites,
                  schedules: widget.schedules,
                  onRefresh: widget.onRefresh,
                  onToast: widget.onToast,
                ),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                  decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFBFDBFE))),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.group_add_rounded, size: 15, color: Color(0xFF1D4ED8)),
                      SizedBox(width: 5),
                      Flexible(
                        child: Text('Affecter en masse', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF1D4ED8))),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: InkWell(
                onTap: widget.onOpenFlashKit,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE2E8F0))),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(child: Text(admLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)))),
                      const Text('Régler →', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF1D4ED8))),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        ...filtered.map((emp) {
          final empId = emp['id'].toString();
          final name = emp['full_name']?.toString() ?? 'Collaborateur';
          final mat = emp['employee_matricule']?.toString() ?? 'N/A';
          final enrolled = emp['is_enrolled'] == true;
          final hasDevice = (emp['bound_device_id']?.toString().isNotEmpty ?? false);
          final token = emp['enrollment_token']?.toString() ?? '';
          final siteName = (emp['pointage_establishments'] as Map<String, dynamic>?)?['name']?.toString() ?? 'Site Principal';
          final hasFace = (emp['face_embedding_vector']?.toString().isNotEmpty ?? false);

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFE2E8F0))),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: const Color(0xFF1D4ED8), borderRadius: BorderRadius.circular(14)),
                      child: Center(
                        child: Text(name.isNotEmpty ? name[0].toUpperCase() : 'E', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w900, fontSize: 13)),
                          Text(
                            '$mat • $siteName • ${hasFace ? 'Face ID actif' : 'Sans Face ID'}',
                            style: const TextStyle(color: Color(0xFF64748B), fontSize: 10.5, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: enrolled ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        enrolled ? 'Actif' : 'En attente',
                        style: TextStyle(
                          color: enrolled ? const Color(0xFF047857) : const Color(0xFFB45309),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (!enrolled)
                      _smallActionBtn('Approuver', Icons.check_circle_outline, const Color(0xFF059669), () async {
                        await _api.approvePendingEmployee(widget.session.orgId, empId, name);
                        widget.onToast('✓ Accès approuvé pour $name !');
                        await widget.onRefresh();
                      }),
                    _smallActionBtn('QR / PDF', Icons.qr_code_rounded, const Color(0xFF1D4ED8), () => _openQrModal(emp)),
                    _smallActionBtn('Code', Icons.copy_rounded, const Color(0xFF475569), () {
                      Clipboard.setData(ClipboardData(text: token));
                      widget.onToast('Code $token copié !');
                    }),
                    _smallActionBtn('Éditer', Icons.edit_rounded, const Color(0xFF475569), () => _openEmployeeModal(emp)),
                    if (hasDevice)
                      _smallActionBtn('Délier Tel', Icons.link_off_rounded, const Color(0xFFD97706), () async {
                        await _api.unbindDevice(widget.session.orgId, empId, name);
                        widget.onToast('Smartphone délié pour $name.');
                        await widget.onRefresh();
                      }),
                    _smallActionBtn('Reset Face', Icons.face_retouching_natural, const Color(0xFF7C3AED), () async {
                      await _api.resetFaceQuota(widget.session.orgId, empId, name);
                      widget.onToast('Quota Face ID réinitialisé (0/2).');
                      await widget.onRefresh();
                    }),
                    _smallActionBtn('Retirer', Icons.delete_outline_rounded, const Color(0xFFE11D48), () async {
                      await _api.archiveEmployee(widget.session.orgId, empId, name);
                      widget.onToast('$name archivé.');
                      await widget.onRefresh();
                    }),
                  ],
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _smallActionBtn(String label, IconData icon, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }
}
