// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_sheet_detent.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_keyboard_scope.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_popup_sheet.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_closer.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_drag.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_drag_zone.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_entrance.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_scope.dart';

/// The centre of a compact workspace with, on a phone, the sheet its right panel is, anchored to
/// the bottom and drawn in the tree of the mode: no route, no scrim, the panel as it is.
///
/// The centre takes the height a half sheet leaves, and is not laid out again while the sheet is
/// dragged or whole. The sheet hides, without leaving the tree, when the user goes back to typing
/// out of it, and goes whole when a field of its own takes the focus. A sheet opening shows
/// whatever the keyboard is doing, and one opening whole also takes the focus off the centre it
/// covers. It is also the frame of the tablet's compact layout, which gives it no panel.
class OcptWorkspacePhoneSheet extends StatefulWidget {
  /// The corner radius of the top of the sheet.
  static const double cornerRadius = 16;

  /// The height of the strip holding the handle, in logical pixels.
  static const double handleStrip = 20;

  /// The mode's main area.
  final Widget centre;

  /// The panel the sheet shows, or null for no sheet.
  final Widget? panel;

  /// The height the sheet rests at.
  final OcptWorkspaceSheetDetent detent;

  /// Called with the height the sheet is to rest at.
  final ValueChanged<OcptWorkspaceSheetDetent> onDetentChanged;

  /// Called to close the sheet.
  final VoidCallback onClosed;

  /// What is drawn over the centre besides the sheet: the drawers.
  final List<Widget> overlays;

  /// Class constructor
  const OcptWorkspacePhoneSheet({
    super.key,
    required this.centre,
    required this.panel,
    required this.detent,
    required this.onDetentChanged,
    required this.onClosed,
    this.overlays = const [],
  });

  /// Create the state following the drags and the focus.
  @override
  State<OcptWorkspacePhoneSheet> createState() => _OcptWorkspacePhoneSheetState();
}

/// The state of [OcptWorkspacePhoneSheet]: the height being dragged to, where the focus is, and
/// whether the centre is shortened.
class _OcptWorkspacePhoneSheetState extends State<OcptWorkspacePhoneSheet> {
  /// What the drag zones of the sheet call.
  late final OcptSheetCloser _closer = OcptSheetCloser(fallback: () => widget.onClosed())
    ..drag = OcptSheetDrag(onUpdated: _onDragUpdated, onEnded: _onDragEnded);

  /// The share of the row the sheet is dragged to, or null while it rests.
  double? _dragFraction;

  /// The height of the row, as last laid out.
  double _rowHeight = 0;

  /// The focused node, read to tell a change of focus from a mere notification.
  FocusNode? _focusedNode;

  /// Whether the user's last move to type was out of the sheet, forgotten as the sheet opens.
  bool _isFocusOutside = false;

  /// Whether the keyboard was up at the last change of dependencies, or null before the first.
  bool? _wasKeyboardUp;

  /// Whether the centre was last given the height a half sheet leaves.
  bool _isCentreShortened = false;

  /// Get the share of the row the sheet rests at.
  double get _restingFraction => widget.detent == OcptWorkspaceSheetDetent.half ? 0.5 : 1;

