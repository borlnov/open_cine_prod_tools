// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_element_sheet_return_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_element_sheet_sourcing_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_element_sheet_tracking_card.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

import '../../../widgets/ocpt_conflicts_test_doubles.dart';

/// An element with only what the cards read.
const _element = OcptElement(
  status: OcptElementStatus.toFind,
  id: 'e1',
  category: OcptElementCategory.prop,
  subCategory: '',
  name: 'Coat',
  code: '',
  quantity: '',
  sourceKind: OcptElementSourceKind.owned,
  ownerPersonId: null,
  ownerNotes: '',
  broughtByPersonId: null,
  storageNotes: '',
  isSecured: false,
  isReadyForShoot: false,
  isReturned: false,
  returnDate: null,
  returnMinute: null,
  cost: null,
  purposeNotes: '',
  notes: '',
  photoAssetId: null,
  photo: null,
  sceneLinks: [],
  roleLinks: [],
);

/// Run the tests of the tint of the fields of an element's sheet.
void main() {
  /// Get the colour of the label [text] of the field, upper-cased as a field's label is.
  Color? labelColor(WidgetTester tester, String text) =>
      tester.widget<Text>(find.text(text.toUpperCase())).style?.color;

  testWidgets('the storage notes of an element are tinted while a conflict is about them', (
    tester,
  ) async {
    final bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    bloc.seed(
      testConflictsState(
        fieldRows: [
          testFieldRow(
            table: 'elements',
            rowId: 'e1',
            column: 'storageNotes',
            mode: OcptWorkspaceMode.resources,
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      wrapWithConflicts(
        OcptElementSheetTrackingCard(
          element: _element,
          fieldValueOf: (field) => '',
          onFieldChanged: (field, rawValue) {},
          onTrackingFlagChanged: (flag, {required value}) {},
          onReturnChanged: (date, minute, {required bases}) {},
        ),
        bloc: bloc,
      ),
    );
    await tester.pump();
    final tr = Tr.of(tester.element(find.byType(OcptElementSheetTrackingCard)));

    expect(
      labelColor(tester, tr.resourcesElementStorageNotesLabel),
      ocptWarningColor(tester.element(find.byType(OcptElementSheetTrackingCard))),
    );
  });

  testWidgets('both boxes of a return are tinted by a conflict on their own column', (
    tester,
  ) async {
    final bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    bloc.seed(
      testConflictsState(
        fieldRows: [
          for (final column in ['returnDate', 'returnMinute'])
            testFieldRow(
              table: 'elements',
              rowId: 'e1',
              column: column,
              mode: OcptWorkspaceMode.resources,
            ),
        ],
      ),
    );
    await tester.pumpWidget(
      wrapWithConflicts(
        SingleChildScrollView(
          child: OcptElementSheetReturnField(
            elementId: 'e1',
            date: DateTime(2026, 3, 12),
            minute: 18 * 60,
            onChanged: (date, minute, {required bases}) {},
          ),
        ),
        bloc: bloc,
      ),
    );
    await tester.pump();
    final context = tester.element(find.byType(OcptElementSheetReturnField));
    final tr = Tr.of(context);

    expect(labelColor(tester, tr.resourcesElementReturnDateLabel), ocptWarningColor(context));
    expect(labelColor(tester, tr.resourcesElementReturnTimeLabel), ocptWarningColor(context));
  });

  testWidgets('the owner notes are tinted for their own column only', (tester) async {
    final bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    bloc.seed(
      testConflictsState(
        fieldRows: [
          testFieldRow(
            table: 'elements',
            rowId: 'e1',
            column: 'ownerNotes',
            mode: OcptWorkspaceMode.resources,
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      wrapWithConflicts(
        SingleChildScrollView(
          child: OcptElementSheetSourcingCard(
            element: _element,
            owner: null,
            bringer: null,
            people: const [],
            currencyCode: 'EUR',
            fieldValueOf: (field) => '',
            onFieldChanged: (field, rawValue) {},
            onSourceKindChanged: (kind) {},
            onOwnerChanged: (personId) {},
            onBringerChanged: (personId) {},
            onPersonSheetOpenRequested: (personId) {},
          ),
        ),
        bloc: bloc,
      ),
    );
    await tester.pump();
    final context = tester.element(find.byType(OcptElementSheetSourcingCard));
    final tr = Tr.of(context);

    expect(labelColor(tester, tr.resourcesElementOwnerNotesLabel), ocptWarningColor(context));
    expect(labelColor(tester, tr.resourcesElementCostLabel), isNot(ocptWarningColor(context)));
  });
}
