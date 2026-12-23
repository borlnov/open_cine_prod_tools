// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_breakdown_palette.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_breakdown_search_candidate.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_target_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_help_sample.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_match_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_popover_category_chip.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_resources_labels.dart';

/// The widest the drawn popover is, in logical pixels — the width the real one has.
const double _ocptBreakdownHelpPopoverWidth = 340;

/// The categories the drawn popover shows, out of the ones the real one offers.
const List<OcptElementCategory> _ocptBreakdownHelpCategories = [
  OcptElementCategory.prop,
  OcptElementCategory.costume,
];

/// The drawing of the help page on linking or creating an element: the window the second click
/// opens, with one match to link and two categories to create from.
class OcptBreakdownHelpLinkDrawing extends StatelessWidget {
  /// Class constructor
  const OcptBreakdownHelpLinkDrawing({super.key});

  /// Build the window as a [Material] holding its quoted passage, a match and a category grid.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _ocptBreakdownHelpPopoverWidth),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusMedium),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Text(
                  '"${ocptBreakdownHelpPassageOf(context)}"',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              Divider(height: 1, color: theme.colorScheme.outlineVariant),
              OcptBreakdownMatchRow(
                candidate: OcptBreakdownSearchCandidate(
                  kind: OcptBreakdownTargetKind.element,
                  id: "help-match",
                  name: tr.breakdownHelpSampleElement,
                  category: OcptElementCategory.prop,
                  taggedSceneCount: 2,
                ),
                onTap: () {},
              ),
              Divider(height: 1, color: theme.colorScheme.outlineVariant),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Text(tr.breakdownPopoverCreateElementTitle.toUpperCase(), style: labelStyle),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                child: Row(
                  children: [
                    for (final category in _ocptBreakdownHelpCategories) ...[
                      if (category != _ocptBreakdownHelpCategories.first) const SizedBox(width: 6),
                      Expanded(
                        child: OcptBreakdownPopoverCategoryChip(
                          label: ocptElementCategoryLabel(tr, category),
                          swatchColor: Color(
                            ocptBreakdownColorOf(
                              kind: OcptBreakdownTargetKind.element,
                              category: category,
                            ),
                          ),
                          onTap: () {},
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
