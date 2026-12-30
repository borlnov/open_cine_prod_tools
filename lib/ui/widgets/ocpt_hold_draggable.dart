// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// A [Draggable] a finger moves after a long press, so that a swipe scrolls the list under it, and
/// a mouse moves at once.
class OcptHoldDraggable<T extends Object> extends StatelessWidget {
  /// The data a drop target receives.
  final T data;

  /// The preview under the pointer.
  final Widget feedback;

  /// What stays in place while the preview is away.
  final Widget childWhenDragging;

  /// The widget that is dragged.
  final Widget child;

  /// Where the preview sits against the pointer, or null to keep the point it was taken by.
  final DragAnchorStrategy? dragAnchorStrategy;

  /// Called when a drag starts, or null.
  final VoidCallback? onDragStarted;

  /// How many drags of the widget may run at once, 0 to start none, null for any number.
  final int? maxSimultaneousDrags;

  /// Class constructor
  const OcptHoldDraggable({
    super.key,
    required this.data,
    required this.feedback,
    required this.childWhenDragging,
    required this.child,
    this.dragAnchorStrategy,
    this.onDragStarted,
    this.maxSimultaneousDrags,
  });

  /// Build the two draggables, each listening to its own pointers.
  @override
  Widget build(BuildContext context) => _OcptMouseDraggable<T>(
    data: data,
    feedback: feedback,
    childWhenDragging: childWhenDragging,
    dragAnchorStrategy: dragAnchorStrategy ?? childDragAnchorStrategy,
    onDragStarted: onDragStarted,
    maxSimultaneousDrags: maxSimultaneousDrags,
    child: _OcptTouchDraggable<T>(
      data: data,
      feedback: feedback,
      childWhenDragging: childWhenDragging,
      dragAnchorStrategy: dragAnchorStrategy ?? childDragAnchorStrategy,
      onDragStarted: onDragStarted,
      maxSimultaneousDrags: maxSimultaneousDrags,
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
    required super.dragAnchorStrategy,
    required super.onDragStarted,
    required super.maxSimultaneousDrags,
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
    required super.dragAnchorStrategy,
    required super.onDragStarted,
    required super.maxSimultaneousDrags,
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
