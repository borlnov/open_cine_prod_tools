// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_referenced_image.dart';

/// The storyboard panels of the shot shown, in full, one page each, which swipe from one to the
/// next and zoom.
///
/// It only reads: nothing of the storyboard can be edited from the set.
class OcptOnSetStoryboardPanel extends StatefulWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetStoryboardPanel({super.key, required this.state});

  /// Create the state of the panel, which holds the page controller.
  @override
  State<OcptOnSetStoryboardPanel> createState() => _OcptOnSetStoryboardPanelState();
}

/// The state of [OcptOnSetStoryboardPanel]: the page it shows.
class _OcptOnSetStoryboardPanelState extends State<OcptOnSetStoryboardPanel> {
  /// The controller of the pages, started on the panel the strip was tapped on.
  late final PageController _controller = PageController(
    initialPage: widget.state.viewedStoryboardIndex,
  );

  /// The page shown.
  late int _page = widget.state.viewedStoryboardIndex;

  /// Build the sheet as a [Column]: the header, then the pages.
  @override
  Widget build(BuildContext context) {
    final shot = widget.state.shownShot;
    final paths = shot == null
        ? const <String>[]
        : (widget.state.storyboardPanelPathsByShotId[shot.id] ?? const <String>[]);

    return Column(
      children: [
        OcptOnSetSheetHeader(
          title: Tr.of(context).onSetStoryboardTitle(_page + 1, paths.length),
          onClosed: () => context.read<OcptOnSetBloc>().add(const OcptOnSetPanelClosedEvent()),
        ),
        Expanded(
          child: PageView.builder(
            controller: _controller,
            itemCount: paths.length,
            onPageChanged: (page) => setState(() => _page = page),
            itemBuilder: (context, index) => Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: InteractiveViewer(
                maxScale: 6,
                child: OcptReferencedImage(
                  path: paths[index],
                  fit: BoxFit.contain,
                  fallbackBuilder: (context) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Dispose the controller.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
