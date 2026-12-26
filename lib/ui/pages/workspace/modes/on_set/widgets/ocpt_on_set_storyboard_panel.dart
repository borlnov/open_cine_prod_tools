// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_storyboard_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_pager.dart';

/// The storyboard panels of the shot shown, in full, one page each, which swipe from one to the
/// next and zoom.
///
/// It only reads: nothing of the storyboard can be edited from the set.
class OcptOnSetStoryboardPanel extends StatefulWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetStoryboardPanel({super.key, required this.state});

  /// Create the state of the panel, which holds the page shown.
  @override
  State<OcptOnSetStoryboardPanel> createState() => _OcptOnSetStoryboardPanelState();
}

/// The state of [OcptOnSetStoryboardPanel]: the page it shows.
class _OcptOnSetStoryboardPanelState extends State<OcptOnSetStoryboardPanel> {
  /// The page shown.
  late int _page = widget.state.viewedStoryboardIndex;

  /// Build the sheet as a [Column]: the header, then the pages.
  @override
  Widget build(BuildContext context) {
    final shot = widget.state.shownShot;
    final pages = ocptStoryboardPagesOf(
      shots: [?shot],
      panelsByShotId: widget.state.storyboardPanelsByShotId,
    );

    final page = pages.isEmpty ? null : pages[math.min(_page, pages.length - 1)];
    final tr = Tr.of(context);

    return Column(
      children: [
        OcptOnSetSheetHeader(
          title: page == null
              ? tr.onSetShotSheetStoryboard
              : tr.onSetStoryboardTitle(page.shotCode, page.rank, page.total),
          onClosed: () => context.read<OcptOnSetBloc>().add(const OcptOnSetPanelClosedEvent()),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: page == null
                ? Center(child: Text(tr.shotListBoardNoPanelYetHint, textAlign: TextAlign.center))
                : OcptStoryboardPager(
                    pages: pages,
                    initialIndex: widget.state.viewedStoryboardIndex,
                    onPageChanged: (index) => setState(() => _page = index),
                  ),
          ),
        ),
      ],
    );
  }
}
