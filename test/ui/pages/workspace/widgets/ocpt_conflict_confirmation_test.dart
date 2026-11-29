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
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_confirmation.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_wired_card.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

import 'ocpt_conflicts_test_doubles.dart';

/// A router manager closing the dialog of the test's own navigator, which `wrapWithConflicts`
/// does not expose: the first route of the app it builds.
class _PoppingRouterManager extends OcptRouterManager {
  /// The context of the widget the tests mounted, whose navigator is the app's.
  BuildContext? context;

  /// Close the topmost dialog with [result].
  @override
  void pop<Y extends Object?>([Y? result]) => Navigator.of(context!).pop(result);
}

/// Run the tests of the confirmation a decision about a whole text asks the page for.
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

  final wholeText = testConflictGroup(kind: OcptSyncConflictKind.screenplayFullText);

  testWidgets('a whole-text card only asks: it opens no dialog and sends an unconfirmed decision', (
    tester,
  ) async {
    final bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    final state = testConflictsState(groups: [wholeText]);
    bloc.seed(state);
    await tester.pumpWidget(
      wrapWithConflicts(
        SingleChildScrollView(
          child: OcptConflictWiredCard(group: wholeText, state: state),
        ),
        bloc: bloc,
      ),
    );
    final tr = Tr.of(tester.element(find.byType(OcptConflictWiredCard)));

    await tester.tap(find.text(tr.conflictActionTakeOther));
    await tester.pumpAndSettle();

    expect(find.byType(OcptConfirmDialog), findsNothing);
    final event = bloc.events.single as OcptConflictsResolveRequestedEvent;
    expect(event.choice, OcptConflictChoice.takeOther);
    expect(event.isConfirmed, isFalse);
  });

  /// Mount the page's listener over [bloc], seeded with nothing to confirm.
  Future<void> pumpListener(WidgetTester tester, StubConflictsBloc bloc) => tester.pumpWidget(
    wrapWithConflicts(
      BlocListener<OcptConflictsBloc, OcptConflictsState>(
        listenWhen: (previous, current) =>
            previous.confirmationEpoch != current.confirmationEpoch && current.confirmation != null,
        listener: ocptConfirmConflictDecision,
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

  testWidgets('the page asks, and sends the decision again once confirmed', (tester) async {
    final bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    bloc.seed(testConflictsState(groups: [wholeText]));
    await pumpListener(tester, bloc);

    bloc.seed(
      testConflictsState(groups: [wholeText])
          .copyWithConfirmation(OcptConflictsConfirmation(group: wholeText)),
    );
    await tester.pumpAndSettle();
    final tr = Tr.of(tester.element(find.byType(OcptConfirmDialog)));
    expect(find.text(tr.conflictTakeOtherWholeTitle), findsOneWidget);
    expect(bloc.events.single, isA<OcptConflictsConfirmationConsumedEvent>());

    await tester.tap(find.text(tr.conflictTakeOtherWholeConfirm));
    await tester.pumpAndSettle();

    final event = bloc.events.last as OcptConflictsResolveRequestedEvent;
    expect(event.choice, OcptConflictChoice.takeOther);
    expect(event.isConfirmed, isTrue);
  });

  testWidgets('cancelling the question sends nothing', (tester) async {
    final bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    bloc.seed(testConflictsState(groups: [wholeText]));
    await pumpListener(tester, bloc);

    bloc.seed(
      testConflictsState(groups: [wholeText])
          .copyWithConfirmation(OcptConflictsConfirmation(group: wholeText)),
    );
    await tester.pumpAndSettle();
    final tr = Tr.of(tester.element(find.byType(OcptConfirmDialog)));

    await tester.tap(find.text(tr.conflictEditCancel));
    await tester.pumpAndSettle();

    expect(bloc.events.whereType<OcptConflictsResolveRequestedEvent>(), isEmpty);
  });
}