  /// Listen to the focus.
  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocusNotified);
    // After the frame: a focused field this very build is moving has no ancestors to look up.
    WidgetsBinding.instance.addPostFrameCallback((_) => _onFocusChanged(canRaise: false));
  }

  /// Read the focus again when the keyboard comes up: the same field may be typed in again.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isKeyboardUp = OcptWorkspaceKeyboardScope.isOpenOf(context);
    if (isKeyboardUp && _wasKeyboardUp == false) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _focusedNode = null;
        _onFocusChanged(canRaise: false);
      });
    }
    _wasKeyboardUp = isKeyboardUp;
  }

  /// Show a sheet that opens or goes whole, and forget a drag of a sheet that is gone.
  @override
  void didUpdateWidget(OcptWorkspacePhoneSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.panel == null) {
      _dragFraction = null;

      return;
    }

    final isWhole = widget.detent == OcptWorkspaceSheetDetent.full;
    if (oldWidget.panel == null || (isWhole && oldWidget.detent != widget.detent)) {
      _isFocusOutside = false;
      if (isWhole) {
        // After the frame: a menu the sheet was asked from gives the focus back before it.
        WidgetsBinding.instance.addPostFrameCallback((_) => _dropOutsideFocus());
      }
    }
  }

  /// Build the centre, the sheet over it and the drawers.
  @override
  Widget build(BuildContext context) {
    final panel = widget.panel;
    final isHidden =
        panel != null && OcptWorkspaceKeyboardScope.isOpenOf(context) && _isFocusOutside;

    return LayoutBuilder(
      builder: (context, constraints) {
        final rowHeight = constraints.maxHeight;
        _rowHeight = rowHeight;
        // Latched here rather than on each change: a drag and a whole sheet keep the last height.
        if (panel == null) {
          _isCentreShortened = false;
        } else if (_dragFraction == null && widget.detent == OcptWorkspaceSheetDetent.half) {
          _isCentreShortened = true;
        }
        final centreHeight = _isCentreShortened && !isHidden ? rowHeight / 2 : rowHeight;

        return Stack(
          children: [
            Positioned(top: 0, left: 0, right: 0, height: centreHeight, child: widget.centre),
            Positioned.fill(
              child: panel == null
                  ? const SizedBox.shrink()
                  : Offstage(
                      offstage: isHidden,
                      child: _OcptWorkspaceSheet(
                        closer: _closer,
                        panel: panel,
                        width: constraints.maxWidth,
                        detent: widget.detent,
                        heightFactor: _dragFraction ?? _restingFraction,
                        isDragged: _dragFraction != null,
                        onHandleTapped: _toggleDetent,
                      ),
                    ),
            ),
            ...widget.overlays,
          ],
        );
      },
    );
  }

  /// Tell whether [nodeContext] is in the sheet.
  bool _isInSheet(BuildContext nodeContext) =>
      nodeContext.findAncestorWidgetOfExactType<OcptSheetScope>()?.closer == _closer;

  /// Read where the focus moved to, and tell whether it entered a text field of the sheet.
  ///
  /// A scope holding the focus, which is what an unfocused field leaves behind, says nothing of
  /// where the user types: the place of the last real focus stays, and the field focused next is
  /// a new one, even when it is the same.
  bool _readFocus() {
    final node = FocusManager.instance.primaryFocus;
    final nodeContext = node?.context;
    if (node is FocusScopeNode) {
      _focusedNode = null;

      return false;
    }
    if (node == null || node == _focusedNode || nodeContext == null || !nodeContext.mounted) {
      return false;
    }
    // A popup over the page is neither in the sheet nor in the centre.
    if (OcptPopupSheet.isIn(nodeContext)) {
      _focusedNode = node;

      return false;
    }

    _focusedNode = node;
    final isInside = _isInSheet(nodeContext);
    _isFocusOutside = !isInside;

    return isInside && nodeContext.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  /// Follow a change of the focus.
  void _onFocusNotified() => _onFocusChanged();

  /// Follow the focus: hide the sheet for a field out of it, and, when [canRaise], raise it for a
  /// field of its own.
  void _onFocusChanged({bool canRaise = true}) {
    if (!mounted) {
      return;
    }

    final wasOutside = _isFocusOutside;
    final hasEnteredAField = _readFocus();
    if (canRaise && hasEnteredAField && widget.panel != null) {
      widget.onDetentChanged(OcptWorkspaceSheetDetent.full);
    }
    if (wasOutside != _isFocusOutside) {
      setState(() {});
    }
  }

  /// Take the focus off the centre, which a whole sheet covers.
  void _dropOutsideFocus() {
    if (!mounted) {
      return;
    }

    final node = FocusManager.instance.primaryFocus;
    final nodeContext = node?.context;
    if (node != null &&
        node is! FocusScopeNode &&
        nodeContext != null &&
        nodeContext.mounted &&
        !_isInSheet(nodeContext)) {
      node.unfocus();
    }
    if (_isFocusOutside) {
      setState(() => _isFocusOutside = false);
    }
  }

  /// Follow the finger, [delta] being the step it went down by.
  void _onDragUpdated(double delta) {
    if (_rowHeight <= 0) {
      return;
    }

    setState(
      () => _dragFraction = ((_dragFraction ?? _restingFraction) - delta / _rowHeight).clamp(0, 1),
    );
  }

  /// Settle the sheet once the finger leaves: a fling goes to the next height in its direction,
  /// anything else to the nearest one, and well under half closes it.
  void _onDragEnded(double dragged, double velocity) {
    final fraction = _dragFraction ?? _restingFraction;
    setState(() => _dragFraction = null);

    const tolerance = 0.001;
    final OcptWorkspaceSheetDetent? detent;
    if (velocity >= OcptSheetDragZone.closeVelocity) {
      detent = fraction > 0.5 + tolerance ? OcptWorkspaceSheetDetent.half : null;
    } else if (velocity <= -OcptSheetDragZone.closeVelocity) {
      detent = fraction < 0.5 - tolerance
          ? OcptWorkspaceSheetDetent.half
          : OcptWorkspaceSheetDetent.full;
    } else if ((0.5 - fraction) * _rowHeight > OcptSheetDragZone.closeDistance) {
      detent = null;
    } else {
      detent = fraction > 0.75 ? OcptWorkspaceSheetDetent.full : OcptWorkspaceSheetDetent.half;
    }

    if (detent == null) {
      widget.onClosed();
    } else {
      widget.onDetentChanged(detent);
    }
  }

  /// Move from one height to the other.
  void _toggleDetent() => widget.onDetentChanged(
    widget.detent == OcptWorkspaceSheetDetent.half
        ? OcptWorkspaceSheetDetent.full
        : OcptWorkspaceSheetDetent.half,
  );

  /// Stop listening to the focus, and release the closer.
  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocusNotified);
    _closer.dispose();
    super.dispose();
  }
}

