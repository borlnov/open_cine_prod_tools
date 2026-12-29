// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_mode_help_pages.dart';

/// The right dock's `Help` tab: the button opening the help pages of the mode, then what they say
/// of the view shown, and when a task counts as late.
///
/// It writes nothing, so it is offered under a read-only preview too.
class OcptProductionHelp extends StatelessWidget {
  /// The central view the help follows.
  final OcptProductionView view;

  /// Called when the reader asks for the help pages of the whole mode.
  final VoidCallback onModeHelpRequested;

  /// Class constructor
  const OcptProductionHelp({super.key, required this.view, required this.onModeHelpRequested});

  /// Build the help as a [SingleChildScrollView].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final (title, body) = switch (view) {
      OcptProductionView.timeline => (
        tr.productionHelpTimelineTitle,
        ocptProductionTimelineHelpBody(context),
      ),
      OcptProductionView.board => (
        tr.productionHelpBoardTitle,
        ocptProductionBoardHelpBody(context),
      ),
    };
    final paragraphs = [
      body,
      tr.productionHelpLateBody(tr.productionTimelineAfterMilestonePill),
      ocptProductionExportHelpBody(context),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OutlinedButton.icon(
            key: const Key("ocptProductionHelpModeHelpButton"),
            onPressed: onModeHelpRequested,
            icon: const Icon(Icons.help_outline, size: 16),
            label: Text(tr.modeHelpMenuEntry),
          ),
          const SizedBox(height: 16),
          Text(title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 12),
          for (final paragraph in paragraphs) ...[
            Text(paragraph, style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}
