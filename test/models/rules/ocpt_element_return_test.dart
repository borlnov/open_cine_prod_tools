// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_element_return.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_status.dart';

/// Build an element called [name], due back on [date] at [minute].
OcptElement _element(
  String name, {
  DateTime? date,
  int? minute,
  bool isReturned = false,
  OcptElementSourceKind sourceKind = OcptElementSourceKind.rented,
}) => OcptElement(
  id: name,
  category: OcptElementCategory.camera,
  subCategory: '',
  name: name,
  code: '',
  quantity: '',
  sourceKind: sourceKind,
  status: OcptElementStatus.confirmed,
  ownerPersonId: null,
  ownerNotes: '',
  broughtByPersonId: null,
  storageNotes: '',
  isSecured: true,
  isReadyForShoot: false,
  isReturned: isReturned,
  returnDate: date,
  returnMinute: minute,
  cost: null,
  purposeNotes: '',
  notes: '',
  photoAssetId: null,
  photo: null,
  sceneLinks: const [],
  roleLinks: const [],
);

/// Run the tests of the rule saying when a rented or borrowed element has to go back.
void main() {
  final due = DateTime(2026, 8, 10);
  const six = 18 * 60;

  group('ocptElementReturnStateOf', () {
    OcptElementReturnState state(OcptElement element, DateTime now) =>
        ocptElementReturnStateOf(element, now);

    test('is today until the hour said, and overdue from it on', () {
      final element = _element('a', date: due, minute: six);

      expect(state(element, DateTime(2026, 8, 10, 17, 59)), OcptElementReturnState.today);
      expect(state(element, DateTime(2026, 8, 10, 18)), OcptElementReturnState.overdue);
      expect(state(element, DateTime(2026, 8, 11, 9)), OcptElementReturnState.overdue);
    });

    test('with no hour is today all day long, and overdue from the next day', () {
      final element = _element('a', date: due);

      expect(state(element, DateTime(2026, 8, 10, 23, 59)), OcptElementReturnState.today);
      expect(state(element, DateTime(2026, 8, 11)), OcptElementReturnState.overdue);
    });

    test('is later on a day before, even past the hour said', () {
      final element = _element('a', date: due, minute: six);

      expect(state(element, DateTime(2026, 8, 9, 23)), OcptElementReturnState.later);
    });

    test('is none with no date, once returned, or for an element not rented nor borrowed', () {
      final now = DateTime(2026, 8, 12);

      expect(state(_element('a'), now), OcptElementReturnState.none);
      expect(state(_element('a', date: due, isReturned: true), now), OcptElementReturnState.none);
      for (final kind in OcptElementSourceKind.values) {
        final isLent =
            kind == OcptElementSourceKind.rented || kind == OcptElementSourceKind.borrowed;
        expect(
          state(_element('a', date: due, sourceKind: kind), now),
          isLent ? OcptElementReturnState.overdue : OcptElementReturnState.none,
          reason: kind.name,
        );
      }
    });
  });

  group('ocptElementsToReturn', () {
    test('keeps what is due today or overdue, by date, hour (none last) then name', () {
      final now = DateTime(2026, 8, 10, 12);
      final elements = [
        _element('later', date: DateTime(2026, 8, 11)),
        _element('z no hour', date: due),
        _element('b at six', date: due, minute: six),
        _element('a at six', date: due, minute: six),
        _element('a no hour', date: due),
        _element('ten', date: due, minute: 10 * 60),
        _element('old', date: DateTime(2026, 8, 8), minute: 20 * 60),
        _element('nothing'),
      ];

      expect(ocptElementsToReturn(elements, now).map((element) => element.name), [
        'old',
        'ten',
        'a at six',
        'b at six',
        'a no hour',
        'z no hour',
      ]);
    });
  });
}
