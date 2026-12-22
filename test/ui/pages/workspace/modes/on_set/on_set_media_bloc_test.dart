// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';

import 'on_set_scenarios_test_doubles.dart';

/// Run the tests of the scope of the sheet of the devices, which narrows it to one trade.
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

  /// Seed a day with a shot being shot and one take, and build the loaded mode and its devices
  /// bloc.
  Future<(OcptOnSetBloc, OcptOnSetMediaBloc, String)> buildLoaded() async {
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
    final bloc = OcptOnSetMediaBloc(modeBloc: modeBloc, projectsManager: harness.projectsManager);
    addTearDown(bloc.close);

    return (modeBloc, bloc, takeId);
  }

  test('the sheet opens on every device unless it is asked to narrow to one trade', () async {
    final (modeBloc, bloc, takeId) = await buildLoaded();

    bloc.add(OcptOnSetMediaSheetOpenedEvent(takeId: takeId));
    await waitFor<OcptOnSetMediaState>(bloc, (state) => state.sheetTakeId == takeId);
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.panel == OcptOnSetPanel.devices);

    expect(bloc.state.sheetScope, isNull);
  });

  test('opening narrowed, widening and closing set the scope and forget it', () async {
    final (modeBloc, bloc, takeId) = await buildLoaded();

    bloc.add(OcptOnSetMediaSheetOpenedEvent(takeId: takeId, scope: OcptRecordingDeviceKind.camera));
    await waitFor<OcptOnSetMediaState>(
      bloc,
      (state) => state.sheetScope == OcptRecordingDeviceKind.camera,
    );
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.panel == OcptOnSetPanel.devices);

    bloc.add(const OcptOnSetMediaSheetScopeWidenedEvent());
    await waitFor<OcptOnSetMediaState>(bloc, (state) => state.sheetScope == null);
    expect(bloc.state.sheetTakeId, takeId);

    bloc.add(
      OcptOnSetMediaSheetOpenedEvent(takeId: takeId, scope: OcptRecordingDeviceKind.soundRecorder),
    );
    await waitFor<OcptOnSetMediaState>(
      bloc,
      (state) => state.sheetScope == OcptRecordingDeviceKind.soundRecorder,
    );

    bloc.add(const OcptOnSetMediaSheetCloseRequestedEvent());
    await waitFor<OcptOnSetMediaState>(bloc, (state) => state.sheetTakeId == null);
    expect(bloc.state.sheetScope, isNull);
  });

  test('opening an already open sheet keeps the numbers corrected on it', () async {
    final (modeBloc, bloc, takeId) = await buildLoaded();
    bloc.add(OcptOnSetMediaSheetOpenedEvent(takeId: takeId));
    await waitFor<OcptOnSetMediaState>(bloc, (state) => state.sheetTakeId == takeId);
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.panel == OcptOnSetPanel.devices);
    final deviceId = modeBloc.state.media.linesOf(takeId).first.deviceId;

    bloc.add(
      OcptOnSetMediaNumberTypedEvent(takeId: takeId, deviceId: deviceId, fileNumber: 'C099'),
    );
    await waitFor<OcptOnSetMediaState>(bloc, (state) => state.corrections.isNotEmpty);

    bloc.add(OcptOnSetMediaSheetOpenedEvent(takeId: takeId, scope: OcptRecordingDeviceKind.camera));
    await waitFor<OcptOnSetMediaState>(
      bloc,
      (state) => state.sheetScope == OcptRecordingDeviceKind.camera,
    );

    expect(bloc.state.corrections, isNotEmpty);
    expect(bloc.state.sheetTakeId, takeId);
  });

  test('opening an already open sheet shows the devices panel again', () async {
    final (modeBloc, bloc, takeId) = await buildLoaded();
    bloc.add(OcptOnSetMediaSheetOpenedEvent(takeId: takeId));
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.panel == OcptOnSetPanel.devices);

    modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.devices));
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.panel != OcptOnSetPanel.devices);
    expect(bloc.state.sheetTakeId, takeId);

    bloc.add(OcptOnSetMediaSheetOpenedEvent(takeId: takeId, scope: OcptRecordingDeviceKind.camera));

    await waitFor<OcptOnSetState>(modeBloc, (state) => state.panel == OcptOnSetPanel.devices);
  });

  test('opening the sheet on another take asks first what the corrected numbers owe', () async {
    final shotIds = await harness.seedShots(1);
    final dayId = await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    await harness.designate(dayId, shotIds.first);
    final firstId = await harness.seedTake(dayId, shotIds.first);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final secondId = await harness.seedTake(dayId, shotIds.first);
    final modeBloc = OcptOnSetBloc(
      projectsManager: harness.projectsManager,
      propertiesManager: harness.propertiesManager,
      routerManager: harness.routerManager,
    );
    addTearDown(modeBloc.close);
    await waitFor<OcptOnSetState>(modeBloc, (state) => !state.isLoading);
    final bloc = OcptOnSetMediaBloc(modeBloc: modeBloc, projectsManager: harness.projectsManager);
    addTearDown(bloc.close);

    bloc.add(OcptOnSetMediaSheetOpenedEvent(takeId: firstId));
    await waitFor<OcptOnSetMediaState>(bloc, (state) => state.sheetTakeId == firstId);
    final deviceId = modeBloc.state.media.linesOf(firstId).first.deviceId;
    bloc.add(
      OcptOnSetMediaNumberTypedEvent(takeId: firstId, deviceId: deviceId, fileNumber: 'C099'),
    );
    await waitFor<OcptOnSetMediaState>(bloc, (state) => state.corrections.isNotEmpty);

    bloc.add(OcptOnSetMediaSheetOpenedEvent(takeId: secondId));
    await waitFor<OcptOnSetMediaState>(bloc, (state) => state.shiftQuestions.isNotEmpty);

    expect(bloc.state.sheetTakeId, firstId, reason: 'the sheet stays on the take being corrected');
    expect(bloc.state.corrections, isNotEmpty);
  });
}
