// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_resources_search.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_list_message.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_row_mark.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_reveal_scroll_target.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_resources_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_minute_clock.dart';

/// The minimum width of a row's code badge, so a column of them lines up whatever they hold.
const double _codeBadgeMinWidth = 40;

/// The separator between the two halves of a row's own muted second line.
const String _secondLineSeparator = " · ";

/// Get the subset of [elements] matching [query], through [ocptResourcesSearchMatches] against
/// every
/// field a row shows or that names the element: its name, its code, its sub-category, and the
/// localized category, tracking status and return mark at [now].
///
/// Shared by [OcptElementsList]'s own body and `OcptResourcesListPanel`'s header count, so the two
/// can never disagree about how many elements a query actually matches.
List<OcptElement> ocptFilteredElementsOf({
  required List<OcptElement> elements,
  required String query,
  required Tr tr,
  required MaterialLocalizations materialLocalizations,
  required DateTime now,
}) => [
  for (final element in elements)
    if (ocptResourcesSearchMatches(
      query: query,
      fields: _searchFieldsOf(tr, materialLocalizations, element, now),
    ))
      element,
];

/// Get every field of [element] a search query may match against, see [ocptFilteredElementsOf].
Iterable<String> _searchFieldsOf(
  Tr tr,
  MaterialLocalizations materialLocalizations,
  OcptElement element,
  DateTime now,
) => [
  element.name,
  element.code,
  element.subCategory,
  ocptElementCategoryLabel(tr, element.category),
  // The mark takes the place of the tracking state on the row, so it is what the row is found by.
  ocptElementReturnMarkLabel(tr, materialLocalizations, element, now) ??
      ocptElementTrackingLabel(tr, element),
];

/// The elements catalogue: one row per [OcptElement], under a heading per category — the mock-up's
/// own grouping, and the only structure a flat list of forty items has.
///
/// A row carries the element's code as a badge, its name, a muted line saying how many of it are
/// needed and where it comes from, and its tracking state on the right, painted the colour that
/// state is painted everywhere else in the mode. On the day a rented or borrowed element goes
/// back, and once it is overdue, the return mark takes that place, following the clock minute by
/// minute. That last column is why the list is worth
/// scanning at all: it is the elements still to secure that lose a shooting day, exactly as it is
/// the location still awaiting its permit.
///
/// The categories are shown in the enum's own order and **only when they hold something** — a
/// heading over nothing would say a production has a costume department it does not have. The
/// grouping is read-time work over the single flat `sortKey` order the catalogue is stored in (see
/// `OcptElementsService`): there is one order to maintain, not one per category.
class OcptElementsList extends StatelessWidget {
  /// The elements to list, in display order.
  final List<OcptElement> elements;

  /// The id of the selected element, or null if none is.
  final String? selectedElementId;

  /// The search query currently filtering the list, or empty while search is closed or nothing was
  /// typed — see [ocptFilteredElementsOf].
  final String searchQuery;

  /// Called with an element's id when its row is clicked.
  final ValueChanged<String> onElementSelected;

  /// Asks what time it is, to say what goes back today and what is overdue.
  final DateTime Function() clock;

  /// Class constructor
  const OcptElementsList({
    super.key,
    required this.elements,
    required this.selectedElementId,
    required this.searchQuery,
    required this.onElementSelected,
    this.clock = DateTime.now,
  });

  /// Build the elements list, built again at each new minute.
  @override
  Widget build(BuildContext context) => OcptMinuteClock(
    clock: clock,
    builder: (context, now) => _ElementRows(list: this, now: now),
  );
}

/// The rows of [OcptElementsList] as they read at [now].
class _ElementRows extends StatelessWidget {
  /// The list these rows are of.
  final OcptElementsList list;

  /// The time it is.
  final DateTime now;

  /// Class constructor
  const _ElementRows({required this.list, required this.now});

