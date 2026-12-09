// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_trailing_number.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';

/// The short sheet opening a new reel for a camera: the question, the label of the reel with a
/// stepper to correct it, the first clip it starts at, and the button that opens it.
class OcptOnSetNewReelSheet extends StatefulWidget {
  /// The short name of the device.
  final String cameraLabel;

  /// Whether the device is a sound recorder: the sheet then opens a new day folder, whose label is
  /// not stepped and whose file number does not restart.
  final bool isRecorder;

  /// The label proposed for the new reel.
  final String proposedReelLabel;

  /// The number the first file of the new reel carries.
  final String firstClipNumber;

  /// Called with the label of the reel to open.
  final ValueChanged<String> onConfirmed;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetNewReelSheet({
    super.key,
    required this.cameraLabel,
    this.isRecorder = false,
    required this.proposedReelLabel,
    required this.firstClipNumber,
    required this.onConfirmed,
    required this.onClosed,
  });

  /// Create the state holding the label of the reel.
  @override
  State<OcptOnSetNewReelSheet> createState() => _OcptOnSetNewReelSheetState();
}

/// The state of [OcptOnSetNewReelSheet]: the label of the reel being corrected.
class _OcptOnSetNewReelSheetState extends State<OcptOnSetNewReelSheet> {
  /// The label of the reel to open.
  late String _label = widget.proposedReelLabel;

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);
    final squareStyle = ocptOnSetLargeButtonStyle(metrics, typography).copyWith(
      maximumSize: WidgetStatePropertyAll(Size.square(metrics.large)),
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
    );

    return Column(
      children: [
        OcptOnSetSheetHeader(
          title: widget.isRecorder
              ? tr.onSetNewFolderTitle(widget.cameraLabel)
              : tr.onSetNewReelTitle(tr.onSetCameraName(widget.cameraLabel)),
          onClosed: widget.onClosed,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            children: [
              Text(
                widget.isRecorder
                    ? tr.onSetNewFolderQuestion(widget.cameraLabel)
                    : tr.onSetNewReelQuestion(widget.cameraLabel),
                style: theme.textTheme.titleMedium,
              ),
              SizedBox(height: metrics.gap),
              SizedBox(
                height: metrics.large,
                child: Row(
                  spacing: metrics.gap,
                  children: [
                    if (!widget.isRecorder)
                      Tooltip(
                        message: tr.onSetNewReelLessTooltip,
                        child: OutlinedButton(
                          style: squareStyle,
                          onPressed: () =>
                              setState(() => _label = ocptShiftTrailingNumber(_label, -1)),
                          child: const Icon(Icons.remove),
                        ),
                      ),
                    Expanded(
                      child: Center(
                        child: Text(
                          _label,
                          style: theme.textTheme.headlineSmall?.merge(typography.takeTitle),
                        ),
                      ),
                    ),
                    if (!widget.isRecorder)
                      Tooltip(
                        message: tr.onSetNewReelMoreTooltip,
                        child: OutlinedButton(
                          style: squareStyle,
                          onPressed: () =>
                              setState(() => _label = ocptShiftTrailingNumber(_label, 1)),
                          child: const Icon(Icons.add),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(height: metrics.gap),
              Text(
                widget.isRecorder
                    ? tr.onSetNewFolderNote
                    : tr.onSetNewReelFirstClip(widget.firstClipNumber),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: ocptOnSetLargeButtonStyle(metrics, typography),
              onPressed: () => widget.onConfirmed(_label),
              child: Text(widget.isRecorder ? tr.onSetDeviceMenuNewFolder : tr.onSetNewReelAction),
            ),
          ),
        ),
      ],
    );
  }
}
