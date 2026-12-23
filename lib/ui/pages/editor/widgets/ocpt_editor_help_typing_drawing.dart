// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:fountain_kit/fountain_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_help_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_key_cap.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_fountain_line_type_labels.dart';

/// The drawing of the first page of the help of the screenplay mode: three lines of a screenplay,
/// each one the line Enter leaves after the previous one, then the line types Tab goes to and
/// comes back from.
class OcptEditorHelpTypingDrawing extends StatelessWidget {
  /// Class constructor
  const OcptEditorHelpTypingDrawing({super.key});

  /// Build the sheet over the two moves of Tab.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final enter = OcptModeHelpKeyCap(label: tr.editorHelpKeyEnter);

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          OcptEditorHelpSheet(
            lines: [
              OcptEditorHelpLine(
                typeLabel: ocptFountainLineTypeLabel(tr, FountainLineType.character),
                text: tr.editorHelpSampleCharacter,
                indent: 70,
                trailing: enter,
              ),
              OcptEditorHelpLine(
                typeLabel: ocptFountainLineTypeLabel(tr, FountainLineType.dialogue),
                text: tr.editorHelpSampleDialogue,
                indent: 28,
                trailing: enter,
              ),
              OcptEditorHelpLine(
                typeLabel: ocptFountainLineTypeLabel(tr, FountainLineType.action),
                text: tr.editorHelpSampleAction,
              ),
            ],
          ),
          _TypeMove(
            keyLabel: tr.editorHelpKeyTab,
            from: ocptFountainLineTypeLabel(tr, FountainLineType.action),
            to: ocptFountainLineTypeLabel(tr, FountainLineType.character),
          ),
          _TypeMove(
            keyLabel: tr.editorHelpKeyShiftTab,
            from: ocptFountainLineTypeLabel(tr, FountainLineType.character),
            to: ocptFountainLineTypeLabel(tr, FountainLineType.action),
          ),
        ],
      ),
    );
  }
}

/// A key and the change of line type it makes: the key, the type a line has, an arrow and the type
/// it takes.
class _TypeMove extends StatelessWidget {
  /// The name of the key.
  final String keyLabel;

  /// The type of the line before.
  final String from;

  /// The type of the line after.
  final String to;

  /// Class constructor
  const _TypeMove({required this.keyLabel, required this.from, required this.to});

  /// Build the move as a [Wrap], which lets a long word fall to the next line at a large text size.
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        OcptModeHelpKeyCap(label: keyLabel),
        _TypeChip(label: from),
        Icon(Icons.arrow_forward, size: 16, color: scheme.onSurfaceVariant),
        _TypeChip(label: to),
      ],
    );
  }
}

/// The name of a line type in a small rounded box.
class _TypeChip extends StatelessWidget {
  /// The name of the type.
  final String label;

  /// Class constructor
  const _TypeChip({required this.label});

  /// Build the chip as a bordered box.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outline),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(label, maxLines: 1, style: theme.textTheme.labelMedium),
      ),
    );
  }
}
