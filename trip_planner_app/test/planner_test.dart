import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_planner_app/core/load.dart';
import 'package:trip_planner_app/features/destinations/domain/cities.dart';
import 'package:trip_planner_app/features/route_planner/domain/routes.dart';
import 'package:trip_planner_app/features/route_planner/presentation/planner.dart';

import 'route_test.dart' show flight;

class FakeSource<T> implements Source<T> {
  FakeSource(this.next);
  Future<T> Function() next;
  int calls = 0, cancels = 0;
  @override
  Future<T> load() {
    calls++;
    return next();
  }

  @override
  void cancel() {
    cancels++;
  }
}

class Flights extends FakeSource<List<Flight>> implements FlightRepository {
  Flights(super.next);
}

class Cities extends FakeSource<CityCatalog> implements CityRepository {
  Cities(super.next);
}

Future<void> tick() => Future<void>.delayed(Duration.zero);

void main() {
  late Flights flights;
  late Cities cities;
  TripPlannerBloc build([RouteFinder finder = findCheapestRoute]) =>
      TripPlannerBloc(flights, cities, finder);
  setUp(() {
    flights = Flights(() async => [flight('A', 'B', 5)]);
    cities = Cities(
      () async => CityCatalog([const City('Z'), const City('B')]),
    );
  });
  blocTest<TripPlannerBloc, TripPlannerState>(
    'catalog first, union includes arrival-only city',
    build: () {
      flights.next = () async {
        await tick();
        return [flight('A', 'B', 1)];
      };
      return build();
    },
    act: (b) => b.add(PlannerStarted()),
    expect: () => [
      isA<TripPlannerState>().having(
        (s) => s.flights.loading && s.catalog.loading,
        'loading',
        true,
      ),
      isA<TripPlannerState>().having((s) => s.names, 'catalog', ['B', 'Z']),
      isA<TripPlannerState>().having((s) => s.names, 'union', ['A', 'B', 'Z']),
    ],
  );
  Future<TripPlannerBloc> selected([
    RouteFinder finder = findCheapestRoute,
  ]) async {
    final b = build(finder)..add(PlannerStarted());
    addTearDown(b.close);
    await tick();
    b
      ..add(DepartureChanged('A'))
      ..add(DestinationChanged('B'));
    await tick();
    return b;
  }

  test('selection, swap, same, invalid', () async {
    final b = await selected();
    expect(b.state.route.trip!.total.toString(), '5');
    b.add(CitiesSwapped());
    await tick();
    expect(b.state.route.kind, Outcome.unreachable);
    b.add(DestinationChanged('B'));
    await tick();
    expect(b.state.route.kind, Outcome.sameCity);
    b.add(DepartureChanged('unknown'));
    await tick();
    expect(b.state.from, isNull);
  });
  test(
    'flights first, failed catalog, duplicate retries and recovery',
    () async {
      final gate = Completer<CityCatalog>();
      cities.next = () => gate.future;
      final b = await selected();
      expect(b.state.route.kind, Outcome.found);
      gate.completeError(const Failure(Operation.catalog, Problem.offline));
      await tick();
      final retry = Completer<CityCatalog>();
      cities.next = () => retry.future;
      b
        ..add(RetryRequested(Operation.catalog))
        ..add(RetryRequested(Operation.catalog));
      await tick();
      expect(cities.calls, 2);
      retry.complete(CityCatalog([]));
      await tick();
      expect(flights.calls, 1);
      expect(b.state.catalog.error, isNull);
    },
  );
  test(
    'refresh preserves edits, merges new prices, coordinates and removals',
    () async {
      final b = await selected();
      final gate = Completer<List<Flight>>();
      flights.next = () => gate.future;
      final done = b.refresh();
      await tick();
      b.add(DestinationChanged(null));
      await tick();
      gate.complete([flight('A', 'B', 9, 30)]);
      await done;
      expect(b.state.route.trip, isNull);
      b.add(DestinationChanged('B'));
      await tick();
      expect(b.state.route.trip!.legs.first.start.longitude, 30);
      expect(b.state.route.trip!.total.toString(), '9');
      flights.next = () async => [flight('X', 'Y', 1)];
      await b.refresh();
      expect(b.state.from, isNull);
    },
  );
  test('failed refresh retains fares and empty success clears them', () async {
    final b = await selected();
    flights.next = () async =>
        throw const Failure(Operation.flights, Problem.timeout);
    await b.refresh();
    expect(b.state.flights.error, isNotNull);
    expect(b.state.route.kind, Outcome.found);
    flights.next = () async => [];
    await b.refresh();
    expect(b.state.route.trip, isNull);
    expect(b.state.flights.error, isNull);
  });
  test('supersession, cancellation and disposal', () async {
    final old = Completer<List<Flight>>();
    flights.next = () => old.future;
    final b = build()..add(PlannerStarted());
    await tick();
    flights.next = () async => [flight('X', 'Y', 7)];
    await b.refresh();
    old.complete([flight('C', 'D', 9)]);
    await tick();
    expect(b.state.names, contains('X'));
    flights.next = () async =>
        throw const Failure(Operation.flights, Problem.cancelled);
    await b.refresh();
    expect(b.state.flights.error, isNull);
    final pending = Completer<List<Flight>>();
    flights.next = () => pending.future;
    final done = b.refresh();
    await tick();
    await b.close();
    await done;
    pending.complete([]);
    await tick();
    expect(flights.cancels, greaterThan(1));
  });
  test(
    'route error is distinct from no path, retry preserves selections',
    () async {
      var fail = true;
      final b = await selected((g, a, z) {
        if (fail) throw StateError('bad');
        return findCheapestRoute(g, a, z);
      });
      expect(b.state.route.kind, Outcome.failed);
      fail = false;
      b.add(RetryRequested(Operation.route));
      await tick();
      expect(b.state.route.kind, Outcome.found);
    },
  );
}
