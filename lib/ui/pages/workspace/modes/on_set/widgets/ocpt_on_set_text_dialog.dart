// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_control.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_popup_dialog.dart';

/// A dialog asking for one short text, as a file number or a lens: a field and a save button.
///
/// Values that were already typed elsewhere may be proposed as chips over the field: touching one
/// answers it at once. It answers the text typed, which may be empty, or null when it was
/// dismissed.
class OcptOnSetTextDialog extends StatefulWidget {
  /// The title of the dialog.
  final String title;

  /// The label of the field.
  final String label;

  /// The text the field starts on.
  final String initialText;

  /// The values proposed as chips over the field, or none.
  final List<String> suggestions;

  /// Class constructor
  const OcptOnSetTextDialog({
    super.key,
    required this.title,
    required this.label,
    required this.initialText,
    this.suggestions = const [],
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
    List<String> suggestions = const [],
  }) => ocptShowPopupDialog<String>(
    context,
    builder: (context) => OcptOnSetTextDialog(
      title: title,
      label: label,
      initialText: initialText,
      suggestions: suggestions,
    ),
  );
}

/// The state of [OcptOnSetTextDialog]: the field.
class _OcptOnSetTextDialogState extends State<OcptOnSetTextDialog> {
  /// The controller of the field, which starts on the text given.
  late final TextEditingController _controller = TextEditingController(text: widget.initialText);

  /// Build the dialog, an [OcptPopupDialog] when it proposes values.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);

    final title = Text(widget.title);
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: metrics.gap,
      children: [
        if (widget.suggestions.isNotEmpty)
          Wrap(
            spacing: metrics.gap,
            runSpacing: metrics.gap,
            children: [
              for (final suggestion in widget.suggestions)
                OcptOnSetControl(
                  height: metrics.small,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  onPressed: () => globalGetIt().get<OcptRouterManager>().pop(suggestion),
                  child: Text(suggestion, style: typography.smallLabel),
                ),
            ],
          ),
        TextField(
          controller: _controller,
          autofocus: true,
          decoration: InputDecoration(labelText: widget.label),
          onSubmitted: (_) => _submit(),
        ),
      ],
    );

    final actions = [
      TextButton(
        onPressed: () => globalGetIt().get<OcptRouterManager>().pop(),
        child: Text(tr.onSetCancelAction),
      ),
      FilledButton(onPressed: _submit, child: Text(tr.onSetSaveAction)),
    ];

    // Proposed values make this a list to pick from: a sheet on a phone. The content scrolls in
    // both forms, so that the chips and the field stay reachable under a keyboard.
    return widget.suggestions.isEmpty
        ? AlertDialog(scrollable: true, title: title, content: content, actions: actions)
        : OcptPopupDialog(isScrollable: true, title: title, content: content, actions: actions);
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
