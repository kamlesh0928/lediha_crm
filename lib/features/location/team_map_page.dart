import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart' show Position;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme.dart';
import '../../core/util.dart';
import '../../core/widgets.dart';
import '../../data/app_auth.dart';
import '../../data/queries.dart';
import '../../data/store.dart';
import '../followups/followups_page.dart' show callNumber;
import 'location_service.dart';
import 'map_links.dart';

/// Admin: where is everyone? Who is on duty, who has no signal and why, and the route someone took.
/// Needs internet; shows the last known picture when offline. Refreshes every 30 seconds.
class TeamMapPage extends StatefulWidget {
  const TeamMapPage({super.key, this.initialDate, this.focusUserId});

  final DateTime? initialDate;

  /// Open with this person selected (for example from an employee's page).
  final String? focusUserId;

  @override
  State<TeamMapPage> createState() => _TeamMapPageState();
}

class _TeamMapPageState extends State<TeamMapPage> {
  final _map = MapController();
  Timer? _timer;
  List<Rec> _team =
      []; // from team_status(): everyone, with their latest position if any
  List<LatLng> _route = [];
  String? _selected;
  late DateTime _day = widget.initialDate ?? DateTime.now();
  bool _loading = true;
  bool _onlyOnDuty = false;
  bool _loadingRoute = false;
  String? _note;

