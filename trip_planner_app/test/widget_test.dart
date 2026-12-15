import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:trip_planner_app/features/route_planner/presentation/route_map.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_planner_app/core/load.dart';
import 'package:trip_planner_app/core/style.dart';
import 'package:trip_planner_app/features/destinations/domain/cities.dart';
import 'package:trip_planner_app/features/destinations/presentation/carousel.dart';
import 'package:trip_planner_app/features/route_planner/presentation/planner.dart';
import 'package:trip_planner_app/features/route_planner/presentation/screen.dart';

import 'planner_test.dart' show Flights, Cities;
import 'route_test.dart' show flight;

import 'package:trip_planner_app/features/route_planner/domain/routes.dart';

class Tiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(TileProvider.transparentImage);
}

const long = 'Very long and unusually detailed city name';
const svg =
    '<svg viewBox="0 0 120 80" xmlns="http://www.w3.org/2000/svg"><rect width="120" height="80" fill="#96dcef"/><circle cx="60" cy="40" r="25" fill="#ffba72"/></svg>';
Future<TripPlannerBloc> render(
  WidgetTester tester, {
  double width = 390,
  double scale = 1,
  Flights? flights,
  Cities? cities,
  Future<String> Function(Uri)? artwork,
  TileProvider Function()? tiles,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 844);
  addTearDown(tester.view.reset);
  final b = TripPlannerBloc(
    flights ??
        Flights(
          () async => [
            flight('Alpha', 'Mid', 20, 179),
            flight('Mid', 'Beta', 30),
            flight('Alpha', 'Beta', 100),
          ],
        ),
    cities ??
        Cities(
          () async => CityCatalog([
            for (final name in ['Alpha', 'Beta', 'Mid', long])
              City(name, Uri.parse('http://example.org/$name.svg')),
          ]),
        ),
    findCheapestRoute,
  );
  addTearDown(b.close);
  await tester.pumpWidget(
    MaterialApp(
      theme: plannerTheme,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: BlocProvider.value(
            value: b..add(PlannerStarted()),
            child: PlannerScreen(
              artwork: artwork ?? (_) async => svg,
              tiles: tiles ?? Tiles.new,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return b;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final dir =
        "${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts";
    for (final family in ['Roboto', 'MaterialIcons']) {
      final loader = FontLoader(family);
      for (final name
          in family == 'Roboto'
              ? ['Roboto-Regular.ttf', 'Roboto-Bold.ttf']
              : ['MaterialIcons-Regular.otf']) {
        loader.addFont(
          File('$dir/$name').readAsBytes().then((v) => ByteData.sublistView(v)),
        );
      }
      await loader.load();
    }
  });
  test('short Pacific crossing and bounded coincident camera', () {
    final pacific = cameraFor([
      const LatLng(0, 179),
      const LatLng(0, -179),
    ], const Size(300, 300));
    expect(pacific.center.longitude.abs(), 180);
    expect(pacific.zoom, greaterThan(6));
    final same = cameraFor([
      const LatLng(0, 0),
      const LatLng(0, 0),
    ], const Size(300, 300));
    expect(same.zoom, 10);
  });
  testWidgets('image retry leaves the selected city and flights intact', (
    t,
  ) async {
    var broken = true;
    final flights = Flights(() async => [flight('Alpha', 'Beta', 5)]);
    final b = await render(
      t,
      flights: flights,
      artwork: (uri) async {
        if (broken && uri.path.contains('Alpha')) {
          throw const Failure(Operation.artwork, Problem.offline);
        }
        return svg;
      },
    );
    await t.tap(find.text('Alpha'));
    await t.pumpAndSettle();
    broken = false;
    await t.tap(find.text('Retry image'));
    await t.pumpAndSettle();
    expect(find.text('Retry image'), findsNothing);
    expect(flights.calls, 1);
    expect(b.state.to, 'Alpha');
  });
  bool zoomEnabled(WidgetTester t, IconData icon) =>
      t.widget<IconButton>(find.widgetWithIcon(IconButton, icon)).onPressed !=
      null;

  testWidgets('map initialization failure and map-only retry', (t) async {
    var broken = true;
    final b = await render(
      t,
      tiles: () {
        if (broken) throw StateError('tiles');
        return Tiles();
      },
    );
    b
      ..add(DepartureChanged('Alpha'))
      ..add(DestinationChanged('Beta'));
    await t.pumpAndSettle();
    expect(find.text(r'$50'), findsOneWidget);
    expect(find.byTooltip('Zoom in'), findsNothing);
    broken = false;
    await t.ensureVisible(find.text('Retry map'));
    await t.pumpAndSettle();
    await t.tap(find.text('Retry map'));
    await t.pumpAndSettle();
    expect(find.byType(MarkerLayer), findsOneWidget);
    expect(zoomEnabled(t, Icons.add), isTrue);
  });
  testWidgets('zoom buttons preserve the center and respect map limits', (
    t,
  ) async {
    final b = await render(t);
    b
      ..add(DepartureChanged('Alpha'))
      ..add(DestinationChanged('Beta'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byType(RouteMap));
    await t.pumpAndSettle();
    final controller = t
        .widget<FlutterMap>(find.byType(FlutterMap))
        .mapController!;
    final zoomIn = find.byTooltip('Zoom in');
    final zoomOut = find.byTooltip('Zoom out');
    final start = controller.camera;
    await t.tap(zoomIn);
    await t.pumpAndSettle();
    expect(controller.camera.zoom, closeTo(start.zoom + 1, 1e-8));
    expect(controller.camera.center, start.center);
    await t.tap(zoomOut);
    await t.pumpAndSettle();
    expect(controller.camera.zoom, closeTo(start.zoom, 1e-8));

    final focus = t.getCenter(find.byType(FlutterMap));
    final left = await t.startGesture(focus - const Offset(30, 0));
    final right = await t.startGesture(focus + const Offset(30, 0));
    for (var i = 0; i < 5; i++) {
      await left.moveBy(const Offset(-10, 0));
      await right.moveBy(const Offset(10, 0));
      await t.pump(const Duration(milliseconds: 30));
    }
    await left.up();
    await right.up();
    await t.pumpAndSettle();
    final pinched = controller.camera.zoom;
    expect(pinched, greaterThan(start.zoom));
    await t.tap(zoomIn);
    await t.pumpAndSettle();
    expect(controller.camera.zoom, closeTo(pinched + 1, 1e-8));

    const center = LatLng(10, 20);
    controller.move(center, 17.75);
    await t.pumpAndSettle();
    await t.tap(zoomIn);
    await t.pumpAndSettle();
    expect(controller.camera.zoom, 18);
    expect(controller.camera.center, center);
    expect(zoomEnabled(t, Icons.add), isFalse);
    controller.move(center, 0.25);
    await t.pumpAndSettle();
    await t.tap(zoomOut);
    await t.pumpAndSettle();
    expect(controller.camera.zoom, 0);
    expect(zoomEnabled(t, Icons.remove), isFalse);
    expect(zoomEnabled(t, Icons.add), isTrue);
  });
  testWidgets('denied service shows setup guidance, catalog stays tappable', (
    t,
  ) async {
    final b = await render(
      t,
      flights: Flights(
        () async => throw const Failure(Operation.flights, Problem.denied),
      ),
    );
    expect(find.textContaining('Access denied'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    await t.tap(find.text('Alpha'));
    await t.pumpAndSettle();
    expect(b.state.to, 'Alpha');
  });
  testWidgets('rate limit disables retry and blocks pull requests', (t) async {
    final repo = Flights(
      () async => throw Failure(
        Operation.flights,
        Problem.limited,
        retryAt: DateTime.now().add(const Duration(minutes: 1)),
      ),
    );
    final b = await render(t, flights: repo);
    expect(find.text('Retry later'), findsOneWidget);
    b
      ..add(RetryRequested(Operation.flights))
      ..add(RefreshRequested());
    await t.pumpAndSettle();
    expect(repo.calls, 1);
  });

  testWidgets('swipe, tap, autocomplete, map, swap and edit', (t) async {
    final b = await render(t);
    await t.drag(find.byType(PageView), const Offset(-300, 0));
    await t.pumpAndSettle();
    await t.tap(find.text('Beta'));
    await t.pumpAndSettle();
    expect(b.state.to, 'Beta');
    await t.enterText(find.byType(TextField).first, 'alP');
    await t.pumpAndSettle();
    await t.tap(find.text('Alpha').last);
    await t.pumpAndSettle();
    expect(find.text(r'$50'), findsOneWidget);
    expect(find.text(r'$20'), findsOneWidget);
    expect(find.text(r'$30'), findsOneWidget);
    expect(t.widget<MarkerLayer>(find.byType(MarkerLayer)).markers.length, 3);
    expect(
      t.widget<PolylineLayer>(find.byType(PolylineLayer)).polylines.length,
      2,
    );
    await t.tap(find.byTooltip('Swap cities'));
    await t.pumpAndSettle();
    expect(
      find.textContaining('No route found from Beta to Alpha'),
      findsOneWidget,
    );
    await t.tap(find.byTooltip('Swap cities'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'unknown');
    await t.pumpAndSettle();
    expect(find.text(r'$50'), findsNothing);
    expect(find.text('No matching cities'), findsOneWidget);
  });
  testWidgets('failed pull preserves selection, inline retry updates fare', (
    t,
  ) async {
    final repo = Flights(() async => [flight('Alpha', 'Beta', 20)]);
    final b = await render(t, flights: repo);
    b
      ..add(DepartureChanged('Alpha'))
      ..add(DestinationChanged('Beta'));
    await t.pumpAndSettle();
    repo.next = () async =>
        throw const Failure(Operation.flights, Problem.offline);
    await t.drag(find.text('Plan your trip'), const Offset(0, 420));
    await t.pumpAndSettle();
    expect(find.textContaining('outdated'), findsOneWidget);
    expect(find.text(r'$20'), findsNWidgets(2));
    repo.next = () async => [flight('Alpha', 'Beta', 35.5)];
    await t.tap(find.text('Retry'));
    await t.pumpAndSettle();
    expect(find.text(r'$35.50'), findsNWidgets(2));
  });
  for (final error in {
    Problem.setup: 'Set API_BASE_URL',
    Problem.timeout: 'too long',
    Problem.server: 'temporarily unavailable',
    Problem.data: 'couldn’t be read',
    Problem.missing: 'Endpoint missing',
    Problem.configuration: 'certificate',
    Problem.request: 'Invalid request',
    Problem.unexpected: 'Something went wrong',
  }.entries) {
    testWidgets('flight failure and eligibility: ${error.key}', (t) async {
      final failure = Failure(Operation.flights, error.key);
      final repo = Flights(() async => throw failure);
      await render(t, flights: repo);
      expect(find.textContaining(error.value), findsOneWidget);
      if (!failure.retryable) {
        expect(find.text('Retry'), findsNothing);
        return;
      }
      repo.next = () async => [flight('Alpha', 'Beta', 20)];
      await t.tap(find.text('Retry'));
      await t.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(2));
      expect(find.textContaining(error.value), findsNothing);
    });
  }
  testWidgets(
    'catalog failure falls back to flight cards and reloads in place',
    (t) async {
      final cities = Cities(
        () async => throw const Failure(Operation.catalog, Problem.offline),
      );
      final b = await render(t, cities: cities);
      await t.tap(find.text('Alpha'));
      await t.pumpAndSettle();
      expect(b.state.to, 'Alpha');
      expect(find.byType(TextField), findsNWidgets(2));
      cities.next = () async =>
          CityCatalog([City('Alpha', Uri.parse('https://example.org/a.svg'))]);
      await t.tap(find.text('Retry destinations'));
      await t.pumpAndSettle();
      expect(find.text('Retry destinations'), findsNothing);
      expect(b.state.to, 'Alpha');
    },
  );
  testWidgets('same city guidance and clear action', (t) async {
    final b = await render(t);
    b
      ..add(DepartureChanged('Alpha'))
      ..add(DestinationChanged('Alpha'));
    await t.pumpAndSettle();
    expect(find.textContaining('different cities'), findsOneWidget);
    await t.tap(find.byTooltip('Clear To'));
    await t.pumpAndSettle();
    expect(b.state.to, isNull);
    expect(b.state.from, 'Alpha');
  });
  testWidgets('Android startup with zero available width defers paging', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 0,
            child: Carousel(
              const [City('Alpha')],
              null,
              (_) {},
              (_) async => svg,
            ),
          ),
        ),
      ),
    );
    expect(t.takeException(), isNull);
    expect(find.byType(PageView), findsNothing);
  });
  testWidgets('keyboard selection and labeled touch targets', (t) async {
    final b = await render(t);
    await t.enterText(find.byType(TextField).first, 'alph');
    await t.pumpAndSettle();
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(b.state.from, 'Alpha');
    await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
  });
  testWidgets('coordinate-only refresh refits map with same names and fares', (
    t,
  ) async {
    var longitude = 10.0;
    final b = await render(
      t,
      flights: Flights(() async => [flight('Alpha', 'Beta', 2, longitude)]),
    );
    b
      ..add(DepartureChanged('Alpha'))
      ..add(DestinationChanged('Beta'));
    await t.pumpAndSettle();
    FlutterMap map() => t.widget<FlutterMap>(find.byType(FlutterMap));
    expect(map().options.initialCenter.longitude, closeTo(5, .01));
    longitude = 40;
    b.add(RefreshRequested());
    await t.pumpAndSettle();
    expect(map().options.initialCenter.longitude, closeTo(20, .01));
    expect(find.text('Direct flight'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
  });
  for (final width in [320.0, 390.0, 900.0]) {
    testWidgets('large text and long names at $width', (t) async {
      final b = await render(
        t,
        width: width,
        scale: 2,
        flights: Flights(() async => [flight(long, 'Beta', 123456.78)]),
      );
      b
        ..add(DepartureChanged(long))
        ..add(DestinationChanged('Beta'));
      await t.pumpAndSettle();
      expect(find.text(r'$123456.78'), findsNWidgets(2));
      expect(t.takeException(), isNull);
    });
  }
  for (final mode in ['loading', 'success', 'empty', 'error']) {
    testWidgets('golden $mode', (t) async {
      final gate = Completer<List<Flight>>();
      final b = await render(
        t,
        flights: Flights(
          () async => switch (mode) {
            'loading' => gate.future,
            'empty' => <Flight>[],
            'error' => throw const Failure(Operation.flights, Problem.offline),
            _ => [flight('Alpha', 'Beta', 24)],
          },
        ),
      );
      if (mode == 'success') {
        b
          ..add(DepartureChanged('Alpha'))
          ..add(DestinationChanged('Beta'));
        await t.pumpAndSettle();
      }
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/$mode.png'),
      );
      gate.complete([]);
      await t.pumpAndSettle();
    });
  }
}
