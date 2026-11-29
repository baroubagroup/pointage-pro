import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Lecteur `.xlsx` & `.csv` natif sans dépendance à `package:excel`.
///
/// Lit uniquement `xl/sharedStrings.xml`, `xl/workbook.xml` (si présent) et
/// la première feuille de calcul (`sheet1.xml` ou cible résolue), en ignorant
/// complètement `xl/styles.xml` afin d'éviter les crashs `custom numFmtId` ou
/// `Bad state` sur les fichiers exportés depuis Excel, WPS, Google Sheets ou RH.
class XlsxReaderService {
  /// Extrait toutes les lignes non vides sous forme de listes de chaînes.
  static List<List<String>> readSpreadsheetRows(Uint8List bytes, String extension) {
    final ext = extension.toLowerCase();
    final bool isZip = bytes.length >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4B;

    if (ext == 'csv' || ext == 'txt' || (!isZip && ext != 'xlsx')) {
      if (ext != 'csv' && ext != 'txt' && ext.isNotEmpty && ext != 'xlsx') {
        throw FormatException('Format ".$ext" non pris en charge. Choisissez un fichier .xlsx ou .csv.');
      }
      return _parseCsv(bytes);
    }

    if (!isZip) {
      throw const FormatException('Fichier .xlsx invalide ou corrompu (signature ZIP absente).');
    }

    return _parseXlsx(bytes);
  }

  static List<List<String>> _parseCsv(Uint8List bytes) {
    final content = utf8.decode(bytes, allowMalformed: true);
    final lines = const LineSplitter().convert(content);
    final rows = <List<String>>[];

    for (final rawLine in lines) {
      if (rawLine.trim().isEmpty) continue;
      final sep = _detectCsvSeparator(rawLine);
      rows.add(_splitCsvLine(rawLine, sep));
    }
    return rows;
  }

