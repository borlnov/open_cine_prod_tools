// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_relative_time.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The dialog composing the result of a conflict by hand: both versions side by side, each with a
/// button copying it into the result, and the result itself, which starts as the version in the
/// text.
///
/// When somebody else resolves the conflict while the dialog is open, it says so, and saving is
/// then an ordinary later edit: the decision it writes replaces theirs, knowing it. The dialog
/// closes through `OcptRouterManager`, answering the text the person wrote, or null when they
/// cancelled.
class OcptConflictEditDialog extends StatefulWidget {
  /// The card being resolved.
  final OcptConflictGroup group;

  /// Resolves how a device is shown: "You", its name, or its presence label.
  final String Function(String deviceId) deviceLabel;

  /// Class constructor
  const OcptConflictEditDialog({super.key, required this.group, required this.deviceLabel});

  /// Create the [_OcptConflictEditDialogState] holding the result being written.
  @override
  State<OcptConflictEditDialog> createState() => _OcptConflictEditDialogState();

  /// Show the dialog for [group] and answer the result the person saved, or null when they
  /// cancelled.
  static Future<String?> show(
    BuildContext context, {
    required OcptConflictGroup group,
    required String Function(String deviceId) deviceLabel,
  }) {
    // The dialog's route sits above the workspace's providers: it is handed the conflicts bloc, to
    // learn that somebody else resolved the conflict meanwhile.
    final bloc = ocptMaybeConflictsBloc(context);
    final dialog = OcptConflictEditDialog(group: group, deviceLabel: deviceLabel);

    return showDialog<String>(
      context: context,
      builder: (context) =>
          bloc == null ? dialog : BlocProvider<OcptConflictsBloc>.value(value: bloc, child: dialog),
    );
  }
}

/// The state of [OcptConflictEditDialog].
class _OcptConflictEditDialogState extends State<OcptConflictEditDialog> {
  /// The controller of the result field.
  late final TextEditingController _resultController;

  /// Start the result as the version that is in the text.
  @override
  void initState() {
    super.initState();
    _resultController = TextEditingController(text: widget.group.winnerText);
  }

  /// Build the edit dialog as an [AlertDialog].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final group = widget.group;
    final when = formatRelativeTime(context, group.detectedAt);

    return AlertDialog(
      title: Text(tr.conflictEditTitle),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr.conflictEditSubtitle, style: theme.textTheme.labelSmall),
              const SizedBox(height: 8),
              OcptConflictsBuilder(
                builder: (context, state) {
                  final current = state.groups.where((card) => card.id == group.id).firstOrNull;
                  final decision = current == null || current.isOpen ? null : current.record;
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
              _OcptConflictEditVersion(
                label: tr.conflictKeptLabel,
                who: widget.deviceLabel(group.winnerDeviceId),
                when: when,
                text: group.winnerText,
                isKept: true,
                onCopyRequested: () => setState(() => _resultController.text = group.winnerText),
              ),
              const SizedBox(height: 8),
              _OcptConflictEditVersion(
                label: tr.conflictLostLabel,
                who: widget.deviceLabel(group.loserDeviceId),
                when: when,
                text: group.loserText,
                isKept: false,
                onCopyRequested: () => setState(() => _resultController.text = group.loserText),
              ),
              const SizedBox(height: 12),
              Text(tr.conflictEditResultLabel, style: theme.textTheme.labelSmall),
              const SizedBox(height: 4),
              TextField(
                controller: _resultController,
                minLines: 3,
                maxLines: 10,
                style: const TextStyle(fontFamily: ocpt_theme.ocptMonospaceFontFamily),
              ),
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

/// One version of the conflict in the edit dialog, with the button copying it into the result.
class _OcptConflictEditVersion extends StatelessWidget {
  /// What the version is called.
  final String label;

  /// Who wrote it.
  final String who;

  /// How long ago, already formatted.
  final String when;

  /// The text of the version.
  final String text;

  /// Whether this is the version that stays in the text.
  final bool isKept;

  /// Called to copy the version into the result.
  final VoidCallback onCopyRequested;

  /// Class constructor
  const _OcptConflictEditVersion({
    required this.label,
    required this.who,
    required this.when,
    required this.text,
    required this.isKept,
    required this.onCopyRequested,
  });

  /// Build the version as a [Column].
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OcptConflictVersion(label: label, who: who, when: when, text: text, isKept: isKept),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          onPressed: onCopyRequested,
          child: Text(Tr.of(context).conflictEditCopyToResult),
        ),
      ),
    ],
  );
}
