// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_changeset_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_merge_service.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_presence_frame.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_presence_roster.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_presence_indicator.dart';

import 'ocpt_conflicts_test_doubles.dart';

/// A sync manager holding a fixed presence roster.
class _RosterManager extends OcptSyncManager {
  /// The roster the manager reports.
  final OcptPresenceRoster fixed;

  /// Report the fixed roster.
  @override
  OcptPresenceRoster? get presenceRoster => fixed;

  /// Never change.
  @override
  Stream<OcptPresenceRoster?> get presenceRosterChanges => const Stream.empty();

  /// Class constructor
  _RosterManager(this.fixed)
    : super(
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      );
}

/// Run the tests of the names the presence avatars go by.
void main() {
  const self = OcptPresenceFrame(
    deviceId: 'device-self-a3f',
    platform: 'windows',
    modeKey: null,
    heartbeat: 0,
  );

  Future<StubConflictsBloc> pump(WidgetTester tester, Map<String, String> names) async {
    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    bloc.seed(testConflictsState(names: names));
    await tester.pumpWidget(
      wrapWithConflicts(
        OcptPresenceIndicator(
          syncManager: _RosterManager(
            OcptPresenceRoster(participants: [self], selfDeviceId: self.deviceId),
          ),
        ),
        bloc: bloc,
      ),
    );
    await tester.pump();

    return bloc;
  }

  testWidgets('shows the initial and the tooltip of the name a device was given', (tester) async {
    await pump(tester, const {'device-self-a3f': 'Julie'});

    expect(find.text('J'), findsOneWidget);
    expect(find.byTooltip('Julie'), findsOneWidget);
  });

  testWidgets('keeps the presence label of a device nobody named', (tester) async {
    await pump(tester, const {});

    expect(find.text('W'), findsOneWidget);
    expect(find.byTooltip('Windows · a3f'), findsOneWidget);
  });

  testWidgets('follows a name that arrives without any new presence frame', (tester) async {
    final bloc = await pump(tester, const {});
    expect(find.text('W'), findsOneWidget);

    bloc.seed(testConflictsState(names: const {'device-self-a3f': 'Tablette'}));
    await tester.pumpAndSettle();

    expect(find.text('T'), findsOneWidget);
    expect(find.byTooltip('Tablette'), findsOneWidget);
  });
}