  static String _detectCsvSeparator(String line) {
    int semis = 0, tabs = 0, commas = 0;
    bool inQuotes = false;
    for (int i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        inQuotes = !inQuotes;
      } else if (!inQuotes) {
        if (ch == ';') semis++;
        if (ch == '\t') tabs++;
        if (ch == ',') commas++;
      }
    }
    if (tabs > semis && tabs >= commas) return '\t';
    if (semis >= commas) return ';';
    return ',';
  }

  static List<String> _splitCsvLine(String line, String sep) {
    final result = <String>[];
    final buf = StringBuffer();
    bool inQuotes = false;

    for (int i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == sep && !inQuotes) {
        result.add(buf.toString().trim());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    result.add(buf.toString().trim());
    return result;
  }

  static List<List<String>> _parseXlsx(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes, verify: false);
    final filesByPath = <String, ArchiveFile>{};
    for (final f in archive.files) {
      if (!f.isFile) continue;
      filesByPath[f.name.replaceAll('\\', '/').toLowerCase()] = f;
    }

    final sharedStrings = _readSharedStrings(filesByPath['xl/sharedstrings.xml']);
    final sheetPath = _resolveFirstWorksheetPath(filesByPath);
    final sheetFile = filesByPath[sheetPath];
    if (sheetFile == null) {
      throw const FormatException('Aucune feuille de calcul détectée dans ce fichier .xlsx.');
    }

    final xmlBytes = _fileBytes(sheetFile);
    final doc = XmlDocument.parse(utf8.decode(xmlBytes, allowMalformed: true));

    final rows = <List<String>>[];
    for (final rowEl in doc.findAllElements('row')) {
      final cellsByCol = <int, String>{};
      int nextFallbackCol = 0;
      int maxColIndex = -1;

      for (final cellEl in rowEl.findElements('c')) {
        final ref = cellEl.getAttribute('r');
        final colIndex = (ref != null && ref.isNotEmpty) ? _columnIndexFromRef(ref) : nextFallbackCol;
        nextFallbackCol = colIndex + 1;

        final value = _extractCellText(cellEl, sharedStrings).trim();
        if (value.isNotEmpty) {
          cellsByCol[colIndex] = value;
          if (colIndex > maxColIndex) maxColIndex = colIndex;
        }
      }

      if (maxColIndex < 0 || cellsByCol.isEmpty) continue;
      final rowValues = List<String>.generate(maxColIndex + 1, (i) => cellsByCol[i] ?? '');
      if (rowValues.any((v) => v.isNotEmpty)) {
        rows.add(rowValues);
      }
    }

    return rows;
  }

  static List<String> _readSharedStrings(ArchiveFile? file) {
    if (file == null) return const [];
    final doc = XmlDocument.parse(utf8.decode(_fileBytes(file), allowMalformed: true));
    final strings = <String>[];
    for (final si in doc.findAllElements('si')) {
      final buf = StringBuffer();
      for (final t in si.findAllElements('t')) {
        buf.write(t.innerText);
      }
      strings.add(buf.toString());
    }
    return strings;
  }

  static String _resolveFirstWorksheetPath(Map<String, ArchiveFile> filesByPath) {
    final workbookFile = filesByPath['xl/workbook.xml'];
    final relsFile = filesByPath['xl/_rels/workbook.xml.rels'];

    if (workbookFile != null && relsFile != null) {
      try {
        final wbDoc = XmlDocument.parse(utf8.decode(_fileBytes(workbookFile), allowMalformed: true));
        final sheets = wbDoc.findAllElements('sheet').toList();
        if (sheets.isNotEmpty) {
          final firstSheet = sheets.first;
          String? rId;
          for (final attr in firstSheet.attributes) {
            if (attr.name.local == 'id') {
              rId = attr.value;
              break;
            }
          }
          if (rId != null) {
            final relsDoc = XmlDocument.parse(utf8.decode(_fileBytes(relsFile), allowMalformed: true));
            for (final rel in relsDoc.findAllElements('Relationship')) {
              if (rel.getAttribute('Id') == rId) {
                var target = (rel.getAttribute('Target') ?? '').replaceAll('\\', '/');
                if (target.startsWith('/')) target = target.substring(1);
                if (!target.toLowerCase().startsWith('xl/')) {
                  target = 'xl/$target';
                }
                final normalized = target.toLowerCase();
                if (filesByPath.containsKey(normalized)) {
                  return normalized;
                }
              }
            }
          }
        }
      } catch (_) {
        // Repli automatique sur sheet1.xml ci-dessous
      }
    }

    if (filesByPath.containsKey('xl/worksheets/sheet1.xml')) {
      return 'xl/worksheets/sheet1.xml';
    }
    for (final key in filesByPath.keys) {
      if (key.startsWith('xl/worksheets/') && key.endsWith('.xml')) {
        return key;
      }
    }
    return 'xl/worksheets/sheet1.xml';
  }

  static String _extractCellText(XmlElement cellEl, List<String> sharedStrings) {
    final type = cellEl.getAttribute('t') ?? '';
    if (type == 'inlineStr') {
      final isEl = cellEl.findElements('is').firstOrNull;
      if (isEl == null) return '';
      return isEl.findAllElements('t').map((e) => e.innerText).join();
    }

    final vEl = cellEl.findElements('v').firstOrNull;
    if (vEl == null) return '';
    final raw = vEl.innerText;

    if (type == 's') {
      final idx = int.tryParse(raw.trim());
      if (idx != null && idx >= 0 && idx < sharedStrings.length) {
        return sharedStrings[idx];
      }
      return '';
    }
    if (type == 'b') {
      return raw.trim() == '1' ? 'OUI' : 'NON';
    }
    return raw;
  }

  static int _columnIndexFromRef(String ref) {
    int col = 0;
    for (int i = 0; i < ref.length; i++) {
      final code = ref.codeUnitAt(i);
      if (code >= 65 && code <= 90) {
        col = col * 26 + (code - 64);
      } else if (code >= 97 && code <= 122) {
        col = col * 26 + (code - 96);
      } else {
        break;
      }
    }
    return col > 0 ? col - 1 : 0;
  }

  static Uint8List _fileBytes(ArchiveFile file) {
    final content = file.content;
    if (content is Uint8List) return content;
    if (content is List<int>) return Uint8List.fromList(content);
    return Uint8List(0);
  }
}
