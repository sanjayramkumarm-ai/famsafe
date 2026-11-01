import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../trusted/trusted_widgets.dart';

/// OpenStreetMap view for journeys. The camera is re-fitted only when [fitKey] changes,
/// so ordinary rebuilds never fight the user's panning.
class JourneyMap extends StatefulWidget {
  const JourneyMap({
    super.key, this.start, this.me, this.dest, this.routes = const [], this.selected = 0,
    this.height = 260, this.fitKey,
  });
  final LatLng? start, me, dest;
  final List<List<LatLng>> routes;
  final int selected;
  final double height;
  final Object? fitKey;
  @override
  State<JourneyMap> createState() => _JourneyMapState();
}

class _JourneyMapState extends State<JourneyMap> {
  final MapController _c = MapController();
  bool _ready = false;

  late final MapOptions _opts = MapOptions(
    initialCenter: const LatLng(20.59, 78.96),
    initialZoom: 4,
    minZoom: 2,
    maxZoom: 19,
    interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
    onMapReady: () {
      _ready = true;
      _fit();
    },
  );

  @override
  void didUpdateWidget(JourneyMap old) {
    super.didUpdateWidget(old);
    if (old.fitKey != widget.fitKey) _fit();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _fit() {
    if (!_ready) return;
    try {
      final pts = <LatLng>[];
      if (widget.routes.isNotEmpty && widget.selected < widget.routes.length) {
        pts.addAll(widget.routes[widget.selected]);
      } else {
        if (widget.me != null) pts.add(widget.me!);
        if (widget.start != null) pts.add(widget.start!);
        if (widget.dest != null) pts.add(widget.dest!);
      }
      if (pts.isEmpty) return;
      if (pts.length == 1) {
        _c.move(pts.first, 15);
        return;
      }
      _c.fitCamera(CameraFit.bounds(bounds: LatLngBounds.fromPoints(pts), padding: const EdgeInsets.all(48)));
    } catch (_) {}
  }

  void _zoom(double d) {
    try {
      final cam = _c.camera;
      _c.move(cam.center, (cam.zoom + d).clamp(2.0, 19.0));
    } catch (_) {}
  }

  Widget _dot(Color color, double size) => Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(blurRadius: 5, color: Colors.black54)],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final polys = <Polyline>[];
    for (var i = 0; i < widget.routes.length; i++) {
      if (i == widget.selected) continue;
      polys.add(Polyline(points: widget.routes[i], strokeWidth: 4, color: Colors.grey));
    }
    if (widget.selected < widget.routes.length) {
      polys.add(Polyline(points: widget.routes[widget.selected], strokeWidth: 5, color: kViolet));
    }
    final markers = <Marker>[
      if (widget.start != null) Marker(point: widget.start!, width: 18, height: 18, child: _dot(const Color(0xFF2E9E6B), 18)),
      if (widget.dest != null)
        Marker(point: widget.dest!, width: 44, height: 44, child: const Icon(Icons.location_on, color: Color(0xFFE53935), size: 44)),
      if (widget.me != null) Marker(point: widget.me!, width: 22, height: 22, child: _dot(Colors.blue, 22)),
    ];
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: widget.height,
        child: Stack(children: [
          FlutterMap(
            mapController: _c,
            options: _opts,
            children: [
              TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.famsafe.famsafe', maxNativeZoom: 19),
              PolylineLayer(polylines: polys),
              MarkerLayer(markers: markers),
              const SimpleAttributionWidget(source: Text('OpenStreetMap contributors')),
            ],
          ),
          Positioned(
            right: 8,
            top: 8,
            child: Column(children: [
              FloatingActionButton.small(heroTag: null, tooltip: 'Zoom in', onPressed: () => _zoom(1), child: const Icon(Icons.add)),
              const SizedBox(height: 6),
              FloatingActionButton.small(heroTag: null, tooltip: 'Zoom out', onPressed: () => _zoom(-1), child: const Icon(Icons.remove)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class InfoBanner extends StatelessWidget {
  const InfoBanner(this.text, this.color, this.icon, {super.key, this.actions = const []});
  final String text;
  final Color color;
  final IconData icon;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: 0.5)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, color: color),
              const SizedBox(width: 10),
              Expanded(child: Text(text)),
            ]),
            if (actions.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Wrap(spacing: 8, runSpacing: 4, children: actions)),
          ]),
        ),
      );
}