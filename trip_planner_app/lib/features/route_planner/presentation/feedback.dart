import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/load.dart';
import '../../../core/style.dart';
import 'planner.dart';

String message(Failure error) {
  final flights = error.operation == Operation.flights;
  return switch (error.problem) {
    Problem.setup =>
      'Set API_BASE_URL to a valid HTTP or HTTPS server address.',
    Problem.offline =>
      flights
          ? 'Can’t reach the flight service. Check the local server and device address.'
          : 'Destination images unavailable. Check the local server and device address.',
    Problem.configuration =>
      'Check the server certificate and local HTTP debug settings.',
    Problem.timeout => 'The service took too long to respond.',
    Problem.request => 'Invalid request. Check the API address and version.',
    Problem.denied => 'Access denied. Check the server permissions.',
    Problem.missing => 'Endpoint missing. Check the API address.',
    Problem.limited => 'Too many requests. Please wait before trying again.',
    Problem.server => 'Service temporarily unavailable.',
    Problem.data =>
      flights
          ? 'Flight data couldn’t be read.'
          : 'Destination data couldn’t be read.',
    Problem.cancelled => '',
    Problem.unexpected => 'Something went wrong. Please reload.',
  };
}

class Notice extends StatefulWidget {
  const Notice(
    this.text, {
    this.target,
    this.error,
    this.action = 'Retry',
    super.key,
  });
  final String text, action;
  final Operation? target;
  final Failure? error;
  @override
  State<Notice> createState() => _NoticeState();
}

class _NoticeState extends State<Notice> {
  Timer? timer;
  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wait = widget.error?.retryAt?.difference(DateTime.now());
    final blocked = wait != null && wait > Duration.zero;
    timer?.cancel();
    if (blocked) {
      timer = Timer(wait, () {
        if (mounted) setState(() {});
      });
    }
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: inset,
        margin: const EdgeInsets.only(top: 8),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: radius,
          border: Border.fromBorderSide(BorderSide(color: line)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.text),
            if (widget.target != null && widget.error?.retryable != false)
              TextButton.icon(
                icon: const Icon(Icons.refresh),
                label: Text(blocked ? 'Retry later' : widget.action),
                onPressed: blocked
                    ? null
                    : () => context.read<TripPlannerBloc>().add(
                        RetryRequested(widget.target!),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}
