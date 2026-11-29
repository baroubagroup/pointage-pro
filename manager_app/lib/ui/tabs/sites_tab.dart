import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:network_info_plus/network_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../services/manager_api_service.dart';
import 'bulk_assign_sheet.dart';
import 'missions_section.dart';

class _WifiEntry {
  final String ssid;
  final String? bssid;

  const _WifiEntry({required this.ssid, this.bssid});
}

class SitesTab extends StatefulWidget {
  final ManagerSession session;
  final List<Map<String, dynamic>> sites;
  final List<Map<String, dynamic>> employees;
  final List<Map<String, dynamic>> schedules;
  final Map<String, dynamic> orgSecurityConfig;
  final Future<void> Function() onRefresh;
  final void Function(String msg) onToast;
  final int quickAddTrigger;
  final int missionsTabTrigger;

  const SitesTab({
    super.key,
    required this.session,
    required this.sites,
    required this.employees,
    required this.schedules,
    required this.orgSecurityConfig,
    required this.onRefresh,
    required this.onToast,
    this.quickAddTrigger = 0,
    this.missionsTabTrigger = 0,
  });

  @override
  State<SitesTab> createState() => _SitesTabState();
}

class _SitesTabState extends State<SitesTab> {
  final _api = ManagerApiService();
  String? _confirmDeleteId;
  int _handledTrigger = 0;
  int _handledMissionsTrigger = 0;
  bool _showMissions = false;

  @override
  void initState() {
    super.initState();
    _checkQuickAdd();
  }

  @override
  void didUpdateWidget(covariant SitesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    _checkQuickAdd();
  }

