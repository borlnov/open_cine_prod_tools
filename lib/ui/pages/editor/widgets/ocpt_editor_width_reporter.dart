// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/editor_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/editor_event.dart';

/// A widget telling the editor bloc whether the window is at a compact width, around [child].
///
/// The bloc knows no width, yet what a mode switch does to the right dock depends on it: at a
/// compact width the dock is a drawer over the text and must not open by itself. This reports the
/// width class once on mount when it is compact and on every change, and asks the bloc to give
/// back the dock remembered for want of width when the window turns wide again
/// (`OcptEditorRightDockRestoredByWidthEvent`, which does nothing when nothing is remembered or the
/// dock is already open, so the shell's own restoring and this one never open it twice).
class OcptEditorWidthReporter extends StatefulWidget {
  /// The widget below, which reads the bloc.
  final Widget child;

  /// Class constructor
  const OcptEditorWidthReporter({super.key, required this.child});

  /// Create the state remembering the last width class reported.
  @override
  State<OcptEditorWidthReporter> createState() => _OcptEditorWidthReporterState();
}

/// The state of [OcptEditorWidthReporter].
class _OcptEditorWidthReporterState extends State<OcptEditorWidthReporter> {
  /// Whether the last width class reported was compact.
  bool _isCompact = false;

  /// Report the width class when it changed since the last report.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // The window width (MediaQuery), where the shell reads its own constraints: they agree unless
    // system insets narrow the shell (every route sits in a SafeArea), which does not happen on
    // the platforms the app runs on today.
    final isCompact = ocptIsCompactWidth(MediaQuery.sizeOf(context).width);
    if (isCompact == _isCompact) {
      return;
    }

    final bloc = context.read<OcptEditorBloc>();
    bloc.add(OcptEditorCompactLayoutChangedEvent(isCompact: isCompact));
    if (!isCompact) {
      bloc.add(const OcptEditorRightDockRestoredByWidthEvent());
    }
    _isCompact = isCompact;
  }

  /// Build [OcptEditorWidthReporter.child] as it is.
  @override
  Widget build(BuildContext context) => widget.child;
}
