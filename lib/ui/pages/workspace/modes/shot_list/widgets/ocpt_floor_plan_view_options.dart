// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_floor_plan_sheet.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_layer.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_tray_sequence_camera.dart';

/// The view options of a floor plan: the eye of each layer and camera, the onion skin, the
/// metrics and field-of-view toggles and the underlay's own row. The editor's palette ends with it,
/// and a narrow window shows it in a popup of its own.
///
/// Everything here is **view state**, which only ever reads, hence no `isReadOnly` flag:
/// [onUnderlayClearRequested] is the one project write, absent when null.
class OcptFloorPlanViewOptions extends StatelessWidget {
  /// Every layer currently hidden, sequence and shot layers alike.
  final Set<OcptFloorPlanLayer> hiddenLayers;

  /// Each `View` group layer's own count of elements currently drawable for the focused
  /// sequence/shot — what the mode counts from the canvas's own drawn sheet, before the
  /// [hiddenLayers]/[hiddenCameraSymbolIds] visibility filter, so toggling a layer off never zeroes
  /// its own count back out. A layer missing from this map (never expected, defensive only) reads
  /// as `0`. No counting logic lives here: the widget only shows the int it is handed.
  final Map<OcptFloorPlanLayer, int> layerElementCounts;

  /// Every live camera symbol of the sequence, for the `View` group's own expandable cameras row.
  final List<OcptFloorPlanTraySequenceCamera> sequenceCameras;

  /// The ids of [sequenceCameras] currently hidden.
  final Set<String> hiddenCameraSymbolIds;

  /// Whether the onion skin's own previous-shot ghost is shown.
  final bool isOnionSkinPreviousShown;

  /// Whether the onion skin's own next-shot ghost is shown.
  final bool isOnionSkinNextShown;

  /// The onion skin's own ghost opacity, 0..1.
  final double onionSkinOpacity;

  /// Whether the metrics toggle is offered: what it draws needs a selected symbol, which only the
  /// editor has.
  final bool isMetricsOffered;

  /// Whether the metrics overlay is shown.
  final bool isMetricsShown;

  /// Whether a camera's own field-of-view wedge is drawn.
  final bool isShowFieldOfViewShown;

  /// Whether the selected set's underlay is currently hidden.
  final bool isUnderlayHidden;

  /// Whether the selected set carries an underlay at all — the row still shows, greyed, while it
  /// doesn't.
  final bool hasUnderlay;

  /// Called with the layer whose eye was clicked.
  final ValueChanged<OcptFloorPlanLayer> onLayerVisibilityToggled;

  /// Called with a camera symbol's id whose own eye was clicked.
  final ValueChanged<String> onCameraVisibilityToggled;

  /// Called with `true` to toggle the previous-shot ghost, `false` for the next-shot one.
  final ValueChanged<bool> onOnionSkinToggled;

  /// Called with the slider's own new opacity.
  final ValueChanged<double> onOnionSkinOpacityChanged;

  /// Called when the metrics toggle is clicked, null only while it is not offered.
  final VoidCallback? onMetricsToggled;

  /// Called when the field-of-view toggle is clicked. Never withheld: it only flips a drawing
  /// preference on `OcptFloorPlanViewportController`.
  final VoidCallback onShowFieldOfViewToggled;

  /// Called when the underlay row's own eye is clicked.
  final VoidCallback onUnderlayVisibilityToggled;

  /// Called when the underlay row's own `Clear underlay` action is clicked, or null while the
  /// action is absent (no underlay to clear, a read-only preview, or a window too narrow to edit).
  /// Only asks: the mode opens `OcptConfirmDialog`.
  final VoidCallback? onUnderlayClearRequested;

