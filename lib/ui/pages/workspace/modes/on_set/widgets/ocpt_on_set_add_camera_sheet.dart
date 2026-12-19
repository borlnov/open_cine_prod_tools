// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_list_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';

/// The short sheet adding a camera to a take: the cameras the project already knows and the take
/// lacks, as single-choice rows, then a new camera with a name field.
class OcptOnSetAddCameraSheet extends StatefulWidget {
  /// The devices the project knows that the take has no line for.
  final List<OcptRecordingDevice> absentCameras;

  /// Whether the sheet adds a sound recorder rather than a camera: the words and the names change.
  final bool isRecorder;

  /// The name proposed for a new device: the next free letter for a camera, `Son 2` for a recorder.
  final String suggestedLabel;

  /// Called with the id of the known camera chosen.
  final ValueChanged<String> onExistingChosen;

  /// Called with the name of the new camera.
  final ValueChanged<String> onNewCreated;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetAddCameraSheet({
    super.key,
    required this.absentCameras,
    this.isRecorder = false,
    required this.suggestedLabel,
    required this.onExistingChosen,
    required this.onNewCreated,
    required this.onClosed,
  });

  /// Create the state holding the choice and the name typed.
  @override
  State<OcptOnSetAddCameraSheet> createState() => _OcptOnSetAddCameraSheetState();
}

/// The state of [OcptOnSetAddCameraSheet]: the row chosen and the field of the new name.
class _OcptOnSetAddCameraSheetState extends State<OcptOnSetAddCameraSheet> {
  /// The controller of the name field, which starts on the name proposed.
  late final TextEditingController _controller = TextEditingController(text: widget.suggestedLabel);

  /// The id of the known camera chosen, or null while the new camera is.
  late String? _chosenId = widget.absentCameras.isEmpty ? null : widget.absentCameras.first.id;

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final isNew = _chosenId == null;

    return Column(
      children: [
        OcptOnSetSheetHeader(
          title: widget.isRecorder ? tr.onSetAddRecorderTitle : tr.onSetAddCameraTitle,
          onClosed: widget.onClosed,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            children: [
              for (final camera in widget.absentCameras)
                _OcptOnSetChoiceRow(
                  label: widget.isRecorder ? camera.label : tr.onSetCameraName(camera.label),
                  isChosen: _chosenId == camera.id,
                  onPressed: () => setState(() => _chosenId = camera.id),
                ),
              _OcptOnSetChoiceRow(
                label: widget.isRecorder ? tr.onSetAddRecorderNew : tr.onSetAddCameraNew,
                isChosen: isNew,
                onPressed: () => setState(() => _chosenId = null),
              ),
              if (isNew)
                Padding(
                  padding: EdgeInsets.only(top: metrics.gap),
                  child: TextField(
                    controller: _controller,
                    decoration: InputDecoration(
                      labelText: widget.isRecorder
                          ? tr.onSetRecorderNameLabel
                          : tr.onSetCameraNameLabel,
                    ),
                    onChanged: (_) => setState(() {}),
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
              style: ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context)),
              onPressed: isNew && _controller.text.trim().isEmpty ? null : _submit,
              child: Text(tr.onSetAddCameraAction),
            ),
          ),
        ),
      ],
    );
  }

  /// Hand the choice over.
  void _submit() {
    final id = _chosenId;
    if (id == null) {
      widget.onNewCreated(_controller.text.trim());
    } else {
      widget.onExistingChosen(id);
    }
  }

  /// Release the controller.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

/// A single-choice row of [OcptOnSetAddCameraSheet], [OcptOnSetMetrics.medium] high.
class _OcptOnSetChoiceRow extends StatelessWidget {
  /// The text of the row.
  final String label;

  /// Whether the row is the one chosen.
  final bool isChosen;

  /// Called when the row is pressed.
  final VoidCallback onPressed;

  /// Class constructor
  const _OcptOnSetChoiceRow({required this.label, required this.isChosen, required this.onPressed});

  /// Build the row as a [ListTile] with a radio mark.
  @override
  Widget build(BuildContext context) => OcptOnSetListRow(
    sideMargin: 0,
    leading: Icon(isChosen ? Icons.radio_button_checked : Icons.radio_button_unchecked),
    title: Text(label),
    onTap: onPressed,
  );
}
