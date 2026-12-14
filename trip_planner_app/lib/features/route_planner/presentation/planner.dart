import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/diagnostics.dart';
import '../../../core/load.dart';
import '../../destinations/domain/cities.dart';
import '../domain/routes.dart';

sealed class PlannerEvent {}

class PlannerStarted extends PlannerEvent {}

class DepartureChanged extends PlannerEvent {
  DepartureChanged(this.city);
  final String? city;
}

class DestinationChanged extends PlannerEvent {
  DestinationChanged(this.city);
  final String? city;
}

class CitiesSwapped extends PlannerEvent {}

class RefreshRequested extends PlannerEvent {}

class RetryRequested extends PlannerEvent {
  RetryRequested(this.target);
  final Operation target;
}

enum Outcome { incomplete, sameCity, found, unreachable, failed }

class RouteOutcome {
  const RouteOutcome._(this.kind, [this.trip]);
  final Outcome kind;
  final Itinerary? trip;
}

class Snapshot<T> {
  const Snapshot({this.data, this.error, this.loading = false});
  final T? data;
  final Failure? error;
  final bool loading;
  bool get delayed => error?.retryAt?.isAfter(DateTime.now()) ?? false;
  Snapshot<T> start() => Snapshot(data: data, loading: true);
}

class TripPlannerState {
  TripPlannerState({
    this.flights = const Snapshot(),
    this.catalog = const Snapshot(),
    this.from,
    this.to,
    this.refreshing = false,
    this.route = const RouteOutcome._(Outcome.incomplete),
  });
  final Snapshot<FlightGraph> flights;
  final Snapshot<CityCatalog> catalog;
  final String? from, to;
  final bool refreshing;
  final RouteOutcome route;
  late final List<String> names = List.unmodifiable(
    (<String>{
      ...?flights.data?.names,
      ...?catalog.data?.cities.map((c) => c.name),
    }.toList()..sort()),
  );
  bool get searchable => flights.data?.names.isNotEmpty ?? false;

  TripPlannerState update({
    Snapshot<FlightGraph>? flights,
    Snapshot<CityCatalog>? catalog,
    bool? refreshing,
  }) => TripPlannerState(
    flights: flights ?? this.flights,
    catalog: catalog ?? this.catalog,
    from: from,
    to: to,
    refreshing: refreshing ?? this.refreshing,
    route: route,
  );
}

class TripPlannerBloc extends Bloc<PlannerEvent, TripPlannerState> {
  TripPlannerBloc(this._flights, this._cities, this._find)
    : super(TripPlannerState()) {
    on<PlannerStarted>((_, emit) => _both(emit, refresh: false));
    on<RefreshRequested>((_, emit) => _both(emit, refresh: true));
    on<DepartureChanged>((e, emit) => emit(_select(state, e.city, state.to)));
    on<DestinationChanged>(
      (e, emit) => emit(_select(state, state.from, e.city)),
    );
    on<CitiesSwapped>((_, emit) => emit(_select(state, state.to, state.from)));
    on<RetryRequested>(_retry);
  }
  final FlightRepository _flights;
  final CityRepository _cities;
  final RouteFinder _find;
  final _generation = <Operation, int>{};
  bool _closing = false;
  Completer<void>? _pending;

  Future<void> refresh() {
    if (_closing) return Future.value();
    if (_pending == null) {
      _pending = Completer<void>();
      add(RefreshRequested());
    }
    return _pending!.future;
  }

