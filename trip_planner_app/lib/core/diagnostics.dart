import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'load.dart';

void reportFailure(Failure failure) {
  if (failure.problem == Problem.cancelled) return;
  debugPrint(
    '${failure.operation.name}: ${failure.problem.name} status=${failure.status} field=${failure.field}',
  );
}

void reportUnexpected(Object error, StackTrace? trace) {
  final frames = trace
      .toString()
      .split('\n')
      .where((s) => s.contains('package:trip_planner_app/'))
      .take(6);
  debugPrint('Unexpected ${error.runtimeType}\n${frames.join('\n')}');
}

class Diagnostics extends BlocObserver {
  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    reportUnexpected(error, stackTrace);
    super.onError(bloc, error, stackTrace);
  }
}
