// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_edit_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_relative_time.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The width of the dialog: both versions fit side by side.
const _ocptConflictFieldEditWidth = 860.0;

/// The width of the content from which the two versions sit side by side.
const _ocptConflictFieldEditSideBySide = 640.0;

/// The dialog composing the value of a long text by hand: the version in place and the one set
/// aside side by side, each with a button copying it into the result, and the result itself, a
/// text of several lines which starts as the version in place.
///
/// When somebody else decides the card while the dialog is open, it says so, and saving is then
/// an ordinary later edit. The dialog closes through `OcptRouterManager`, answering the text the
/// person wrote, or null when they cancelled.
class OcptConflictFieldEditDialog extends StatefulWidget {
  /// The card being resolved.
  final OcptFieldConflictCard card;

  /// Resolves how a device is shown: "You", its name, or its presence label.
  final String Function(String deviceId) deviceLabel;

  /// Resolves how a raw value of the field is read.
  final String Function(Object? value) valueText;

  /// Where the conflict is, shown under the title, or null.
  final String? placeLabel;

  /// Class constructor
  const OcptConflictFieldEditDialog({
    super.key,
    required this.card,
    required this.deviceLabel,
    required this.valueText,
    this.placeLabel,
  });

  /// Create the [_OcptConflictFieldEditDialogState] holding the result being written.
  @override
  State<OcptConflictFieldEditDialog> createState() => _OcptConflictFieldEditDialogState();

  /// Show the dialog for [card] and answer the result the person saved, or null when they
  /// cancelled.
  static Future<String?> show(
    BuildContext context, {
    required OcptFieldConflictCard card,
    required String Function(String deviceId) deviceLabel,
    required String Function(Object? value) valueText,
    String? placeLabel,
  }) {
    // The dialog's route sits above the workspace's providers: it is handed the conflicts bloc, to
    // learn that somebody else decided the card meanwhile.
    final bloc = ocptMaybeConflictsBloc(context);
    final dialog = OcptConflictFieldEditDialog(
      card: card,
      deviceLabel: deviceLabel,
      valueText: valueText,
      placeLabel: placeLabel,
    );

    return showDialog<String>(
      context: context,
      builder: (context) =>
          bloc == null ? dialog : BlocProvider<OcptConflictsBloc>.value(value: bloc, child: dialog),
    );
  }
}

/// The state of [OcptConflictFieldEditDialog].
class _OcptConflictFieldEditDialogState extends State<OcptConflictFieldEditDialog> {
  /// The controller of the result field.
  late final TextEditingController _resultController;

  /// Get the text a value is edited as: what it holds, never the placeholder shown for an empty
  /// one.
  String _rawText(Object? value) => value == null ? '' : '$value';

  /// Start the result as the value in place.
  @override
  void initState() {
    super.initState();
    _resultController = TextEditingController(text: _rawText(widget.card.currentValue));
  }

  /// Build the edit dialog as an [AlertDialog].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final card = widget.card;
    final kept = card.kept;
    final keptText = widget.valueText(kept.value);
    final other = card.others.firstOrNull;
    final otherText = other == null ? null : widget.valueText(other.value);
    final keptBox = OcptConflictEditVersion(
      label: tr.conflictKeptLabel,
      who: widget.deviceLabel(kept.deviceId),
      when: formatRelativeTime(context, kept.at),
      text: keptText,
      onCopyRequested: () => setState(() => _resultController.text = _rawText(kept.value)),
    );
    final otherBox = other == null
        ? null
        : OcptConflictEditVersion(
            label: tr.conflictLostLabel,
            who: widget.deviceLabel(other.deviceId),
            when: formatRelativeTime(context, other.at),
            text: otherText!,
            onCopyRequested: () => setState(() => _resultController.text = _rawText(other.value)),
          );

    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr.conflictEditTitle),
          if (widget.placeLabel != null)
            Text(
              widget.placeLabel!,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
      content: SizedBox(
        width: _ocptConflictFieldEditWidth,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OcptConflictsBuilder(
                builder: (context, state) {
                  final live = state.fieldCards.where((c) => c.id == card.id).firstOrNull;
                  final decision = live == null || live.isOpen ? null : live.lastDecision;
                  if (decision == null) {
                    return const SizedBox.shrink();
                  }

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      tr.conflictEditResolvedByPeer(widget.deviceLabel(decision.deviceId)),
                      style: theme.textTheme.bodySmall?.copyWith(color: ocptWarningColor(context)),
                    ),
                  );
                },
              ),
              LayoutBuilder(
                builder: (context, constraints) =>
                    otherBox != null && constraints.maxWidth >= _ocptConflictFieldEditSideBySide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: keptBox),
                          const SizedBox(width: 12),
                          Expanded(child: otherBox),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          keptBox,
                          if (otherBox != null) ...[const SizedBox(height: 8), otherBox],
                        ],
                      ),
              ),
              const SizedBox(height: 12),
              Text(tr.conflictEditResultLabel, style: theme.textTheme.labelSmall),
              const SizedBox(height: 4),
              TextField(controller: _resultController, minLines: 3, maxLines: 10),
              const SizedBox(height: 4),
              Text(
                tr.conflictEditResultHint,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => globalGetIt().get<OcptRouterManager>().pop(),
          child: Text(tr.conflictEditCancel),
        ),
        FilledButton(
          onPressed: () =>
              globalGetIt().get<OcptRouterManager>().pop<String>(_resultController.text),
          child: Text(tr.conflictEditSave),
        ),
      ],
    );
  }

  /// Dispose the result controller.
  @override
  void dispose() {
    _resultController.dispose();
    super.dispose();
  }
}
