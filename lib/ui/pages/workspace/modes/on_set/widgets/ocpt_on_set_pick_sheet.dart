// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';

/// One entry of [OcptOnSetPickSheet]: a line to tap, or a group header.
typedef OcptOnSetPickEntry = ({String label, String? subtitle, bool isHeader, VoidCallback? onTap});

/// A short sheet listing choices as lines of one control height, where one tap picks and closes:
/// the four things a sound is attached to, the shots, the locations and the sets.
class OcptOnSetPickSheet extends StatelessWidget {
  /// The title of the sheet.
  final String title;

  /// The text shown when [entries] is empty.
  final String emptyText;

  /// The lines, in order.
  final List<OcptOnSetPickEntry> entries;

  /// Called to go back to the body of the sheet.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetPickSheet({
    super.key,
    required this.title,
    required this.emptyText,
    required this.entries,
    required this.onClosed,
  });

  /// Build the sheet as a [Column]: the header, then the scrolling lines.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);

    return Column(
      children: [
        OcptOnSetSheetHeader(title: title, onClosed: onClosed),
        Expanded(
          child: entries.isEmpty
              ? Center(child: Text(emptyText))
              : ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    if (entry.isHeader) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Text(
                          entry.label,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      );
                    }

                    return SizedBox(
                      height: metrics.medium,
                      child: ListTile(
                        title: Text(entry.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: entry.subtitle == null
                            ? null
                            : Text(entry.subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: entry.onTap,
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
