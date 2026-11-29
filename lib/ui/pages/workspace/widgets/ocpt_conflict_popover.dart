// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_wired_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';

/// The width of the popover of a conflicting passage.
const _ocptConflictPopoverWidth = 340.0;

/// The distance kept between the margin bar and the popover, and from the window's edge.
const _ocptConflictPopoverGap = 12.0;

/// The popover a click on the margin bar of a conflicting passage opens: its title and the same
/// card as the `Conflicts` tab, without the place (the passage is right there).
///
/// It is an overlay entry over the window, placed **beside the bar, on the side with room** so
/// that it does not cover the passage, closed by a click outside, by an action, and by itself
/// once the conflict is no longer open. The overlay sits above the workspace's providers, so the
/// entry is handed the conflicts bloc to read the card from.
class OcptConflictPopover extends StatelessWidget {
  /// The id of the card the popover is about.
  final String groupId;

  /// Called to close the popover.
  final VoidCallback onClose;

  /// Called to hide the popover while a dialog is open over it.
  final VoidCallback onDialogOpening;

  /// Class constructor
  const OcptConflictPopover({
    super.key,
    required this.groupId,
    required this.onClose,
    required this.onDialogOpening,
  });

  /// Build the popover's content: the card, or nothing (and a close) once it is no longer open.
  @override
  Widget build(BuildContext context) => OcptConflictsBuilder(
    builder: (context, state) {
      final tr = Tr.of(context);
      final group = state.groups.where((card) => card.id == groupId).firstOrNull;
      if (group == null || !group.isOpen) {
        WidgetsBinding.instance.addPostFrameCallback((_) => onClose());

        return const SizedBox.shrink();
      }

      return Semantics(
        label: tr.conflictPopoverTitle,
        container: true,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                child: Text(tr.conflictPopoverTitle, style: Theme.of(context).textTheme.titleSmall),
              ),
              OcptConflictWiredCard(
                group: group,
                state: state,
                showsLocation: false,
                keptLabel: tr.conflictKeptInTextLabel,
                onActed: onClose,
                onDialogOpening: onDialogOpening,
              ),
            ],
          ),
        ),
      );
    },
  );

  /// Show the popover of the card [groupId] beside [globalPosition], the place of the click on the
  /// margin bar, over the bloc of [context].
  static void show(
    BuildContext context, {
    required String groupId,
    required Offset globalPosition,
  }) {
    final bloc = ocptMaybeConflictsBloc(context);
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (bloc == null || overlay == null) {
      return;
    }

    final size = MediaQuery.sizeOf(context);
    // Left of the bar when there is room (the margin and the dock border), right of it otherwise.
    final fitsLeft = globalPosition.dx - _ocptConflictPopoverWidth - _ocptConflictPopoverGap >= 0;
    final left = fitsLeft
        ? globalPosition.dx - _ocptConflictPopoverWidth - _ocptConflictPopoverGap
        : min(
            globalPosition.dx + _ocptConflictPopoverGap,
            size.width - _ocptConflictPopoverWidth - _ocptConflictPopoverGap,
          );
    final top = min(globalPosition.dy, max(_ocptConflictPopoverGap, size.height - 360));

    final isSuspended = ValueNotifier<bool>(false);
    late final OverlayEntry entry;
    void close() {
      if (entry.mounted) {
        entry.remove();
      }
      isSuspended.dispose();
    }

    entry = OverlayEntry(
      builder: (overlayContext) => BlocProvider<OcptConflictsBloc>.value(
        value: bloc,
        child: ValueListenableBuilder<bool>(
          valueListenable: isSuspended,
          builder: (context, suspended, child) =>
              Visibility(visible: !suspended, maintainState: true, child: child!),
          child: CallbackShortcuts(
            bindings: {const SingleActivator(LogicalKeyboardKey.escape): close},
            child: Focus(
              autofocus: true,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: GestureDetector(behavior: HitTestBehavior.translucent, onTap: close),
                  ),
                  Positioned(
                    left: max(_ocptConflictPopoverGap, left),
                    top: top,
                    width: _ocptConflictPopoverWidth,
                    child: Material(
                      elevation: 6,
                      borderRadius: BorderRadius.circular(8),
                      color: Theme.of(overlayContext).colorScheme.surfaceContainerHigh,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: max(160, size.height - top - 12)),
                        child: SingleChildScrollView(
                          child: OcptConflictPopover(
                            groupId: groupId,
                            onClose: close,
                            onDialogOpening: () => isSuspended.value = true,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(entry);
  }
}
