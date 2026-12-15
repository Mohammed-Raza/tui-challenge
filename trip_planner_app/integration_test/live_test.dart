import 'package:dio/dio.dart';
import 'package:trip_planner_app/core/api.dart';
import 'package:trip_planner_app/features/route_planner/domain/routes.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trip_planner_app/main.dart';
import 'package:trip_planner_app/features/route_planner/presentation/planner.dart';
import 'package:trip_planner_app/features/route_planner/presentation/screen.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('supplied service, artwork, directed searches and live tiles', (
    t,
  ) async {
    // Fail only the first connections request against an unused loopback port.
    var offline = true;
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 4),
        receiveTimeout: const Duration(seconds: 12),
        sendTimeout: const Duration(seconds: 8),
      ),
    );
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          if (offline && request.uri.path == '/connections') {
            request.path = 'http://127.0.0.1:1/connections';
          }
          handler.next(request);
        },
      ),
    );
    await t.pumpWidget(PlannerApp(createApi: () => Api(baseUrl, dio: dio)));
    final b = t.element(find.byType(PlannerScreen)).read<TripPlannerBloc>();
    Future<void> until(bool Function() ready, String why) async {
      for (var i = 0; i < 160 && !ready(); i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(ready(), isTrue, reason: why);
    }

    await until(
      () => find.text('Retry').evaluate().isNotEmpty,
      'offline feedback',
    );
    offline = false;
    await t.ensureVisible(find.text('Retry'));
    await t.tap(find.text('Retry'));
    await until(
      () => b.state.searchable && find.byType(SvgPicture).evaluate().isNotEmpty,
      'API and artwork at $baseUrl',
    );
    expect(b.state.names.length, 7);
    final graph = b.state.flights.data!;
    final pairs = [
      for (final from in b.state.names)
        for (final to in b.state.names)
          if (from != to) findCheapestRoute(graph, from, to),
    ];
    expect(pairs.length, 42);
    expect(pairs.whereType<Itinerary>().length, 36);
    Future<void> choose(int index, String name) async {
      final field = find.byType(TextField).at(index);
      await t.ensureVisible(field);
      await t.enterText(field, name.substring(0, 3));
      await t.pumpAndSettle();
      await t.tap(find.text(name).last);
      await t.pumpAndSettle();
    }

    await choose(0, 'London');
    await choose(1, 'Cape Town');
    for (final fare in [r'$520', r'$220', r'$100', r'$200']) {
      expect(find.text(fare), findsOneWidget);
    }
    expect(t.widget<MarkerLayer>(find.byType(MarkerLayer)).markers.length, 4);
    expect(
      t.widget<PolylineLayer>(find.byType(PolylineLayer)).polylines.length,
      3,
    );
    await t.ensureVisible(find.byType(FlutterMap));
    await until(
      () => t
          .widgetList<RawImage>(
            find.descendant(
              of: find.byType(TileLayer),
              matching: find.byType(RawImage),
            ),
          )
          .any((w) => w.image != null),
      'real tile image',
    );
    expect(find.text('Retry image'), findsNothing);
    final controller = t
        .widget<FlutterMap>(find.byType(FlutterMap))
        .mapController!;
    final initialZoom = controller.camera.zoom;
    await t.ensureVisible(find.byTooltip('Zoom in'));
    await t.tap(find.byTooltip('Zoom in'));
    await t.pumpAndSettle();
    expect(controller.camera.zoom, closeTo(initialZoom + 1, 1e-8));
    await t.tap(find.byTooltip('Zoom out'));
    await t.pumpAndSettle();
    expect(controller.camera.zoom, closeTo(initialZoom, 1e-8));
    for (final (from, to, total) in [
      ('London', 'Tokyo', '220'),
      ('Tokyo', 'London', '200'),
      ('New York', 'Porto', '520'),
      ('Porto', 'London', null),
    ]) {
      b
        ..add(DepartureChanged(from))
        ..add(DestinationChanged(to));
      await t.pumpAndSettle();
      expect(b.state.route.trip?.total.toString(), total);
      if (total == null) {
        expect(
          find.textContaining('No route found from Porto to London'),
          findsOneWidget,
        );
      }
    }
  });
}
