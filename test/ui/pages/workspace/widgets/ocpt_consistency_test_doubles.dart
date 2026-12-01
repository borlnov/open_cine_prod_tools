// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alert.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_consistency_report.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_state.dart';

/// An [OcptConsistencyBloc] that reads no project and handles no event: a test seeds its state with
/// [seed] and reads the events the widgets sent from [events].
class StubConsistencyBloc extends OcptConsistencyBloc {
  /// The events the widgets sent, oldest first.
  final List<BlocEventForMixin> events = [];

  /// Class constructor
  StubConsistencyBloc();

  /// Show [next] to the widgets.
  void seed(OcptConsistencyState next) => emit(next);

  /// Record [event] instead of handling it.
  @override
  void add(BlocEventForMixin event) {
    if (event is OcptConsistencyEvent) {
      events.add(event);
    } else {
      super.add(event);
    }
  }
}

/// Build the place of the object [rowId] of [tableName], named [name], at the root of its mode.
OcptObjectPlace testPlace(String tableName, String rowId, String name) => OcptObjectPlace(
  tableName: tableName,
  rowId: rowId,
  steps: [OcptPlaceStep(tableName: tableName, rowId: rowId, text: name)],
);

/// Build the alert of [rule] about [rows].
OcptConsistencyAlert testAlert(OcptConsistencyRule rule, List<OcptRowKey> rows) =>
    OcptConsistencyAlert(rule: rule, rows: rows, key: 'key-${rule.name}-${rows.length}');

/// The two people two devices added, whose alert tells who created each and one phone number.
final testDuplicatePeople = testAlert(OcptConsistencyRule.duplicatePerson, [
  ('people', 'p-a'),
  ('people', 'p-b'),
]);

/// The two roles two devices added.
final testDuplicateRoles = testAlert(OcptConsistencyRule.duplicateRole, [
  ('roles', 'r-a'),
  ('roles', 'r-b'),
]);

/// The cash entry with a debit and a credit.
final testEntryAlert = testAlert(OcptConsistencyRule.entryDebitAndCredit, [
  ('budget_entries', 'e-1'),
]);

/// The unavailability that ends before it starts.
final testWindowAlert = testAlert(OcptConsistencyRule.windowEndsBeforeStart, [
  ('person_unavailabilities', 'u-1'),
]);

/// Build the state of a project holding [alerts], this device being `device-own`.
OcptConsistencyState testConsistencyState({
  List<OcptConsistencyAlert>? alerts,
  Map<String, String> names = const {'device-julie': 'Julie'},
  bool isReadOnly = false,
  bool isPaired = true,
}) => OcptConsistencyState(
  report: OcptConsistencyReport(
    fingerprint: 'fp',
    isPaired: isPaired,
    currencyCode: 'USD',
    alerts: alerts ?? [testDuplicatePeople, testDuplicateRoles, testEntryAlert, testWindowAlert],
    places: {
      'people/p-a': testPlace('people', 'p-a', 'Anne Dupont'),
      'people/p-b': testPlace('people', 'p-b', 'Anne Dupont'),
      'roles/r-a': testPlace('roles', 'r-a', 'Le Boucher'),
      'roles/r-b': testPlace('roles', 'r-b', 'Le Boucher'),
      'budget_entries/e-1': testPlace('budget_entries', 'e-1', 'Location camion'),
      'person_unavailabilities/u-1': testPlace('person_unavailabilities', 'u-1', 'Anne Dupont'),
    },
    details: const {
      // 2026-03-10 and 2026-03-02, as seconds since the epoch.
      'person_unavailabilities/u-1': OcptConsistencyRowDetail(
        creatorDeviceId: '',
        fields: {'start': '1773100800', 'end': '1772409600'},
      ),
      'people/p-a': OcptConsistencyRowDetail(
        creatorDeviceId: 'device-own',
        fields: {'firstName': 'Anne', 'lastName': 'Dupont', 'email': '', 'phone': '0612345678'},
      ),
      'people/p-b': OcptConsistencyRowDetail(
        creatorDeviceId: 'device-julie',
        fields: {'firstName': 'Anne', 'lastName': 'Dupont', 'email': 'anne@example.org'},
      ),
      'roles/r-a': OcptConsistencyRowDetail(
        creatorDeviceId: 'device-own',
        fields: {'name': 'Le Boucher'},
      ),
      'roles/r-b': OcptConsistencyRowDetail(
        creatorDeviceId: 'device-julie',
        fields: {'name': 'Le Boucher'},
      ),
      'budget_entries/e-1': OcptConsistencyRowDetail(
        creatorDeviceId: '',
        fields: {'debit': '12000', 'credit': '8050'},
      ),
    },
  ),
  deviceNames: names,
  ownDeviceId: 'device-own',
  isReadOnly: isReadOnly,
);

/// Mount [child] in a localized app, under [bloc] when there is one.
Widget wrapWithConsistency(
  Widget child, {
  StubConsistencyBloc? bloc,
  double width = 420,
  Locale? locale,
}) {
  final app = MaterialApp(
    locale: locale,
    localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
    supportedLocales: Tr.delegate.supportedLocales,
    home: Scaffold(
      body: SizedBox(width: width, height: 700, child: child),
    ),
  );

  return bloc == null ? app : BlocProvider<OcptConsistencyBloc>.value(value: bloc, child: app);
}
