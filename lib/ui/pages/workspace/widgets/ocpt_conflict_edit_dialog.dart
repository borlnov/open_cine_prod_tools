// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_font_families.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_relative_time.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The width of the dialog: both versions fit side by side.
const _ocptConflictEditWidth = 860.0;

/// The width of the content from which the two versions sit side by side.
const _ocptConflictEditSideBySide = 640.0;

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

  /// Where the conflict is (`Screenplay › Scene 4 › Passage`), shown under the title, or null.
  final String? locationLabel;

  /// Class constructor
  const OcptConflictEditDialog({
    super.key,
    required this.group,
    required this.deviceLabel,
    this.locationLabel,
  });

  /// Create the [_OcptConflictEditDialogState] holding the result being written.
  @override
  State<OcptConflictEditDialog> createState() => _OcptConflictEditDialogState();

  /// Show the dialog for [group] and answer the result the person saved, or null when they
  /// cancelled.
  static Future<String?> show(
    BuildContext context, {
    required OcptConflictGroup group,
    required String Function(String deviceId) deviceLabel,
    String? locationLabel,
  }) {
    // The dialog's route sits above the workspace's providers: it is handed the conflicts bloc, to
    // learn that somebody else resolved the conflict meanwhile.
    final bloc = ocptMaybeConflictsBloc(context);
    final dialog = OcptConflictEditDialog(
      group: group,
      deviceLabel: deviceLabel,
      locationLabel: locationLabel,
    );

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

  /// Start the result as what is in the text: the version that stayed, or when none is found any
  /// more, the passage standing where it was, or else the first version.
  @override
  void initState() {
    super.initState();
    _resultController = TextEditingController(
      text: widget.group.gapText ?? widget.group.currentText,
    );
  }

  /// Build the edit dialog as an [AlertDialog].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final group = widget.group;
    final when = formatRelativeTime(context, group.detectedAt);

    final current = widget.group.currentText;
    final other = widget.group.otherText;
    final keptBox = OcptConflictEditVersion(
      label: tr.conflictKeptLabel,
      who: widget.deviceLabel(group.winnerDeviceId),
      when: when,
      text: current,
      onCopyRequested: () => setState(() => _resultController.text = current),
    );
    final lostBox = OcptConflictEditVersion(
      label: tr.conflictLostLabel,
      who: widget.deviceLabel(group.loserDeviceId),
      when: when,
      text: other,
      onCopyRequested: () => setState(() => _resultController.text = other),
    );

    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr.conflictEditTitle),
          if (widget.locationLabel != null)
            Text(
              widget.locationLabel!,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
      content: SizedBox(
        width: _ocptConflictEditWidth,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OcptConflictsBuilder(
                builder: (context, state) {
                  final live = state.groups.where((card) => card.id == group.id).firstOrNull;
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
                    constraints.maxWidth >= _ocptConflictEditSideBySide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: keptBox),
                          const SizedBox(width: 12),
                          Expanded(child: lostBox),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [keptBox, const SizedBox(height: 8), lostBox],
                      ),
              ),
              const SizedBox(height: 12),
              Text(tr.conflictEditResultLabel, style: theme.textTheme.labelSmall),
              const SizedBox(height: 4),
              TextField(
                controller: _resultController,
                minLines: 3,
                maxLines: 10,
                style: const TextStyle(fontFamily: ocptMonospaceFontFamily),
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

/// One version of the conflict in the edit dialog: a header row (who, when) with the button
/// copying the version into the result, and the version itself in a neutral box.
class OcptConflictEditVersion extends StatelessWidget {
  /// What the version is called.
  final String label;

  /// Who wrote it.
  final String who;

  /// How long ago, already formatted.
  final String when;

  /// The text of the version.
  final String text;

  /// Called to copy the version into the result.
  final VoidCallback onCopyRequested;

  /// Class constructor
  const OcptConflictEditVersion({
    super.key,
    required this.label,
    required this.who,
    required this.when,
    required this.text,
    required this.onCopyRequested,
  });

  /// Build the version as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Wrapped: in a narrow dialog the button goes under the authorship.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              tr.conflictVersionAuthorship(label, who, when),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            TextButton(onPressed: onCopyRequested, child: Text(tr.conflictEditCopyToResult)),
          ],
        ),
        OcptConflictVersionText(text: text),
      ],
    );
  }
}
