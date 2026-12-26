// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_reveal_anchor_registry.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_reveal_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_reveal_ticket.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_reveal_scroll_math.dart';

/// Scroll the object a `Go to the object` names into view in the list, the tree or the view it
/// wraps, once per request.
///
/// The object is found in two ways, which a list may combine. A row of a lazy list is found by its
/// index, [indexOf]: when it is not built (the 400th of 500) the list is moved to where it should
/// stand and moved again as the rows built show their real size, until the row is built. A row of
/// a list that builds everything, or a row inside another one (a shot under its sequence), is found
/// by the `OcptRevealAnchor` that marks it. When the object itself is not shown, its nearest
/// container is.
///
/// A row already on screen does not move the list, a request is taken once whatever the list does
/// afterwards (a peer's write reloading it never scrolls it again), and the user scrolling by hand
/// ends the request for this list.
class OcptRevealScrollTarget extends StatefulWidget {
  /// The number of passes a request may take to reach an unbuilt row.
  static const int maxPasses = 40;

  /// Get the index of the row showing the object `(tableName, rowId)` in the lazy list, or null
  /// when the list does not show it as a row of its own. A `ListView.separated` counts its
  /// separators: the row of item `n` is the child `2 * n`.
  final int? Function(String tableName, String rowId)? indexOf;

  /// The position, among the lazy slivers below, of the one [indexOf] counts rows of.
  final int sliverIndex;

  /// Resolves the position of the lazy sliver that shows the rows of a table, when the list holds
  /// several of them; [sliverIndex] stands for the others.
  final int Function(String tableName)? sliverIndexOf;

  /// The controller of the list, or null to let the target own one, handed to [builder].
  final ScrollController? controller;

  /// Build the list, scrolled by the given controller.
  final Widget Function(BuildContext context, ScrollController controller) builder;

  /// Class constructor
  const OcptRevealScrollTarget({
    super.key,
    this.indexOf,
    this.sliverIndex = 0,
    this.sliverIndexOf,
    this.controller,
    required this.builder,
  });

  /// Create the [_OcptRevealScrollTargetState] following the tickets.
  @override
  State<OcptRevealScrollTarget> createState() => _OcptRevealScrollTargetState();
}

/// The state of [OcptRevealScrollTarget].
class _OcptRevealScrollTargetState extends State<OcptRevealScrollTarget> {
  /// The anchors built below.
  final Map<String, BuildContext> _anchors = {};

  /// The controller the target owns when the widget gives none.
  ScrollController? _ownController;

  /// The ticket this list is done with: reached, or interrupted by the user.
  OcptRevealTicket? _doneTicket;

  /// The ticket the passes in flight serve.
  OcptRevealTicket? _activeTicket;

  /// The rank, among the candidates of the ticket, of the best row reached so far.
  int _reachedRank = 1 << 30;

  /// The number of passes taken for the active ticket.
  int _passes = 0;

  /// Whether a pass is waiting for the next frame.
  bool _isScheduled = false;

  /// Get the controller the list scrolls with.
  ScrollController get _controller => widget.controller ?? (_ownController ??= ScrollController());

  /// Look for the row of a ticket that arrived.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ticket = OcptRevealScope.ticketOf(context);
    if (ticket == null) {
      return;
    }

