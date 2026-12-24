// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_popover_placement.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_wired_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_popup_sheet.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_drag_zone.dart';

/// The width of the popover of a conflicting passage.
const _ocptConflictPopoverWidth = 340.0;

/// The distance kept between the passage and the popover, and from the window's edge.
const _ocptConflictPopoverGap = 12.0;

/// The popover a click on the margin bar of a conflicting passage opens: its title and the same
/// card as the `Conflicts` tab, without the place (the passage is right there).
///
/// It is shown by an [OcptConflictPopoverHost], which places it under the passage when there is
/// room, over it otherwise, beside it for a passage taller than either; on a phone it is an
/// [OcptPopupSheet]. It closes by a click outside, by Escape, by an action, and by itself once the
/// conflict is no longer open.
class OcptConflictPopover extends StatelessWidget {
  /// The id of the card the popover is about.
  final String groupId;

  /// Called to close the popover.
  final VoidCallback onClose;

  /// Called to hide the popover while a dialog is open over it.
  final VoidCallback onDialogOpening;

  /// Called once that dialog is closed without an action, to show the popover again.
  final VoidCallback onDialogClosed;

  /// Class constructor
  const OcptConflictPopover({
    super.key,
    required this.groupId,
    required this.onClose,
    required this.onDialogOpening,
    required this.onDialogClosed,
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
              OcptSheetDragZone(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                  child: Text(
                    tr.conflictPopoverTitle,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              ),
              OcptConflictWiredCard(
                group: group,
                state: state,
                showsLocation: false,
                keptLabel: tr.conflictKeptInTextLabel,
                onActed: onClose,
                onDialogOpening: onDialogOpening,
                onDialogClosed: onDialogClosed,
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Hosts the popover of a conflicting passage over the editor it is mounted around.
///
/// The popover is tied to what hosts it: it is an [OverlayPortal] of this widget, so it goes with
/// the editor when the mode changes or the editor is unmounted, it sees the editor's providers (the
/// conflicts bloc), and the system's back button closes it before it leaves the page.
class OcptConflictPopoverHost extends StatefulWidget {
  /// The editor the popover opens over.
  final Widget child;

  /// Class constructor
  const OcptConflictPopoverHost({super.key, required this.child});

  /// Create the [OcptConflictPopoverHostState] holding the open popover.
  @override
  State<OcptConflictPopoverHost> createState() => OcptConflictPopoverHostState();

  /// Find the host above [context], or null when there is none.
  static OcptConflictPopoverHostState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<OcptConflictPopoverHostState>();
}

/// The state of [OcptConflictPopoverHost]: which card is open, next to what.
class OcptConflictPopoverHostState extends State<OcptConflictPopoverHost> {
  /// Shows and hides the popover's overlay.
  final OverlayPortalController _portal = OverlayPortalController();

  /// The card the popover is about, or null while it is closed.
  String? _groupId;

  /// The passage's bar, in global coordinates.
  Rect _anchor = Rect.zero;

  /// Whether a dialog is open over the popover, which then hides.
  bool _isSuspended = false;

  /// The focus of the popover: taken when it opens, since the editor it opens over holds the focus
  /// and would keep the keys, Escape included.
  final FocusNode _focusNode = FocusNode(debugLabel: 'OcptConflictPopover');

  /// Keeps the popover's state while it moves between the passage and the sheet.
  final GlobalKey _popoverKey = GlobalKey(debugLabel: 'conflictPopover');

  /// What held the focus when the popover opened, given it back when it closes.
  FocusNode? _previousFocus;

  /// Tell whether a popover is open.
  bool get isOpen => _groupId != null;

  /// Open the popover of the card [groupId] next to [anchor], the global rectangle of its bar.
  void show({required String groupId, required Rect anchor}) {
    setState(() {
      _groupId = groupId;
      _anchor = anchor;
      _isSuspended = false;
    });
    if (!_focusNode.hasFocus) {
      _previousFocus = FocusManager.instance.primaryFocus;
    }
    _portal.show();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && isOpen) {
        _focusNode.requestFocus();
      }
    });
  }

  /// Close the popover.
  void dismiss() {
    if (_groupId == null) {
      return;
    }

    final previousFocus = _previousFocus;
    if (_focusNode.hasFocus && (previousFocus?.context?.mounted ?? false)) {
      previousFocus!.requestFocus();
    }
    _previousFocus = null;
    _portal.hide();
    if (mounted) {
      setState(() {
        _groupId = null;
        _isSuspended = false;
      });
    }
  }

  /// Build the editor, with the popover over it while one is open, and the back button closing it.
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !isOpen,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) {
        dismiss();
      }
    },
    child: OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (context) => switch (_groupId) {
        null => const SizedBox.shrink(),
        final groupId => _OcptConflictPopoverSurface(
          popoverKey: _popoverKey,
          groupId: groupId,
          anchor: _anchor,
          isSuspended: _isSuspended,
          focusNode: _focusNode,
          onClose: dismiss,
          onDialogOpening: () => setState(() => _isSuspended = true),
          onDialogClosed: () => setState(() => _isSuspended = false),
        ),
      },
      child: widget.child,
    ),
  );

  /// Dispose the focus of the popover.
  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }
}

