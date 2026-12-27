// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// Run the tests of the writes of the body of a camera by the devices bloc.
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

  /// Create an element called [name], returning its id.
  Future<String> seedElement(
    String name, {
    OcptElementCategory category = OcptElementCategory.camera,
    bool isReturned = false,
  }) async {
    final id = await harness.projectsManager.elementsService
        .createElement(
          database: harness.database,
          name: name,
          category: category,
          sourceKind: OcptElementSourceKind.rented,
        )
        .valueOrFail;
    if (isReturned) {
      await harness.projectsManager.elementsService
          .updateElement(database: harness.database, elementId: id, isReturned: const Value(true))
          .okOrFail;
    }

    return id;
  }

  /// Read the live elements back.
  Future<List<OcptElement>> readElements() => harness.projectsManager.elementsService
      .loadElements(database: harness.database, projectFilePath: '/projects/test.ocpt')
      .valueOrFail;

  /// Seed a day whose first shot is being shot with [takeCount] takes, and build the loaded blocs.
  Future<({OcptOnSetBloc mode, OcptOnSetMediaBloc media, List<String> takeIds, String cameraId})>
  buildLoaded({int takeCount = 1}) async {
    final shotIds = await harness.seedShots(1);
    final dayId = await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    await harness.designate(dayId, shotIds.first);
    final takeIds = <String>[];
    for (var index = 0; index < takeCount; index++) {
      takeIds.add(await harness.seedTake(dayId, shotIds.first));
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    final mode = OcptOnSetBloc(
      projectsManager: harness.projectsManager,
      propertiesManager: harness.propertiesManager,
      routerManager: harness.routerManager,
    );
    addTearDown(mode.close);
    await waitFor<OcptOnSetState>(
      mode,
      (state) => !state.isLoading && (takeCount > 0 || state.pendingTake != null),
    );
    final media = OcptOnSetMediaBloc(modeBloc: mode, projectsManager: harness.projectsManager);
    addTearDown(media.close);
    final id = takeIds.isEmpty ? mode.state.pendingTake!.take.id : takeIds.first;
    final cameraId = mode.state.mediaForTake(id).camerasOf(id).single.id;

    return (mode: mode, media: media, takeIds: takeIds, cameraId: cameraId);
  }

  test('writes the body on that take alone, numbers unchanged, and later takes carry it', () async {
    final bodyId = await seedElement('Alexa');
    final loaded = await buildLoaded(takeCount: 2);
    final [first, second] = loaded.takeIds;
    String numberOf(String takeId) =>
        loaded.mode.state.media.lineOf(takeId, loaded.cameraId)!.fileNumber;
    final numbers = [numberOf(first), numberOf(second)];

    loaded.media.add(
      OcptOnSetMediaCameraBodySetEvent(
        takeId: second,
        deviceId: loaded.cameraId,
        elementId: bodyId,
      ),
    );
    await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.media.lineOf(second, loaded.cameraId)?.elementId == bodyId,
    );

    expect(loaded.mode.state.media.lineOf(first, loaded.cameraId)!.elementId, isNull);
    expect([numberOf(first), numberOf(second)], numbers);
    final shotId = loaded.mode.state.takeById(second)!.shotId!;
    final dayId = loaded.mode.state.takeById(second)!.shootingDayId;
    final third = await harness.seedTake(dayId, shotId);
    final media = await harness.projectsManager.onSetMediaService
        .loadMedia(database: harness.database)
        .valueOrFail;
    expect(media.lineOf(third, loaded.cameraId)!.elementId, bodyId);
    expect(media.lineOf(first, loaded.cameraId)!.elementId, isNull);
  });

  test('takes the pending take along when the body is the first gesture', () async {
    final bodyId = await seedElement('Alexa');
    final loaded = await buildLoaded(takeCount: 0);
    final takeId = loaded.mode.state.pendingTake!.take.id;
    final number = loaded.mode.state.pendingTake!.media.lineOf(takeId, loaded.cameraId)!.fileNumber;

    loaded.media.add(
      OcptOnSetMediaCameraBodySetEvent(
        takeId: takeId,
        deviceId: loaded.cameraId,
        elementId: bodyId,
      ),
    );
    await waitFor<OcptOnSetState>(loaded.mode, (state) => state.media.lines.isNotEmpty);

    expect(await harness.readTakes(), hasLength(1));
    final line = loaded.mode.state.media.lineOf(takeId, loaded.cameraId)!;
    expect(line.elementId, bodyId);
    expect(line.fileNumber, number);
  });

  test('creates an owned camera element for a new name and mounts it', () async {
    final loaded = await buildLoaded(takeCount: 0);
    final takeId = loaded.mode.state.pendingTake!.take.id;

    loaded.media.add(
      OcptOnSetMediaCameraBodyCreatedEvent(
        takeId: takeId,
        deviceId: loaded.cameraId,
        name: '  Venice  ',
      ),
    );
    final state = await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.elements.isNotEmpty && state.media.lines.isNotEmpty,
    );

    final element = (await readElements()).single;
    expect(element.name, 'Venice');
    expect(element.category, OcptElementCategory.camera);
    expect(element.sourceKind, OcptElementSourceKind.owned);
    expect(state.media.lineOf(takeId, loaded.cameraId)!.elementId, element.id);
  });

  test('mounts the camera already called so instead of creating a second one', () async {
    await seedElement('Alexa', isReturned: true);
    final kept = await seedElement('alexa');
    final loaded = await buildLoaded();

    loaded.media.add(
      OcptOnSetMediaCameraBodyCreatedEvent(
        takeId: loaded.takeIds.first,
        deviceId: loaded.cameraId,
        name: ' ALEXA ',
      ),
    );
    await waitFor<OcptOnSetState>(
      loaded.mode,
      (state) => state.media.lineOf(loaded.takeIds.first, loaded.cameraId)?.elementId == kept,
    );

    expect(await readElements(), hasLength(2));
  });

  test('takes the body off with no element', () async {
    final bodyId = await seedElement('Alexa');
    final loaded = await buildLoaded();
    final takeId = loaded.takeIds.first;
    for (final elementId in [bodyId, null]) {
      loaded.media.add(
        OcptOnSetMediaCameraBodySetEvent(
          takeId: takeId,
          deviceId: loaded.cameraId,
          elementId: elementId,
        ),
      );
      await waitFor<OcptOnSetState>(
        loaded.mode,
        (state) => state.media.lineOf(takeId, loaded.cameraId)?.elementId == elementId,
      );
    }
  });

  test('leaves no element behind when there is no line to mount it on', () async {
    final loaded = await buildLoaded();

    final outcome = await harness.projectsManager.onSetMediaService.mountNewCameraBody(
      database: harness.database,
      takeId: loaded.takeIds.first,
      deviceId: 'no-such-camera',
      create: () => harness.projectsManager.elementsService.createElement(
        database: harness.database,
        name: 'Venice',
        category: OcptElementCategory.camera,
        sourceKind: OcptElementSourceKind.owned,
      ),
    );

    expect(outcome.isError, isTrue);
    expect(await readElements(), isEmpty);
  });
}
