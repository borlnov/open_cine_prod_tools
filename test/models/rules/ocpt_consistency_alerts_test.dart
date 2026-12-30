// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alert.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alerts.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_snapshot.dart';

/// Build a row of the snapshot.
OcptAlertRow _row(String table, String id, String creator, Map<String, String> fields) =>
    (row: (table, id), creatorDeviceId: creator, fields: fields);

/// Build a person row.
OcptAlertRow _person(String id, String creator, String first, String last, {String email = ''}) =>
    _row('people', id, creator, {
      'firstName': first,
      'lastName': last,
      'email': email,
      'phone': '',
    });

/// Get the rules of the alerts of [snapshot], in order.
List<OcptConsistencyRule> _rules(OcptConsistencySnapshot snapshot) => [
  for (final alert in ocptComputeConsistencyAlerts(snapshot)) alert.rule,
];

/// Run the tests of the rules of consistency.
void main() {
  group('duplicates', () {
    test('two people of one name that two devices added are one alert', () {
      final alerts = ocptComputeConsistencyAlerts(
        OcptConsistencySnapshot(
          people: [_person('p2', 'b', 'Anne', 'Dupont'), _person('p1', 'a', 'Anne', 'Dupont')],
        ),
      );

      expect(alerts, hasLength(1));
      expect(alerts.single.rule, OcptConsistencyRule.duplicatePerson);
      expect(alerts.single.rows, [('people', 'p1'), ('people', 'p2')]);
    });

    test('case, accents and spaces are no difference', () {
      expect(
        _rules(
          OcptConsistencySnapshot(
            people: [
              _person('p1', 'a', 'ÉLODIE', 'Du  Pont'),
              _person('p2', 'b', 'elodie', 'du pont'),
            ],
          ),
        ),
        [OcptConsistencyRule.duplicatePerson],
      );
    });

    test('one device making both is meant, and an unknown creator is no alert', () {
      expect(
        _rules(
          OcptConsistencySnapshot(
            people: [_person('p1', 'a', 'Anne', 'Dupont'), _person('p2', 'a', 'Anne', 'Dupont')],
          ),
        ),
        isEmpty,
      );
      expect(
        _rules(
          OcptConsistencySnapshot(
            people: [_person('p1', '', 'Anne', 'Dupont'), _person('p2', 'b', 'Anne', 'Dupont')],
          ),
        ),
        isEmpty,
      );
    });

    test('a different e-mail address tells two people apart, a missing one does not', () {
      expect(
        _rules(
          OcptConsistencySnapshot(
            people: [
              _person('p1', 'a', 'Anne', 'Dupont', email: 'a@x.org'),
              _person('p2', 'b', 'Anne', 'Dupont', email: 'b@x.org'),
            ],
          ),
        ),
        isEmpty,
      );
      expect(
        _rules(
          OcptConsistencySnapshot(
            people: [
              _person('p1', 'a', 'Anne', 'Dupont', email: 'a@x.org'),
              _person('p2', 'b', 'Anne', 'Dupont'),
            ],
          ),
        ),
        [OcptConsistencyRule.duplicatePerson],
      );
    });

    test('locations of one name, unless a town tells them apart', () {
      OcptAlertRow location(String id, String creator, String city) =>
          _row('locations', id, creator, {'name': 'Manoir', 'city': city});

      expect(
        _rules(
          OcptConsistencySnapshot(
            locations: [location('l1', 'a', 'Lyon'), location('l2', 'b', '')],
          ),
        ),
        [OcptConsistencyRule.duplicateLocation],
      );
      expect(
        _rules(
          OcptConsistencySnapshot(
            locations: [location('l1', 'a', 'Lyon'), location('l2', 'b', 'Nantes')],
          ),
        ),
        isEmpty,
      );
    });

    test('sets of one location and name, elements of one category and name, roles by hand', () {
      OcptAlertRow set(String id, String creator, String location) =>
          _row('sets', id, creator, {'locationId': location, 'name': 'Cuisine'});
      OcptAlertRow element(String id, String creator, String category) =>
          _row('elements', id, creator, {'category': category, 'name': 'Couteau'});
      OcptAlertRow role(String id, String creator) => _row('roles', id, creator, {'name': 'ANNE'});

      final snapshot = OcptConsistencySnapshot(
        sets: [set('s1', 'a', 'L'), set('s2', 'b', 'L'), set('s3', 'b', 'M')],
        elements: [
          element('e1', 'a', 'prop'),
          element('e2', 'b', 'prop'),
          element('e3', 'b', 'sound'),
        ],
        roles: [role('r1', 'a'), role('r2', 'b')],
      );

      expect(_rules(snapshot), [
        OcptConsistencyRule.duplicateSet,
        OcptConsistencyRule.duplicateElement,
        OcptConsistencyRule.duplicateRole,
      ]);
    });

    test('roles of the text double each other, a role of the text and one by hand do not', () {
      OcptAlertRow role(String id, String creator, String origin) =>
          _row('roles', id, creator, {'name': 'ANNE', 'origin': origin});

      expect(_rules(OcptConsistencySnapshot(roles: [role('r1', 'a', '1'), role('r2', 'b', '1')])), [
        OcptConsistencyRule.duplicateRole,
      ]);
      expect(
        _rules(OcptConsistencySnapshot(roles: [role('r1', 'a', '1'), role('r2', 'b', '0')])),
        isEmpty,
      );
    });

    test('codes, days and slots are never compared', () {
      OcptAlertRow withCode(String id, String creator) =>
          _row('sets', id, creator, {'locationId': 'L$id', 'name': 'N$id', 'code': 'KIT'});

      expect(
        _rules(OcptConsistencySnapshot(sets: [withCode('1', 'a'), withCode('2', 'b')])),
        isEmpty,
      );
    });
  });

  group('contradictions', () {
    test(
      'an entry with a debit and a credit, a window that ends first, a line of another poste',
      () {
        final snapshot = OcptConsistencySnapshot(
          entries: [
            _row('budget_entries', 'e1', '', {'debit': '100', 'credit': '50'}),
            _row('budget_entries', 'e2', '', {'debit': '100', 'credit': '0'}),
          ],
          windows: [
            _row('person_unavailabilities', 'w1', '', {'start': '20', 'end': '10'}),
            _row('person_unavailabilities', 'w2', '', {'start': '10', 'end': '10'}),
            _row('budget_allowances', 'w3', '', {'start': '10', 'end': ''}),
          ],
          commitments: [
            _row('budget_commitments', 'c1', '', {
              'posteId': 'P1',
              'linePosteId': 'P2',
              'lineId': 'L',
            }),
            _row('budget_commitments', 'c2', '', {
              'posteId': 'P1',
              'linePosteId': 'P1',
              'lineId': 'L',
            }),
          ],
        );

        expect(_rules(snapshot), [
          OcptConsistencyRule.entryDebitAndCredit,
          OcptConsistencyRule.windowEndsBeforeStart,
          OcptConsistencyRule.commitmentLineInOtherPoste,
        ]);
      },
    );
  });

  test('a window is compared by its two days, whatever their time zone suffixes', () {
    final snapshot = OcptConsistencySnapshot(
      windows: [
        _row('tasks', 'same-day', '', {
          'start': '2026-03-10T00:00:00.000Z',
          'end': '2026-03-10T00:00:00.000 +02:00',
        }),
        _row('tasks', 'crossed', '', {
          'start': '2026-03-18T00:00:00.000 +01:00',
          'end': '2026-03-15T00:00:00.000Z',
        }),
      ],
    );

    expect(_rules(snapshot), [OcptConsistencyRule.windowEndsBeforeStart]);
  });

  group('keys', () {
    test('an alert has the same key on every replica, and another once a row changes', () {
      OcptConsistencySnapshot people(String secondEmail) => OcptConsistencySnapshot(
        people: [
          _person('p1', 'a', 'Anne', 'Dupont'),
          _person('p2', 'b', 'Anne', 'Dupont', email: secondEmail),
        ],
      );

      final first = ocptComputeConsistencyAlerts(people('')).single.key;

      expect(ocptComputeConsistencyAlerts(people('')).single.key, first);
      expect(ocptComputeConsistencyAlerts(people('a@x.org')).single.key, isNot(first));
    });

    test('a key holds no id and no value in clear', () {
      final alert = ocptComputeConsistencyAlerts(
        OcptConsistencySnapshot(
          people: [_person('p1', 'a', 'Anne', 'Dupont'), _person('p2', 'b', 'Anne', 'Dupont')],
        ),
      ).single;

      expect(alert.key, matches(RegExp(r'^[0-9a-f]{64}$')));
    });
  });
}
