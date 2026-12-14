enum Operation { flights, catalog, route, artwork, map }

enum Problem {
  setup,
  offline,
  configuration,
  timeout,
  request,
  denied,
  missing,
  limited,
  server,
  data,
  cancelled,
  unexpected,
}

class Failure implements Exception {
  const Failure(
    this.operation,
    this.problem, {
    this.status,
    this.retryAt,
    this.field,
  });
  final Operation operation;
  final Problem problem;
  final int? status;
  final DateTime? retryAt;
  final String? field;
  bool get retryable => !const {
    Problem.setup,
    Problem.request,
    Problem.denied,
    Problem.missing,
    Problem.cancelled,
  }.contains(problem);
}

abstract interface class Source<T> {
  Future<T> load();
  void cancel();
}