/// The popover over the whole overlay: the strip a click outside closes it on, and the card itself
/// placed around the passage.
class _OcptConflictPopoverSurface extends StatelessWidget {
  /// The key of the popover's content.
  final GlobalKey popoverKey;

  /// The card the popover is about.
  final String groupId;

  /// The passage's bar, in global coordinates.
  final Rect anchor;

  /// Whether a dialog is open over the popover, which then hides.
  final bool isSuspended;

  /// The focus of the popover, which Escape is read from.
  final FocusNode focusNode;

  /// Called when the popover has to close.
  final VoidCallback onClose;

  /// Called when a dialog is about to open over the popover.
  final VoidCallback onDialogOpening;

  /// Called when that dialog is closed.
  final VoidCallback onDialogClosed;

  /// Class constructor
  const _OcptConflictPopoverSurface({
    required this.popoverKey,
    required this.groupId,
    required this.anchor,
    required this.isSuspended,
    required this.focusNode,
    required this.onClose,
    required this.onDialogOpening,
    required this.onDialogClosed,
  });

  /// Build the popover, kept in the tree while a dialog hides it.
  @override
  Widget build(BuildContext context) => Visibility(
    visible: !isSuspended,
    maintainState: true,
    child: CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): onClose},
      child: Focus(
        focusNode: focusNode,
        child: Builder(
          builder: (context) {
            final popover = SingleChildScrollView(
              key: popoverKey,
              child: OcptConflictPopover(
                groupId: groupId,
                onClose: onClose,
                onDialogOpening: onDialogOpening,
                onDialogClosed: onDialogClosed,
              ),
            );
            if (ocptIsPhoneWidth(MediaQuery.sizeOf(context).width)) {
              return OcptPopupSheet(isOverlay: true, onClose: onClose, child: popover);
            }

            return Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(behavior: HitTestBehavior.translucent, onTap: onClose),
                ),
                Positioned.fill(
                  child: CustomSingleChildLayout(
                    delegate: _PopoverLayoutDelegate(anchor: anchor),
                    child: Material(
                      elevation: 6,
                      borderRadius: BorderRadius.circular(8),
                      color: Theme.of(context).colorScheme.surfaceContainerHigh,
                      child: popover,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

/// Lays the popover out next to the passage, once its own size is known.
class _PopoverLayoutDelegate extends SingleChildLayoutDelegate {
  /// The passage's bar, in global coordinates.
  final Rect anchor;

  /// Class constructor
  const _PopoverLayoutDelegate({required this.anchor});

  /// Give the popover its width and the height the area leaves it.
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => BoxConstraints(
    minWidth: _ocptConflictPopoverWidth,
    maxWidth: _ocptConflictPopoverWidth,
    maxHeight: constraints.maxHeight - 2 * _ocptConflictPopoverGap,
  );

  /// Place the popover where [ocptPlaceConflictPopover] says.
  @override
  Offset getPositionForChild(Size size, Size childSize) =>
      ocptPlaceConflictPopover(anchor: anchor, bounds: size, size: childSize).offset;

  /// Lay out again when the passage moved.
  @override
  bool shouldRelayout(_PopoverLayoutDelegate oldDelegate) => oldDelegate.anchor != anchor;
}