  /// Class constructor
  const OcptFloorPlanViewOptions({
    super.key,
    required this.hiddenLayers,
    required this.layerElementCounts,
    required this.sequenceCameras,
    required this.hiddenCameraSymbolIds,
    required this.isOnionSkinPreviousShown,
    required this.isOnionSkinNextShown,
    required this.onionSkinOpacity,
    required this.isMetricsOffered,
    this.isMetricsShown = false,
    required this.isShowFieldOfViewShown,
    required this.isUnderlayHidden,
    required this.hasUnderlay,
    required this.onLayerVisibilityToggled,
    required this.onCameraVisibilityToggled,
    required this.onOnionSkinToggled,
    required this.onOnionSkinOpacityChanged,
    required this.onMetricsToggled,
    required this.onShowFieldOfViewToggled,
    required this.onUnderlayVisibilityToggled,
    required this.onUnderlayClearRequested,
  }) : assert(!isMetricsOffered || onMetricsToggled != null, "An offered toggle needs a callback");

  /// Build the options as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final onMetricsToggled = this.onMetricsToggled;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _LayerRow(
          options: this,
          layer: OcptFloorPlanLayer.set,
          label: tr.shotListFloorPlanLayerSetLabel,
        ),
        _CamerasRow(options: this),
        _LayerRow(
          options: this,
          layer: OcptFloorPlanLayer.characters,
          label: tr.shotListFloorPlanLayerCharactersLabel,
        ),
        _LayerRow(
          options: this,
          layer: OcptFloorPlanLayer.lights,
          label: tr.shotListFloorPlanLayerLightsLabel,
        ),
        _LayerRow(
          options: this,
          layer: OcptFloorPlanLayer.props,
          label: tr.shotListFloorPlanLayerPropsLabel,
        ),
        const Divider(height: 16),
        _OnionSkinBlock(options: this),
        const Divider(height: 16),
        if (isMetricsOffered && onMetricsToggled != null)
          _OcptFloorPlanMetricsToggleRow(
            isMetricsShown: isMetricsShown,
            onMetricsToggled: onMetricsToggled,
          ),
        _ShowFieldOfViewToggle(options: this),
        const Divider(height: 16),
        _UnderlayRow(options: this),
      ],
    );
  }
}

/// The cameras row, expanded into one sub-row per [OcptFloorPlanViewOptions.sequenceCameras] entry
/// with its own eye. Its title carries that list's count, exactly like a plain layer row (each
/// entry already carries its own eye, so the title itself has none to withhold).
class _CamerasRow extends StatelessWidget {
  /// {@template open_cine_prod_tools.floorPlanViewOptionsPartOwner}
  /// The view options this part belongs to, which supply the visibility state and the callbacks.
  /// {@endtemplate}
  final OcptFloorPlanViewOptions options;

  /// Class constructor
  const _CamerasRow({required this.options});

  /// Build the cameras row as an [ExpansionTile].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);

    return ExpansionTile(
      initiallyExpanded: true,
      tilePadding: const EdgeInsets.symmetric(horizontal: 12),
      childrenPadding: EdgeInsets.zero,
      title: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: Color(ocptFloorPlanLayerColorArgb(OcptFloorPlanLayer.cameras)),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              tr.shotListFloorPlanLayerRowWithCountLabel(
                tr.shotListFloorPlanLayerCamerasLabel,
                options.sequenceCameras.length,
              ),
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
      children: options.sequenceCameras.isEmpty
          ? [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Text(
                  tr.shotListFloorPlanNoCamerasHint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ]
          : [
              for (final camera in options.sequenceCameras)
                _CameraRow(options: options, camera: camera),
            ],
    );
  }
}

/// One camera's own sub-row of [_CamerasRow]: its derived label and a trailing eye.
class _CameraRow extends StatelessWidget {
  /// {@macro open_cine_prod_tools.floorPlanViewOptionsPartOwner}
  final OcptFloorPlanViewOptions options;

  /// The camera this part draws.
  final OcptFloorPlanTraySequenceCamera camera;

  /// Class constructor
  const _CameraRow({required this.options, required this.camera});

  /// Build the camera row as a [Padding].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final isHidden = options.hiddenCameraSymbolIds.contains(camera.symbolId);

