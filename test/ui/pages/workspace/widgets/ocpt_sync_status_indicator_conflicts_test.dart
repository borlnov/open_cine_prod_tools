// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_changeset_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_merge_service.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_sync_status_indicator.dart';

import 'ocpt_conflicts_test_doubles.dart';

/// An [OcptSyncManager] that is always in sync.
class _InSyncManager extends OcptSyncManager {
  /// Report an idle session.
  @override
  OcptSyncStatus? get syncStatus => const OcptSyncStatusInSync();

  /// Never change.
  @override
  Stream<OcptSyncStatus?> get syncStatusChanges => const Stream.empty();

  /// Class constructor
  _InSyncManager()
    : super(
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      );
}

/// Run the tests of the conflicts the sync status indicator counts and points to.
void main() {
  Future<StubConflictsBloc> pumpIndicator(WidgetTester tester, int openCount) async {
    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    bloc.seed(
      testConflictsState(
        groups: [for (var i = 0; i < openCount; i++) testConflictGroup(id: 'c$i')],
      ),
    );
    await tester.pumpWidget(
      wrapWithConflicts(
        OcptSyncStatusIndicator(syncManager: _InSyncManager(), isReadOnly: false),
        bloc: bloc,
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    return bloc;
  }

  testWidgets('counts the open conflicts beside the status', (tester) async {
    await pumpIndicator(tester, 3);

    final tr = Tr.of(tester.element(find.byType(OcptSyncStatusIndicator)));
    expect(find.text(tr.conflictsSyncBadge(3)), findsOneWidget);
  });

  testWidgets('says nothing about conflicts when none is open', (tester) async {
    await pumpIndicator(tester, 0);

    final tr = Tr.of(tester.element(find.byType(OcptSyncStatusIndicator)));
    expect(find.text(tr.conflictsSyncBadge(0)), findsNothing);
  });

  testWidgets('its panel names the open conflicts and opens the tab', (tester) async {
    final bloc = await pumpIndicator(tester, 2);
    final tr = Tr.of(tester.element(find.byType(OcptSyncStatusIndicator)));

    await tester.tap(find.text(tr.workspaceSyncStatusInSync));
    await tester.pumpAndSettle();
    expect(find.text(tr.conflictsSyncPanelLine(2)), findsOneWidget);

    await tester.tap(find.text(tr.conflictsSyncPanelView));
    await tester.pumpAndSettle();

    expect(bloc.events, [const OcptConflictsTabRequestedEvent()]);
  });
}
