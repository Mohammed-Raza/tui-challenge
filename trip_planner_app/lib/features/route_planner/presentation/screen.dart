import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/load.dart';
import '../../../core/style.dart';
import '../../destinations/domain/cities.dart';
import '../../destinations/presentation/carousel.dart';
import '../domain/routes.dart';
import 'feedback.dart';
import 'planner.dart';
import 'results.dart';
import 'route_map.dart';
import 'search.dart';

class PlannerScreen extends StatelessWidget {
  const PlannerScreen({required this.artwork, this.tiles, super.key});
  final ArtworkLoader artwork;
  final TileFactory? tiles;
  @override
  Widget build(BuildContext context) {
    final bloc = context.read<TripPlannerBloc>();
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final map = BlocSelector<TripPlannerBloc, TripPlannerState, Itinerary?>(
      selector: (s) => s.route.trip,
      builder: (context, trip) => trip == null
          ? const SizedBox.shrink()
          : RouteMap(trip, key: ObjectKey(trip), tiles: tiles),
    );
    return Scaffold(
      body: SafeArea(
        child: BlocListener<TripPlannerBloc, TripPlannerState>(
          listenWhen: (a, b) =>
              a.refreshing &&
              !b.refreshing &&
              b.flights.error == null &&
              b.catalog.error == null,
          listener: (context, state) => ScaffoldMessenger.of(context)
              .showSnackBar(
                const SnackBar(
                  content: Text('Trip data refreshed'),
                  duration: Duration(seconds: 2),
                ),
              ),
          child: RefreshIndicator(
            onRefresh: bloc.refresh,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1160),
                  child: Padding(
                    padding: inset,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.flight_rounded,
                              color: ocean,
                              size: 20,
                            ),
                            gap,
                            const Expanded(
                              child: Text(
                                'TUI Mobility Hub',
                                style: TextStyle(
                                  color: ocean,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: .6,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            BlocSelector<
                              TripPlannerBloc,
                              TripPlannerState,
                              bool
                            >(
                              selector: (s) => s.refreshing,
                              builder: (context, busy) => IconButton(
                                tooltip: 'Refresh trip data',
                                onPressed: busy ? null : bloc.refresh,
                                icon: busy
                                    ? const SizedBox.square(
                                        dimension: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.refresh),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          'Plan your trip',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        gap,
                        BlocSelector<
                          TripPlannerBloc,
                          TripPlannerState,
                          (
                            Snapshot<CityCatalog>,
                            Snapshot<FlightGraph>,
                            String?,
                          )
                        >(
                          selector: (s) => (s.catalog, s.flights, s.to),
                          builder: (context, values) {
                            final (catalog, flights, to) = values;
                            final items = {
                              for (final c
                                  in catalog.data?.cities ?? const <City>[])
                                c.name: c,
                            };
                            for (final name
                                in flights.data?.names ?? const <String>[]) {
                              items.putIfAbsent(name, () => City(name));
                            }
                            final cities = items.values.toList()
                              ..sort((a, b) => a.name.compareTo(b.name));
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (cities.isNotEmpty || catalog.loading)
                                  Carousel(cities, to, (city) {
                                    FocusScope.of(context).unfocus();
                                    bloc.add(DestinationChanged(city));
                                  }, artwork),
                                if (catalog.error case final error?)
                                  Notice(
                                    message(error),
                                    target: Operation.catalog,
                                    error: error,
                                    action: 'Retry destinations',
                                  )
                                else if (!catalog.loading &&
                                    catalog.data != null &&
                                    (catalog.data!.partial ||
                                        catalog.data!.cities.isEmpty))
                                  const Notice(
                                    'Some destination images are unavailable.',
                                    target: Operation.catalog,
                                    action: 'Reload destinations',
                                  ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 24),
                        if (wide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Expanded(child: _Plan()),
                              const SizedBox(width: 24),
                              Expanded(
                                child:
                                    BlocSelector<
                                      TripPlannerBloc,
                                      TripPlannerState,
                                      bool
                                    >(
                                      selector: (s) => s.route.trip != null,
                                      builder: (context, found) =>
                                          found ? map : const _MapPrompt(),
                                    ),
                              ),
                            ],
                          )
                        else ...[
                          const _Plan(),
                          const SizedBox(height: 16),
                          map,
                        ],
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Plan extends StatelessWidget {
  const _Plan();
  @override
  Widget build(
    BuildContext context,
  ) => BlocSelector<TripPlannerBloc, TripPlannerState, Snapshot<FlightGraph>>(
    selector: (s) => s.flights,
    builder: (context, flights) {
      final available = flights.data?.names.isNotEmpty ?? false;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (flights.error case final error?)
            Notice(
              '${message(error)}${available ? ' Prices may be outdated.' : ''}',
              target: Operation.flights,
              error: error,
            )
          else if (flights.loading && flights.data == null)
            Semantics(
              label: 'Loading flights',
              child: DecoratedBox(
                decoration: BoxDecoration(color: line, borderRadius: radius),
                child: SizedBox(height: 208),
              ),
            )
          else if (!available)
            const Notice(
              'No flights available',
              target: Operation.flights,
              action: 'Refresh flights',
            ),
          if (available) ...[
            gap,
            const SearchCard(),
            const SizedBox(height: 16),
            const Results(),
          ],
        ],
      );
    },
  );
}

class _MapPrompt extends StatelessWidget {
  const _MapPrompt();
  @override
  Widget build(BuildContext context) => Panel(
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 56),
      child: Column(
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.trip_origin, color: ocean),
              gap,
              SizedBox(width: 44, child: Divider(color: ocean)),
              gap,
              Icon(Icons.flight_takeoff, color: ocean, size: 32),
              gap,
              SizedBox(width: 44, child: Divider(color: ocean)),
              gap,
              Icon(Icons.place, color: sun),
            ],
          ),
          const SizedBox(height: 16),
          const Text('Route map', style: heading),
          gap,
          const Text(
            'Your flight path will appear here.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}
