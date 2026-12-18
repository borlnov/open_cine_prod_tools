// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';

/// The short sheet renaming a camera: a name field and the button that applies it to the whole
/// project.
class OcptOnSetRenameCameraSheet extends StatefulWidget {
  /// The current short name of the device.
  final String label;

  /// Whether the device is a sound recorder rather than a camera: the words change.
  final bool isRecorder;

  /// Called with the new name.
  final ValueChanged<String> onRenamed;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetRenameCameraSheet({
    super.key,
    required this.label,
    this.isRecorder = false,
    required this.onRenamed,
    required this.onClosed,
  });

  /// Create the state owning the name field.
  @override
  State<OcptOnSetRenameCameraSheet> createState() => _OcptOnSetRenameCameraSheetState();
}

/// The state of [OcptOnSetRenameCameraSheet]: the name field.
class _OcptOnSetRenameCameraSheetState extends State<OcptOnSetRenameCameraSheet> {
  /// The controller of the name field, which starts on the current name.
  late final TextEditingController _controller = TextEditingController(text: widget.label);

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);

    return Column(
      children: [
        OcptOnSetSheetHeader(
          title: widget.isRecorder
              ? tr.onSetRenameRecorderTitle(widget.label)
              : tr.onSetRenameCameraTitle(widget.label),
          onClosed: widget.onClosed,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: TextField(
            controller: _controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: widget.isRecorder ? tr.onSetRecorderNameLabel : tr.onSetCameraNameLabel,
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
          ),
        ),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context)),
              onPressed: _controller.text.trim().isEmpty ? null : _submit,
              child: Text(tr.onSetRenameCameraAction),
            ),
          ),
        ),
      ],
    );
  }

  /// Hand the name over.
  void _submit() {
    final label = _controller.text.trim();
    if (label.isNotEmpty) {
      widget.onRenamed(label);
    }
  }

  /// Release the controller.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
