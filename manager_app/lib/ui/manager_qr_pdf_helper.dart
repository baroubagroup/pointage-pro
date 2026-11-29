import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

class ManagerQrPdfHelper {
  static String buildEmployeeJoinUrl({
    required String apiBaseUrl,
    required String orgCode,
    required String token,
  }) {
    final cleanBase = apiBaseUrl.endsWith('/') ? apiBaseUrl.substring(0, apiBaseUrl.length - 1) : apiBaseUrl;
    return '$cleanBase/rejoindre?org=${Uri.encodeQueryComponent(orgCode)}&token=${Uri.encodeQueryComponent(token)}';
  }

  static String buildOrgFlashJoinUrl({
    required String apiBaseUrl,
    required String orgCode,
  }) {
    final cleanBase = apiBaseUrl.endsWith('/') ? apiBaseUrl.substring(0, apiBaseUrl.length - 1) : apiBaseUrl;
    return '$cleanBase/rejoindre?org=${Uri.encodeQueryComponent(orgCode)}';
  }

  static Future<void> openWhatsAppInvite({
    String? phone,
    required String orgName,
    required String orgCode,
    required String fullName,
    required String matricule,
    required String siteName,
    required String token,
    required String joinUrl,
  }) async {
    final msg =
        'Bonjour $fullName,\n\nVotre accès Watillo ($orgName) est prêt pour le site "$siteName".\n\n'
        '• Matricule : $matricule\n'
        '• Code d\'activation : $token\n'
        '• Lien d\'activation directe : $joinUrl\n\n'
        'Ouvrez le lien ou scannez votre QR Code dans Watillo.';
    final cleanPhone = (phone ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    final uri = cleanPhone.length >= 6
        ? Uri.parse('https://wa.me/$cleanPhone?text=${Uri.encodeComponent(msg)}')
        : Uri.parse('https://wa.me/?text=${Uri.encodeComponent(msg)}');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  static Future<void> shareA4PosterPdf({
    required BuildContext context,
    required String orgName,
    required String orgCode,
    required String qrPayload,
    String? employeeName,
    String? matricule,
    String? token,
  }) async {
    final doc = pw.Document();
    final isPersonal = employeeName != null && employeeName.isNotEmpty;

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (ctx) => pw.Container(
          padding: const pw.EdgeInsets.all(28),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColor.fromHex('#1D4ED8'), width: 3),
            borderRadius: pw.BorderRadius.circular(18),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: pw.BoxDecoration(
                  color: PdfColor.fromHex('#1D4ED8'),
                  borderRadius: pw.BorderRadius.circular(12),
                ),
                child: pw.Text(
                  'WATILLO • POINTAGE BIOMÉTRIQUE CERTIFIÉ',
                  style: pw.TextStyle(color: PdfColors.white, fontSize: 12, fontWeight: pw.FontWeight.bold),
                ),
              ),
              pw.SizedBox(height: 18),
              pw.Text(
                orgName,
                style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#0F172A')),
              ),
              pw.SizedBox(height: 6),
              pw.Text(
                isPersonal
                    ? 'Badge d\'Activation Individuel — $employeeName'
                    : 'Affiche d\'Enrôlement Flash Équipe',
                style: pw.TextStyle(fontSize: 14, color: PdfColor.fromHex('#475569')),
              ),
              pw.SizedBox(height: 24),
              pw.BarcodeWidget(
                barcode: pw.Barcode.qrCode(),
                data: qrPayload,
                width: 240,
                height: 240,
              ),
              pw.SizedBox(height: 22),
              pw.Container(
                padding: const pw.EdgeInsets.all(14),
                decoration: pw.BoxDecoration(
                  color: PdfColor.fromHex('#F8FAFC'),
                  borderRadius: pw.BorderRadius.circular(12),
                  border: pw.Border.all(color: PdfColor.fromHex('#CBD5E1')),
                ),
                child: pw.Column(
                  children: [
                    pw.Text(
                      'Code Entreprise : $orgCode',
                      style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#1D4ED8')),
                    ),
                    if (isPersonal && matricule != null) ...[
                      pw.SizedBox(height: 4),
                      pw.Text('Matricule : $matricule', style: const pw.TextStyle(fontSize: 13)),
                    ],
                    if (isPersonal && token != null) ...[
                      pw.SizedBox(height: 4),
                      pw.Text('Jeton personnel : $token', style: const pw.TextStyle(fontSize: 12)),
                    ],
                  ],
                ),
              ),
              pw.Spacer(),
              pw.Text(
                '1. Téléchargez Watillo  •  2. Scannez ce QR Code  •  3. Enregistrez votre Face ID en direct',
                style: pw.TextStyle(fontSize: 11, color: PdfColor.fromHex('#64748B')),
                textAlign: pw.TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );

    final bytes = await doc.save();
    await Printing.sharePdf(
      bytes: bytes,
      filename: isPersonal ? 'Watillo_QR_${matricule ?? "Agent"}.pdf' : 'Watillo_Affiche_A4_$orgCode.pdf',
    );
  }
}
