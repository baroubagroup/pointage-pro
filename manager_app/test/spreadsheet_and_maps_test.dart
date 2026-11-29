import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watillo_gerant/services/maps_link_resolver.dart';
import 'package:watillo_gerant/services/xlsx_reader_service.dart';

Uint8List _buildSyntheticXlsxWithCustomStyles() {
  final archive = Archive();

  void addXml(String path, String xml) {
    final data = utf8.encode(xml);
    archive.addFile(ArchiveFile(path, data.length, data));
  }

  // Intentionally include custom numFmtId values that crash package:excel (e.g. 164, 100)
  addXml(
    'xl/styles.xml',
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<numFmts count="2"><numFmt numFmtId="164" formatCode="@"/><numFmt numFmtId="100" formatCode="0.00"/></numFmts>'
    '</styleSheet>',
  );

  addXml(
    'xl/sharedStrings.xml',
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="4" uniqueCount="4">'
    '<si><t>Nom Complet</t></si>'
    '<si><r><t>Matri</t></r><r><t>cule</t></r></si>'
    '<si><t>Site</t></si>'
    '<si><t>Amadou Traore</t></si>'
    '</sst>',
  );

  addXml(
    'xl/workbook.xml',
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
    '<sheets><sheet name="Personnel" sheetId="1" r:id="rId1"/></sheets>'
    '</workbook>',
  );

  addXml(
    'xl/_rels/workbook.xml.rels',
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
    '</Relationships>',
  );

  addXml(
    'xl/worksheets/sheet1.xml',
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<sheetData>'
    '<row r="1">'
    '<c r="A1" t="s"><v>0</v></c>'
    '<c r="B1" t="s"><v>1</v></c>'
    '<c r="D1" t="s"><v>2</v></c>'
    '</row>'
    '<row r="2">'
    '<c r="A2" t="s"><v>3</v></c>'
    '<c r="B2" t="inlineStr"><is><t>MAT-007</t></is></c>'
    '<c r="D2" t="inlineStr"><is><t>Siège</t></is></c>'
    '</row>'
    '</sheetData>'
    '</worksheet>',
  );

  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

void main() {
  test('XlsxReaderService decodes xlsx with custom numFmtId and sparse columns cleanly', () {
    final bytes = _buildSyntheticXlsxWithCustomStyles();
    final rows = XlsxReaderService.readSpreadsheetRows(bytes, 'xlsx');
    expect(rows.length, 2);
    expect(rows[0], ['Nom Complet', 'Matricule', '', 'Site']);
    expect(rows[1], ['Amadou Traore', 'MAT-007', '', 'Siège']);
  });

  test('XlsxReaderService decodes quoted CSV rows cleanly', () {
    final csvBytes = Uint8List.fromList(utf8.encode('Nom;Téléphone;Site\n"Sako, Paul";+22670000001;Siège\n'));
    final rows = XlsxReaderService.readSpreadsheetRows(csvBytes, 'csv');
    expect(rows.length, 2);
    expect(rows[1], ['Sako, Paul', '+22670000001', 'Siège']);
  });

  test('MapsLinkResolver extracts coordinates from various Google Maps URL formats', () {
    final c1 = MapsLinkResolver.extractCoords('https://www.google.com/maps/place/Test/@11.177123,-4.297912,17z');
    expect(c1?.lat, 11.177123);
    expect(c1?.lon, -4.297912);

    final c2 = MapsLinkResolver.extractCoords('https://www.google.com/maps/place/Test/data=!3d12.371427!4d-1.519660');
    expect(c2?.lat, 12.371427);
    expect(c2?.lon, -1.51966);

    final c3 = MapsLinkResolver.extractCoords('https://maps.google.com/?q=11.1771%2C-4.2979');
    expect(c3?.lat, 11.1771);
    expect(c3?.lon, -4.2979);

    final c4 = MapsLinkResolver.extractCoords('12.3686, -1.5275');
    expect(c4?.lat, 12.3686);
    expect(c4?.lon, -1.5275);
  });
}
