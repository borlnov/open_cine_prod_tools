// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_breakdown_palette.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_breakdown_search_candidate.dart';

/// One clickable match row of the breakdown tag popover: its own swatch, its name and — while
/// already tagged somewhere — the number of scenes it is tagged in.
class OcptBreakdownMatchRow extends StatelessWidget {
  /// The candidate the row shows.
  final OcptBreakdownSearchCandidate candidate;

  /// Called when the row is clicked.
  final VoidCallback onTap;

  /// Class constructor
  const OcptBreakdownMatchRow({super.key, required this.candidate, required this.onTap});

  /// Build the match row as an [InkWell].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InkWell(
      onTap: onTap,
      mouseCursor: ocpt_theme.ocptClickableCursor,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: Color(
                  ocptBreakdownColorOf(kind: candidate.kind, category: candidate.category),
                ),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                candidate.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ),
            if (candidate.taggedSceneCount > 0) ...[
              const SizedBox(width: 8),
              Text(
                Tr.of(context).breakdownInspectorSceneCountLabel(candidate.taggedSceneCount),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
