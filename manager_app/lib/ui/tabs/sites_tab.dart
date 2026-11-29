import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:network_info_plus/network_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../services/manager_api_service.dart';

class SitesTab extends StatefulWidget {
  final ManagerSession session;
  final List<Map<String, dynamic>> sites;
  final Future<void> Function() onRefresh;
  final void Function(String msg) onToast;

  const SitesTab({
    super.key,
    required this.session,
    required this.sites,
    required this.onRefresh,
    required this.onToast,
  });

  @override
  State<SitesTab> createState() => _SitesTabState();
}

class _SitesTabState extends State<SitesTab> {
  final _api = ManagerApiService();
  String? _confirmDeleteId;

  Future<void> _openSiteModal([Map<String, dynamic>? site]) async {
    final nameCtrl = TextEditingController(text: site?['name']?.toString() ?? '');
    final cityCtrl = TextEditingController(text: site?['city']?.toString() ?? 'Principal');
    final latCtrl = TextEditingController(text: site?['latitude']?.toString() ?? '');
    final lonCtrl = TextEditingController(text: site?['longitude']?.toString() ?? '');
    final mapsCtrl = TextEditingController();
    final wifiSsidCtrl = TextEditingController(text: site?['wifi_ssid']?.toString() ?? '');
    final wifiBssids = List<String>.from(
      (site?['wifi_bssids'] as List<dynamic>? ?? []).map((e) => e.toString()),
    );
    int radius = (site?['radius_meters'] as num?)?.toInt() ?? 80;
    String gpsMode = 'current';
    bool busyGps = false;
    bool busyMaps = false;
    bool saving = false;
    String? statusNote;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          Future<void> calibrateGps() async {
            setSheetState(() {
              busyGps = true;
              statusNote = 'Acquisition satellite GPS haute précision...';
            });
            try {
              var perm = await Geolocator.checkPermission();
              if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
              if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
                throw Exception('Permission GPS refusée.');
              }
              final pos = await Geolocator.getCurrentPosition(
                locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 12)),
              );
              latCtrl.text = pos.latitude.toStringAsFixed(6);
              lonCtrl.text = pos.longitude.toStringAsFixed(6);
              setSheetState(() {
                busyGps = false;
                statusNote = '✓ Position GPS capturée (±${pos.accuracy.round()}m)';
              });
            } catch (e) {
              setSheetState(() {
                busyGps = false;
                statusNote = e.toString().replaceAll('Exception: ', '');
              });
            }
          }

          Future<void> resolveMaps() async {
            final raw = mapsCtrl.text.trim();
            if (raw.isEmpty) return;
            final directMatch = RegExp(r'(-?\d{1,2}\.\d+)[,\s]+(-?\d{1,3}\.\d+)').firstMatch(raw);
            if (directMatch != null) {
              latCtrl.text = double.parse(directMatch.group(1)!).toStringAsFixed(6);
              lonCtrl.text = double.parse(directMatch.group(2)!).toStringAsFixed(6);
              setSheetState(() => statusNote = '✓ Coordonnées extraites directement.');
              return;
            }
            setSheetState(() {
              busyMaps = true;
              statusNote = 'Analyse du lien Google Maps...';
            });
            try {
              final res = await _api.resolveMapsUrl(raw);
              if (res['success'] == true && res['lat'] != null && res['lon'] != null) {
                latCtrl.text = (res['lat'] as num).toDouble().toStringAsFixed(6);
                lonCtrl.text = (res['lon'] as num).toDouble().toStringAsFixed(6);
                setSheetState(() {
                  busyMaps = false;
                  statusNote = '✓ Coordonnées extraites du lien Maps !';
                });
              } else {
                setSheetState(() {
                  busyMaps = false;
                  statusNote = res['error']?.toString() ?? 'Lien Maps non reconnu.';
                });
              }
            } catch (e) {
              setSheetState(() {
                busyMaps = false;
                statusNote = 'Erreur lecture Maps : $e';
              });
            }
          }

          Future<void> captureWifi() async {
            try {
              await Permission.locationWhenInUse.request();
              final info = NetworkInfo();
              final rawName = await info.getWifiName();
              final bssid = await info.getWifiBSSID();
              final cleanName = rawName?.replaceAll('"', '').trim();
              if (cleanName != null && cleanName.isNotEmpty) wifiSsidCtrl.text = cleanName;
              if (bssid != null && bssid.isNotEmpty && !wifiBssids.contains(bssid)) {
                wifiBssids.add(bssid);
              }
              setSheetState(() {
                statusNote = (cleanName != null || bssid != null)
                    ? '✓ Box Wi-Fi capturée : ${cleanName ?? ''} (${bssid ?? 'BSSID OK'})'
                    : 'Aucun Wi-Fi connecté détecté sur ce téléphone.';
              });
            } catch (e) {
              setSheetState(() => statusNote = 'Lecture Wi-Fi impossible : $e');
            }
          }

          return Padding(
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
                        site != null ? 'Modifier / Calibrer le Site' : 'Nouveau Site & Géofencing',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded, color: Color(0xFF1D4ED8)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nom du site *',
                      filled: true,
                      fillColor: Color(0xFFF8FAFC),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: cityCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Ville / Quartier',
                            filled: true,
                            fillColor: Color(0xFFF8FAFC),
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: [30, 50, 80, 100, 150, 250].contains(radius) ? radius : 80,
                          decoration: const InputDecoration(
                            labelText: 'Rayon GPS',
                            filled: true,
                            fillColor: Color(0xFFF8FAFC),
                            border: OutlineInputBorder(),
                          ),
                          items: const [30, 50, 80, 100, 150, 250]
                              .map((r) => DropdownMenuItem(value: r, child: Text('$r mètres')))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setSheetState(() => radius = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // 2 modes GPS (Ma position / Personnalisée)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('POSITION GPS DU SITE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF1E3A8A))),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => setSheetState(() => gpsMode = 'current'),
                                icon: const Icon(Icons.my_location_rounded, size: 15),
                                label: const Text('Ma position', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: gpsMode == 'current' ? Colors.white : Colors.transparent,
                                  side: BorderSide(color: gpsMode == 'current' ? const Color(0xFF1D4ED8) : const Color(0xFFCBD5E1)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => setSheetState(() => gpsMode = 'custom'),
                                icon: const Icon(Icons.link_rounded, size: 15),
                                label: const Text('Personnalisée', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: gpsMode == 'custom' ? Colors.white : Colors.transparent,
                                  side: BorderSide(color: gpsMode == 'custom' ? const Color(0xFF1D4ED8) : const Color(0xFFCBD5E1)),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (gpsMode == 'current')
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: busyGps ? null : calibrateGps,
                              icon: const Icon(Icons.gps_fixed_rounded, size: 16),
                              label: Text(busyGps ? 'Affinement satellite...' : 'Caler ma Position GPS Actuelle'),
                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
                            ),
                          )
                        else
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: mapsCtrl,
                                  decoration: const InputDecoration(
                                    hintText: 'Lien Maps ou Lat, Lon',
                                    filled: true,
                                    fillColor: Colors.white,
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              ElevatedButton(
                                onPressed: busyMaps ? null : resolveMaps,
                                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4F46E5), foregroundColor: Colors.white),
                                child: Text(busyMaps ? '...' : 'Extraire'),
                              ),
                            ],
                          ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: latCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                                decoration: const InputDecoration(labelText: 'Latitude', filled: true, fillColor: Colors.white, isDense: true, border: OutlineInputBorder()),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: lonCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                                decoration: const InputDecoration(labelText: 'Longitude', filled: true, fillColor: Colors.white, isDense: true, border: OutlineInputBorder()),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: wifiSsidCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Box Wi-Fi autorisée (SSID)',
                            filled: true,
                            fillColor: Color(0xFFF8FAFC),
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        onPressed: captureWifi,
                        icon: const Icon(Icons.wifi_rounded, size: 15),
                        label: const Text('Capter'),
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                      ),
                    ],
                  ),
                  if (wifiBssids.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('BSSID enregistrés : ${wifiBssids.join(", ")}', style: const TextStyle(fontSize: 10.5, color: Color(0xFF475569), fontFamily: 'monospace')),
                    ),

                  if (statusNote != null) ...[
                    const SizedBox(height: 8),
                    Text(statusNote!, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF1D4ED8))),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton(
                      onPressed: saving
                          ? null
                          : () async {
                              final lat = double.tryParse(latCtrl.text.trim().replaceAll(',', '.'));
                              final lon = double.tryParse(lonCtrl.text.trim().replaceAll(',', '.'));
                              if (nameCtrl.text.trim().isEmpty || lat == null || lon == null) {
                                setSheetState(() => statusNote = 'Nom du site, latitude et longitude requis.');
                                return;
                              }
                              setSheetState(() => saving = true);
                              try {
                                await _api.saveSite(
                                  orgId: widget.session.orgId,
                                  siteId: site?['id']?.toString(),
                                  name: nameCtrl.text,
                                  city: cityCtrl.text,
                                  latitude: lat,
                                  longitude: lon,
                                  radiusMeters: radius,
                                  wifiSsid: wifiSsidCtrl.text,
                                  wifiBssids: wifiBssids,
                                );
                                if (ctx.mounted) Navigator.pop(ctx);
                                widget.onToast(site != null ? '✓ Site mis à jour !' : '✓ Nouveau site créé !');
                                await widget.onRefresh();
                              } catch (e) {
                                setSheetState(() {
                                  saving = false;
                                  statusNote = e.toString().replaceAll('Exception: ', '');
                                });
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1D4ED8),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: Text(saving ? 'Enregistrement...' : 'Enregistrer ce Site', style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
                Text(
                  'Sites & Géofencing (${widget.sites.length})',
                  style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14, fontWeight: FontWeight.w900),
                ),
                const Text(
                  'Périmètres satellite WGS84 et box Wi-Fi',
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 11),
                ),
              ],
            ),
            ElevatedButton.icon(
              onPressed: () => _openSiteModal(),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Créer Site', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1D4ED8),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        ...widget.sites.map((site) {
          final siteId = site['id'].toString();
          final lat = (site['latitude'] as num?)?.toStringAsFixed(6) ?? '0.000000';
          final lon = (site['longitude'] as num?)?.toStringAsFixed(6) ?? '0.000000';
          final rad = site['radius_meters'] ?? 80;
          final wifi = site['wifi_ssid']?.toString();
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(14)),
                      child: const Icon(Icons.apartment_rounded, color: Color(0xFF1D4ED8), size: 22),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(site['name']?.toString() ?? 'Site', style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w900, fontSize: 13.5)),
                          Text('${site['city'] ?? 'Principal'} • Rayon ${rad}m', style: const TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFA7F3D0))),
                      child: const Text('Actif', style: TextStyle(color: Color(0xFF047857), fontSize: 10, fontWeight: FontWeight.w900)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE2E8F0))),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('GPS WGS84 :', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                          Text('$lat°, $lon°', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, fontSize: 11, color: Color(0xFF0F172A))),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Box Wi-Fi :', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                          Text(wifi != null && wifi.isNotEmpty ? wifi : 'Aucun Wi-Fi requis', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: Color(0xFF0F172A))),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (_confirmDeleteId == siteId)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFFFF1F2), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFFECDD3))),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Supprimer ce site ?', style: TextStyle(color: Color(0xFF9F1239), fontWeight: FontWeight.w800, fontSize: 12)),
                        Row(
                          children: [
                            ElevatedButton(
                              onPressed: () async {
                                await _api.deleteSite(widget.session.orgId, siteId, site['name']?.toString() ?? 'Site');
                                setState(() => _confirmDeleteId = null);
                                widget.onToast('Site archivé.');
                                await widget.onRefresh();
                              },
                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE11D48), foregroundColor: Colors.white, minimumSize: const Size(0, 32)),
                              child: const Text('Confirmer', style: TextStyle(fontSize: 11)),
                            ),
                            const SizedBox(width: 6),
                            OutlinedButton(
                              onPressed: () => setState(() => _confirmDeleteId = null),
                              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 32)),
                              child: const Text('Annuler', style: TextStyle(fontSize: 11)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _openSiteModal(site),
                          icon: const Icon(Icons.edit_location_alt_rounded, size: 15, color: Color(0xFF1D4ED8)),
                          label: const Text('Modifier / Calibrer', style: TextStyle(color: Color(0xFF0F172A), fontSize: 11.5, fontWeight: FontWeight.w800)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFF1F5F9),
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => setState(() => _confirmDeleteId = siteId),
                        icon: const Icon(Icons.delete_outline_rounded, size: 15, color: Color(0xFFBE123C)),
                        label: const Text('Supprimer', style: TextStyle(color: Color(0xFFBE123C), fontSize: 11.5, fontWeight: FontWeight.w800)),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: const Color(0xFFFFF1F2),
                          side: const BorderSide(color: Color(0xFFFECDD3)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          );
        }),
      ],
    );
  }
}
