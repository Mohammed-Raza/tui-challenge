import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'core/api.dart';
import 'core/diagnostics.dart';
import 'core/load.dart';
import 'core/style.dart';
import 'features/destinations/data/catalog.dart';
import 'features/route_planner/data/connections.dart';
import 'features/route_planner/domain/routes.dart';
import 'features/route_planner/presentation/planner.dart';
import 'features/route_planner/presentation/screen.dart';

String get baseUrl {
  if (const bool.hasEnvironment('API_BASE_URL')) {
    return const String.fromEnvironment('API_BASE_URL');
  }
  // The Android emulator exposes the development machine's loopback here.
  return !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? 'http://10.0.2.2:8000'
      : 'http://localhost:8000';
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  Bloc.observer = Diagnostics();
  FlutterError.onError = (details) {
    reportUnexpected(details.exception, details.stack);
    assert(() {
      FlutterError.presentError(details);
      return true;
    }());
  };
  PlatformDispatcher.instance.onError = (error, trace) {
    reportUnexpected(error, trace);
    return !kDebugMode;
  };
  runApp(const PlannerApp());
}

class PlannerApp extends StatelessWidget {
  const PlannerApp({this.createApi, super.key});
  final Api Function()? createApi;
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'TUI Mobility Hub',
    theme: plannerTheme,
    home: RepositoryProvider(
      create: (_) => createApi?.call() ?? Api(baseUrl),
      dispose: (api) => api.close(),
      child: Builder(
        builder: (context) {
          final api = context.read<Api>();
          return BlocProvider(
            create: (_) => TripPlannerBloc(
              Connections(api),
              Catalog(api),
              findCheapestRoute,
            )..add(PlannerStarted()),
            child: PlannerScreen(
              artwork: (uri) =>
                  api.get(Operation.artwork, uri.toString(), CancelToken()),
            ),
          );
        },
      ),
    ),
  );
}
