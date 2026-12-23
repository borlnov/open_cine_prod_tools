// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_tag_question.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_state.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// Run the tests of [OcptOnSetTagsBloc], event by event.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Wait for the first state of [bloc] matching [predicate], the current one included.
  Future<S> waitFor<S>(Bloc<Object?, S> bloc, bool Function(S) predicate) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  OcptTakeTagChoice phrase(String key) => OcptTakeTagChoice.phrase(ocptTakeTagPhraseOf(key)!);

  /// Seed a day with a shot and one take, then build the loaded mode bloc and its notes view.
  Future<(OcptOnSetBloc, OcptOnSetTagsBloc, String)> buildLoaded() async {
    final shotIds = await harness.seedShots(1);
    final dayId = await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    await harness.designate(dayId, shotIds.first);
    final takeId = await harness.seedTake(dayId, shotIds.first);
    final modeBloc = OcptOnSetBloc(
      projectsManager: harness.projectsManager,
      propertiesManager: harness.propertiesManager,
      routerManager: harness.routerManager,
    );
    addTearDown(modeBloc.close);
    await waitFor<OcptOnSetState>(modeBloc, (state) => !state.isLoading);
    final bloc = OcptOnSetTagsBloc(modeBloc: modeBloc, projectsManager: harness.projectsManager);
    addTearDown(bloc.close);

    return (modeBloc, bloc, takeId);
  }

  test("opening the sheet opens the notes panel, closing it gives the panel back", () async {
    final (modeBloc, bloc, takeId) = await buildLoaded();

    bloc.add(OcptOnSetTagsOpenedEvent(takeId: takeId));
    await waitFor<OcptOnSetTagsState>(bloc, (state) => state.openedTakeId == takeId);
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.panel == OcptOnSetPanel.notes);

    bloc.add(const OcptOnSetTagsClosedEvent());
    await waitFor<OcptOnSetTagsState>(bloc, (state) => state.openedTakeId == null);
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.panel == OcptOnSetPanel.none);
  });

  test("a phrase with nothing to hesitate about is written at once", () async {
    final (modeBloc, bloc, takeId) = await buildLoaded();
    bloc.add(OcptOnSetTagsOpenedEvent(takeId: takeId));
    await waitFor<OcptOnSetTagsState>(bloc, (state) => state.openedTakeId == takeId);

    bloc.add(OcptOnSetTagsChoiceSelectedEvent(choice: phrase('framing')));
    final state = await waitFor<OcptOnSetState>(modeBloc, (state) => state.tags.isNotEmpty);

    expect(state.tags.single.phraseKey, 'framing');
    expect(bloc.state.question, OcptOnSetTagQuestion.none);
  });

  test("a typed text is written as typed, and its twin in another case is the same tag", () async {
    final (modeBloc, bloc, takeId) = await buildLoaded();
    bloc.add(OcptOnSetTagsOpenedEvent(takeId: takeId));
    await waitFor<OcptOnSetTagsState>(bloc, (state) => state.openedTakeId == takeId);

    bloc
      ..add(const OcptOnSetTagsTypedEvent(text: ' Dog barking '))
      ..add(const OcptOnSetTagsTypedEvent(text: 'dog barking'));
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.tags.isNotEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(modeBloc.state.tags, hasLength(1));
    expect(modeBloc.state.tags.single.label, 'Dog barking');
    expect(modeBloc.state.tags.single.family, OcptTakeTagFamily.other);
  });

  test("a tag is taken off by its id, and by its key", () async {
    final (modeBloc, bloc, takeId) = await buildLoaded();
    bloc.add(OcptOnSetTagsOpenedEvent(takeId: takeId));
    await waitFor<OcptOnSetTagsState>(bloc, (state) => state.openedTakeId == takeId);
    bloc
      ..add(OcptOnSetTagsChoiceSelectedEvent(choice: phrase('framing')))
      ..add(OcptOnSetTagsChoiceSelectedEvent(choice: phrase('blur')));
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.tags.length == 2);

    bloc.add(OcptOnSetTagsRemovedEvent(tagId: modeBloc.state.tags.first.id));
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.tags.length == 1);
    final left = modeBloc.state.tags.single;
    bloc.add(OcptOnSetTagsKeyRemovedEvent(key: left.key));
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.tags.isEmpty);

    expect(await harness.readTakes(), isNotEmpty);
  });

  test("the sheet stays on the ready take when the last take of the shot is deleted", () async {
    final (modeBloc, bloc, takeId) = await buildLoaded();
    bloc.add(OcptOnSetTagsOpenedEvent(takeId: takeId));
    await waitFor<OcptOnSetTagsState>(bloc, (state) => state.openedTakeId == takeId);

    await harness.projectsManager.onSetService
        .deleteTake(database: harness.database, takeId: takeId)
        .okOrFail;
    await modeBloc.reload({OcptOnSetReloadScope.onSet});
    await Future<void>.delayed(const Duration(milliseconds: 100));

    // The shot is back to its ready first take, which has the same id: the sheet is about it.
    expect(bloc.state.openedTakeId, takeId);
    expect(modeBloc.state.takesOf(modeBloc.state.liveShot!.id), isEmpty);
    expect(modeBloc.state.pendingTakeFor(takeId), isNotNull);
  });

  test("the sheet closes when its take is gone and the shot still has another", () async {
    final (modeBloc, bloc, _) = await buildLoaded();
    final shotId = modeBloc.state.liveShot!.id;
    final secondId = await harness.seedTake(modeBloc.state.selectedDayId!, shotId);
    await modeBloc.reload({OcptOnSetReloadScope.onSet});
    bloc.add(OcptOnSetTagsOpenedEvent(takeId: secondId));
    await waitFor<OcptOnSetTagsState>(bloc, (state) => state.openedTakeId == secondId);

    await harness.projectsManager.onSetService
        .deleteTake(database: harness.database, takeId: secondId)
        .okOrFail;
    await modeBloc.reload({OcptOnSetReloadScope.onSet});

    await waitFor<OcptOnSetTagsState>(bloc, (state) => state.openedTakeId == null);
  });
}
