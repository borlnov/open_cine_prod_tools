// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// A part of the screen that says something about the time of day, built again at each minute
/// boundary.
///
/// The time it reads is the wall clock of the device unless [clock] says otherwise, which a test or
/// a drawing does to show one given moment.
class OcptMinuteClock extends StatefulWidget {
  /// Called with the context and the time it is, at the first build and at each new minute.
  final Widget Function(BuildContext context, DateTime now) builder;

  /// Asks what time it is.
  final DateTime Function() clock;

  /// Class constructor
  const OcptMinuteClock({super.key, required this.builder, this.clock = DateTime.now});

  /// Create the [State] that holds the timer of the next minute.
  @override
  State<OcptMinuteClock> createState() => _OcptMinuteClockState();
}

/// The state of [OcptMinuteClock]: one timer, armed for the next minute boundary.
class _OcptMinuteClockState extends State<OcptMinuteClock> {
  /// The timer that fires at the next minute boundary.
  Timer? _timer;

  /// Arm the timer of the first minute boundary.
  @override
  void initState() {
    super.initState();
    _armTimer();
  }

  /// Arm the timer again from [widget]'s own clock when that clock was replaced.
  @override
  void didUpdateWidget(covariant OcptMinuteClock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.clock != oldWidget.clock) {
      _armTimer();
    }
  }

  /// Build what [OcptMinuteClock.builder] answers for the time it is.
  @override
  Widget build(BuildContext context) => widget.builder(context, widget.clock());

  /// Arm the timer so that it fires when the minute the clock is in ends.
  void _armTimer() {
    _timer?.cancel();
    final now = widget.clock();
    final elapsed = Duration(
      seconds: now.second,
      milliseconds: now.millisecond,
      microseconds: now.microsecond,
    );
    _timer = Timer(const Duration(minutes: 1) - elapsed, () {
      setState(() {});
      _armTimer();
    });
  }

  /// Cancel the timer.
  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
