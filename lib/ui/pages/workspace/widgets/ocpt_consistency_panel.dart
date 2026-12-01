// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_consistency_builder.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_consistency_texts.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_consistency_wired_card.dart';

/// The `Alerts` tab of a mode's right dock: the consistency alerts of the mode, each as a card, or
/// a sentence saying there is nothing to check.
///
/// An alert is not a conflict: the tab carries a neutral count, nothing here is ever added to the
/// conflicts, and nothing about it reaches the mode switcher or the notices. The list is lazy: a
/// card is built only when it scrolls into view, and the state is read again by the bloc only when
/// a row the rules read moved, never while somebody types.
class OcptConsistencyPanel extends StatelessWidget {
  /// The mode whose dock hosts this panel.
  final OcptWorkspaceMode mode;

  /// Called with an object of [mode] to select it, or null when the mode has no such way yet: the
  /// panel then asks the workspace to switch to the mode, which opens on its own default.
  final ValueChanged<OcptConflictGoToRequest>? onGoToObjectRequested;

  /// Class constructor
  const OcptConsistencyPanel({super.key, required this.mode, this.onGoToObjectRequested});

  /// Build the alerts tab as a lazy list.
  @override
  Widget build(BuildContext context) => OcptConsistencyBuilder(
    builder: (context, state) {
      final tr = Tr.of(context);
      final theme = Theme.of(context);
      final alerts = state.alertsOf(mode);
      if (alerts.isEmpty) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              tr.consistencyEmpty,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        );
      }

      final texts = OcptConsistencyTexts(
        tr: tr,
        state: state,
        localeName: Localizations.localeOf(context).toString(),
      );

      return ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: alerts.length + 1,
        itemBuilder: (context, index) => index == 0
            ? Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  tr.consistencySummary(alerts.length),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            : Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OcptConsistencyWiredCard(
                  alert: alerts[index - 1],
                  state: state,
                  texts: texts,
                  mode: mode,
                  onGoToObjectRequested: onGoToObjectRequested,
                ),
              ),
      );
    },
  );
}

/// The `Consistency` section the schedule's `Alerts` tab shows below its own alerts: the same
/// cards as the other modes' tab, under a heading, with nothing of the schedule's own counts or day
/// badges changed. It draws nothing while the project is not shared.
class OcptConsistencySection extends StatelessWidget {
  /// The mode whose dock hosts this section.
  final OcptWorkspaceMode mode;

  /// Class constructor
  const OcptConsistencySection({super.key, required this.mode});

  /// Build the section as a [Column].
  @override
  Widget build(BuildContext context) => OcptConsistencyBuilder(
    builder: (context, state) {
      if (!state.hasTabIn(mode)) {
        return const SizedBox.shrink();
      }

      final tr = Tr.of(context);
      final theme = Theme.of(context);
      final alerts = state.alertsOf(mode);
      final texts = OcptConsistencyTexts(
        tr: tr,
        state: state,
        localeName: Localizations.localeOf(context).toString(),
      );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            alerts.isEmpty
                ? tr.consistencySectionTitle
                : '${tr.consistencySectionTitle} · ${tr.consistencySummary(alerts.length)}',
            style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          if (alerts.isEmpty)
            Text(
              tr.consistencyEmpty,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          for (final alert in alerts)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OcptConsistencyWiredCard(alert: alert, state: state, texts: texts, mode: mode),
            ),
        ],
      );
    },
  );
}
