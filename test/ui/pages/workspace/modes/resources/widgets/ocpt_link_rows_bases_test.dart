// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/ocpt_person_unavailability.dart';
import 'package:open_cine_prod_tools/models/ocpt_role_element_link.dart';
import 'package:open_cine_prod_tools/models/ocpt_scene_element_link.dart';
import 'package:open_cine_prod_tools/models/ocpt_scene_ref.dart';
import 'package:open_cine_prod_tools/types/ocpt_day_part_slot.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_element_sheet_scenes_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_person_sheet_unavailabilities_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_role_sheet_elements_card.dart';

/// Wrap [child] with the localization delegates so [Tr.of] lookups resolve.
Widget _wrap(Widget child) => MaterialApp(
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  home: Scaffold(
    body: SizedBox(width: 500, height: 600, child: SingleChildScrollView(child: child)),
  ),
);

/// An element carrying the role links [roleLinks].
OcptElement _element(List<OcptRoleElementLink> roleLinks) => OcptElement(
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
  sceneLinks: const [],
  roleLinks: roleLinks,
);

/// Run the tests of the columns the rows of a link start from.
void main() {
  const scene = OcptSceneRef(
    id: 's1',
    position: 0,
    heading: 'INT. KITCHEN - DAY',
    sceneNumber: null,
    episodeNumber: null,
  );

  testWidgets('a scene link row reports the note it started from, whatever a peer wrote since', (
    tester,
  ) async {
    final reported = <Map<String, Object?>>[];
    Widget card(String notes) => _wrap(
      OcptElementSheetScenesCard(
        sceneLinks: [OcptSceneElementLink(id: 'l1', sceneId: 's1', quantity: '1', notes: notes)],
        scenes: const [scene],
        onSceneAssigned: null,
        onLinkUpdated: (id, {quantity, notes, required bases}) => reported.add(bases),
        onLinkRemoved: null,
      ),
    );

    await tester.pumpWidget(card('first note'));
    await tester.enterText(find.widgetWithText(TextField, 'first note'), 'my note');
    await tester.pump();
    // A peer's note arrives while the person is still typing.
    await tester.pumpWidget(card('peer note'));
    await tester.pump(const Duration(seconds: 1));

    expect(reported, hasLength(1));
    expect(reported.single['notes'], 'first note');
    expect(reported.single['quantity'], '1');
  });

  testWidgets('a scene link row left as it was starts from what it shows now', (tester) async {
    final reported = <Map<String, Object?>>[];
    Widget card(String notes, String quantity) => _wrap(
      OcptElementSheetScenesCard(
        sceneLinks: [
          OcptSceneElementLink(id: 'l1', sceneId: 's1', quantity: quantity, notes: notes),
        ],
        scenes: const [scene],
        onSceneAssigned: null,
        onLinkUpdated: (id, {quantity, notes, required bases}) => reported.add(bases),
        onLinkRemoved: null,
      ),
    );

    await tester.pumpWidget(card('note', '1'));
    await tester.enterText(find.widgetWithText(TextField, 'note'), 'my note');
    await tester.pump();
    // The quantity was not typed in: a peer's one is adopted, and is what the save starts from.
    await tester.pumpWidget(card('note', '3'));
    await tester.pump(const Duration(seconds: 1));

    expect(reported.single['quantity'], '3');
    expect(reported.single['notes'], 'note');
  });

  testWidgets('a role element row reports the note it started from', (tester) async {
    final reported = <(String, Map<String, Object?>)>[];
    Widget card(String notes) => _wrap(
      OcptRoleSheetElementsCard(
        roleId: 'r1',
        elements: [
          _element([OcptRoleElementLink(id: 'l1', roleId: 'r1', notes: notes)]),
        ],
        onElementLinked: null,
        onLinkUpdated: (id, notes, bases) => reported.add((notes, bases)),
        onLinkRemoved: null,
      ),
    );

    await tester.pumpWidget(card('first note'));
    await tester.enterText(find.widgetWithText(TextField, 'first note'), 'my note');
    await tester.pump();
    await tester.pumpWidget(card('peer note'));
    await tester.pump(const Duration(seconds: 1));

    expect(reported, hasLength(1));
    expect(reported.single.$1, 'my note');
    expect(reported.single.$2['notes'], 'first note');
  });

  testWidgets('an unavailability row reports the reason it started from, whatever a peer wrote', (
    tester,
  ) async {
    final reported = <Map<String, Object?>>[];
    Widget card(String reason) => _wrap(
      OcptPersonSheetUnavailabilitiesCard(
        unavailabilities: [
          OcptPersonUnavailability(
            id: 'u1',
            personId: 'p1',
            startDate: DateTime(2026, 8, 15),
            endDate: DateTime(2026, 8, 15),
            slot: OcptDayPartSlot.fullDay,
            startMinute: null,
            endMinute: null,
            reason: reason,
          ),
        ],
        onUpdated: (
          id, {
          required startDate,
          required endDate,
          required slot,
          required startMinute,
          required endMinute,
          required reason,
          required bases,
        }) => reported.add(bases),
        onRemoved: null,
        onAdded: null,
      ),
    );

    await tester.pumpWidget(card('first reason'));
    await tester.enterText(find.widgetWithText(TextField, 'first reason'), 'my reason');
    await tester.pump();
    // A peer's reason arrives while the person is still typing.
    await tester.pumpWidget(card('peer reason'));
    await tester.pump(const Duration(seconds: 1));

    expect(reported, hasLength(1));
    expect(reported.single['reason'], 'first reason');
  });
}
