// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';

/// The dialog asking for the name this person goes by when they share a project, shown at the
/// first share or join and again at the next while no name is stored: the others see it beside
/// the changes, so they know who did what when two people touch the same place.
///
/// `Later` is always allowed. The dialog closes through `OcptRouterManager`, answering the name
/// entered, or null for `Later`.
class OcptNamePromptDialog extends StatefulWidget {
  /// Class constructor
  const OcptNamePromptDialog({super.key});

  /// Create the [_OcptNamePromptDialogState] holding the name being typed.
  @override
  State<OcptNamePromptDialog> createState() => _OcptNamePromptDialogState();

  /// Show the dialog and answer the name the person entered, or null when they chose `Later`.
  static Future<String?> show(BuildContext context) =>
      showDialog<String>(context: context, builder: (context) => const OcptNamePromptDialog());
}

/// The state of [OcptNamePromptDialog].
class _OcptNamePromptDialogState extends State<OcptNamePromptDialog> {
  /// The controller of the name field.
  final _controller = TextEditingController();

  /// Build the name prompt as an [AlertDialog].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);

    return AlertDialog(
      title: Text(tr.namePromptTitle),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr.namePromptHeading, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Text(tr.namePromptBody, style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              autofocus: true,
              decoration: InputDecoration(
                labelText: tr.namePromptFieldLabel,
                helperText: tr.namePromptFieldHint,
                helperMaxLines: 2,
              ),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => globalGetIt().get<OcptRouterManager>().pop(),
          child: Text(tr.namePromptLater),
        ),
        FilledButton(onPressed: _submit, child: Text(tr.namePromptContinue)),
      ],
    );
  }

  /// Close the dialog with the name entered, or as `Later` when it is blank.
  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      globalGetIt().get<OcptRouterManager>().pop();
    } else {
      globalGetIt().get<OcptRouterManager>().pop<String>(name);
    }
  }

  /// Dispose the name controller.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
