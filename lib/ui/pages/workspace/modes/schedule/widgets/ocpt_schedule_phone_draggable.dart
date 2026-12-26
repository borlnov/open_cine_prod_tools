// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// A [Draggable] for a screen as narrow as a phone's: a finger drags it after a long press, so that
/// a swipe scrolls the list under it, and a mouse drags it at once, as it does on a wider window.
class OcptSchedulePhoneDraggable<T extends Object> extends StatelessWidget {
  /// The data a drop target receives.
  final T data;

  /// The preview under the pointer.
  final Widget feedback;

  /// What stays in place while the preview is away.
  final Widget childWhenDragging;

  /// The widget that is dragged.
  final Widget child;

  /// Class constructor
  const OcptSchedulePhoneDraggable({
    super.key,
    required this.data,
    required this.feedback,
    required this.childWhenDragging,
    required this.child,
  });

  /// Build the two draggables, each listening to its own pointers.
  @override
  Widget build(BuildContext context) => _OcptMouseDraggable<T>(
    data: data,
    feedback: feedback,
    childWhenDragging: childWhenDragging,
    child: _OcptTouchDraggable<T>(
      data: data,
      feedback: feedback,
      childWhenDragging: childWhenDragging,
      child: child,
    ),
  );
}

/// A [Draggable] only a mouse starts.
class _OcptMouseDraggable<T extends Object> extends Draggable<T> {
  /// Class constructor
  const _OcptMouseDraggable({
    required super.data,
    required super.feedback,
    required super.childWhenDragging,
    required super.child,
  });

  /// Create the recognizer of the drag, deaf to everything but a mouse.
  @override
  MultiDragGestureRecognizer createRecognizer(GestureMultiDragStartCallback onStart) =>
      super.createRecognizer(onStart)..supportedDevices = {PointerDeviceKind.mouse};
}

/// A [LongPressDraggable] a mouse does not start.
class _OcptTouchDraggable<T extends Object> extends LongPressDraggable<T> {
  /// Class constructor
  const _OcptTouchDraggable({
    required super.data,
    required super.feedback,
    required super.childWhenDragging,
    required super.child,
  });

  /// Create the recognizer of the drag, deaf to a mouse.
  @override
  DelayedMultiDragGestureRecognizer createRecognizer(GestureMultiDragStartCallback onStart) =>
      super.createRecognizer(onStart)
        ..supportedDevices = {
          for (final kind in PointerDeviceKind.values)
            if (kind != PointerDeviceKind.mouse) kind,
        };
}