  /// Build the rows as a [ListView].
  @override
  Widget build(BuildContext context) {
    final OcptElementsList(:elements, :searchQuery, :selectedElementId, :onElementSelected) = list;
    final tr = Tr.of(context);

    if (elements.isEmpty) {
      return OcptResourcesListMessage(message: tr.resourcesElementsEmptyHint);
    }

    final filtered = ocptFilteredElementsOf(
      elements: elements,
      query: searchQuery,
      tr: tr,
      materialLocalizations: MaterialLocalizations.of(context),
      now: now,
    );
    if (filtered.isEmpty) {
      return OcptResourcesListMessage(message: tr.resourcesSearchNoMatchHint(searchQuery));
    }

    final theme = Theme.of(context);

    // The headings and the elements flattened into one list, each item a category (its heading) or
    // an element (its row), so the list builds only the rows in view.
    final items = <Object>[
      for (final category in OcptElementCategory.values)
        if (_elementsOf(filtered, category) case final categoryElements
            when categoryElements.isNotEmpty) ...[
          category,
          ...categoryElements,
        ],
    ];

    return OcptRevealScrollTarget(
      indexOf: (tableName, rowId) {
        if (tableName != 'elements') {
          return null;
        }
        final index = items.indexWhere((item) => item is OcptElement && item.id == rowId);

        return index < 0 ? null : index;
      },
      builder: (context, controller) => ListView.builder(
        controller: controller,
        itemCount: items.length,
        itemBuilder: (context, index) => switch (items[index]) {
          final OcptElementCategory category => Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              ocptElementCategoryLabel(tr, category).toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                letterSpacing: 0.6,
              ),
            ),
          ),
          final OcptElement element => _OcptElementEntry(
            element: element,
            now: now,
            isSelected: element.id == selectedElementId,
            onTap: () => onElementSelected(element.id),
          ),
          _ => const SizedBox.shrink(),
        },
      ),
    );
  }

  /// Get the elements of [category] among [elements] (the already-filtered list), in the
  /// catalogue's
  /// own order. A category holding none of them — every one of its elements filtered out, or
  /// simply having none to begin with — drops its heading too, since [elements] is what decides
  /// which headings are worth drawing at all.
  List<OcptElement> _elementsOf(List<OcptElement> elements, OcptElementCategory category) => [
    for (final element in elements)
      if (element.category == category) element,
  ];
}

/// One row of [OcptElementsList].
class _OcptElementEntry extends StatelessWidget {
  /// The element this row shows.
  final OcptElement element;

  /// The time it is.
  final DateTime now;

  /// Whether this element is the selected one.
  final bool isSelected;

  /// Called when the row is clicked.
  final VoidCallback onTap;

  /// Class constructor
  const _OcptElementEntry({
    required this.element,
    required this.now,
    required this.isSelected,
    required this.onTap,
  });

  /// Build the element entry as an [InkWell].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final returnMark = ocptElementReturnMarkLabel(
      tr,
      MaterialLocalizations.of(context),
      element,
      now,
    );

    return InkWell(
      onTap: onTap,
      mouseCursor: ocpt_theme.ocptClickableCursor,
      child: ColoredBox(
        color: isSelected
            ? theme.colorScheme.primary.withValues(alpha: ocpt_theme.ocptSelectedStateAlpha)
            : Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              if (element.code.isNotEmpty) ...[
                Container(
                  constraints: const BoxConstraints(minWidth: _codeBadgeMinWidth),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusSmall),
                  ),
                  child: Text(
                    element.code,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.primary),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      element.name.isEmpty ? tr.resourcesElementUnnamed : element.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                        fontStyle: element.name.isEmpty ? FontStyle.italic : FontStyle.normal,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _secondLineOf(tr),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                returnMark ?? ocptElementTrackingLabel(tr, element),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: returnMark == null
                      ? ocptElementTrackingColor(context, element)
                      : ocptElementReturnMarkColor(context, element, now),
                ),
              ),
              OcptConflictRowMark(
                tableName: 'elements',
                rowId: element.id,
                mode: OcptWorkspaceMode.resources,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Get the row's muted second line: the production's own sub-category when it gave one, then how
  /// many
  /// of the element are needed and where it comes from.
  ///
  /// The empty halves are dropped rather than shown as a placeholder — a leading separator would
  /// read as a missing word, and the provenance alone is always worth stating, since it is what
  /// says whether anyone still has to do something about it.
  String _secondLineOf(Tr tr) => [
    if (element.subCategory.isNotEmpty) element.subCategory,
    if (element.quantity.isNotEmpty) element.quantity,
    ocptElementSourceKindLabel(tr, element.sourceKind),
  ].join(_secondLineSeparator);
}
