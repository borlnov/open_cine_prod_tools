// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Recognize a pinch of two fingers over the timeline, taking it from the scrolls and the long
/// press under it.
///
/// A lone finger is left to them. As the second one lands, both are claimed, which rejects whatever
/// was still waiting on the first. What had already won the first one, a running scroll, is for
/// [onStarted] to stop, the arena being over for it. Every position is a global one.
class OcptProductionPinchRecognizer extends OneSequenceGestureRecognizer {
  /// Asks whether a pinch may start: not while a bar is held.
  bool Function()? canStart;

  /// Called with the middle of the two fingers and the distance between them as the pinch starts.
  void Function(Offset focal, double span)? onStarted;

  /// Called with the middle of the two fingers and the distance between them as they move.
  void Function(Offset focal, double span)? onMoved;

  /// Called when one of the two fingers leaves, or the gesture is given up.
  VoidCallback? onEnded;

  /// Where each finger down is, by pointer, the first down first.
  final Map<int, Offset> _positions = {};

  /// Whether a pinch is going on.
  bool _isPinching = false;

  /// Get the description of the gesture, for the debug output.
  @override
  String get debugDescription => "production pinch";

  /// Class constructor
  OcptProductionPinchRecognizer({super.debugOwner, super.supportedDevices});

  /// Follow a finger that lands, and start the pinch with the second one.
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _positions[event.pointer] = event.position;
    if (!_isPinching && _positions.length == 2 && (canStart?.call() ?? false)) {
      _isPinching = true;
      resolve(GestureDisposition.accepted);
      _report(onStarted);
    }
  }

  /// Follow the fingers, and end the pinch as one of its two leaves.
  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) {
      _positions[event.pointer] = event.position;
      if (_isPinching && _positions.keys.take(2).contains(event.pointer)) {
        _report(onMoved);
      }
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      final wasOfThePinch = _positions.keys.take(2).contains(event.pointer);
      _positions.remove(event.pointer);
      if (_isPinching && wasOfThePinch) {
        _isPinching = false;
        onEnded?.call();
      }
      stopTrackingPointer(event.pointer);
    }
  }

  /// Keep following a finger another gesture won: it may still be one of a pinch.
  @override
  void rejectGesture(int pointer) {}

  /// Leave the arena once no finger is down.
  @override
  void didStopTrackingLastPointer(int pointer) {}

  /// Tell [callback] where the pinch is.
  void _report(void Function(Offset focal, double span)? callback) {
    final [first, second, ...] = _positions.values.toList();
    callback?.call((first + second) / 2, (first - second).distance);
  }

  /// Forget the fingers, and release the recognizer.
  @override
  void dispose() {
    _positions.clear();
    super.dispose();
  }
}
