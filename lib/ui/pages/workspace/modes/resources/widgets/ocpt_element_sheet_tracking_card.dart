// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_editable_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_tracking_flag.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_element_sheet_return_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_sheet_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_sheet_field.dart';

/// "Tracking": the three boxes both reference spreadsheets tick about an element, in the order the
/// shoot goes through them, when a rented or borrowed one goes back, and where the thing waits
/// until then.
///
/// The three are shown as one column of ticks rather than as a single "status" picker because they
/// are **not** exclusive: an item can be secured and returned without ever having been marked
/// ready, and a production that skipped a box should not be made to lie about it. The header's own
/// badge is what reads the three of them as one sentence.
///
/// While the sheet may not be written to, the boxes are shown with no callback at all: Flutter's
/// own [Checkbox] renders a null `onChanged` as the greyed, unclickable state, which is the one
/// case where reading the value out matters more than withholding the control — a tick nobody can
/// see is a fact lost.
class OcptElementSheetTrackingCard extends StatelessWidget {
  /// The element this card belongs to.
  final OcptElement element;

  /// The element's current value for `field`.
  final String Function(OcptElementField field) fieldValueOf;

  /// {@macro open_cine_prod_tools.fieldTextChangedCallback}
  final void Function(OcptElementField field, String rawValue)? onFieldChanged;

  /// Called with the flag ticked or unticked and what it now holds, or null while they may not be
  /// changed.
  final void Function(OcptElementTrackingFlag flag, {required bool value})? onTrackingFlagChanged;

  /// Called with the day and the time the element now goes back and the values the change started
  /// from, or null while they may not be changed.
  final void Function(DateTime? date, int? minute, {required Map<String, Object?> bases})?
  onReturnChanged;

  /// Class constructor
  const OcptElementSheetTrackingCard({
    super.key,
    required this.element,
    required this.fieldValueOf,
    required this.onFieldChanged,
    required this.onTrackingFlagChanged,
    required this.onReturnChanged,
  });

  /// Build the element sheet tracking card as an [OcptResourcesSheetCard].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final onFieldChanged = this.onFieldChanged;

    return OcptResourcesSheetCard(
      title: tr.resourcesElementTrackingCardTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Flag(
            label: tr.resourcesElementSecuredLabel,
            flag: OcptElementTrackingFlag.secured,
            value: element.isSecured,
            onTrackingFlagChanged: onTrackingFlagChanged,
          ),
          _Flag(
            label: tr.resourcesElementReadyLabel,
            flag: OcptElementTrackingFlag.readyForShoot,
            value: element.isReadyForShoot,
            onTrackingFlagChanged: onTrackingFlagChanged,
          ),
          _Flag(
            label: tr.resourcesElementReturnedLabel,
            flag: OcptElementTrackingFlag.returned,
            value: element.isReturned,
            onTrackingFlagChanged: onTrackingFlagChanged,
          ),
          if (element.sourceKind == OcptElementSourceKind.rented ||
              element.sourceKind == OcptElementSourceKind.borrowed) ...[
            const SizedBox(height: 8),
            OcptElementSheetReturnField(
              elementId: element.id,
              date: element.returnDate,
              minute: element.returnMinute,
              onChanged: onReturnChanged,
            ),
          ],
          const SizedBox(height: 8),
          OcptResourcesSheetField(
            ownerId: element.id,
            label: tr.resourcesElementStorageNotesLabel,
            value: fieldValueOf(OcptElementField.storageNotes),
            onChanged: onFieldChanged == null
                ? null
                : (value) => onFieldChanged(OcptElementField.storageNotes, value),
            conflictTableName: 'elements',
            conflictColumnName: OcptElementField.storageNotes.name,
          ),
        ],
      ),
    );
  }
}

/// One tick of the card: the box and its label, the whole row being what toggles it.
class _Flag extends StatelessWidget {
  /// The tick's label.
  final String label;

  /// The flag this tick toggles.
  final OcptElementTrackingFlag flag;

  /// What the flag currently holds.
  final bool value;

  /// Called with the flag and what it now holds, or null while it may not be changed.
  final void Function(OcptElementTrackingFlag flag, {required bool value})? onTrackingFlagChanged;

  /// Class constructor
  const _Flag({
    required this.label,
    required this.flag,
    required this.value,
    required this.onTrackingFlagChanged,
  });

  /// Build the flag as an [InkWell].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onTrackingFlagChanged = this.onTrackingFlagChanged;
    final onToggled = onTrackingFlagChanged == null
        ? null
        : () => onTrackingFlagChanged(flag, value: !value);

    return InkWell(
      onTap: onToggled,
      mouseCursor: onToggled == null ? MouseCursor.defer : ocpt_theme.ocptClickableCursor,
      borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusSmall),
      child: Row(
        children: [
          Checkbox(
            value: value,
            onChanged: onTrackingFlagChanged == null
                ? null
                : (checked) => onTrackingFlagChanged(flag, value: checked ?? false),
          ),
          const SizedBox(width: 4),
          Expanded(child: Text(label, style: theme.textTheme.bodySmall)),
        ],
      ),
    );
  }
}
