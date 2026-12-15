import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_planner_app/core/api.dart';
import 'package:trip_planner_app/core/load.dart';
import 'package:trip_planner_app/features/destinations/data/catalog.dart';
import 'package:trip_planner_app/features/route_planner/data/connections.dart';
import 'package:trip_planner_app/main.dart' show baseUrl;

const row = {
  'from': ' A ',
  'to': 'B',
  'price': 95.5,
  'coordinates': {
    'from': {'lat': 0, 'long': -1},
    'to': {'lat': 90, 'long': 180},
  },
};
void main() {
  test('the local API address follows the platform unless overridden', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(
      baseUrl,
      const String.fromEnvironment(
        'API_BASE_URL',
        defaultValue: kIsWeb ? 'http://localhost:8000' : 'http://10.0.2.2:8000',
      ),
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(
      baseUrl,
      const String.fromEnvironment(
        'API_BASE_URL',
        defaultValue: 'http://localhost:8000',
      ),
    );
  });

  late Api api;
  Object? body;
  int code = 200;
  DioExceptionType? failure;
  setUp(() {
    code = 200;
    failure = null;
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) {
            if (failure != null) {
              h.reject(DioException(requestOptions: o, type: failure!));
              return;
            }
            h.resolve(
              Response(
                requestOptions: o,
                statusCode: code,
                headers: Headers.fromMap({
                  'retry-after': ['60'],
                }),
                data: body is String ? body : jsonEncode(body),
              ),
            );
          },
        ),
      );
    api = Api('http://10.0.2.2:9000', dio: dio);
  });
  Future flights() => Connections(api).load();
  Matcher fails(Problem p) =>
      throwsA(isA<Failure>().having((e) => e.problem, 'problem', p));
  test(
    'reads both endpoints, zero, negative longitude and exact prices',
    () async {
      body = {
        'connections': [
          row,
          {...row, 'price': 4},
        ],
      };
      final result = await Connections(api).load();
      expect(result.first.from, 'A');
      expect(result.first.start.longitude, -1);
      expect(result.first.end.latitude, 90);
      expect(result.first.price.toString(), '95.5');
      expect(result.last.price.toString(), '4');
      body = {
        'cities': [
          {'name': ' A ', 'imageUrl': '/assets/default.svg'},
          null,
          {'name': 'B'},
        ],
      };
      final catalog = await Catalog(api).load();
      expect(
        catalog.cities.first.image.toString(),
        'http://10.0.2.2:9000/assets/default.svg',
      );
      expect(catalog.cities.last.image, isNull);
      expect(catalog.partial, isTrue);
    },
  );
  test(
    'keeps original decimal tokens before making routing comparisons',
    () async {
      body = jsonEncode({
        'connections': [
          {...row, 'from': 'City 9.8'},
          row,
        ],
      }).replaceFirst('95.5', '0.300000000000000001');
      final legs = await Connections(api).load();
      expect(legs.first.price.toString(), '0.300000000000000001');
      expect(legs.last.price.toString(), '95.5');
    },
  );
  test('empty arrays succeed', () async {
    body = {'connections': [], 'cities': []};
    expect(await flights(), isEmpty);
    expect((await Catalog(api).load()).cities, isEmpty);
  });
  test('rejects corrupt envelope or any bad leg', () async {
    for (body in [
      '',
      '{',
      '[]',
      {},
      {'connections': 'wrong'},
      for (final patch in [
        {'price': -1},
        {'price': '4'},
        {'from': ' '},
        {'to': null},
        {'coordinates': null},
        for (final coords in [
          {'lat': 91, 'long': 0},
          {'lat': 0, 'long': -181},
          {'lat': '0'},
          {'lat': 1, 'lng': 2},
        ])
          {
            'coordinates': {'from': coords, 'to': coords},
          },
      ])
        {
          'connections': [
            row,
            {...row, ...patch},
          ],
        },
    ]) {
      await expectLater(flights(), fails(Problem.data));
    }
  });
  test('reject invalid host or scheme before network', () async {
    for (final url in ['bad', 'ftp://host', 'http://', 'http://bad host']) {
      await expectLater(Connections(Api(url)).load(), fails(Problem.setup));
    }
  });
  test('classifies HTTP status and respects Retry-After', () async {
    for (final entry in {
      400: Problem.request,
      401: Problem.denied,
      403: Problem.denied,
      404: Problem.missing,
      408: Problem.timeout,
      429: Problem.limited,
      500: Problem.server,
      503: Problem.server,
    }.entries) {
      code = entry.key;
      await expectLater(flights(), fails(entry.value));
    }
  });
  test('delay and status survive mapping', () async {
    code = 429;
    await expectLater(
      flights(),
      throwsA(
        isA<Failure>()
            .having((e) => e.status, 'status', 429)
            .having(
              (e) => e.retryAt!.difference(DateTime.now()).inSeconds,
              'wait',
              inInclusiveRange(58, 60),
            ),
      ),
    );
  });
  test('diagnostics identify bad field without payload', () async {
    body = {
      'connections': [
        row,
        {...row, 'price': -5},
      ],
    };
    await expectLater(
      flights(),
      throwsA(
        isA<Failure>().having((e) => e.field, 'field', 'connections[1].price'),
      ),
    );
    body = '{"connections":[{"from":"X","to":"Y","price":1e999}]}';
    await expectLater(flights(), fails(Problem.data));
  });
  test('transport categories', () async {
    for (final entry in {
      DioExceptionType.connectionTimeout: Problem.timeout,
      DioExceptionType.sendTimeout: Problem.timeout,
      DioExceptionType.receiveTimeout: Problem.timeout,
      DioExceptionType.badCertificate: Problem.configuration,
      DioExceptionType.connectionError: Problem.offline,
      DioExceptionType.cancel: Problem.cancelled,
    }.entries) {
      failure = entry.key;
      await expectLater(flights(), fails(entry.value));
    }
  });
}
