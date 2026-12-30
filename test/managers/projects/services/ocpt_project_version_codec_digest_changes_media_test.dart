// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_version_codec.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_version_payload.dart';
import 'package:open_cine_prod_tools/types/ocpt_mic_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

import 'ocpt_project_version_codec_test_doubles.dart';

/// Get [payload] with the given recording-device tables swapped in, the rest kept.
OcptProjectVersionPayload _withMedia(
  OcptProjectVersionPayload payload, {
  List<OcptRecordingDeviceRow>? devices,
  List<OcptMediaLoadRow>? loads,
  List<OcptRecordingInputRow>? inputs,
  List<OcptTakeMediaRow>? lines,
  List<OcptMediaCardRow>? cards,
  List<OcptOnSetSettingsRow>? settings,
}) => OcptProjectVersionPayload(
  screenplays: payload.screenplays,
  scenes: payload.scenes,
  shots: payload.shots,
  shotCharacters: payload.shotCharacters,
  shotCoverages: payload.shotCoverages,
  people: payload.people,
  personPositions: payload.personPositions,
  personSkills: payload.personSkills,
  personUnavailabilities: payload.personUnavailabilities,
  roles: payload.roles,
  roleEpisodes: payload.roleEpisodes,
  locations: payload.locations,
  locationAvailabilities: payload.locationAvailabilities,
  sets: payload.sets,
  sceneSets: payload.sceneSets,
  elements: payload.elements,
  sceneElements: payload.sceneElements,
  roleElements: payload.roleElements,
  roleCandidates: payload.roleCandidates,
  budgetAccounts: payload.budgetAccounts,
  budgetLines: payload.budgetLines,
  budgetEntries: payload.budgetEntries,
  budgetCommitments: payload.budgetCommitments,
  budgetResources: payload.budgetResources,
  budgetMileageRates: payload.budgetMileageRates,
  budgetRevenues: payload.budgetRevenues,
  budgetShares: payload.budgetShares,
  budgetAllowances: payload.budgetAllowances,
  storyboardPanels: payload.storyboardPanels,
  storyboardAnnotations: payload.storyboardAnnotations,
  floorPlanSets: payload.floorPlanSets,
  floorPlanSymbols: payload.floorPlanSymbols,
  floorPlanArrows: payload.floorPlanArrows,
  takes: payload.takes,
  recordingDevices: devices ?? payload.recordingDevices,
  recordingInputs: inputs ?? payload.recordingInputs,
  mediaCards: cards ?? payload.mediaCards,
  onSetSettings: settings ?? payload.onSetSettings,
  mediaLoads: loads ?? payload.mediaLoads,
  takeMedia: lines ?? payload.takeMedia,
  takeScenes: payload.takeScenes,
  takeTags: payload.takeTags,
  onSetNotes: payload.onSetNotes,
  milestones: payload.milestones,
  tasks: payload.tasks,
  taskAssignees: payload.taskAssignees,
  assets: payload.assets,
  breakdownTags: payload.breakdownTags,
  sceneBreakdowns: payload.sceneBreakdowns,
  shootingDays: payload.shootingDays,
  shootingSlots: payload.shootingSlots,
  shootingSlotCrew: payload.shootingSlotCrew,
  shootingSlotCast: payload.shootingSlotCast,
  shootingDayBlocks: payload.shootingDayBlocks,
  shootingSlotGuests: payload.shootingSlotGuests,
  shootingDayEvents: payload.shootingDayEvents,
  projectDictionaryWords: payload.projectDictionaryWords,
  rowFieldVersions: payload.rowFieldVersions,
  pageSetup: payload.pageSetup,
  settingsJson: payload.settingsJson,
  currencyCode: payload.currencyCode,
  minimumRestMinutes: payload.minimumRestMinutes,
  screenplayLanguage: payload.screenplayLanguage,
  shootingBlockCandidates: payload.shootingBlockCandidates,
  defaultVatRateBasisPoints: payload.defaultVatRateBasisPoints,
  mealPriceCents: payload.mealPriceCents,
  snackPriceCents: payload.snackPriceCents,
  isBudgetSimplified: payload.isBudgetSimplified,
);

