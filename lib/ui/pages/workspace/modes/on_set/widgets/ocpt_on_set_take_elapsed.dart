// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_duration_format.dart';

/// The time of a take: the time elapsed since it started while it is being timed, counting up every
/// second, otherwise how long it ran, or `0:00` while it was never timed.
class OcptOnSetTakeElapsed extends StatefulWidget {
  /// The instant the take started being timed at, or null while it is not being timed.
  final DateTime? startedAt;

  /// How long the take ran, in milliseconds, or null while it was not timed.
  final int? durationMs;

  /// The style of the text.
  final TextStyle? style;

  /// Class constructor
  const OcptOnSetTakeElapsed({
    super.key,
    required this.startedAt,
    required this.durationMs,
    required this.style,
  });

  /// Create the state redrawing the time every second while the take is timed.
  @override
  State<OcptOnSetTakeElapsed> createState() => _OcptOnSetTakeElapsedState();
}

/// The state of [OcptOnSetTakeElapsed].
class _OcptOnSetTakeElapsedState extends State<OcptOnSetTakeElapsed> {
  /// The timer redrawing the time, or null while the take is not timed.
  Timer? _ticker;

  /// Start redrawing when the take is timed.
  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  /// Start or stop redrawing as the take starts or stops being timed.
  @override
  void didUpdateWidget(OcptOnSetTakeElapsed oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTicker();
  }

  /// Build the time as a [Text].
  @override
  Widget build(BuildContext context) {
    final startedAt = widget.startedAt;
    final elapsed = startedAt != null
        ? DateTime.now().difference(startedAt)
        : Duration(milliseconds: widget.durationMs ?? 0);

    return Text(
      ocptFormatTakeDuration(elapsed),
      maxLines: 1,
      textScaler: OcptOnSetTypography.largeScalerOf(context),
      style: widget.style,
    );
  }

  /// Run the ticker exactly while the take is being timed.
  void _syncTicker() {
    final isTimed = widget.startedAt != null;
    if (isTimed && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) {
          setState(() {});
        }
      });
    } else if (!isTimed && _ticker != null) {
      _ticker!.cancel();
      _ticker = null;
    }
  }

  /// Stop redrawing.
  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}