    if (!identical(ticket, _activeTicket)) {
      _activeTicket = ticket;
      _reachedRank = 1 << 30;
      _passes = 0;
    }
    _schedule();
  }

  /// Look again for the row once the list changed, as its data may have just arrived.
  @override
  void didUpdateWidget(OcptRevealScrollTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_activeTicket != null) {
      _schedule();
    }
  }

  /// Build the list, with the anchor registry and the listener of the user's own scrolls.
  @override
  Widget build(BuildContext context) => OcptRevealAnchorRegistry(
    contexts: _anchors,
    onAnchorAdded: _onAnchorAdded,
    child: NotificationListener<UserScrollNotification>(
      onNotification: _onUserScroll,
      child: widget.builder(context, _controller),
    ),
  );

  /// End the request for this list as soon as the user moves it.
  bool _onUserScroll(UserScrollNotification notification) {
    if (notification.direction != ScrollDirection.idle) {
      _doneTicket = _activeTicket;
    }

    return false;
  }

  /// Look again for the row when a new one was built under the target.
  void _onAnchorAdded() {
    if (_activeTicket != null) {
      _schedule();
    }
  }

  /// Take a pass after the next frame, once.
  void _schedule() {
    final ticket = _activeTicket;
    if (_isScheduled || ticket == null || identical(ticket, _doneTicket)) {
      return;
    }

    _isScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _isScheduled = false;
      if (mounted) {
        _pass();
      }
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  /// Bring the best row the list shows for the active ticket into view, or move the list closer to
  /// it, and finish the request once the object itself has been reached.
  void _pass() {
    final ticket = _activeTicket;
    if (ticket == null || identical(ticket, _doneTicket)) {
      return;
    }

    final candidates = ticket.candidates;
    for (var rank = 0; rank < candidates.length && rank <= _reachedRank; rank++) {
      final (tableName, rowId) = candidates[rank];
      final isReached = _reveal(tableName, rowId);
      if (isReached == null) {
        continue;
      }

      _reachedRank = rank;
      if (isReached) {
        _doneTicket = rank == 0 ? ticket : _doneTicket;
      } else if (_passes < OcptRevealScrollTarget.maxPasses) {
        _passes += 1;
        _isScheduled = false;
        _schedule();
      }

      return;
    }
  }

  /// Bring the row of `(tableName, rowId)` into view, answering null when this list does not show
  /// it, true when it is on screen, and false when the list was moved closer to it.
  bool? _reveal(String tableName, String rowId) {
    final anchor = _anchors[OcptRevealAnchorRegistry.keyOf(tableName, rowId)];
    if (anchor != null && anchor.mounted) {
      final position = Scrollable.maybeOf(anchor, axis: Axis.vertical)?.position;
      final render = anchor.findRenderObject();
      if (position != null && render != null) {
        _scrollTo(position, render);
        _revealAround(anchor);

        return true;
      }
    }

    final index = widget.indexOf?.call(tableName, rowId);
    if (index == null) {
      return null;
    }

    final controller = _controller;
    if (!controller.hasClients) {
      return false;
    }

    final position = controller.position;
    final sliver = ocptFindLazySliver(
      context.findRenderObject(),
      nth: widget.sliverIndexOf?.call(tableName) ?? widget.sliverIndex,
    );
    if (sliver == null) {
      return false;
    }

    final built = ocptBuiltChildAt(sliver, index);
    if (built != null) {
      _scrollTo(position, built);

      return true;
    }

    final estimate = ocptEstimateRevealOffset(sliver, index);
    if (estimate == null) {
      return false;
    }

    final target = estimate.clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((target - position.pixels).abs() < 1) {
      // The estimate lands where the list already is: the row will not be built from here.
      return null;
    }
    position.jumpTo(target);

    return false;
  }

  /// Move [position] to show [render], unless it is on screen.
  void _scrollTo(ScrollPosition position, RenderObject render) {
    final offset = ocptRevealOffsetFor(render, position);
    if (offset != null) {
      position.jumpTo(offset);
    }
  }

  /// Bring the row at [anchor] into view in what scrolls around its list too, such as a whole view
  /// scrolling on a phone: one scrollable after each frame, the next one reading the layout the
  /// one before it led to.
  void _revealAround(BuildContext anchor, [BuildContext? from]) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !anchor.mounted) {
        return;
      }

      final inner = from ?? Scrollable.maybeOf(anchor, axis: Axis.vertical)?.context;
      if (inner == null || !inner.mounted) {
        return;
      }

      final outer = Scrollable.maybeOf(inner, axis: Axis.vertical);
      final render = anchor.findRenderObject();
      if (outer == null || render == null) {
        return;
      }

      _scrollTo(outer.position, render);
      _revealAround(anchor, outer.context);
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  /// Release the controller the target owns.
  @override
  void dispose() {
    _ownController?.dispose();
    super.dispose();
  }
}