    return Padding(
      padding: const EdgeInsets.only(left: 30, right: 12, top: 2, bottom: 2),
      child: Row(
        children: [
          Expanded(child: Text(camera.label, style: theme.textTheme.bodySmall)),
          IconButton(
            iconSize: 16,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            tooltip: isHidden
                ? tr.shotListFloorPlanShowLayerAction
                : tr.shotListFloorPlanHideLayerAction,
            onPressed: () => options.onCameraVisibilityToggled(camera.symbolId),
            icon: Icon(isHidden ? Icons.visibility_off_outlined : Icons.visibility_outlined),
          ),
        ],
      ),
    );
  }
}

/// The `Onion skin` block: the previous/next toggles and the opacity slider.
class _OnionSkinBlock extends StatelessWidget {
  /// {@macro open_cine_prod_tools.floorPlanViewOptionsPartOwner}
  final OcptFloorPlanViewOptions options;

  /// Class constructor
  const _OnionSkinBlock({required this.options});

  /// Build the onion skin block as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Text(
            tr.shotListFloorPlanOnionSkinGroupTitle,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        CheckboxListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          controlAffinity: ListTileControlAffinity.leading,
          value: options.isOnionSkinPreviousShown,
          onChanged: (_) => options.onOnionSkinToggled(true),
          title: Text(tr.shotListFloorPlanOnionSkinPreviousLabel, style: theme.textTheme.bodySmall),
        ),
        CheckboxListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          controlAffinity: ListTileControlAffinity.leading,
          value: options.isOnionSkinNextShown,
          onChanged: (_) => options.onOnionSkinToggled(false),
          title: Text(tr.shotListFloorPlanOnionSkinNextLabel, style: theme.textTheme.bodySmall),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Text(tr.shotListFloorPlanOnionSkinOpacityLabel, style: theme.textTheme.bodySmall),
              Expanded(
                child: Slider(
                  value: options.onionSkinOpacity,
                  min: 0.05,
                  onChanged: options.onOnionSkinOpacityChanged,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The field-of-view overlay's own toggle row: every camera's own wedge, on by default.
class _ShowFieldOfViewToggle extends StatelessWidget {
  /// {@macro open_cine_prod_tools.floorPlanViewOptionsPartOwner}
  final OcptFloorPlanViewOptions options;

  /// Class constructor
  const _ShowFieldOfViewToggle({required this.options});

  /// Build the show field of view toggle as a [CheckboxListTile].
  @override
  Widget build(BuildContext context) => CheckboxListTile(
    dense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
    controlAffinity: ListTileControlAffinity.leading,
    value: options.isShowFieldOfViewShown,
    onChanged: (_) => options.onShowFieldOfViewToggled(),
    title: Text(
      Tr.of(context).shotListFloorPlanFieldOfViewToggleLabel,
      style: Theme.of(context).textTheme.bodySmall,
    ),
  );
}

/// One layer row: a leading colour swatch, the label with its own
/// [OcptFloorPlanViewOptions.layerElementCounts] count, and a trailing eye toggling its visibility.
/// No radio dot: every remaining layer places through its own palette entry or tool, not through an
/// "active layer" pick — the set layer having merged into one (`OcptFloorPlanLayer.set`) is the
/// only sequence layer left, and every shot layer already has its own dedicated entry above.
///
/// The eye is withheld (disabled, not hidden) while the layer's own count is `0` and it isn't
/// already hidden — nothing to hide — but stays enabled while hidden regardless of the count, so
/// a layer hidden before its last element was removed can still be shown again.
class _LayerRow extends StatelessWidget {
  /// {@macro open_cine_prod_tools.floorPlanViewOptionsPartOwner}
  final OcptFloorPlanViewOptions options;

  /// The layer this part draws.
  final OcptFloorPlanLayer layer;

  /// The label this part draws.
  final String label;

  /// Class constructor
  const _LayerRow({required this.options, required this.layer, required this.label});

  /// Build the layer row as a [Padding].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final isHidden = options.hiddenLayers.contains(layer);
    final count = options.layerElementCounts[layer] ?? 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: Color(ocptFloorPlanLayerColorArgb(layer)),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              tr.shotListFloorPlanLayerRowWithCountLabel(label, count),
              style: theme.textTheme.bodySmall,
            ),
          ),
          IconButton(
            iconSize: 16,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            tooltip: isHidden
                ? tr.shotListFloorPlanShowLayerAction
                : tr.shotListFloorPlanHideLayerAction,
            onPressed: (isHidden || count > 0)
                ? () => options.onLayerVisibilityToggled(layer)
                : null,
            icon: Icon(isHidden ? Icons.visibility_off_outlined : Icons.visibility_outlined),
          ),
        ],
      ),
    );
  }
}