/// Run the tests of the project version codec digest changes of the recording devices.
void main() {
  // The codec logs through appLogger(), which requires a global manager instance to be set; merely
  // accessing it creates the (otherwise unused) singleton.
  setUpAll(() => OcptGlobalManager.instance);

  const codec = OcptProjectVersionCodec(logger: SilentLogger());

  group('OcptProjectVersionCodec contentDigest', () {
    test("changes when a device, a microphone, a reel or a line of a take changes", () {
      final payload = buildRichPayload();
      OcptProjectVersionPayload withMedia({
        List<OcptRecordingDeviceRow>? devices,
        List<OcptMediaLoadRow>? loads,
        List<OcptRecordingInputRow>? inputs,
        List<OcptTakeMediaRow>? lines,
        List<OcptMediaCardRow>? cards,
        List<OcptOnSetSettingsRow>? settings,
      }) => _withMedia(
        payload,
        devices: devices,
        loads: loads,
        inputs: inputs,
        lines: lines,
        cards: cards,
        settings: settings,
      );

      final digest = codec.contentDigest(payload);

      expect(digest, isNot(codec.contentDigest(withMedia(devices: const []))));
      expect(digest, isNot(codec.contentDigest(withMedia(loads: const []))));
      expect(digest, isNot(codec.contentDigest(withMedia(lines: const []))));
      final line = payload.takeMedia.first;
      for (final changed in [
        line.copyWith(fileNumber: "C099"),
        line.copyWith(isVerified: !line.isVerified),
        line.copyWith(verdict: OcptTakeVerdict.noGood),
        line.copyWith(lens: "50 mm"),
        line.copyWith(loadId: const drift.Value(null)),
        line.copyWith(elementId: const drift.Value(null)),
        line.copyWith(isDeleted: true),
      ]) {
        expect(
          codec.contentDigest(withMedia(lines: [changed, ...payload.takeMedia.skip(1)])),
          isNot(digest),
        );
      }
      final device = payload.recordingDevices.first;
      expect(
        codec.contentDigest(
          withMedia(
            devices: [
              device.copyWith(label: "Q"),
              ...payload.recordingDevices.skip(1),
            ],
          ),
        ),
        isNot(digest),
      );
      final load = payload.mediaLoads.first;
      expect(
        codec.contentDigest(
          withMedia(
            loads: [
              load.copyWith(label: "A099"),
              ...payload.mediaLoads.skip(1),
            ],
          ),
        ),
        isNot(digest),
      );
      final input = payload.recordingInputs.first;
      for (final changed in [
        input.copyWith(label: "Perche"),
        input.copyWith(kind: OcptMicKind.plant),
        input.copyWith(roleId: const drift.Value("role-1")),
        input.copyWith(isDeleted: true),
      ]) {
        expect(
          codec.contentDigest(withMedia(inputs: [changed, ...payload.recordingInputs.skip(1)])),
          isNot(digest),
        );
      }
    });

    test("changes when a card, the option to track them or the offload of a reel changes", () {
      final payload = buildRichPayload();
      OcptProjectVersionPayload withMedia({
        List<OcptMediaLoadRow>? loads,
        List<OcptMediaCardRow>? cards,
        List<OcptOnSetSettingsRow>? settings,
      }) => _withMedia(payload, loads: loads, cards: cards, settings: settings);

      final digest = codec.contentDigest(payload);

      expect(digest, isNot(codec.contentDigest(withMedia(cards: const []))));
      expect(digest, isNot(codec.contentDigest(withMedia(settings: const []))));
      final card = payload.mediaCards.first;
      for (final changed in [
        card.copyWith(label: "Carte 9"),
        card.copyWith(kind: OcptRecordingDeviceKind.soundRecorder),
        card.copyWith(sortKey: "b0"),
        card.copyWith(isDeleted: true),
      ]) {
        expect(
          codec.contentDigest(withMedia(cards: [changed, ...payload.mediaCards.skip(1)])),
          isNot(digest),
        );
      }
      final settings = payload.onSetSettings.first;
      expect(
        codec.contentDigest(
          withMedia(
            settings: [settings.copyWith(tracksMediaOffload: !settings.tracksMediaOffload)],
          ),
        ),
        isNot(digest),
      );
      final load = payload.mediaLoads.first;
      for (final changed in [
        load.copyWith(cardId: const drift.Value("card-2")),
        load.copyWith(offloadedAt: const drift.Value(null)),
        load.copyWith(offloadedBy: "Marc"),
        load.copyWith(backupCount: 1),
      ]) {
        expect(
          codec.contentDigest(withMedia(loads: [changed, ...payload.mediaLoads.skip(1)])),
          isNot(digest),
        );
      }
    });
  });
}
