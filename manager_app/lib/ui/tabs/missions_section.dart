import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/manager_api_service.dart';

class MissionsSection extends StatefulWidget {
  final ManagerSession session;
  final Map<String, dynamic> orgSecurityConfig;
  final List<Map<String, dynamic>> sites;
  final List<Map<String, dynamic>> employees;
  final Future<void> Function() onRefresh;
  final void Function(String msg) onToast;

  const MissionsSection({
    super.key,
    required this.session,
    required this.orgSecurityConfig,
    required this.sites,
    required this.employees,
    required this.onRefresh,
    required this.onToast,
  });

  @override
  State<MissionsSection> createState() => _MissionsSectionState();
}

class _MissionsSectionState extends State<MissionsSection> {
  final _api = ManagerApiService();

  List<Map<String, dynamic>> get _missions {
    final raw = widget.orgSecurityConfig['missions'];
    if (raw is List) {
      return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return [];
  }

  String _fmtDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _openMissionModal([Map<String, dynamic>? mission]) async {
    final titleCtrl = TextEditingController(text: mission?['title']?.toString() ?? '');
    final siteNameCtrl = TextEditingController(text: mission?['site_name']?.toString() ?? '');
    final defaultLat = widget.sites.isNotEmpty ? (widget.sites.first['latitude'] as num?)?.toDouble() : 11.1771;
    final defaultLon = widget.sites.isNotEmpty ? (widget.sites.first['longitude'] as num?)?.toDouble() : -4.2979;
    final latCtrl = TextEditingController(text: (mission?['latitude'] ?? defaultLat)?.toString() ?? '');
    final lonCtrl = TextEditingController(text: (mission?['longitude'] ?? defaultLon)?.toString() ?? '');
    final mapsCtrl = TextEditingController();

    DateTime startDate = DateTime.tryParse(mission?['start_date']?.toString() ?? '') ?? DateTime.now();
    DateTime endDate = DateTime.tryParse(mission?['end_date']?.toString() ?? '') ?? startDate;
    int radius = (mission?['radius_meters'] as num?)?.toInt() ?? 100;

    final rawCat = mission?['category']?.toString() ?? 'Arrivée seule';
    bool trackArrival = rawCat != 'Départ seul';
    bool trackDeparture = rawCat != 'Arrivée seule';
    bool hasBreak = rawCat == 'Avec pause';

    final startCtrl = TextEditingController(text: mission?['morning_start']?.toString() ?? '08:30');
    final endCtrl = TextEditingController(text: mission?['afternoon_end']?.toString() ?? '17:00');
    final breakStartCtrl = TextEditingController(text: mission?['lunch_start']?.toString() ?? '12:00');
    final breakEndCtrl = TextEditingController(text: mission?['lunch_end']?.toString() ?? '13:30');
    final tolCtrl = TextEditingController(text: (mission?['tolerance_minutes'] ?? 15).toString());

    final Map<String, Map<String, dynamic>> dayOverrides = {};
    if (mission?['day_overrides'] is Map) {
      (mission!['day_overrides'] as Map).forEach((k, v) {
        if (v is Map) dayOverrides[k.toString()] = Map<String, dynamic>.from(v);
      });
    }

    String ovDateKey = _fmtDate(startDate);
    final ovStartCtrl = TextEditingController(text: startCtrl.text);
    final ovEndCtrl = TextEditingController(text: '13:00');
    bool ovHasBreak = false;
    bool showOverrideEditor = false;

    bool assignAll = mission?['assign_all'] == true;
    final selectedEmpIds = Set<String>.from(
      (mission?['employee_ids'] as List<dynamic>? ?? []).map((e) => e.toString()),
    );
    String empSearch = '';
    String empSiteFilter = 'ALL';
    bool notifyParticipants = mission == null;
    bool busyGps = false;
    bool busyMaps = false;
    double? liveAccuracy;
    Position? bestPos;
    String? statusNote;
    bool saving = false;
    StreamSubscription<Position>? gpsSub;
    Timer? gpsTimer;
    final mapCtrl = MapController();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          double? pLat() => double.tryParse(latCtrl.text.trim().replaceAll(',', '.'));
          double? pLon() => double.tryParse(lonCtrl.text.trim().replaceAll(',', '.'));

          void moveMap(double lat, double lon) {
            try {
              mapCtrl.move(LatLng(lat, lon), 16.5);
            } catch (_) {}
          }

          void stopGps([String? msg]) {
            gpsSub?.cancel();
            gpsSub = null;
            gpsTimer?.cancel();
            gpsTimer = null;
            if (ctx.mounted) {
              setSheet(() {
                busyGps = false;
                if (msg != null) statusNote = msg;
              });
            }
          }

          Future<void> captureLiveGps() async {
            await gpsSub?.cancel();
            gpsTimer?.cancel();
            bestPos = null;
            liveAccuracy = null;
            setSheet(() {
              busyGps = true;
              statusNote = 'Acquisition GPS en cours...';
            });
            try {
              var perm = await Geolocator.checkPermission();
              if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
              if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
                throw Exception('Permission GPS refusée.');
              }
              gpsTimer = Timer(const Duration(seconds: 20), () {
                stopGps(bestPos != null ? '✓ Position GPS prête (±${bestPos!.accuracy.round()}m)' : 'Signal GPS faible.');
              });
              gpsSub = Geolocator.getPositionStream(
                locationSettings: const LocationSettings(accuracy: LocationAccuracy.bestForNavigation, distanceFilter: 0),
              ).listen((pos) {
                if (!ctx.mounted) return;
                if (bestPos == null || pos.accuracy <= bestPos!.accuracy) {
                  bestPos = pos;
                  latCtrl.text = pos.latitude.toStringAsFixed(6);
                  lonCtrl.text = pos.longitude.toStringAsFixed(6);
                  moveMap(pos.latitude, pos.longitude);
                }
                setSheet(() {
                  liveAccuracy = bestPos!.accuracy;
                  statusNote = 'Précision GPS : ±${bestPos!.accuracy.round()}m';
                });
                if (bestPos!.accuracy <= 5.0) {
                  stopGps('✓ Position haute précision (±${bestPos!.accuracy.round()}m)');
                }
              });
            } catch (e) {
              stopGps(e.toString().replaceAll('Exception: ', ''));
            }
          }

          Future<void> extractMaps() async {
            final raw = mapsCtrl.text.trim();
            if (raw.isEmpty) return;
            final directMatch = RegExp(r'(-?\d{1,2}\.\d+)[,\s]+(-?\d{1,3}\.\d+)').firstMatch(raw);
            if (directMatch != null) {
              final lat = double.parse(directMatch.group(1)!);
              final lon = double.parse(directMatch.group(2)!);
              latCtrl.text = lat.toStringAsFixed(6);
              lonCtrl.text = lon.toStringAsFixed(6);
              moveMap(lat, lon);
              setSheet(() => statusNote = '✓ Coordonnées extraites.');
              return;
            }
            setSheet(() => busyMaps = true);
            try {
              final res = await _api.resolveMapsUrl(raw);
              if (res['success'] == true && res['lat'] != null && res['lon'] != null) {
                final lat = (res['lat'] as num).toDouble();
                final lon = (res['lon'] as num).toDouble();
                latCtrl.text = lat.toStringAsFixed(6);
                lonCtrl.text = lon.toStringAsFixed(6);
                moveMap(lat, lon);
                setSheet(() {
                  busyMaps = false;
                  statusNote = '✓ Coordonnées extraites du lien Maps !';
                });
              } else {
                setSheet(() {
                  busyMaps = false;
                  statusNote = res['error']?.toString() ?? 'Lien non reconnu.';
                });
              }
            } catch (e) {
              setSheet(() {
                busyMaps = false;
                statusNote = 'Erreur Maps : $e';
              });
            }
          }

          final curLat = pLat();
          final curLon = pLon();
          final hasCoords = curLat != null && curLon != null;
          final mapCenter = hasCoords ? LatLng(curLat, curLon) : const LatLng(11.1771, -4.2979);

          final List<DateTime> missionDays = [];
          for (var d = startDate; !d.isAfter(endDate) && missionDays.length < 14; d = d.add(const Duration(days: 1))) {
            missionDays.add(d);
          }
          if (!missionDays.any((d) => _fmtDate(d) == ovDateKey) && missionDays.isNotEmpty) {
            ovDateKey = _fmtDate(missionDays.first);
          }

          final filteredEmps = widget.employees.where((e) {
            if (empSiteFilter != 'ALL' && (e['default_establishment_id']?.toString() ?? '') != empSiteFilter) {
              return false;
            }
            if (empSearch.trim().isNotEmpty) {
              final q = empSearch.toLowerCase();
              return (e['full_name']?.toString().toLowerCase().contains(q) ?? false) ||
                  (e['employee_matricule']?.toString().toLowerCase().contains(q) ?? false);
            }
            return true;
          }).toList();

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
                        child: Text(
                          mission != null ? 'Modifier la Mission Terrain' : 'Nouvelle Mission / Activité Ponctuelle',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
                        ),
                      ),
                      IconButton(
                        onPressed: () {
                          stopGps();
                          Navigator.pop(ctx);
                        },
                        icon: const Icon(Icons.close_rounded, color: Color(0xFF1D4ED8)),
                      ),
                    ],
                  ),
                  const Text(
                    'Convoquez vos collaborateurs sur un lieu temporaire sans modifier leur site permanent.',
                    style: TextStyle(color: Color(0xFF64748B), fontSize: 11),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Titre de l\'activité / mission *',
                      hintText: 'Ex: Couverture Conférence Ouaga 2000',
                      filled: true,
                      fillColor: Color(0xFFF8FAFC),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: siteNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nom du point de rendez-vous *',
                      hintText: 'Ex: Palais des Sports Ouaga 2000',
                      filled: true,
                      fillColor: Color(0xFFF8FAFC),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Dates début / fin
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: startDate,
                              firstDate: DateTime.now().subtract(const Duration(days: 7)),
                              lastDate: DateTime.now().add(const Duration(days: 365)),
                            );
                            if (picked != null) {
                              setSheet(() {
                                startDate = picked;
                                if (endDate.isBefore(startDate)) endDate = startDate;
                              });
                            }
                          },
                          icon: const Icon(Icons.calendar_today_rounded, size: 14),
                          label: Text('Du ${DateFormat('dd/MM/yy').format(startDate)}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: endDate.isBefore(startDate) ? startDate : endDate,
                              firstDate: startDate,
                              lastDate: DateTime.now().add(const Duration(days: 365)),
                            );
                            if (picked != null) setSheet(() => endDate = picked);
                          },
                          icon: const Icon(Icons.event_available_rounded, size: 14),
                          label: Text('Au ${DateFormat('dd/MM/yy').format(endDate)}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Localisation GPS / Carte Satellite / Copier d'un site existant
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFBFDBFE))),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('POINT GPS & RAYON DE LA MISSION', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF1E3A8A))),
                            if (liveAccuracy != null)
                              Text('±${liveAccuracy!.round()}m', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF047857))),
                          ],
                        ),
                        const SizedBox(height: 6),
                        if (widget.sites.isNotEmpty)
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                ElevatedButton.icon(
                                  onPressed: busyGps ? null : captureLiveGps,
                                  icon: const Icon(Icons.my_location_rounded, size: 14),
                                  label: Text(busyGps ? 'GPS...' : 'Ma position', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white, minimumSize: const Size(0, 32)),
                                ),
                                ...widget.sites.map((s) => Padding(
                                      padding: const EdgeInsets.only(left: 6),
                                      child: ActionChip(
                                        backgroundColor: Colors.white,
                                        label: Text('Reprendre : ${s['name']}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
                                        onPressed: () {
                                          final sLat = (s['latitude'] as num?)?.toDouble();
                                          final sLon = (s['longitude'] as num?)?.toDouble();
                                          if (sLat != null && sLon != null) {
                                            latCtrl.text = sLat.toStringAsFixed(6);
                                            lonCtrl.text = sLon.toStringAsFixed(6);
                                            if (siteNameCtrl.text.trim().isEmpty) {
                                              siteNameCtrl.text = s['name']?.toString() ?? '';
                                            }
                                            moveMap(sLat, sLon);
                                            setSheet(() {});
                                          }
                                        },
                                      ),
                                    )),
                              ],
                            ),
                          ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: mapsCtrl,
                                decoration: const InputDecoration(hintText: 'Coller lien Maps ou Lat, Lon', isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                              ),
                            ),
                            const SizedBox(width: 6),
                            ElevatedButton(
                              onPressed: busyMaps ? null : extractMaps,
                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4F46E5), foregroundColor: Colors.white),
                              child: Text(busyMaps ? '...' : 'OK', style: const TextStyle(fontSize: 11)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: SizedBox(
                            height: 145,
                            child: FlutterMap(
                              mapController: mapCtrl,
                              options: MapOptions(
                                initialCenter: mapCenter,
                                initialZoom: hasCoords ? 16.5 : 12.0,
                                onTap: (_, pt) {
                                  latCtrl.text = pt.latitude.toStringAsFixed(6);
                                  lonCtrl.text = pt.longitude.toStringAsFixed(6);
                                  setSheet(() => statusNote = '✓ Point de rendez-vous déplacé sur la carte.');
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
                                        color: const Color(0xFFF59E0B).withValues(alpha: 0.25),
                                        borderColor: const Color(0xFFF59E0B),
                                        borderStrokeWidth: 2,
                                      ),
                                    ],
                                  ),
                                if (hasCoords)
                                  MarkerLayer(
                                    markers: [
                                      Marker(
                                        point: LatLng(curLat, curLon),
                                        width: 34,
                                        height: 34,
                                        child: const Icon(Icons.flag_circle_rounded, color: Color(0xFFE11D48), size: 32),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        DropdownButtonFormField<int>(
                          initialValue: [50, 80, 100, 150, 250, 500].contains(radius) ? radius : 100,
                          decoration: const InputDecoration(labelText: 'Rayon autorisé sur place', isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                          items: const [50, 80, 100, 150, 250, 500]
                              .map((r) => DropdownMenuItem(value: r, child: Text('$r mètres')))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setSheet(() => radius = v);
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Moteur horaire identique aux Couloirs (Arrivée / Départ / Pause / Jours Spéciaux)
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE2E8F0))),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('HORAIRES & CONTRÔLE DE LA MISSION', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF0F172A))),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Pointer l\'arrivée sur place', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                          value: trackArrival,
                          onChanged: (v) {
                            if (!v && !trackDeparture) return;
                            setSheet(() => trackArrival = v);
                          },
                        ),
                        if (trackArrival)
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: startCtrl,
                                  decoration: const InputDecoration(labelText: 'Heure arrivée (HH:mm)', isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: tolCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(labelText: 'Tolérance (min)', isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                                ),
                              ),
                            ],
                          ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Exiger aussi le pointage de départ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                          value: trackDeparture,
                          onChanged: (v) {
                            if (!v && !trackArrival) return;
                            setSheet(() {
                              trackDeparture = v;
                              if (!v) hasBreak = false;
                            });
                          },
                        ),
                        if (trackDeparture) ...[
                          TextField(
                            controller: endCtrl,
                            decoration: const InputDecoration(labelText: 'Heure départ prévue (HH:mm)', isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                          ),
                          if (trackArrival)
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              title: const Text('Inclure une pause déjeuner', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                              value: hasBreak,
                              onChanged: (v) => setSheet(() => hasBreak = v),
                            ),
                          if (hasBreak && trackArrival)
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: breakStartCtrl,
                                    decoration: const InputDecoration(labelText: 'Début pause', isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    controller: breakEndCtrl,
                                    decoration: const InputDecoration(labelText: 'Reprise', isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                                  ),
                                ),
                              ],
                            ),
                        ],
                        if (missionDays.length > 1) ...[
                          const Divider(height: 18),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Jours Spéciaux (ex: jour 2 fini plus tôt)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                              TextButton(
                                onPressed: () => setSheet(() => showOverrideEditor = !showOverrideEditor),
                                child: Text(showOverrideEditor ? 'Fermer' : '+ Exception', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                              ),
                            ],
                          ),
                          if (dayOverrides.isNotEmpty)
                            Wrap(
                              spacing: 6,
                              children: dayOverrides.entries.map((entry) {
                                final ov = entry.value;
                                return Chip(
                                  label: Text('${entry.key} : ${ov['morning_start']}→${ov['afternoon_end']}', style: const TextStyle(fontSize: 10)),
                                  onDeleted: () => setSheet(() => dayOverrides.remove(entry.key)),
                                );
                              }).toList(),
                            ),
                          if (showOverrideEditor) ...[
                            DropdownButtonFormField<String>(
                              initialValue: ovDateKey,
                              decoration: const InputDecoration(labelText: 'Date concernée', isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                              items: missionDays
                                  .map((d) => DropdownMenuItem(value: _fmtDate(d), child: Text(DateFormat('EEEE dd/MM', 'fr_FR').format(d))))
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) setSheet(() => ovDateKey = v);
                              },
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: ovStartCtrl,
                                    decoration: const InputDecoration(labelText: 'Début', isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: TextField(
                                    controller: ovEndCtrl,
                                    decoration: const InputDecoration(labelText: 'Fin', isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                ElevatedButton(
                                  onPressed: () {
                                    setSheet(() {
                                      dayOverrides[ovDateKey] = {
                                        'morning_start': ovStartCtrl.text.trim(),
                                        'afternoon_end': ovEndCtrl.text.trim(),
                                        'has_break': ovHasBreak,
                                      };
                                      showOverrideEditor = false;
                                    });
                                  },
                                  child: const Text('OK'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Participants (Toute l'entreprise vs Sélection ciblée)
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE2E8F0))),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text('Convoquer toute l\'entreprise (${widget.employees.length})', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                          value: assignAll,
                          onChanged: (v) => setSheet(() => assignAll = v),
                        ),
                        if (!assignAll) ...[
                          TextField(
                            onChanged: (v) => setSheet(() => empSearch = v),
                            decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded, size: 17), hintText: 'Chercher un participant...', isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
                          ),
                          const SizedBox(height: 6),
                          if (widget.sites.isNotEmpty)
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  ChoiceChip(label: const Text('Tous', style: TextStyle(fontSize: 10)), selected: empSiteFilter == 'ALL', onSelected: (_) => setSheet(() => empSiteFilter = 'ALL')),
                                  ...widget.sites.map((s) => Padding(
                                        padding: const EdgeInsets.only(left: 5),
                                        child: ChoiceChip(
                                          label: Text(s['name']?.toString() ?? 'Site', style: const TextStyle(fontSize: 10)),
                                          selected: empSiteFilter == s['id'].toString(),
                                          onSelected: (_) => setSheet(() => empSiteFilter = s['id'].toString()),
                                        ),
                                      )),
                                ],
                              ),
                            ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('${selectedEmpIds.length} convoqué(s)', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF1D4ED8))),
                              Row(
                                children: [
                                  TextButton(
                                    onPressed: () => setSheet(() {
                                      for (final e in filteredEmps) {
                                        selectedEmpIds.add(e['id'].toString());
                                      }
                                    }),
                                    child: const Text('Tout cocher', style: TextStyle(fontSize: 10.5)),
                                  ),
                                  TextButton(
                                    onPressed: () => setSheet(() {
                                      for (final e in filteredEmps) {
                                        selectedEmpIds.remove(e['id'].toString());
                                      }
                                    }),
                                    child: const Text('Aucun', style: TextStyle(fontSize: 10.5, color: Color(0xFF64748B))),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Container(
                            constraints: const BoxConstraints(maxHeight: 170),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE2E8F0))),
                            child: ListView.builder(
                              shrinkWrap: true,
                              itemCount: filteredEmps.length,
                              itemBuilder: (_, idx) {
                                final e = filteredEmps[idx];
                                final eid = e['id'].toString();
                                return CheckboxListTile(
                                  dense: true,
                                  value: selectedEmpIds.contains(eid),
                                  onChanged: (v) => setSheet(() {
                                    if (v == true) {
                                      selectedEmpIds.add(eid);
                                    } else {
                                      selectedEmpIds.remove(eid);
                                    }
                                  }),
                                  title: Text(e['full_name']?.toString() ?? 'Agent', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                                  subtitle: Text(e['employee_matricule']?.toString() ?? '', style: const TextStyle(fontSize: 10)),
                                );
                              },
                            ),
                          ),
                        ],
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Notifier par Push FCM uniquement les participants', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                          value: notifyParticipants,
                          onChanged: (v) => setSheet(() => notifyParticipants = v),
                        ),
                      ],
                    ),
                  ),

                  if (statusNote != null) ...[
                    const SizedBox(height: 8),
                    Text(statusNote!, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF1D4ED8))),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton.icon(
                      onPressed: saving
                          ? null
                          : () async {
                              final lat = pLat();
                              final lon = pLon();
                              if (titleCtrl.text.trim().isEmpty || siteNameCtrl.text.trim().isEmpty || lat == null || lon == null) {
                                setSheet(() => statusNote = 'Titre, lieu et position GPS sont obligatoires.');
                                return;
                              }
                              if (!assignAll && selectedEmpIds.isEmpty) {
                                setSheet(() => statusNote = 'Sélectionnez au moins un participant ou activez Toute l\'entreprise.');
                                return;
                              }
                              stopGps();
                              setSheet(() => saving = true);

                              final String cat = (trackArrival && !trackDeparture)
                                  ? 'Arrivée seule'
                                  : ((!trackArrival && trackDeparture)
                                      ? 'Départ seul'
                                      : (hasBreak ? 'Avec pause' : 'Continu'));

                              final missionId = mission?['id']?.toString() ?? 'mis_${DateTime.now().millisecondsSinceEpoch}';
                              final payload = <String, dynamic>{
                                'id': missionId,
                                'title': titleCtrl.text.trim(),
                                'site_name': siteNameCtrl.text.trim(),
                                'latitude': lat,
                                'longitude': lon,
                                'radius_meters': radius,
                                'start_date': _fmtDate(startDate),
                                'end_date': _fmtDate(endDate),
                                'category': cat,
                                'morning_start': startCtrl.text.trim(),
                                'afternoon_end': endCtrl.text.trim(),
                                'lunch_start': breakStartCtrl.text.trim(),
                                'lunch_end': breakEndCtrl.text.trim(),
                                'tolerance_minutes': int.tryParse(tolCtrl.text) ?? 15,
                                'day_overrides': dayOverrides,
                                'assign_all': assignAll,
                                'employee_ids': assignAll ? [] : selectedEmpIds.toList(),
                                'is_active': true,
                                'created_at': mission?['created_at'] ?? DateTime.now().toUtc().toIso8601String(),
                              };

                              final nextMissions = _missions.where((m) => m['id']?.toString() != missionId).toList()
                                ..insert(0, payload);

                              try {
                                await _api.saveMissionsAndNotify(
                                  orgId: widget.session.orgId,
                                  securityConfig: widget.orgSecurityConfig,
                                  missions: nextMissions,
                                  notifyMission: notifyParticipants ? payload : null,
                                  managerName: widget.session.managerName,
                                );
                                if (ctx.mounted) Navigator.pop(ctx);
                                widget.onToast(notifyParticipants
                                    ? '✓ Mission enregistrée & convocations Push envoyées !'
                                    : '✓ Mission « ${payload['title']} » enregistrée !');
                                await widget.onRefresh();
                              } catch (e) {
                                setSheet(() {
                                  saving = false;
                                  statusNote = e.toString().replaceAll('Exception: ', '');
                                });
                              }
                            },
                      icon: const Icon(Icons.flag_rounded, size: 17),
                      label: Text(saving ? 'Déploiement...' : 'Enregistrer la Mission', style: const TextStyle(fontWeight: FontWeight.w800)),
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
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
      gpsTimer?.cancel();
    });
  }

  Future<void> _openMissionMonitorModal(Map<String, dynamic> mission) async {
    final startD = DateTime.tryParse(mission['start_date']?.toString() ?? '') ?? DateTime.now();
    final endD = DateTime.tryParse(mission['end_date']?.toString() ?? '') ?? startD;
    final missionId = mission['id']?.toString() ?? '';
    final assignAll = mission['assign_all'] == true;
    final targetIds = Set<String>.from((mission['employee_ids'] as List<dynamic>? ?? []).map((e) => e.toString()));

    final invited = assignAll
        ? widget.employees
        : widget.employees.where((e) => targetIds.contains(e['id'].toString())).toList();

    final logs = await _api.loadLogsForRange(
      orgId: widget.session.orgId,
      startDate: startD,
      endDate: endD,
    );

    if (!mounted) return;
    final missionTag = 'MISSION_$missionId';
    final missionLogs = logs.where((l) {
      final flags = (l['flag_reasons'] as List<dynamic>? ?? []).map((f) => f.toString()).toList();
      if (flags.contains(missionTag)) return true;
      // Fallback: correspondance GPS si pointé dans le rayon de la mission sur cette plage
      final lat = (l['latitude'] as num?)?.toDouble();
      final lon = (l['longitude'] as num?)?.toDouble();
      final mLat = (mission['latitude'] as num?)?.toDouble();
      final mLon = (mission['longitude'] as num?)?.toDouble();
      final mRad = (mission['radius_meters'] as num?)?.toDouble() ?? 120.0;
      if (lat != null && lon != null && mLat != null && mLon != null) {
        return Geolocator.distanceBetween(lat, lon, mLat, mLon) <= mRad + 25;
      }
      return false;
    }).toList();

    final Map<String, Map<String, dynamic>> bestByEmp = {};
    for (final l in missionLogs) {
      final eid = l['employee_id']?.toString() ?? '';
      if (eid.isEmpty) continue;
      bestByEmp.putIfAbsent(eid, () => l);
    }

    int onTimeCount = 0;
    int lateCount = 0;
    final List<Map<String, dynamic>> missing = [];
    final List<(Map<String, dynamic>, Map<String, dynamic>)> arrived = [];

    for (final emp in invited) {
      final eid = emp['id'].toString();
      final log = bestByEmp[eid];
      if (log == null) {
        missing.add(emp);
      } else {
        arrived.add((emp, log));
        if (log['status'] == 'LATE') {
          lateCount++;
        } else {
          onTimeCount++;
        }
      }
    }

    String viewFilter = 'ALL';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => DraggableScrollableSheet(
          initialChildSize: 0.78,
          maxChildSize: 0.94,
          minChildSize: 0.45,
          expand: false,
          builder: (ctx, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Suivi Live : ${mission['title']}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                        Text('${mission['site_name']} • ${mission['start_date']} → ${mission['end_date']}', style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                      ],
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, color: Color(0xFF1D4ED8))),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _kpiTile('${invited.length}', 'Convoqués', const Color(0xFF1D4ED8))),
                  const SizedBox(width: 6),
                  Expanded(child: _kpiTile('$onTimeCount', 'À l\'heure', const Color(0xFF059669))),
                  const SizedBox(width: 6),
                  Expanded(child: _kpiTile('$lateCount', 'En retard', const Color(0xFFD97706))),
                  const SizedBox(width: 6),
                  Expanded(child: _kpiTile('${missing.length}', 'Absents', const Color(0xFFE11D48))),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: [
                  ChoiceChip(label: const Text('Tous', style: TextStyle(fontSize: 11)), selected: viewFilter == 'ALL', onSelected: (_) => setSheet(() => viewFilter = 'ALL')),
                  ChoiceChip(label: Text('À l\'heure ($onTimeCount)', style: const TextStyle(fontSize: 11)), selected: viewFilter == 'ON_TIME', onSelected: (_) => setSheet(() => viewFilter = 'ON_TIME')),
                  ChoiceChip(label: Text('Retards ($lateCount)', style: const TextStyle(fontSize: 11)), selected: viewFilter == 'LATE', onSelected: (_) => setSheet(() => viewFilter = 'LATE')),
                  ChoiceChip(label: Text('Non arrivés (${missing.length})', style: const TextStyle(fontSize: 11)), selected: viewFilter == 'MISSING', onSelected: (_) => setSheet(() => viewFilter = 'MISSING')),
                ],
              ),
              const SizedBox(height: 10),
              if (viewFilter != 'MISSING')
                ...arrived.where((pair) {
                  if (viewFilter == 'LATE') return pair.$2['status'] == 'LATE';
                  if (viewFilter == 'ON_TIME') return pair.$2['status'] != 'LATE';
                  return true;
                }).map((pair) {
                  final emp = pair.$1;
                  final log = pair.$2;
                  final dt = DateTime.tryParse(log['recorded_at_utc']?.toString() ?? '')?.toLocal();
                  final isLate = log['status'] == 'LATE';
                  return ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                    leading: CircleAvatar(
                      backgroundColor: isLate ? const Color(0xFFFEF3C7) : const Color(0xFFECFDF5),
                      child: Icon(isLate ? Icons.schedule_rounded : Icons.check_rounded, color: isLate ? const Color(0xFFD97706) : const Color(0xFF059669), size: 18),
                    ),
                    title: Text(emp['full_name']?.toString() ?? 'Agent', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                    subtitle: Text('${emp['employee_matricule'] ?? ''} • Pointé à ${dt != null ? DateFormat('HH:mm').format(dt) : '--:--'}', style: const TextStyle(fontSize: 11)),
                    trailing: Text(isLate ? 'Retard' : 'À l\'heure', style: TextStyle(color: isLate ? const Color(0xFFD97706) : const Color(0xFF059669), fontWeight: FontWeight.w900, fontSize: 11)),
                  );
                }),
              if (viewFilter == 'ALL' || viewFilter == 'MISSING')
                ...missing.map((emp) {
                  final phone = emp['phone']?.toString() ?? '';
                  final name = emp['full_name']?.toString() ?? 'Collaborateur';
                  return ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFFFFF1F2),
                      child: Icon(Icons.person_off_rounded, color: Color(0xFFE11D48), size: 18),
                    ),
                    title: Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                    subtitle: Text('${emp['employee_matricule'] ?? ''} • Pas encore arrivé', style: const TextStyle(fontSize: 11, color: Color(0xFFE11D48))),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (phone.isNotEmpty)
                          IconButton(icon: const Icon(Icons.phone_rounded, size: 18, color: Color(0xFF1D4ED8)), onPressed: () => launchUrl(Uri.parse('tel:$phone'))),
                        IconButton(
                          icon: const Icon(Icons.chat_rounded, size: 18, color: Color(0xFF059669)),
                          onPressed: () {
                            final clean = phone.replaceAll(RegExp(r'[^0-9]'), '');
                            final msg = 'Bonjour $name, rappel concernant la mission « ${mission['title']} » à ${mission['site_name']}.';
                            final url = clean.length >= 6
                                ? Uri.parse('https://wa.me/$clean?text=${Uri.encodeComponent(msg)}')
                                : Uri.parse('https://wa.me/?text=${Uri.encodeComponent(msg)}');
                            launchUrl(url, mode: LaunchMode.externalApplication);
                          },
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kpiTile(String val, String label, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(color: fg.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14), border: Border.all(color: fg.withValues(alpha: 0.25))),
      child: Column(
        children: [
          Text(val, style: TextStyle(color: fg, fontSize: 16, fontWeight: FontWeight.w900)),
          Text(label, style: TextStyle(color: fg, fontSize: 9.5, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final missions = _missions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Missions & Activités (${missions.length})', style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14, fontWeight: FontWeight.w900)),
                  const Text('Points de rendez-vous ponctuels multi-jours', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                ],
              ),
            ),
            ElevatedButton.icon(
              onPressed: () => _openMissionModal(),
              icon: const Icon(Icons.flag_rounded, size: 15),
              label: const Text('Créer Mission', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD97706), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (missions.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE2E8F0))),
            child: const Column(
              children: [
                Icon(Icons.flag_outlined, color: Color(0xFFD97706), size: 34),
                SizedBox(height: 8),
                Text('Aucune mission terrain planifiée', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                SizedBox(height: 4),
                Text(
                  'Créez un point de rendez-vous en ville pour convoquer vos équipes sur 1 ou plusieurs jours avec retour automatique au site habituel.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 11),
                ),
              ],
            ),
          )
        else
          ...missions.map((m) {
            final mid = m['id'].toString();
            final countLabel = m['assign_all'] == true
                ? 'Toute l\'entreprise (${widget.employees.length})'
                : '${(m['employee_ids'] as List<dynamic>? ?? []).length} convoqué(s)';
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0xFFE2E8F0))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(12)),
                        child: const Icon(Icons.flag_rounded, color: Color(0xFFD97706), size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(m['title']?.toString() ?? 'Mission', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5)),
                            Text('${m['site_name'] ?? ''} • Rayon ${m['radius_meters'] ?? 100}m', style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(10)),
                        child: Text(m['category']?.toString() ?? 'Continu', style: const TextStyle(color: Color(0xFF1D4ED8), fontSize: 10, fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Du ${m['start_date']} au ${m['end_date']} • ${m['morning_start'] ?? '08:00'}→${m['afternoon_end'] ?? '17:00'} • $countLabel',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _openMissionMonitorModal(m),
                          icon: const Icon(Icons.visibility_rounded, size: 15),
                          label: const Text('Suivi en direct', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        onPressed: () => _openMissionModal(m),
                        icon: const Icon(Icons.edit_rounded, color: Color(0xFF475569), size: 19),
                      ),
                      IconButton(
                        onPressed: () async {
                          final next = _missions.where((item) => item['id'].toString() != mid).toList();
                          await _api.saveMissionsAndNotify(
                            orgId: widget.session.orgId,
                            securityConfig: widget.orgSecurityConfig,
                            missions: next,
                            managerName: widget.session.managerName,
                            auditEvent: 'MISSION_DELETED',
                          );
                          widget.onToast('Mission supprimée.');
                          await widget.onRefresh();
                        },
                        icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFE11D48), size: 19),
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
