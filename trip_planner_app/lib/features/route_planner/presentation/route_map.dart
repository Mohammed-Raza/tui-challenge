import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/diagnostics.dart';
import '../../../core/load.dart';
import '../../../core/style.dart';
import '../domain/routes.dart';

typedef TileFactory = TileProvider Function();

LatLng _point(PointOnEarth p) => LatLng(p.latitude, p.longitude);

// Fit the same continuous world copy that flutter_map draws over the dateline.
({LatLng center, double zoom}) cameraFor(Iterable<LatLng> points, Size size) {
  var west = points.first.longitude, east = west, last = west;
  var top = 1.0, bottom = 0.0;
  for (final point in points) {
    final x = last + (point.longitude - last + 180) % 360 - 180;
    last = x;
    west = min(west, x);
    east = max(east, x);
    final radians = point.latitude.clamp(-85.05112878, 85.05112878) * pi / 180;
    final y = .5 - log(tan(pi / 4 + radians / 2)) / (2 * pi);
    top = min(top, y);
    bottom = max(bottom, y);
  }
  final scale = min(
    (size.width - 64) / max(1e-8, (east - west) / 360),
    (size.height - 64) / max(1e-8, bottom - top),
  );
  final zoom = (log(scale / 256) / ln2).clamp(0.0, 10.0);
  final lat = (2 * atan(exp(pi * (1 - top - bottom))) - pi / 2) * 180 / pi;
  return (
    center: LatLng(lat, ((west + east) / 2 + 180) % 360 - 180),
    zoom: zoom,
  );
}

class StopBadge extends StatelessWidget {
  const StopBadge(this.number, {super.key});
  final int number;
  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 32,
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: ocean,
      border: Border.all(color: Colors.white, width: 2),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        '$number',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 15,
          fontWeight: FontWeight.bold,
        ),
      ),
    ),
  );
}

class RouteMap extends StatefulWidget {
  const RouteMap(this.trip, {this.tiles, super.key});
  final Itinerary trip;
  final TileFactory? tiles;
  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> {
  var controller = MapController();
  bool failed = false;
  int attempt = 0;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void fail(int generation) {
    if (!mounted || generation != attempt || failed) return;
    reportFailure(const Failure(Operation.map, Problem.offline));
    setState(() => failed = true);
  }

  Widget map(Size size) {
    final legs = widget.trip.legs;
    final points = [
      _point(legs.first.start),
      for (final leg in legs) _point(leg.end),
    ];
    final camera = cameraFor(
      legs.expand((leg) => [_point(leg.start), _point(leg.end)]),
      size,
    );
    final generation = attempt;
    return FlutterMap(
      key: ValueKey(attempt),
      mapController: controller,
      options: MapOptions(
        initialCenter: camera.center,
        initialZoom: camera.zoom,
        minZoom: 0,
        maxZoom: 18,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.example.tui_mobility_hub',
          tileProvider: widget.tiles?.call(),
          panBuffer: 0,
          errorTileCallback: (_, _, _) => WidgetsBinding.instance
              .addPostFrameCallback((_) => fail(generation)),
        ),
        PolylineLayer(
          cullingMargin: null,
          polylines: [
            for (final leg in legs)
              Polyline(
                points: [_point(leg.start), _point(leg.end)],
                strokeWidth: 4,
                color: ocean,
                borderStrokeWidth: 2,
                borderColor: Colors.white,
              ),
          ],
        ),
        MarkerLayer(
          markers: [
            for (final (i, p) in points.indexed)
              Marker(point: p, width: 32, height: 32, child: StopBadge(i + 1)),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Panel(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            const Text('Route map', style: heading),
            if (!failed) _ZoomControls(controller),
          ],
        ),
        gap,
        SizedBox(
          height: 300,
          child: ClipRRect(
            borderRadius: radius,
            child: ColoredBox(
              color: soft,
              child: LayoutBuilder(
                builder: (context, box) {
                  if (!failed) {
                    try {
                      return Semantics(
                        label:
                            'Flight route: ${[widget.trip.legs.first.from, ...widget.trip.legs.map((f) => f.to)].join(' to ')}',
                        excludeSemantics: true,
                        child: map(box.biggest),
                      );
                    } catch (error, trace) {
                      reportUnexpected(error, trace);
                      final generation = attempt;
                      WidgetsBinding.instance.addPostFrameCallback(
                        (_) => fail(generation),
                      );
                    }
                  }
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Map unavailable',
                          textAlign: TextAlign.center,
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            controller.dispose();
                            controller = MapController();
                            failed = false;
                            attempt++;
                          }),
                          child: const Text('Retry map'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () async {
              final uri = Uri.parse('https://www.openstreetmap.org/copyright');
              try {
                if (await launchUrl(uri)) return;
              } catch (error, trace) {
                reportUnexpected(error, trace);
              }
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(uri.toString())));
              }
            },
            child: const Text(
              '© OpenStreetMap contributors',
              style: TextStyle(fontSize: 12),
            ),
          ),
        ),
      ],
    ),
  );
}

class _ZoomControls extends StatelessWidget {
  const _ZoomControls(this.controller);
  final MapController controller;

  void zoom(double step) {
    final camera = controller.camera;
    controller.move(camera.center, camera.clampZoom(camera.zoom + step));
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<MapEvent>(
    stream: controller.mapEventStream,
    builder: (context, snapshot) {
      final camera = snapshot.data?.camera;
      return Material(
        color: soft,
        shape: const StadiumBorder(),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Zoom out',
              icon: const Icon(Icons.remove),
              disabledColor: Colors.black38,
              onPressed: camera == null || camera.zoom == camera.minZoom
                  ? null
                  : () => zoom(-1),
            ),
            const SizedBox(height: 22, child: VerticalDivider(width: 1)),
            IconButton(
              tooltip: 'Zoom in',
              icon: const Icon(Icons.add),
              disabledColor: Colors.black38,
              onPressed: camera == null || camera.zoom == camera.maxZoom
                  ? null
                  : () => zoom(1),
            ),
          ],
        ),
      );
    },
  );
}
