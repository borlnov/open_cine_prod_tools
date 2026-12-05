// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_spans.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';

/// How long after the last change of the text the passages are looked for again.
const _ocptConflictSpansDelay = Duration(milliseconds: 250);

/// Build [builder] with where the open conflicts stand in [text], found **once per change of the
/// text, a moment after the last keystroke** rather than at every rebuild: locating a passage
/// reads the whole text, which a keystroke must not pay for each conflict. Until the new spans are
/// there the last ones are kept; when no conflict is open there is nothing to look for.
class OcptConflictSpansBuilder extends StatefulWidget {
  /// The text the passages are looked for in.
  final String text;

  /// The screenplay shown, or null for any.
  final String? screenplayId;

  /// The open cards.
  final List<OcptConflictGroup> groups;

  /// Builds the child from the spans.
  final Widget Function(BuildContext context, List<OcptConflictSpan> spans) builder;

  /// Class constructor
  const OcptConflictSpansBuilder({
    super.key,
    required this.text,
    required this.screenplayId,
    required this.groups,
    required this.builder,
  });

  /// Create the [_OcptConflictSpansBuilderState] holding the spans found last.
  @override
  State<OcptConflictSpansBuilder> createState() => _OcptConflictSpansBuilderState();
}

/// The state of [OcptConflictSpansBuilder].
class _OcptConflictSpansBuilderState extends State<OcptConflictSpansBuilder> {
  /// The spans found last.
  List<OcptConflictSpan> _spans = const [];

  /// The pending search, or null.
  Timer? _timer;

  /// Look for the passages at once the first time.
  @override
  void initState() {
    super.initState();
    _spans = _find();
  }

  /// Look for the passages again, after the delay, when the text or the cards changed.
  @override
  void didUpdateWidget(OcptConflictSpansBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.groups.isEmpty) {
      _timer?.cancel();
      _spans = const [];
    } else if (oldWidget.text != widget.text || !listEquals(oldWidget.groups, widget.groups)) {
      _timer?.cancel();
      _timer = Timer(_ocptConflictSpansDelay, () {
        if (mounted) {
          setState(() => _spans = _find());
        }
      });
    }
  }

  /// Build the child from the spans found last.
  @override
  Widget build(BuildContext context) => widget.builder(context, _spans);

  /// Find the passages of the open cards in the text.
  List<OcptConflictSpan> _find() => widget.groups.isEmpty
      ? const []
      : ocptConflictSpans(
          text: widget.text,
          screenplayId: widget.screenplayId,
          groups: widget.groups,
        );

  /// Stop the pending search.
  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