/// The sheet itself, at the height it rests at or is dragged to.
class _OcptWorkspaceSheet extends StatelessWidget {
  /// The least height the content is laid out in, under which the sheet cuts it.
  static const double _minContentHeight = 120;

  /// What the drag zones of the sheet call.
  final OcptSheetCloser closer;

  /// The panel the sheet shows.
  final Widget panel;

  /// The width of the sheet.
  final double width;

  /// The height the sheet rests at.
  final OcptWorkspaceSheetDetent detent;

  /// The share of the row the sheet takes.
  final double heightFactor;

  /// Whether a finger is dragging the sheet, which it then follows with no animation.
  final bool isDragged;

  /// Called when the handle is tapped.
  final VoidCallback onHandleTapped;

  /// Class constructor
  const _OcptWorkspaceSheet({
    required this.closer,
    required this.panel,
    required this.width,
    required this.detent,
    required this.heightFactor,
    required this.isDragged,
    required this.onHandleTapped,
  });

  /// Build the sheet, sliding up as it appears.
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shape = RoundedRectangleBorder(
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(OcptWorkspacePhoneSheet.cornerRadius),
      ),
      side: BorderSide(color: scheme.outlineVariant),
    );
    final isStill = isDragged || MediaQuery.disableAnimationsOf(context);

    return AnimatedFractionallySizedBox(
      duration: isStill ? Duration.zero : OcptSheetEntrance.duration,
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      widthFactor: 1,
      heightFactor: heightFactor,
      child: OcptSheetEntrance(
        from: const Offset(0, 1),
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: shape,
            shadows: [
              BoxShadow(
                color: scheme.shadow.withValues(alpha: 0.35),
                blurRadius: 24,
                offset: const Offset(0, -8),
              ),
            ],
          ),
          child: Material(
            key: const Key("workspace-sheet"),
            color: scheme.surfaceContainerLow,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: OcptSheetScope(
              closer: closer,
              // A sheet dragged almost shut is shorter than its handle: what does not fit is cut.
              child: LayoutBuilder(
                builder: (context, constraints) => OverflowBox(
                  alignment: Alignment.topCenter,
                  maxHeight: math.max(constraints.maxHeight, _minContentHeight),
                  child: Column(
                    children: [
                      _OcptWorkspaceSheetHandle(detent: detent, onTap: onHandleTapped),
                      Expanded(
                        child: OcptWorkspaceDock(width: width, child: panel),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The handle of the sheet: dragged to resize it, tapped to move it from one height to the other.
class _OcptWorkspaceSheetHandle extends StatelessWidget {
  /// The height the sheet rests at.
  final OcptWorkspaceSheetDetent detent;

  /// Called when the handle is tapped.
  final VoidCallback onTap;

  /// Class constructor
  const _OcptWorkspaceSheetHandle({required this.detent, required this.onTap});

  /// Build the handle as a button over a drag zone.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return Semantics(
      button: true,
      label: detent == OcptWorkspaceSheetDetent.half
          ? tr.workspaceSheetExpandLabel
          : tr.workspaceSheetReduceLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: ocpt_theme.ocptClickableCursor,
        child: OcptSheetDragZone(
          child: GestureDetector(
            key: const Key("workspace-sheet-handle"),
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: SizedBox(
              height: OcptWorkspacePhoneSheet.handleStrip,
              width: double.infinity,
              child: Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: const SizedBox(width: 36, height: 4),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
