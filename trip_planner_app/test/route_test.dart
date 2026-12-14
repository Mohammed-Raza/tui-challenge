import 'dart:math';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_planner_app/features/route_planner/domain/routes.dart';

Flight flight(String a, String b, num fare, [double longitude = 0]) => Flight(
  a,
  b,
  Decimal.parse('$fare'),
  PointOnEarth(0, longitude),
  const PointOnEarth(0, 0),
);
void main() {
  test('cheapest fare beats first discovery and fewest stops', () {
    for (final price in [100, 40]) {
      final graph = FlightGraph([
        flight('A', 'C', price),
        flight('A', 'B', 20),
        flight('B', 'C', 30),
      ]);
      final route = findCheapestRoute(graph, 'A', 'C')!;
      expect(route.total.toString(), price == 100 ? '50' : '40');
      expect(route.legs.length, price == 100 ? 2 : 1);
    }
  });
  test('parallel flights, cycles, stale entries and stable decimal ties', () {
    final first = flight('A', 'B', 0.1, 15);
    final graph = FlightGraph([
      flight('A', 'B', 1),
      first,
      flight('B', 'A', 0),
      flight('B', 'D', 0.2),
      flight('A', 'C', 0.15),
      flight('C', 'D', 0.15),
    ]);
    final route = findCheapestRoute(graph, 'A', 'D')!;
    expect(route.total.toString(), '0.3');
    expect(route.legs.first, same(first));
    expect(findCheapestRoute(graph, 'D', 'A'), isNull);
  });
  test('expensive second leg loses', () {
    expect(
      findCheapestRoute(
        FlightGraph([
          flight('A', 'B', 1),
          flight('B', 'D', 100),
          flight('A', 'C', 5),
          flight('C', 'D', 5),
        ]),
        'A',
        'D',
      )!.total.toString(),
      '10',
    );
  });
  test('seeded multigraphs match exhaustive simple paths', () {
    final random = Random(2026);
    const names = ['A', 'B', 'C', 'D', 'E', 'F'];
    for (var n = 0; n < 30; n++) {
      final edges = List.generate(
        14,
        (_) => flight(
          names[random.nextInt(6)],
          names[random.nextInt(6)],
          random.nextInt(8),
        ),
      );
      final graph = FlightGraph(edges);
      for (final a in names) {
        for (final b in names.where((s) => s != a)) {
          Decimal? best;
          void visit(String city, Set<String> seen, Decimal cost) {
            if (city == b) {
              if (best == null || cost < best!) best = cost;
              return;
            }
            for (final f in edges.where(
              (f) => f.from == city && !seen.contains(f.to),
            )) {
              visit(f.to, {...seen, f.to}, cost + f.price);
            }
          }

          visit(a, {a}, Decimal.zero);
          final result = findCheapestRoute(graph, a, b);
          expect(result?.total, best);
          if (result == null) continue;
          var city = a;
          var sum = Decimal.zero;
          for (final leg in result.legs) {
            expect(edges, contains(leg));
            expect(leg.from, city);
            city = leg.to;
            sum += leg.price;
          }
          expect(city, b);
          expect(sum, best);
        }
      }
    }
  });
}
