// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Get the scroll offset that brings [target] into the middle of its viewport, or null when it is
/// already wholly on screen at the current offset of [position] (a row in view never moves).
///
/// A row taller than the viewport counts as in view as soon as it fills it.
double? ocptRevealOffsetFor(RenderObject target, ScrollPosition position) {
  final viewport = _viewportOf(target, position);
  if (viewport == null) {
    return null;
  }

  final atStart = viewport.getOffsetToReveal(target, 0).offset;
  final atEnd = viewport.getOffsetToReveal(target, 1).offset;
  final low = math.min(atStart, atEnd);
  final high = math.max(atStart, atEnd);
  final pixels = position.pixels;
  if (pixels >= low - 0.5 && pixels <= high + 0.5) {
    return null;
  }

  final centred = viewport.getOffsetToReveal(target, 0.5).offset;
  final clamped = centred.clamp(position.minScrollExtent, position.maxScrollExtent);

  return clamped == pixels ? null : clamped;
}

/// Get the viewport [position] scrolls around [target], or null when there is none.
///
/// A row may sit in a viewport of its own, such as a table scrolling sideways inside a list, so
/// this is the outermost viewport under the scrollable of [position], not the nearest one.
RenderAbstractViewport? _viewportOf(RenderObject target, ScrollPosition position) {
  final scrollable = position.context.storageContext.findRenderObject();
  var viewport = RenderAbstractViewport.maybeOf(target);
  var outer = RenderAbstractViewport.maybeOf(viewport?.parent);
  while (outer != null && _isUnder(outer, scrollable)) {
    viewport = outer;
    outer = RenderAbstractViewport.maybeOf(outer.parent);
  }

  return viewport;
}

/// Tell whether [object] sits below [ancestor] in the render tree.
bool _isUnder(RenderObject object, RenderObject? ancestor) {
  for (var parent = object.parent; parent != null; parent = parent.parent) {
    if (identical(parent, ancestor)) {
      return true;
    }
  }

  return false;
}

/// Find the [nth] lazy sliver below [root], in tree order, or null when there are fewer.
RenderSliverMultiBoxAdaptor? ocptFindLazySliver(RenderObject? root, {int nth = 0}) {
  var remaining = nth;
  RenderSliverMultiBoxAdaptor? found;

  void visit(RenderObject node) {
    if (found != null) {
      return;
    }

    if (node is RenderSliverMultiBoxAdaptor) {
      if (remaining == 0) {
        found = node;

        return;
      }
      remaining -= 1;
    }
    node.visitChildren(visit);
  }

  if (root != null) {
    visit(root);
  }

  return found;
}

/// Get the built child of [sliver] showing item [index], or null when that item is not built.
RenderBox? ocptBuiltChildAt(RenderSliverMultiBoxAdaptor sliver, int index) {
  var child = sliver.firstChild;
  while (child != null) {
    final parentData = child.parentData;
    if (parentData is SliverMultiBoxAdaptorParentData && parentData.index == index) {
      return child;
    }
    child = sliver.childAfter(child);
  }

  return null;
}

/// Estimate the scroll offset that puts item [index] of [sliver] about the middle of the viewport,
/// from the extent of the items it has built, or null when it has built none.
double? ocptEstimateRevealOffset(RenderSliverMultiBoxAdaptor sliver, int index) {
  final first = sliver.firstChild;
  final last = sliver.lastChild;
  if (first == null || last == null) {
    return null;
  }

  final firstData = first.parentData! as SliverMultiBoxAdaptorParentData;
  final lastData = last.parentData! as SliverMultiBoxAdaptorParentData;
  final firstIndex = firstData.index ?? 0;
  final lastIndex = lastData.index ?? firstIndex;
  final firstOffset = firstData.layoutOffset ?? 0;
  final isVertical = sliver.constraints.axis == Axis.vertical;
  final lastEnd = (lastData.layoutOffset ?? 0) + (isVertical ? last.size.height : last.size.width);
  final count = lastIndex - firstIndex + 1;
  final average = (lastEnd - firstOffset) / count;
  final constraints = sliver.constraints;
  final estimated = firstOffset + (index - firstIndex) * average;

  return constraints.precedingScrollExtent + estimated - constraints.viewportMainAxisExtent / 2;
}
