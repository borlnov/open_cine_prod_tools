// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';

/// A dialog asking for one short text, as a file number or a lens: a field and a save button.
///
/// It answers the text typed, which may be empty, or null when it was dismissed.
class OcptOnSetTextDialog extends StatefulWidget {
  /// The title of the dialog.
  final String title;

  /// The label of the field.
  final String label;

  /// The text the field starts on.
  final String initialText;

  /// Class constructor
  const OcptOnSetTextDialog({
    super.key,
    required this.title,
    required this.label,
    required this.initialText,
  });

  /// Create the state owning the field.
  @override
  State<OcptOnSetTextDialog> createState() => _OcptOnSetTextDialogState();

  /// Open the dialog and answer the text typed, or null when it was dismissed.
  static Future<String?> show(
    BuildContext context, {
    required String title,
    required String label,
    required String initialText,
  }) => showDialog<String>(
    context: context,
    builder: (context) => OcptOnSetTextDialog(title: title, label: label, initialText: initialText),
  );
}

/// The state of [OcptOnSetTextDialog]: the field.
class _OcptOnSetTextDialogState extends State<OcptOnSetTextDialog> {
  /// The controller of the field, which starts on the text given.
  late final TextEditingController _controller = TextEditingController(text: widget.initialText);

  /// Build the dialog as an [AlertDialog].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(labelText: widget.label),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => globalGetIt().get<OcptRouterManager>().pop(),
          child: Text(tr.onSetCancelAction),
        ),
        FilledButton(onPressed: _submit, child: Text(tr.onSetSaveAction)),
      ],
    );
  }

  /// Answer the text typed.
  void _submit() => globalGetIt().get<OcptRouterManager>().pop(_controller.text.trim());

  /// Release the controller.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
