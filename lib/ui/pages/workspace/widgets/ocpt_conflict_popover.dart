// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_wired_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';

/// The width of the popover of a conflicting passage.
const _ocptConflictPopoverWidth = 340.0;

/// The popover a click on the margin bar of a conflicting passage opens: its title and the same
/// card as the `Conflicts` tab, without the place (the passage is right there).
///
/// It is a menu route, which closes on a click outside and through `OcptRouterManager` once an
/// action was sent. The route sits above the workspace's providers, so it is handed the conflicts
/// bloc to read the card from.
class OcptConflictPopover extends StatelessWidget {
  /// The id of the card the popover is about.
  final String groupId;

  /// Class constructor
  const OcptConflictPopover({super.key, required this.groupId});

  /// Show the popover of the card [groupId] at [globalPosition], over the bloc of [context].
  static Future<void> show(
    BuildContext context, {
    required String groupId,
    required Offset globalPosition,
  }) {
    final bloc = ocptMaybeConflictsBloc(context);
    if (bloc == null) {
      return Future.value();
    }

    final size = MediaQuery.sizeOf(context);

    return showMenu<void>(
      context: context,
      position: RelativeRect.fromLTRB(
        globalPosition.dx,
        globalPosition.dy,
        size.width - globalPosition.dx,
        size.height - globalPosition.dy,
      ),
      constraints: const BoxConstraints(
        minWidth: _ocptConflictPopoverWidth,
        maxWidth: _ocptConflictPopoverWidth,
      ),
      items: [
        PopupMenuItem<void>(
          enabled: false,
          padding: EdgeInsets.zero,
          child: BlocProvider<OcptConflictsBloc>.value(
            value: bloc,
            child: OcptConflictPopover(groupId: groupId),
          ),
        ),
      ],
    );
  }

  /// Build the popover's content.
  @override
  Widget build(BuildContext context) => OcptConflictsBuilder(
    builder: (context, state) {
      final tr = Tr.of(context);
      final group = state.groups.where((card) => card.id == groupId).firstOrNull;

      return Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
              child: Text(tr.conflictPopoverTitle, style: Theme.of(context).textTheme.titleSmall),
            ),
            if (group != null)
              OcptConflictWiredCard(
                group: group,
                state: state,
                showsLocation: false,
                keptLabel: tr.conflictKeptInTextLabel,
                onActed: () => globalGetIt().get<OcptRouterManager>().pop(),
              ),
          ],
        ),
      );
    },
  );
}
