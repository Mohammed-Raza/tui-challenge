import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:http_parser/http_parser.dart';

import 'load.dart';

bool validUrl(Uri? uri) =>
    uri != null &&
    ['https', 'http'].contains(uri.scheme) &&
    uri.host.isNotEmpty &&
    !uri.host.contains('%') &&
    uri.userInfo.isEmpty &&
    uri.port > 0 &&
    uri.port <= 65535;

class Api {
  Api(String url, {Dio? dio})
    : base = Uri.tryParse(url),
      _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 6),
              sendTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 12),
            ),
          );
  final Uri? base;
  final Dio _dio;
  void close() => _dio.close(force: true);

  Future<String> get(Operation op, String path, CancelToken token) async {
    if (!validUrl(base) || base!.hasQuery || base!.hasFragment) {
      throw Failure(op, Problem.setup);
    }
    try {
      final uri = base!.resolve(path);
      final response = await _dio.getUri<String>(
        uri,
        cancelToken: token,
        options: Options(
          responseType: ResponseType.plain,
          validateStatus: (_) => true,
        ),
      );
      final status = response.statusCode ?? 0;
      if (status < 200 || status >= 300) throw _status(op, response);
      return response.data ?? '';
    } on DioException catch (e) {
      if (e.response != null) throw _status(op, e.response!);
      final cause = e.error.toString().toLowerCase();
      final problem = switch (e.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout => Problem.timeout,
        DioExceptionType.cancel => Problem.cancelled,
        DioExceptionType.badCertificate => Problem.configuration,
        _
            when [
              'handshake',
              'certificate',
              'cleartext',
              'insecure http',
              'not permitted',
            ].any(cause.contains) =>
          Problem.configuration,
        _ => Problem.offline,
      };
      throw Failure(op, problem);
    }
  }
}

Failure _status(Operation op, Response<dynamic> response) {
  final code = response.statusCode ?? 0;
  final problem = switch (code) {
    401 || 403 => Problem.denied,
    404 => Problem.missing,
    408 => Problem.timeout,
    429 => Problem.limited,
    >= 500 => Problem.server,
    _ => Problem.request,
  };
  final value = response.headers['retry-after']?.firstOrNull?.trim();
  DateTime? retry;
  if (value != null) {
    try {
      final seconds = int.tryParse(value);
      retry = seconds != null && seconds >= 0
          ? DateTime.now().add(Duration(seconds: seconds))
          : parseHttpDate(value);
    } on FormatException {
      /* Ignore malformed server hints. */
    } on RangeError {
      /* Out of range. */
    }
  }
  return Failure(op, problem, status: code, retryAt: retry);
}

abstract class ApiSource<T> implements Source<T> {
  ApiSource(this.api, this.operation, this.key);
  final Api api;
  final Operation operation;
  final String key;
  CancelToken? _token;

  @override
  void cancel() => _token?.cancel();

  @override
  Future<T> load() async {
    final token = _token = CancelToken();
    try {
      final body = await api.get(operation, '/$key', token);
      final json = decode(body);
      if (json is! Map || json[key] is! List) {
        throw Failure(operation, Problem.data, field: key);
      }
      return parse(json[key] as List);
    } on FormatException {
      throw Failure(operation, Problem.data, field: key);
    } finally {
      if (_token == token) _token = null;
    }
  }

  Object? decode(String body) => jsonDecode(body);
  T parse(List<dynamic> rows);
}