  TripPlannerState _select(TripPlannerState s, String? from, String? to) {
    if (!s.names.contains(from)) from = null;
    if (!s.names.contains(to)) to = null;
    var route = const RouteOutcome._(Outcome.incomplete);
    if (from != null && to != null && s.searchable) {
      if (from == to) {
        route = const RouteOutcome._(Outcome.sameCity);
      } else {
        try {
          final graph = s.flights.data!;
          final trip = _find(graph, from, to);
          if (trip != null &&
              (trip.legs.first.from != from ||
                  trip.legs.last.to != to ||
                  !trip.legs.every(graph.contains))) {
            throw StateError('Invalid itinerary');
          }
          route = trip == null
              ? const RouteOutcome._(Outcome.unreachable)
              : RouteOutcome._(Outcome.found, trip);
        } catch (error, trace) {
          reportUnexpected(error, trace);
          route = const RouteOutcome._(Outcome.failed);
        }
      }
    }
    return TripPlannerState(
      flights: s.flights,
      catalog: s.catalog,
      refreshing: s.refreshing,
      from: from,
      to: to,
      route: route,
    );
  }

  Future<void> _both(
    Emitter<TripPlannerState> emit, {
    required bool refresh,
  }) async {
    if (state.refreshing) return;
    final flights = !state.flights.delayed;
    final catalog = !state.catalog.delayed;
    emit(
      state.update(
        refreshing: refresh,
        flights: flights ? state.flights.start() : null,
        catalog: catalog ? state.catalog.start() : null,
      ),
    );
    await Future.wait([
      if (flights) _loadFlights(emit),
      if (catalog) _loadCatalog(emit),
    ]);
    if (refresh && !emit.isDone && !_closing) {
      emit(state.update(refreshing: false));
      _pending?.complete();
      _pending = null;
    }
  }

  Future<void> _retry(
    RetryRequested event,
    Emitter<TripPlannerState> emit,
  ) async {
    switch (event.target) {
      case Operation.flights:
        if (state.flights.loading ||
            state.flights.delayed ||
            state.flights.error?.retryable == false) {
          return;
        }
        emit(state.update(flights: state.flights.start()));
        await _loadFlights(emit);
      case Operation.catalog:
        if (state.catalog.loading ||
            state.catalog.delayed ||
            state.catalog.error?.retryable == false) {
          return;
        }
        emit(state.update(catalog: state.catalog.start()));
        await _loadCatalog(emit);
      case Operation.route:
        emit(_select(state, state.from, state.to));
      default:
        break;
    }
  }

  Future<void> _loadFlights(Emitter<TripPlannerState> emit) => _load(
    emit,
    Operation.flights,
    _flights,
    FlightGraph.new,
    state.flights.data,
    (snapshot) => state.update(flights: snapshot),
  );
  Future<void> _loadCatalog(Emitter<TripPlannerState> emit) => _load(
    emit,
    Operation.catalog,
    _cities,
    (value) => value,
    state.catalog.data,
    (snapshot) => state.update(catalog: snapshot),
  );

  Future<void> _load<I, T>(
    Emitter<TripPlannerState> emit,
    Operation op,
    Source<I> source,
    T Function(I) transform,
    T? previous,
    TripPlannerState Function(Snapshot<T>) merge,
  ) async {
    final id = _generation.update(op, (i) => i + 1, ifAbsent: () => 1);
    if (id > 1) source.cancel();
    Snapshot<T> result;
    try {
      result = Snapshot(data: transform(await source.load()));
    } catch (error, trace) {
      if (_closing || emit.isDone || _generation[op] != id) return;
      if (error is! Failure) reportUnexpected(error, trace);
      final failure = error is Failure
          ? error
          : Failure(op, Problem.unexpected);
      reportFailure(failure);
      result = Snapshot(
        data: previous,
        error: failure.problem == Problem.cancelled ? null : failure,
      );
    }
    if (_closing || emit.isDone || _generation[op] != id) return;
    // Merge into the current state, including edits made during the request.
    final next = merge(result);
    final newGraph = op == Operation.flights && result.data != previous;
    final lostSelection =
        (next.from != null && !next.names.contains(next.from)) ||
        (next.to != null && !next.names.contains(next.to));
    emit(newGraph || lostSelection ? _select(next, next.from, next.to) : next);
  }

  @override
  Future<void> close() {
    _closing = true;
    _flights.cancel();
    _cities.cancel();
    _pending?.complete();
    _pending = null;
    return super.close();
  }
}
