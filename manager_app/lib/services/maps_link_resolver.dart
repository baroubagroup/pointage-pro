import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

/// Résout localement sur smartphone les coordonnées GPS depuis n'importe quel
/// lien Google Maps (lien complet, coordonnées brutes, ou lien court
/// `maps.app.goo.gl/...` / `goo.gl/maps/...`) sans dépendre d'un backend tiers.
class MapsLinkResolver {
  static final List<RegExp> _coordPatterns = [
    RegExp(r'@(-?\d{1,2}\.\d+),\s*(-?\d{1,3}\.\d+)'),
    RegExp(r'!3d(-?\d{1,2}\.\d+)!4d(-?\d{1,3}\.\d+)'),
    RegExp(r'[?&](?:q|ll|center|sll|destination)=(-?\d{1,2}\.\d+)(?:,|%2C|\s+)(-?\d{1,3}\.\d+)', caseSensitive: false),
    RegExp(r'/search/(-?\d{1,2}\.\d+)(?:,|%2C|\s+)(-?\d{1,3}\.\d+)', caseSensitive: false),
    RegExp(r'geo:(-?\d{1,2}\.\d+),(-?\d{1,3}\.\d+)'),
    RegExp(r'(-?\d{1,2}\.\d{4,})\s*,\s*(-?\d{1,3}\.\d{4,})'),
  ];

  static ({double lat, double lon})? extractCoords(String raw) {
    final decoded = Uri.decodeFull(raw);
    for (final text in [raw, decoded]) {
      for (final pattern in _coordPatterns) {
        final match = pattern.firstMatch(text);
        if (match == null) continue;
        final lat = double.tryParse(match.group(1) ?? '');
        final lon = double.tryParse(match.group(2) ?? '');
        if (lat != null && lon != null && lat.abs() <= 90.0 && lon.abs() <= 180.0) {
          return (
            lat: double.parse(lat.toStringAsFixed(6)),
            lon: double.parse(lon.toStringAsFixed(6)),
          );
        }
      }
    }
    return null;
  }

  /// Extrait une éventuelle URL HTTPS collée avec du texte Google Maps
  /// (ex: "Maquis Chez Tantie https://maps.app.goo.gl/xxxx").
  static String _extractUrlToken(String input) {
    final match = RegExp(r'https?://[^\s]+', caseSensitive: false).firstMatch(input.trim());
    return match != null ? match.group(0)! : input.trim();
  }

  static Future<Map<String, dynamic>> resolve(
    String inputUrl, {
    String? backendBaseUrl,
  }) async {
    final trimmed = inputUrl.trim();
    if (trimmed.isEmpty) {
      return {'success': false, 'error': 'Lien ou coordonnées vides.'};
    }

    // 1. Extraction directe si coordonnées déjà présentes dans le lien
    final direct = extractCoords(trimmed);
    if (direct != null) {
      return {'success': true, 'lat': direct.lat, 'lon': direct.lon, 'source': 'direct'};
    }

    final urlStr = _extractUrlToken(trimmed);
    final parsed = Uri.tryParse(urlStr);
    if (parsed == null || !parsed.hasScheme || (parsed.scheme != 'https' && parsed.scheme != 'http')) {
      return {'success': false, 'error': 'Format non reconnu. Collez un lien Google Maps ou "lat, lon".'};
    }

    // 2. Résolution native sur téléphone via suivi manuel des redirections HTTP
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 7);
    try {
      Uri current = parsed;
      String? lastBody;

      for (int hop = 0; hop < 8; hop++) {
        final req = await client.getUrl(current).timeout(const Duration(seconds: 7));
        req.followRedirects = false;
        req.headers.set(
          HttpHeaders.userAgentHeader,
          'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
        );
        req.headers.set(HttpHeaders.acceptLanguageHeader, 'fr-FR,fr;q=0.9,en;q=0.8');

        final resp = await req.close().timeout(const Duration(seconds: 7));
        final location = resp.headers.value(HttpHeaders.locationHeader);

        if (location != null && location.isNotEmpty) {
          final locCoords = extractCoords(location);
          if (locCoords != null) {
            await resp.drain<void>();
            return {
              'success': true,
              'lat': locCoords.lat,
              'lon': locCoords.lon,
              'resolvedUrl': location,
              'source': 'native_redirect',
            };
          }
          await resp.drain<void>();
          current = current.resolve(location);
          final nextCoords = extractCoords(current.toString());
          if (nextCoords != null) {
            return {
              'success': true,
              'lat': nextCoords.lat,
              'lon': nextCoords.lon,
              'resolvedUrl': current.toString(),
              'source': 'native_redirect',
            };
          }
          continue;
        }

        // Réponse finale (200 OK ou consentement) : inspecter le corps HTML
        final bytes = await resp.fold<List<int>>([], (acc, chunk) {
          if (acc.length < 250000) acc.addAll(chunk);
          return acc;
        });
        lastBody = utf8.decode(bytes, allowMalformed: true);
        break;
      }

      if (lastBody != null && lastBody.isNotEmpty) {
        final htmlCoords = extractCoords(lastBody);
        if (htmlCoords != null) {
          return {
            'success': true,
            'lat': htmlCoords.lat,
            'lon': htmlCoords.lon,
            'resolvedUrl': current.toString(),
            'source': 'native_html',
          };
        }

        // Format Google App Initialization State: [null,null,-4.2979,11.1771] ou [lat,lon] dans meta/JSON
        final stateMatch = RegExp(
          r'staticmap\?center=(-?\d{1,2}\.\d+)(?:%2C|,)(-?\d{1,3}\.\d+)',
          caseSensitive: false,
        ).firstMatch(lastBody);
        if (stateMatch != null) {
          final lat = double.tryParse(stateMatch.group(1) ?? '');
          final lon = double.tryParse(stateMatch.group(2) ?? '');
          if (lat != null && lon != null && lat.abs() <= 90 && lon.abs() <= 180) {
            return {
              'success': true,
              'lat': double.parse(lat.toStringAsFixed(6)),
              'lon': double.parse(lon.toStringAsFixed(6)),
              'source': 'native_staticmap',
            };
          }
        }
      }
    } catch (_) {
      // On tente le fallback backend ci-dessous
    } finally {
      client.close(force: true);
    }

    // 3. Fallback backend si disponible
    if (backendBaseUrl != null && backendBaseUrl.isNotEmpty) {
      try {
        final resp = await http
            .get(Uri.parse('$backendBaseUrl/api/maps/resolve?url=${Uri.encodeQueryComponent(urlStr)}'))
            .timeout(const Duration(seconds: 7));
        if (resp.statusCode >= 200 && resp.statusCode < 300) {
          final decoded = Map<String, dynamic>.from(jsonDecode(resp.body));
          if (decoded['success'] == true) {
            return decoded;
          }
        }
      } catch (_) {}
    }

    return {
      'success': false,
      'error': 'Impossible d\'extraire la position GPS depuis ce lien. Vérifiez la connexion ou ouvrez le point dans Google Maps et copiez ses coordonnées (ex: 11.1771, -4.2979).',
    };
  }
}