  @override
  void initState() {
    super.initState();
    _refresh(first: true);
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh({bool first = false}) async {
    try {
      final res = await Supabase.instance.client.rpc('team_status');
      _team = List<Rec>.from(
        (res as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      await Store.setMeta('team_status', jsonEncode(_team));
      _note = null;
    } catch (e) {
      final missing =
          e is PostgrestException &&
          (e.code == 'PGRST202' || e.code == '42883');
      if (missing) {
        // Migration 0003 not run yet: fall back to the basic list so the map still works.
        try {
          _team = await _basicTeam();
          _note =
              'Basic mode. For the full status view, run supabase/migrations/0003_admin_attendance_tracking.sql in Supabase.';
        } catch (e2) {
          _note = 'Could not load positions: $e2';
        }
      } else {
        final cached = await Store.getMeta('team_status');
        if (cached != null) {
          _team = List<Rec>.from(
            (jsonDecode(cached) as List).map(
              (e) => Map<String, dynamic>.from(e as Map),
            ),
          );
          _note = 'Offline - showing the last known positions.';
        } else {
          _note = 'Could not load: $e';
        }
      }
    }
    if (!mounted) return;
    setState(() => _loading = false);
    if (first) {
      final id = widget.focusUserId;
      final p = id == null ? null : _byId(id);
      if (p != null && _hasPos(p)) {
        await _focus(p);
      } else {
        _fit(_visiblePoints());
      }
    }
  }

  /// Works with the original database (migration 0001): positions + attendance + profiles.
  Future<List<Rec>> _basicTeam() async {
    final res = await Supabase.instance.client.rpc('latest_locations');
    final pings = {
      for (final p in (res as List))
        p['user_id'].toString(): Map<String, dynamic>.from(p as Map),
    };
    final now = DateTime.now();
    final onDuty = {
      for (final a in await Q.attendance())
        if (a['check_in_at'] != null &&
            a['check_out_at'] == null &&
            now.difference(parseDt(a['check_in_at'])!) <
                const Duration(hours: 16))
          a['user_id'].toString(),
    };
    return [
      for (final p in await Q.staff())
        {
          'user_id': p['id'],
          'full_name': p['full_name'],
          'role': p['role'],
          'phone': p['phone'],
          'lat': pings[p['id'].toString()]?['lat'],
          'lng': pings[p['id'].toString()]?['lng'],
          'recorded_at': pings[p['id'].toString()]?['recorded_at'],
          'last_seen_at': null,
          'on_duty': onDuty.contains(p['id'].toString()),
        },
    ];
  }

  Rec? _byId(String id) {
    for (final p in _team) {
      if (p['user_id'].toString() == id) return p;
    }
    return null;
  }

  bool _hasPos(Rec p) => p['lat'] != null && p['lng'] != null;
  LatLng _point(Rec p) => LatLng(toNum(p['lat']), toNum(p['lng']));
  bool _onDuty(Rec p) => p['on_duty'] == true;

  List<Rec> get _shown => [
    for (final p in _team)
      if (!_onlyOnDuty || _onDuty(p)) p,
  ];

  List<LatLng> _visiblePoints() => [
    for (final p in _shown)
      if (_hasPos(p)) _point(p),
  ];

  void _fit(List<LatLng> pts) {
    if (pts.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        if (pts.length == 1) {
          _map.move(pts.first, 15);
        } else {
          _map.fitCamera(
            CameraFit.coordinates(
              coordinates: pts,
              padding: const EdgeInsets.all(48),
              maxZoom: 16,
            ),
          );
        }
      } catch (_) {
        /* map not ready yet */
      }
    });
  }

  String _ago(DateTime? t) {
    if (t == null) return 'never';
    final m = DateTime.now().difference(t).inMinutes;
    if (m < 1) return 'just now';
    if (m < 60) return '$m min ago';
    if (m < 1440) return '${m ~/ 60} h ago';
    return fmtDateTime(t);
  }

  /// Plain-language status plus the most likely reason when there is no fresh position.
  ({String label, String? hint, Color color, IconData icon}) _status(Rec p) {
    final rec = parseDt(p['recorded_at']);
    final seen = parseDt(p['last_seen_at']);
    if (!_onDuty(p)) {
      return (
        label: 'Off duty${rec != null ? ' - last position ${_ago(rec)}' : ''}',
        hint: null,
        color: AppColors.textMuted,
        icon: Icons.person_pin_circle_outlined,
      );
    }
    if (rec != null && DateTime.now().difference(rec).inMinutes <= 15) {
      return (
        label: 'On duty - live (${_ago(rec)})',
        hint: null,
        color: AppColors.statusConverted,
        icon: Icons.my_location,
      );
    }
    String hint;
    if (seen == null) {
      hint =
          'The app has never been opened on their phone. Ask them to sign in.';
    } else if (DateTime.now().difference(seen).inMinutes > 30) {
      hint = 'App last used ${_ago(seen)}. Ask them to open the app.';
    } else {
      hint =
          'The app is open but sends no position. Location may be off - tap Locate now or call them.';
    }
    return (
      label: rec == null
          ? 'On duty - no position yet'
          : 'On duty - signal lost (${_ago(rec)})',
      hint: hint,
      color: AppColors.statusContacted,
      icon: Icons.location_off_outlined,
    );
  }

  Future<void> _focus(Rec p) async {
    if (!_hasPos(p)) return;
    try {
      _map.move(_point(p), 15);
    } catch (_) {}
    await _loadRoute(p['user_id'].toString());
  }

  Future<void> _loadRoute(String userId) async {
    setState(() {
      _selected = userId;
      _route = [];
      _loadingRoute = true;
    });
    try {
      final start = DateTime(_day.year, _day.month, _day.day);
      final rows = await Supabase.instance.client
          .from('location_pings')
          .select('lat,lng,recorded_at')
          .eq('user_id', userId)
          .gte('recorded_at', start.toUtc().toIso8601String())
          .lt(
            'recorded_at',
            start.add(const Duration(days: 1)).toUtc().toIso8601String(),
          )
          .order('recorded_at', ascending: true)
          .limit(2000);
      final pts = [
        for (final r in rows) LatLng(toNum(r['lat']), toNum(r['lng'])),
      ];
      if (!mounted) return;
      setState(() => _route = pts);
      if (pts.length > 1) _fit(pts);
    } catch (_) {
      if (mounted) toast(context, 'Could not load the route (offline?).');
    }
    if (mounted) setState(() => _loadingRoute = false);
  }

  double get _routeKm {
    const d = Distance();
    var m = 0.0;
    for (var i = 1; i < _route.length; i++) {
      m += d.as(LengthUnit.Meter, _route[i - 1], _route[i]);
    }
    return m / 1000;
  }

  Future<void> _pickDay() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime.now().subtract(const Duration(days: 120)),
      lastDate: DateTime.now(),
    );
    if (d == null) return;
    setState(() => _day = d);
    if (_selected != null) await _loadRoute(_selected!);
  }

  /// Asks the person's phone to send a position right now (works while they are on duty and the
  /// app is running - which it is, because tracking keeps it alive).
  Future<void> _locateNow(Rec p) async {
    if (!_onDuty(p)) {
      toast(
        context,
        '${p['full_name']} is off duty, so their location is not recorded.',
      );
      return;
    }
    try {
      await Supabase.instance.client.from('location_requests').insert({
        'user_id': p['user_id'],
        'requested_by': AppAuth.instance.uid,
      });
      if (!mounted) return;
      toast(context, 'Asked ${p['full_name']}\'s phone for a position...');
      await Future.delayed(const Duration(seconds: 8));
      await _refresh();
    } catch (e) {
      if (mounted) toast(context, 'Could not send the request: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    final withPos = shown.where(_hasPos).toList();
    final selectedName = _selected == null
        ? null
        : str(_byId(_selected!)?['full_name']);
    final center = withPos.isNotEmpty
        ? _point(withPos.first)
        : const LatLng(18.5204, 73.8567);
    final onDutyCount = _team.where(_onDuty).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Team Location'),
        actions: [
          // Admin can share their own position to check that the whole chain works.
          ValueListenableBuilder<bool>(
            valueListenable: LocationService.isTracking,
            builder: (context, on, _) => IconButton(
              tooltip: on
                  ? 'Stop sharing my location'
                  : 'Share my location (test)',
              icon: Icon(on ? Icons.gps_fixed : Icons.gps_not_fixed),
              onPressed: () async {
                if (!on && !await LocationService.ensureReady(context)) return;
                await LocationService.toggleTracking();
                await Future.delayed(const Duration(seconds: 3));
                await _refresh();
              },
            ),
          ),
          IconButton(
            tooltip: 'Show everyone',
            icon: const Icon(Icons.zoom_out_map),
            onPressed: () => _fit(_visiblePoints()),
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _refresh,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_note != null)
            Container(
              width: double.infinity,
              color: AppColors.brandYellowLight,
              padding: const EdgeInsets.all(8),
              child: Text(_note!, style: const TextStyle(fontSize: 12)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
            child: Row(
              children: [
                ChoiceChip(
                  label: Text('On duty ($onDutyCount)'),
                  selected: _onlyOnDuty,
                  onSelected: (_) => setState(() => _onlyOnDuty = true),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Everyone'),
                  selected: !_onlyOnDuty,
                  onSelected: (_) => setState(() => _onlyOnDuty = false),
                ),
                const Spacer(),
                Flexible(
                  child: TextButton.icon(
                    onPressed: _pickDay,
                    icon: const Icon(Icons.event, size: 18),
                    label: Text(
                      sameDay(_day, DateTime.now()) ? 'Today' : fmtDate(_day),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 5,
            child: FlutterMap(
              mapController: _map,
              options: MapOptions(initialCenter: center, initialZoom: 12),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.lediha.lediha_crm',
                ),
                if (_route.length > 1)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: _route,
                        strokeWidth: 5,
                        color: AppColors.brandRed,
                      ),
                    ],
                  ),
                if (_route.length > 1)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: _route.first,
                        width: 24,
                        height: 24,
                        child: const Icon(
                          Icons.flag_circle,
                          color: AppColors.statusConverted,
                          size: 24,
                        ),
                      ),
                      Marker(
                        point: _route.last,
                        width: 24,
                        height: 24,
                        child: const Icon(
                          Icons.stop_circle,
                          color: AppColors.brandRedDark,
                          size: 24,
                        ),
                      ),
                    ],
                  ),
                ValueListenableBuilder<Position?>(
                  valueListenable: LocationService.latestPosition,
                  builder: (context, pos, _) => MarkerLayer(
                    markers: [
                      if (pos != null && LocationService.isTracking.value)
                        Marker(
                          point: LatLng(pos.latitude, pos.longitude),
                          width: 40,
                          height: 40,
                          child: const Icon(
                            Icons.my_location,
                            color: Colors.blue,
                            size: 30,
                          ),
                        ),
                    ],
                  ),
                ),
                MarkerLayer(
                  markers: [
                    for (final p in withPos)
                      Marker(
                        point: _point(p),
                        width: 96,
                        height: 62,
                        child: GestureDetector(
                          onTap: () => _focus(p),
                          child: Column(
                            children: [
                              Container(
                                constraints: const BoxConstraints(maxWidth: 92),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: AppColors.divider),
                                ),
                                child: Text(
                                  (str(p['full_name']) ?? '').split(' ').first,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.location_on,
                                size: 34,
                                color: p['user_id'].toString() == _selected
                                    ? AppColors.brandRed
                                    : _status(p).color,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                RichAttributionWidget(
                  attributions: [
                    TextSourceAttribution('\u00A9 OpenStreetMap contributors'),
                  ],
                ),
              ],
            ),
          ),
          if (_selected != null)
            Container(
              width: double.infinity,
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: _loadingRoute
                  ? const Text(
                      'Loading route...',
                      style: TextStyle(fontSize: 12),
                    )
                  : Text(
                      _route.length > 1
                          ? '${selectedName ?? 'Route'} - ${sameDay(_day, DateTime.now()) ? 'today' : fmtDate(_day)}: '
                                '${_route.length} points, about ${_routeKm.toStringAsFixed(1)} km '
                                '(green flag = start, red = end)'
                          : 'No route recorded for ${selectedName ?? 'this person'} on this day.',
                      style: const TextStyle(fontSize: 12),
                    ),
            ),
          Expanded(
            flex: 5,
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : shown.isEmpty
                ? const EmptyState(
                    'Nobody to show yet.\n'
                    '1) Mark an employee present in Attendance.\n'
                    '2) They open the app and allow location.\n'
                    '3) Their position appears here within a few minutes.',
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(10, 4, 10, 16),
                    itemCount: shown.length,
                    itemBuilder: (_, i) => _tile(shown[i]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _tile(Rec p) {
    final st = _status(p);
    final id = p['user_id'].toString();
    final phone = str(p['phone']) ?? '';
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: id == _selected ? AppColors.brandRed : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _hasPos(p)
            ? () => _focus(p)
            : () => toast(
                context,
                'No position received from ${p['full_name']} yet.',
              ),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: st.color.withAlpha(36),
                    child: Icon(st.icon, color: st.color, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          str(p['full_name']) ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          st.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: st.color,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (st.hint != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    st.hint!,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              // Wrap, not Row: the buttons flow onto a second line on narrow phones instead of overflowing.
              Wrap(
                spacing: 6,
                runSpacing: 0,
                children: [
                  if (_onDuty(p))
                    TextButton.icon(
                      onPressed: () => _locateNow(p),
                      icon: const Icon(Icons.radar, size: 18),
                      label: const Text('Locate now'),
                    ),
                  if (_hasPos(p))
                    TextButton.icon(
                      onPressed: () => _loadRoute(id),
                      icon: const Icon(Icons.route, size: 18),
                      label: const Text('Route'),
                    ),
                  if (_hasPos(p))
                    TextButton.icon(
                      onPressed: () =>
                          openInMaps(toNum(p['lat']), toNum(p['lng'])),
                      icon: const Icon(Icons.directions, size: 18),
                      label: const Text('Maps'),
                    ),
                  if (phone.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => callNumber(phone),
                      icon: const Icon(Icons.call, size: 18),
                      label: const Text('Call'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