/// The underlay's own row: its label and a trailing eye toggling its visibility.
class _UnderlayRow extends StatelessWidget {
  /// {@macro open_cine_prod_tools.floorPlanViewOptionsPartOwner}
  final OcptFloorPlanViewOptions options;

  /// Class constructor
  const _UnderlayRow({required this.options});

  /// Build the underlay row as a [Padding].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              tr.shotListFloorPlanUnderlayRowLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                color: options.hasUnderlay ? null : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (options.onUnderlayClearRequested != null)
            IconButton(
              iconSize: 16,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              tooltip: tr.shotListFloorPlanClearUnderlayAction,
              onPressed: options.onUnderlayClearRequested,
              icon: const Icon(Icons.delete_outline),
            ),
          IconButton(
            iconSize: 16,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            tooltip: options.isUnderlayHidden
                ? tr.shotListFloorPlanShowLayerAction
                : tr.shotListFloorPlanHideLayerAction,
            onPressed: options.hasUnderlay ? options.onUnderlayVisibilityToggled : null,
            icon: Icon(
              options.isUnderlayHidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            ),
          ),
        ],
      ),
    );
  }
}

/// The metrics overlay's own toggle row: a [CheckboxListTile] plus a help button whose press shows
/// or hides an inline paragraph underneath, explaining what the overlay draws (the distance from
/// the selected object to every other visible one, or, with a camera selected, the distance to the
/// subject). A real [IconButton] rather than a [Tooltip] — a `Tooltip`'s tap trigger still needs a
/// long press once it sits inside a `CheckboxListTile`'s `secondary` slot, which never reaches a
/// touch device — and its own open/closed state is this row's own local UI state, never bloc
/// state, mirroring the editor page's own `help`/`help_outline` toggle icon
/// (`lib/ui/pages/editor/editor_page.dart`).
class _OcptFloorPlanMetricsToggleRow extends StatefulWidget {
  /// Whether the metrics overlay is shown.
  final bool isMetricsShown;

  /// Called when the metrics toggle is clicked.
  final VoidCallback onMetricsToggled;

  /// Class constructor
  const _OcptFloorPlanMetricsToggleRow({
    required this.isMetricsShown,
    required this.onMetricsToggled,
  });

  /// Create the [_OcptFloorPlanMetricsToggleRowState] holding the state of the floor plan metrics
  /// toggle row.
  @override
  State<_OcptFloorPlanMetricsToggleRow> createState() => _OcptFloorPlanMetricsToggleRowState();
}

/// [_OcptFloorPlanMetricsToggleRow]'s own state: just whether the help paragraph is open.
class _OcptFloorPlanMetricsToggleRowState extends State<_OcptFloorPlanMetricsToggleRow> {
  /// Whether the help paragraph is showing.
  bool _isHelpOpen = false;

  /// Build the floor plan metrics toggle row as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          controlAffinity: ListTileControlAffinity.leading,
          value: widget.isMetricsShown,
          onChanged: (_) => widget.onMetricsToggled(),
          title: Text(tr.shotListFloorPlanMetricsToggleLabel, style: theme.textTheme.bodySmall),
          secondary: IconButton(
            iconSize: 16,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            tooltip: tr.shotListFloorPlanMetricsHelpAction,
            isSelected: _isHelpOpen,
            onPressed: () => setState(() => _isHelpOpen = !_isHelpOpen),
            icon: Icon(_isHelpOpen ? Icons.help : Icons.help_outline),
          ),
        ),
        if (_isHelpOpen)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Text(
              tr.shotListFloorPlanMetricsHelpText,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}
