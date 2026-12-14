import 'dart:convert';

import 'package:decimal/decimal.dart';

import '../../../core/api.dart';
import '../../../core/load.dart';
import '../domain/routes.dart';

class Connections extends ApiSource<List<Flight>> implements FlightRepository {
  Connections(Api api) : super(api, Operation.flights, 'connections');

  // jsonDecode validates the complete document but rounds decimal literals
  // to double before calling its reviver. Keep the raw numeric tokens in
  // encounter order, skipping entire strings (including escaped quotes).
  static final _tokens = RegExp(
    r'"(?:[^"\\]|\\.)*"|-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?',
  );
  @override
  Object? decode(String body) {
    final numbers = _tokens
        .allMatches(body)
        .where((m) => body[m.start] != '"')
        .iterator;
    return jsonDecode(
      body,
      reviver: (key, value) {
        if (value is! num) return value;
        if (!numbers.moveNext()) throw const FormatException();
        if (key != 'price' || !value.isFinite) return value;
        final literal = numbers.current[0]!;
        // Reject exponents that underflow the supported finite input range.
        if (value == 0 &&
            literal.split(RegExp('[eE]')).first.contains(RegExp('[1-9]'))) {
          return null;
        }
        return value == 0 ? Decimal.zero : Decimal.parse(literal);
      },
    );
  }

  @override
  List<Flight> parse(List<dynamic> rows) =>
      List.unmodifiable([for (final (i, row) in rows.indexed) _flight(i, row)]);

  Flight _flight(int index, Object? row) {
    Never invalid(String path) => throw Failure(
      operation,
      Problem.data,
      field: 'connections[$index].$path',
    );
    if (row is! Map) invalid('record');
    String name(String key) {
      final value = row[key];
      if (value is! String || value.trim().isEmpty) invalid(key);
      return value.trim();
    }

    final price = row['price'];
    if (price is! Decimal || price < Decimal.zero) invalid('price');
    final coords = row['coordinates'];
    if (coords is! Map) invalid('coordinates');
    PointOnEarth point(String end) {
      final data = coords[end];
      if (data is! Map) invalid('coordinates.$end');
      double read(String axis, int max) {
        final value = data[axis];
        if (value is! num || !value.isFinite || value.abs() > max) {
          invalid('coordinates.$end.$axis');
        }
        return value.toDouble();
      }

      return PointOnEarth(read('lat', 90), read('long', 180));
    }

    return Flight(name('from'), name('to'), price, point('from'), point('to'));
  }
}
