// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_spans.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/ocpt_editor_search_text_controller.dart';

/// Tell the raw source field's controller which passages of its text are in conflict, once the
/// frame that gave them is built: the controller notifies its listeners, which a build must not
/// trigger. It draws nothing itself.
class OcptEditorRawConflictFeeder extends StatefulWidget {
  /// The controller of the raw source field.
  final OcptEditorSearchTextController controller;

  /// Where the open conflicts stand in the controller's text.
  final List<OcptConflictSpan> spans;

  /// The raw source field.
  final Widget child;

  /// Class constructor
  const OcptEditorRawConflictFeeder({
    super.key,
    required this.controller,
    required this.spans,
    required this.child,
  });

  /// Create the [_OcptEditorRawConflictFeederState] handing the passages over.
  @override
  State<OcptEditorRawConflictFeeder> createState() => _OcptEditorRawConflictFeederState();
}

/// The state of [OcptEditorRawConflictFeeder].
class _OcptEditorRawConflictFeederState extends State<OcptEditorRawConflictFeeder> {
  /// Hand the passages over after the first frame.
  @override
  void initState() {
    super.initState();
    _feedAfterFrame();
  }

  /// Hand the passages over again when they changed.
  @override
  void didUpdateWidget(OcptEditorRawConflictFeeder oldWidget) {
    super.didUpdateWidget(oldWidget);
    _feedAfterFrame();
  }

  /// Build the field below.
  @override
  Widget build(BuildContext context) => widget.child;

  /// Hand the passages to the controller once the frame is built.
  void _feedAfterFrame() {
    final controller = widget.controller;
    final ranges = [for (final span in widget.spans) (span.startOffset, span.endOffset)];
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        controller.updateConflictRanges(ranges);
      }
    });
  }

  /// Stop tinting: the field is leaving.
  @override
  void dispose() {
    widget.controller.updateConflictRanges(const [], isSilent: true);
    super.dispose();
  }
}
