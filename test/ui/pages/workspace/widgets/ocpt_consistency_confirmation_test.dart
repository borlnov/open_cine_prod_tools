// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_consistency_confirmation.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

import 'ocpt_consistency_test_doubles.dart';

/// A router manager closing the dialog of the test's own navigator.
class _PoppingRouterManager extends OcptRouterManager {
  /// The context of the widget the tests mounted, whose navigator is the app's.
  BuildContext? context;

  /// Close the topmost dialog with [result].
  @override
  void pop<Y extends Object?>([Y? result]) => Navigator.of(context!).pop(result);
}

/// Run the tests of the confirmation the merge of two roles asks the page for.
void main() {
  late _PoppingRouterManager routerManager;

  setUpAll(() => OcptGlobalManager.instance);

  setUp(() async {
    final managers = globalGetIt();
    if (managers.isRegistered<OcptRouterManager>()) {
      await managers.unregister<OcptRouterManager>();
    }
    routerManager = _PoppingRouterManager();
    managers.registerSingleton<OcptRouterManager>(routerManager);
  });

  const confirmation = OcptConsistencyMergeConfirmation(
    keptRoleId: 'r-a',
    mergedRoleIds: ['r-b'],
    roleName: 'Le Boucher',
  );

  /// Mount the page's listener over [bloc].
  Future<void> pumpListener(WidgetTester tester, StubConsistencyBloc bloc) => tester.pumpWidget(
    wrapWithConsistency(
      MultiBlocListener(
        listeners: [
          BlocListener<OcptConsistencyBloc, OcptConsistencyState>(
            listenWhen: (previous, current) =>
                previous.confirmationEpoch != current.confirmationEpoch &&
                current.confirmation != null,
            listener: ocptConfirmConsistencyMerge,
          ),
          BlocListener<OcptConsistencyBloc, OcptConsistencyState>(
            listenWhen: (previous, current) =>
                previous.noticeEpoch != current.noticeEpoch && current.notice != null,
            listener: ocptShowConsistencyNotice,
          ),
        ],
        child: Builder(
          builder: (context) {
            routerManager.context = context;

            return const SizedBox.expand();
          },
        ),
      ),
      bloc: bloc,
    ),
  );

  testWidgets('the page asks, and sends the merge once the person agrees', (tester) async {
    final bloc = StubConsistencyBloc();
    addTearDown(bloc.close);
    bloc.seed(testConsistencyState());
    await pumpListener(tester, bloc);

    bloc.seed(testConsistencyState().copyWithConfirmation(confirmation));
    await tester.pumpAndSettle();
    final tr = Tr.of(tester.element(find.byType(OcptConfirmDialog)));
    expect(find.text(tr.consistencyMergeTitle), findsOneWidget);
    expect(find.text(tr.consistencyMergeMessage(2, 'Le Boucher')), findsOneWidget);
    expect(bloc.events.single, isA<OcptConsistencyConfirmationConsumedEvent>());

    await tester.tap(find.text(tr.consistencyMergeConfirm));
    await tester.pumpAndSettle();

    final event = bloc.events.last as OcptConsistencyMergeConfirmedEvent;
    expect(event.keptRoleId, 'r-a');
    expect(event.mergedRoleIds, ['r-b']);
  });

  testWidgets('cancelling the question merges nothing', (tester) async {
    final bloc = StubConsistencyBloc();
    addTearDown(bloc.close);
    bloc.seed(testConsistencyState());
    await pumpListener(tester, bloc);

    bloc.seed(testConsistencyState().copyWithConfirmation(confirmation));
    await tester.pumpAndSettle();
    final tr = Tr.of(tester.element(find.byType(OcptConfirmDialog)));

    await tester.tap(find.text(tr.conflictEditCancel));
    await tester.pumpAndSettle();

    expect(bloc.events.whereType<OcptConsistencyMergeConfirmedEvent>(), isEmpty);
  });

  testWidgets('a failed action is told once, and marked told', (tester) async {
    final bloc = StubConsistencyBloc();
    addTearDown(bloc.close);
    bloc.seed(testConsistencyState());
    await pumpListener(tester, bloc);

    bloc.seed(testConsistencyState().copyWithNotice(const OcptConsistencyNotice(isFailure: true)));
    await tester.pump();
    final tr = Tr.of(tester.element(find.byType(Scaffold)));

    expect(find.text(tr.consistencyNoticeFailed), findsOneWidget);
    expect(bloc.events.single, isA<OcptConsistencyNoticeConsumedEvent>());
  });
}