  void _checkQuickAdd() {
    if (widget.missionsTabTrigger > _handledMissionsTrigger) {
      _handledMissionsTrigger = widget.missionsTabTrigger;
      _showMissions = true;
    }
    if (widget.quickAddTrigger > _handledTrigger) {
      _handledTrigger = widget.quickAddTrigger;
      _showMissions = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openSiteModal();
      });
    }
  }

  Future<void> _openSiteModal([Map<String, dynamic>? site]) async {
    final nameCtrl = TextEditingController(text: site?['name']?.toString() ?? '');
    final cityCtrl = TextEditingController(text: site?['city']?.toString() ?? 'Principal');
    final latCtrl = TextEditingController(text: site?['latitude']?.toString() ?? '');
    final lonCtrl = TextEditingController(text: site?['longitude']?.toString() ?? '');
    final mapsCtrl = TextEditingController();
    final manualSsidCtrl = TextEditingController();
    final manualBssidCtrl = TextEditingController();

    // Parse existing Wi-Fi SSIDs & BSSIDs into editable multi-entry list
    final rawSsid = (site?['wifi_ssid']?.toString() ?? '').trim();
    final rawSsids = rawSsid.isEmpty
        ? <String>[]
        : rawSsid.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    final rawBssids = List<String>.from(
      (site?['wifi_bssids'] as List<dynamic>? ?? []).map((e) => e.toString().trim()).where((e) => e.isNotEmpty),
    );
    final List<_WifiEntry> wifiEntries = [];
    final maxWifiCount = rawSsids.length > rawBssids.length ? rawSsids.length : rawBssids.length;
    for (int i = 0; i < maxWifiCount; i++) {
      wifiEntries.add(
        _WifiEntry(
          ssid: i < rawSsids.length ? rawSsids[i] : 'Box Wi-Fi #${i + 1}',
          bssid: i < rawBssids.length ? rawBssids[i] : null,
        ),
      );
    }

    int radius = (site?['radius_meters'] as num?)?.toInt() ?? 80;
    String gpsMode = 'current';
    bool busyGps = false;
    bool busyMaps = false;
    bool saving = false;
    double? liveAccuracy;
    Position? bestPos;
    String? statusNote;
    StreamSubscription<Position>? gpsSub;
    Timer? gpsTimeoutTimer;
    final mapController = MapController();

    double? parsedLat() => double.tryParse(latCtrl.text.trim().replaceAll(',', '.'));
    double? parsedLon() => double.tryParse(lonCtrl.text.trim().replaceAll(',', '.'));

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          void recenterMap(double lat, double lon) {
            try {
              mapController.move(LatLng(lat, lon), 17.0);
            } catch (_) {}
          }

          void stopGpsStream({String? finalMsg}) {
            gpsSub?.cancel();
            gpsSub = null;
            gpsTimeoutTimer?.cancel();
            gpsTimeoutTimer = null;
            if (ctx.mounted) {
              setSheetState(() {
                busyGps = false;
                if (finalMsg != null) statusNote = finalMsg;
              });
            }
          }

          Future<void> calibrateGpsLive() async {
            await gpsSub?.cancel();
            gpsTimeoutTimer?.cancel();
            bestPos = null;
            liveAccuracy = null;

            setSheetState(() {
              busyGps = true;
              statusNote = 'Recherche des satellites GPS (affinement progressif)...';
            });

            try {
              var perm = await Geolocator.checkPermission();
              if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
              if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
                throw Exception('Permission GPS refusée.');
              }

              gpsTimeoutTimer = Timer(const Duration(seconds: 25), () {
                if (bestPos != null) {
                  stopGpsStream(finalMsg: '✓ Position verrouillée (±${bestPos!.accuracy.round()}m)');
                } else {
                  stopGpsStream(finalMsg: 'Signal GPS faible. Approchez-vous d\'une fenêtre ou utilisez Personnalisée.');
                }
              });

              gpsSub = Geolocator.getPositionStream(
                locationSettings: const LocationSettings(
                  accuracy: LocationAccuracy.bestForNavigation,
                  distanceFilter: 0,
                ),
              ).listen((pos) {
                if (!ctx.mounted) return;
                if (bestPos == null || pos.accuracy <= bestPos!.accuracy) {
                  bestPos = pos;
                  latCtrl.text = pos.latitude.toStringAsFixed(6);
                  lonCtrl.text = pos.longitude.toStringAsFixed(6);
                  recenterMap(pos.latitude, pos.longitude);
                }
                setSheetState(() {
                  liveAccuracy = bestPos!.accuracy;
                  statusNote =
                      'Acquisition satellite en cours : ±${bestPos!.accuracy.round()}m (objectif ≤ 5m)...';
                });
                if (bestPos!.accuracy <= 5.0) {
                  stopGpsStream(finalMsg: '✓ Position GPS haute précision verrouillée (±${bestPos!.accuracy.round()}m)');
                }
              }, onError: (e) {
                stopGpsStream(finalMsg: 'Erreur flux GPS : $e');
              });
            } catch (e) {
              stopGpsStream(finalMsg: e.toString().replaceAll('Exception: ', ''));
            }
          }

          Future<void> resolveMaps() async {
            final raw = mapsCtrl.text.trim();
            if (raw.isEmpty) return;
            final directMatch = RegExp(r'(-?\d{1,2}\.\d+)[,\s]+(-?\d{1,3}\.\d+)').firstMatch(raw);
            if (directMatch != null) {
              final lat = double.parse(directMatch.group(1)!);
              final lon = double.parse(directMatch.group(2)!);
              latCtrl.text = lat.toStringAsFixed(6);
              lonCtrl.text = lon.toStringAsFixed(6);
              recenterMap(lat, lon);
              setSheetState(() => statusNote = '✓ Coordonnées extraites et affichées sur la carte.');
              return;
            }
            setSheetState(() {
              busyMaps = true;
              statusNote = 'Analyse du lien Google Maps...';
            });
            try {
              final res = await _api.resolveMapsUrl(raw);
              if (res['success'] == true && res['lat'] != null && res['lon'] != null) {
                final lat = (res['lat'] as num).toDouble();
                final lon = (res['lon'] as num).toDouble();
                latCtrl.text = lat.toStringAsFixed(6);
                lonCtrl.text = lon.toStringAsFixed(6);
                recenterMap(lat, lon);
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

          Future<void> captureWifiAuto() async {
            try {
              await Permission.locationWhenInUse.request();
              final info = NetworkInfo();
              final rawName = await info.getWifiName();
              final bssid = (await info.getWifiBSSID())?.trim();
              final cleanName = rawName?.replaceAll('"', '').trim();

              if ((cleanName == null || cleanName.isEmpty) && (bssid == null || bssid.isEmpty)) {
                setSheetState(() => statusNote = 'Aucun Wi-Fi connecté détecté sur ce téléphone.');
                return;
              }
              final exists = wifiEntries.any(
                (w) =>
                    (bssid != null && bssid.isNotEmpty && w.bssid?.toLowerCase() == bssid.toLowerCase()) ||
                    (cleanName != null && cleanName.isNotEmpty && w.ssid.toLowerCase() == cleanName.toLowerCase()),
              );
              if (!exists) {
                wifiEntries.add(
                  _WifiEntry(
                    ssid: (cleanName != null && cleanName.isNotEmpty) ? cleanName : 'Réseau Wi-Fi',
                    bssid: (bssid != null && bssid.isNotEmpty) ? bssid : null,
                  ),
                );
              }
              setSheetState(() {
                statusNote = '✓ Box Wi-Fi ajoutée : ${cleanName ?? 'SSID'} (${bssid ?? 'BSSID OK'})';
              });
            } catch (e) {
              setSheetState(() => statusNote = 'Lecture Wi-Fi impossible : $e');
            }
          }

          void addManualWifi() {
            final ssid = manualSsidCtrl.text.trim();
            final bssid = manualBssidCtrl.text.trim();
            if (ssid.isEmpty && bssid.isEmpty) return;
            wifiEntries.add(
              _WifiEntry(
                ssid: ssid.isNotEmpty ? ssid : 'Routeur (${wifiEntries.length + 1})',
                bssid: bssid.isNotEmpty ? bssid : null,
              ),
            );
            manualSsidCtrl.clear();
            manualBssidCtrl.clear();
            setSheetState(() {});
          }

          final curLat = parsedLat();
          final curLon = parsedLon();
          final hasCoords = curLat != null && curLon != null;
          final mapCenter = hasCoords ? LatLng(curLat, curLon) : const LatLng(11.1771, -4.2979);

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
                        onPressed: () {
                          stopGpsStream();
                          Navigator.pop(ctx);
                        },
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

                  // 2 modes GPS (Affinement Live / Personnalisée)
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
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('POSITION GPS SATELLITE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF1E3A8A))),
                            if (liveAccuracy != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: liveAccuracy! <= 8 ? const Color(0xFFECFDF5) : const Color(0xFFFEF3C7),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'Précision ±${liveAccuracy!.round()}m',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    color: liveAccuracy! <= 8 ? const Color(0xFF047857) : const Color(0xFF92400E),
                                  ),
                                ),
                              ),
                          ],
                        ),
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
                        if (gpsMode == 'current') ...[
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: busyGps ? null : calibrateGpsLive,
                                  icon: Icon(busyGps ? Icons.satellite_alt_rounded : Icons.gps_fixed_rounded, size: 16),
                                  label: Text(
                                    busyGps ? 'Affinement (${liveAccuracy?.round() ?? '...'}m)...' : 'Caler ma Position Actuelle',
                                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                                  ),
                                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
                                ),
                              ),
                              if (busyGps && liveAccuracy != null && liveAccuracy! <= 15.0) ...[
                                const SizedBox(width: 6),
                                ElevatedButton(
                                  onPressed: () => stopGpsStream(finalMsg: '✓ Position acceptée à ±${liveAccuracy!.round()}m'),
                                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
                                  child: const Text('Valider', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                                ),
                              ],
                            ],
                          ),
                        ] else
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
                                onChanged: (_) => setSheetState(() {}),
                                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                                decoration: const InputDecoration(labelText: 'Latitude', filled: true, fillColor: Colors.white, isDense: true, border: OutlineInputBorder()),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: lonCtrl,
                                onChanged: (_) => setSheetState(() {}),
                                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                                decoration: const InputDecoration(labelText: 'Longitude', filled: true, fillColor: Colors.white, isDense: true, border: OutlineInputBorder()),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // APERÇU CARTE SATELLITE & PÉRIMÈTRE GÉOFENCE
                  const SizedBox(height: 12),
                  const Text('APERÇU SATELLITE DU PÉRIMÈTRE (touchez la carte pour ajuster)', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF475569))),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      height: 185,
                      decoration: BoxDecoration(border: Border.all(color: const Color(0xFFCBD5E1)), borderRadius: BorderRadius.circular(18)),
                      child: FlutterMap(
                        mapController: mapController,
                        options: MapOptions(
                          initialCenter: mapCenter,
                          initialZoom: hasCoords ? 17.0 : 12.0,
                          onTap: (_, pt) {
                            latCtrl.text = pt.latitude.toStringAsFixed(6);
                            lonCtrl.text = pt.longitude.toStringAsFixed(6);
                            setSheetState(() => statusNote = '✓ Centre ajusté sur la vue satellite.');
                          },
                        ),
                        children: [
                          TileLayer(
                            urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
                            userAgentPackageName: 'com.barouba.watillo_gerant',
                          ),
                          if (hasCoords)
                            CircleLayer(
                              circles: [
                                CircleMarker(
                                  point: LatLng(curLat, curLon),
                                  radius: radius.toDouble(),
                                  useRadiusInMeter: true,
                                  color: const Color(0xFF1D4ED8).withValues(alpha: 0.24),
                                  borderColor: const Color(0xFF60A5FA),
                                  borderStrokeWidth: 2.5,
                                ),
                              ],
                            ),
                          if (hasCoords)
                            MarkerLayer(
                              markers: [
                                Marker(
                                  point: LatLng(curLat, curLon),
                                  width: 36,
                                  height: 36,
                                  child: const Icon(Icons.location_pin, color: Color(0xFFE11D48), size: 34),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),

                  // MULTI-WI-FI DE L'ÉTABLISSEMENT
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('BOX WI-FI AUTORISÉES (${wifiEntries.length})', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF0F172A))),
                            ElevatedButton.icon(
                              onPressed: captureWifiAuto,
                              icon: const Icon(Icons.wifi_rounded, size: 14),
                              label: const Text('Capter Wi-Fi actuel', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF059669),
                                foregroundColor: Colors.white,
                                minimumSize: const Size(0, 32),
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: TextField(
                                controller: manualSsidCtrl,
                                decoration: const InputDecoration(
                                  hintText: 'Nom Wi-Fi (SSID)',
                                  isDense: true,
                                  filled: true,
                                  fillColor: Colors.white,
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              flex: 3,
                              child: TextField(
                                controller: manualBssidCtrl,
                                decoration: const InputDecoration(
                                  hintText: 'BSSID (optionnel)',
                                  isDense: true,
                                  filled: true,
                                  fillColor: Colors.white,
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            ElevatedButton(
                              onPressed: addManualWifi,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF1D4ED8),
                                foregroundColor: Colors.white,
                                minimumSize: const Size(40, 42),
                                padding: EdgeInsets.zero,
                              ),
                              child: const Icon(Icons.add_rounded, size: 18),
                            ),
                          ],
                        ),
                        if (wifiEntries.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: List.generate(wifiEntries.length, (i) {
                              final w = wifiEntries[i];
                              final label = w.bssid != null ? '${w.ssid} (${w.bssid})' : w.ssid;
                              return Chip(
                                backgroundColor: Colors.white,
                                avatar: const Icon(Icons.router_rounded, size: 15, color: Color(0xFF059669)),
                                label: Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
                                deleteIcon: const Icon(Icons.close, size: 14, color: Color(0xFFE11D48)),
                                onDeleted: () => setSheetState(() => wifiEntries.removeAt(i)),
                              );
                            }),
                          ),
                        ],
                      ],
                    ),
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
                              final lat = parsedLat();
                              final lon = parsedLon();
                              if (nameCtrl.text.trim().isEmpty || lat == null || lon == null) {
                                setSheetState(() => statusNote = 'Nom du site, latitude et longitude requis.');
                                return;
                              }
                              stopGpsStream();
                              setSheetState(() => saving = true);
                              try {
                                final joinedSsids = wifiEntries.map((e) => e.ssid).toSet().join(', ');
                                final bssidList = wifiEntries
                                    .map((e) => e.bssid)
                                    .where((b) => b != null && b.isNotEmpty)
                                    .cast<String>()
                                    .toSet()
                                    .toList();
                                await _api.saveSite(
                                  orgId: widget.session.orgId,
                                  siteId: site?['id']?.toString(),
                                  name: nameCtrl.text,
                                  city: cityCtrl.text,
                                  latitude: lat,
                                  longitude: lon,
                                  radiusMeters: radius,
                                  wifiSsid: joinedSsids,
                                  wifiBssids: bssidList,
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
    ).whenComplete(() {
      gpsSub?.cancel();
      gpsTimeoutTimer?.cancel();
    });
  }

  @override
  Widget build(BuildContext context) {
    final missionsCount = (widget.orgSecurityConfig['missions'] as List<dynamic>? ?? []).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      physics: const BouncingScrollPhysics(),
      children: [
        // Sélecteur Sites Permanents | Missions & Activités Terrain
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _showMissions = false),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: !_showMissions ? const Color(0xFF1D4ED8) : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: Text(
                        'Sites Permanents (${widget.sites.length})',
                        style: TextStyle(color: !_showMissions ? Colors.white : const Color(0xFF475569), fontWeight: FontWeight.w800, fontSize: 11.5),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _showMissions = true),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: _showMissions ? const Color(0xFFD97706) : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: Text(
                        'Missions Terrain ($missionsCount)',
                        style: TextStyle(color: _showMissions ? Colors.white : const Color(0xFF475569), fontWeight: FontWeight.w800, fontSize: 11.5),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (_showMissions)
          MissionsSection(
            session: widget.session,
            orgSecurityConfig: widget.orgSecurityConfig,
            sites: widget.sites,
            employees: widget.employees,
            onRefresh: widget.onRefresh,
            onToast: widget.onToast,
          )
        else ...[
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
          final bssidCount = (site['wifi_bssids'] as List<dynamic>? ?? []).length;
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
                          Flexible(
                            child: Text(
                              wifi != null && wifi.isNotEmpty
                                  ? '$wifi${bssidCount > 0 ? ' ($bssidCount BSSID)' : ''}'
                                  : 'Aucun Wi-Fi requis',
                              textAlign: TextAlign.right,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: Color(0xFF0F172A)),
                            ),
                          ),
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
                          label: const Text('Calibrer', style: TextStyle(color: Color(0xFF0F172A), fontSize: 11.5, fontWeight: FontWeight.w800)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFF1F5F9),
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton.icon(
                        onPressed: () => BulkAssignSheet.show(
                          context,
                          session: widget.session,
                          employees: widget.employees,
                          sites: widget.sites,
                          schedules: widget.schedules,
                          preselectedSiteId: siteId,
                          onRefresh: widget.onRefresh,
                          onToast: widget.onToast,
                        ),
                        icon: const Icon(Icons.group_add_rounded, size: 14, color: Color(0xFF1D4ED8)),
                        label: const Text('Équipe', style: TextStyle(color: Color(0xFF1D4ED8), fontSize: 11.5, fontWeight: FontWeight.w800)),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: const Color(0xFFEFF6FF),
                          side: const BorderSide(color: Color(0xFFBFDBFE)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        onPressed: () => setState(() => _confirmDeleteId = siteId),
                        icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Color(0xFFBE123C)),
                      ),
                    ],
                  ),
              ],
            ),
          );
        }),
        ],
      ],
    );
  }
}
