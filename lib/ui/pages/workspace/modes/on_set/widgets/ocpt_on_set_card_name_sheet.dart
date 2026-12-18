// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';

/// The short sheet naming a card, to declare it or to rename it: a name field, a line under it
/// when another card has that name, and the button that applies it.
class OcptOnSetCardNameSheet extends StatefulWidget {
  /// The title of the sheet.
  final String title;

  /// The name the field starts on.
  final String initialLabel;

  /// The words of the button applying the name.
  final String actionLabel;

  /// Tells whether another card already has the name typed.
  final bool Function(String label) isTaken;

  /// Called with the name typed, trimmed.
  final ValueChanged<String> onSubmitted;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetCardNameSheet({
    super.key,
    required this.title,
    required this.initialLabel,
    required this.actionLabel,
    required this.isTaken,
    required this.onSubmitted,
    required this.onClosed,
  });

  /// Create the state owning the name field.
  @override
  State<OcptOnSetCardNameSheet> createState() => _OcptOnSetCardNameSheetState();
}

/// The state of [OcptOnSetCardNameSheet]: the name field.
class _OcptOnSetCardNameSheetState extends State<OcptOnSetCardNameSheet> {
  /// The controller of the name field, which starts on the name proposed.
  late final TextEditingController _controller = TextEditingController(text: widget.initialLabel);

  /// Tell whether the name typed can be applied: not empty, and no other card has it.
  bool get _isValid {
    final label = _controller.text.trim();

    return label.isNotEmpty && !widget.isTaken(label);
  }

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final isTaken = _controller.text.trim().isNotEmpty && widget.isTaken(_controller.text.trim());

    return Column(
      children: [
        OcptOnSetSheetHeader(title: widget.title, onClosed: widget.onClosed),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: TextField(
            controller: _controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: tr.onSetCardsNameLabel,
              errorText: isTaken ? tr.onSetCardsNameTaken : null,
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
              onPressed: _isValid ? _submit : null,
              child: Text(widget.actionLabel),
            ),
          ),
        ),
      ],
    );
  }

  /// Hand the name over when it can be applied.
  void _submit() {
    if (_isValid) {
      widget.onSubmitted(_controller.text.trim());
    }
  }

  /// Release the controller.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
