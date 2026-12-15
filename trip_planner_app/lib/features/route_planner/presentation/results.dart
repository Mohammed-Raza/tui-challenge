import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/load.dart';
import '../../../core/style.dart';
import '../domain/routes.dart';
import 'feedback.dart';
import 'planner.dart';
import 'route_map.dart';

class Results extends StatelessWidget {
  const Results({super.key});
  @override
  Widget build(BuildContext context) =>
      BlocSelector<
        TripPlannerBloc,
        TripPlannerState,
        (RouteOutcome, String?, String?)
      >(
        selector: (s) => (s.route, s.from, s.to),
        builder: (context, data) {
          final (route, from, to) = data;
          return AnimatedSwitcher(
            duration: fade(context),
            child: switch (route.kind) {
              Outcome.incomplete => const Padding(
                padding: inset,
                child: Text(
                  'Choose two cities from the suggestions to see the lowest fare.',
                  textAlign: TextAlign.center,
                ),
              ),
              Outcome.sameCity => const Notice('Choose two different cities.'),
              Outcome.unreachable => Notice(
                'No route found from $from to $to. Swap cities or edit your search.',
              ),
              Outcome.failed => const Notice(
                'Couldn’t calculate this route.',
                target: Operation.route,
                action: 'Recalculate',
              ),
              Outcome.found => _Timeline(
                route.trip!,
                key: ObjectKey(route.trip),
              ),
            },
          );
        },
      );
}

String _dollars(Decimal amount) =>
    '\$${amount.scale == 1 ? amount.toStringAsFixed(2) : amount}';

class _Timeline extends StatelessWidget {
  const _Timeline(this.trip, {super.key});
  final Itinerary trip;
  @override
  Widget build(BuildContext context) {
    final stops = trip.legs.length - 1;
    return Panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Lowest fare', style: heading),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            children: [
              Semantics(
                liveRegion: true,
                label: 'Total fare',
                child: Text(_dollars(trip.total), style: fare),
              ),
              Text(
                stops == 0
                    ? 'Direct flight'
                    : '$stops ${stops == 1 ? 'stop' : 'stops'}',
              ),
            ],
          ),
          const Divider(height: 32),
          for (final (i, leg) in trip.legs.indexed) ...[
            _Stop(i + 1, leg.from),
            IntrinsicHeight(
              child: Row(
                children: [
                  const SizedBox(
                    width: 32,
                    child: VerticalDivider(color: line, thickness: 2),
                  ),
                  gap,
                  const Icon(Icons.flight_takeoff, size: 18, color: ocean),
                  gap,
                  Expanded(
                    child: Text(
                      'Leg ${i + 1}',
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          _dollars(leg.price),
                          textAlign: TextAlign.right,
                          style: fare.copyWith(fontSize: 18),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          _Stop(trip.legs.length + 1, trip.legs.last.to),
        ],
      ),
    );
  }
}

class _Stop extends StatelessWidget {
  const _Stop(this.index, this.name);
  final int index;
  final String name;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      StopBadge(index),
      gap,
      Expanded(
        child: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
    ],
  );
}
