// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// A widget that plays a short entrance once, when it first appears: a slide from [from] (a share
/// of its own size) and a fade. It plays nothing when the platform asks for reduced motion, and
/// nothing again when what it holds changes, so a sheet opened from another keeps its frame still.
class OcptSheetEntrance extends StatefulWidget {
  /// How long the entrance lasts.
  static const Duration duration = Duration(milliseconds: 220);

  /// What enters.
  final Widget child;

  /// Where the child starts from, as a share of its own size.
  final Offset from;

  /// Class constructor
  const OcptSheetEntrance({super.key, required this.child, this.from = Offset.zero});

  /// Create the state holding the animation.
  @override
  State<OcptSheetEntrance> createState() => _OcptSheetEntranceState();
}

/// The state of [OcptSheetEntrance]: the animation, started once.
class _OcptSheetEntranceState extends State<OcptSheetEntrance> with SingleTickerProviderStateMixin {
  /// The animation of the entrance.
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: OcptSheetEntrance.duration,
  );

  /// The curve of the entrance.
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );

  /// Whether the animation was started already.
  bool _isStarted = false;

  /// Start the animation the first time the dependencies are known, unless motion is reduced.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isStarted) {
      return;
    }

    _isStarted = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  /// Build the child under a fade and a slide.
  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curve,
    child: SlideTransition(
      position: Tween<Offset>(begin: widget.from, end: Offset.zero).animate(_curve),
      child: widget.child,
    ),
  );

  /// Release the animation.
  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }
}
