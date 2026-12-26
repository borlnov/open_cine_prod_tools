// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:act_global_manager/act_global_manager.dart';
import 'package:collection/collection.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_page.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_panel.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_shot_list_selection.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_storyboard_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_state_derived.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_pager.dart';

/// The storyboard images of a sequence read full screen, one at a time, under the code of the shot
/// and the rank of the image.
///
/// It follows the mode bloc while it is open, so that a panel written or deleted meanwhile is shown
/// as it now is. It only reads.
class OcptStoryboardViewerDialog extends StatefulWidget {
  /// The id of the sequence whose pages are shown, or null while no sequence holds them.
  final String? sequenceId;

  /// The index of the page shown first.
  final int initialIndex;

  /// Class constructor
  const OcptStoryboardViewerDialog({
    super.key,
    required this.sequenceId,
    required this.initialIndex,
  });

  /// Create the state of the dialog, which holds the page shown.
  @override
  State<OcptStoryboardViewerDialog> createState() => _OcptStoryboardViewerDialogState();

  /// Get the pages of [shots]: the panels of [panelsByShotId] which have an image.
  static List<OcptStoryboardPage> pagesOf({
    required List<OcptShot> shots,
    required Map<String, List<OcptStoryboardPanel>> panelsByShotId,
  }) => ocptStoryboardPagesOf(
    shots: shots,
    panelsByShotId: {
      for (final MapEntry(:key, :value) in panelsByShotId.entries)
        key: [
          for (final panel in value)
            if (panel.imagePath != null) panel,
        ],
    },
  );

  /// Show the pages of the sequence holding [pages], opened on the one at [initialIndex].
  static Future<void> show(
    BuildContext context, {
    required List<OcptStoryboardPage> pages,
    required int initialIndex,
  }) {
    final modeBloc = context.read<OcptShotListBloc>();
    final sequence = ocptSequenceHolding(
      sequences: modeBloc.state.sequences,
      shotId: pages[initialIndex].shotId,
    );

    return showDialog<void>(
      context: context,
      builder: (dialogContext) => BlocProvider.value(
        value: modeBloc,
        child: OcptStoryboardViewerDialog(sequenceId: sequence?.id, initialIndex: initialIndex),
      ),
    );
  }
}

/// The state of [OcptStoryboardViewerDialog]: the page it shows.
class _OcptStoryboardViewerDialogState extends State<OcptStoryboardViewerDialog> {
  /// The page shown.
  late int _page = widget.initialIndex;

  /// Build the title and the close button over the pages, filling the screen.
  @override
  Widget build(BuildContext context) {
    final state = context.watch<OcptShotListBloc>().state;
    final sequence = state.sequences.firstWhereOrNull(
      (candidate) => candidate.id == widget.sequenceId,
    );
    final pages = OcptStoryboardViewerDialog.pagesOf(
      shots: sequence?.imageShots ?? const [],
      panelsByShotId: state.storyboardSnapshot?.panelsByShotId ?? const {},
    );
    final page = pages.isEmpty ? null : pages[math.min(_page, pages.length - 1)];

    return Dialog.fullscreen(
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      page == null ? "" : "${page.shotCode} · ${page.rank}/${page.total}",
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                    onPressed: () => globalGetIt().get<OcptRouterManager>().pop(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: OcptStoryboardPager(
                  pages: pages,
                  initialIndex: widget.initialIndex,
                  onPageChanged: (page) => setState(() => _page = page),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
