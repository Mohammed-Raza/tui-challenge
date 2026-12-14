import 'package:collection/collection.dart';
import 'package:decimal/decimal.dart';

import '../../../core/load.dart';

abstract interface class FlightRepository implements Source<List<Flight>> {}

class PointOnEarth {
  const PointOnEarth(this.latitude, this.longitude);
  final double latitude, longitude;
}

class Flight {
  const Flight(this.from, this.to, this.price, this.start, this.end);
  final String from, to;
  final PointOnEarth start, end;
  final Decimal price;
}

class Itinerary {
  Itinerary(Iterable<Flight> flights) : legs = List.unmodifiable(flights) {
    if (legs.isEmpty) throw ArgumentError('Empty itinerary');
    for (var i = 1; i < legs.length; i++) {
      if (legs[i - 1].to != legs[i].from) {
        throw ArgumentError('Disconnected itinerary');
      }
    }
  }
  final List<Flight> legs;
  late final Decimal total = legs.fold(Decimal.zero, (sum, f) => sum + f.price);
}

class FlightGraph {
  FlightGraph(Iterable<Flight> flights) {
    for (final f in flights) {
      if (f.price < Decimal.zero) throw ArgumentError('Negative fare');
      (_outgoing[f.from] ??= []).add(f);
      _cities.addAll([f.from, f.to]);
    }
  }
  final _outgoing = <String, List<Flight>>{};
  final _cities = <String>{};
  Iterable<String> get names => _cities.map((city) => city);
  bool contains(Flight flight) =>
      _outgoing[flight.from]?.contains(flight) ?? false;
}

typedef RouteFinder = Itinerary? Function(
  FlightGraph graph,
  String from,
  String to,
);
typedef _Entry = ({Decimal cost, String city, int order});

Itinerary? findCheapestRoute(FlightGraph graph, String from, String to) {
  if (from == to) return null;
  final best = {from: Decimal.zero};
  final previous = <String, Flight>{};
  var sequence = 0;
  final queue = HeapPriorityQueue<_Entry>(
    (a, b) => a.cost == b.cost
        ? a.order.compareTo(b.order)
        : a.cost.compareTo(b.cost),
  );
  queue.add((city: from, cost: Decimal.zero, order: sequence++));
  while (queue.isNotEmpty) {
    final current = queue.removeFirst();
    if (current.cost != best[current.city]) continue;
    // Only removal at the current best fare settles a city.
    if (current.city == to) {
      final path = <Flight>[];
      for (var city = to; city != from;) {
        final flight = previous[city]!;
        path.add(flight);
        city = flight.from;
      }
      return Itinerary(path.reversed);
    }
    for (final edge in graph._outgoing[current.city] ?? const <Flight>[]) {
      final next = current.cost + edge.price;
      if (best[edge.to] != null && next >= best[edge.to]!) continue;
      best[edge.to] = next;
      previous[edge.to] = edge;
      queue.add((city: edge.to, cost: next, order: sequence++));
    }
  }
  return null;
}
