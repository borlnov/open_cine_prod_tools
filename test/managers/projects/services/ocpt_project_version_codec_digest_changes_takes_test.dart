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
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

import 'ocpt_project_version_codec_test_doubles.dart';

/// Run the tests of the project version codec digest changes of the takes.
void main() {
  // The codec logs through appLogger(), which requires a global manager instance to be set; merely
  // accessing it creates the (otherwise unused) singleton.
  setUpAll(() => OcptGlobalManager.instance);

  const codec = OcptProjectVersionCodec(logger: SilentLogger());

  group('OcptProjectVersionCodec contentDigest', () {
    test("changes when a take's verdict, circling or timing changes", () {
      final payload = buildRichPayload();
      final digest = codec.contentDigest(payload);
      final first = payload.takes.first;

      expect(digest, isNot(codec.contentDigest(_withTakes(payload, const []))));
      for (final changed in [
        first.copyWith(result: OcptTakeVerdict.noGood),
        first.copyWith(isCircled: !first.isCircled),
        first.copyWith(durationMs: const drift.Value(1)),
        first.copyWith(isDeleted: true),
        first.copyWith(kind: OcptTakeKind.soundOnly),
        first.copyWith(soundOnlyKind: const drift.Value(OcptSoundOnlyKind.effect)),
        first.copyWith(relatedTakeId: const drift.Value("take-2")),
        first.copyWith(locationId: const drift.Value("location-1")),
        first.copyWith(setId: const drift.Value("set-1")),
        first.copyWith(label: "Birds"),
      ]) {
        expect(
          codec.contentDigest(_withTakes(payload, [changed, ...payload.takes.skip(1)])),
          isNot(digest),
        );
      }
    });

    test("changes when a link between a take and a sequence changes", () {
      final payload = buildRichPayload();
      final first = payload.takeScenes.first;
      final digest = codec.contentDigest(payload);

      expect(payload.takeScenes, isNotEmpty);
      expect(
        codec.contentDigest(
          _withTakes(
            payload,
            payload.takes,
            scenes: [
              first.copyWith(isDeleted: !first.isDeleted),
              ...payload.takeScenes.skip(1),
            ],
          ),
        ),
        isNot(digest),
      );
      expect(
        codec.contentDigest(_withTakes(payload, payload.takes, scenes: const [])),
        isNot(digest),
      );
    });

    test("changes when a tag on a take changes", () {
      final payload = buildRichPayload();
      final first = payload.takeTags.first;
      final digest = codec.contentDigest(payload);

      expect(payload.takeTags, isNotEmpty);
      for (final tags in [
        [first.copyWith(isDeleted: !first.isDeleted), ...payload.takeTags.skip(1)],
        [first.copyWith(phraseKey: "framing"), ...payload.takeTags.skip(1)],
        [first.copyWith(label: "Blurry"), ...payload.takeTags.skip(1)],
        [first.copyWith(family: OcptTakeTagFamily.sound), ...payload.takeTags.skip(1)],
        [first.copyWith(deviceId: const drift.Value("device-b")), ...payload.takeTags.skip(1)],
        [first.copyWith(roleId: const drift.Value("role-1")), ...payload.takeTags.skip(1)],
        [first.copyWith(inputId: const drift.Value("input-2")), ...payload.takeTags.skip(1)],
        [first.copyWith(createdAt: DateTime.utc(2026)), ...payload.takeTags.skip(1)],
        const <OcptTakeTagRow>[],
      ]) {
        expect(codec.contentDigest(_withTakes(payload, payload.takes, tags: tags)), isNot(digest));
      }
    });

    test("changes when a continuity note changes", () {
      final payload = buildRichPayload();
      final first = payload.onSetNotes.first;
      final digest = codec.contentDigest(payload);

      expect(payload.onSetNotes, isNotEmpty);
      for (final notes in [
        [first.copyWith(isDeleted: !first.isDeleted), ...payload.onSetNotes.skip(1)],
        [first.copyWith(body: "Another text"), ...payload.onSetNotes.skip(1)],
        [first.copyWith(topic: OcptOnSetTopic.axis), ...payload.onSetNotes.skip(1)],
        [first.copyWith(roleId: const drift.Value("role-1")), ...payload.onSetNotes.skip(1)],
        [first.copyWith(shotId: const drift.Value("shot-1")), ...payload.onSetNotes.skip(1)],
        [first.copyWith(sceneId: const drift.Value("scene-2")), ...payload.onSetNotes.skip(1)],
        [first.copyWith(sortKey: "zz"), ...payload.onSetNotes.skip(1)],
        [first.copyWith(createdAt: DateTime.utc(2026)), ...payload.onSetNotes.skip(1)],
        const <OcptOnSetNoteRow>[],
      ]) {
        expect(
          codec.contentDigest(_withTakes(payload, payload.takes, notes: notes)),
          isNot(digest),
        );
      }
    });
  });
}

/// Copy [payload] with its takes, its links to sequences when [scenes] is given, its tags when
/// [tags] is and its continuity notes when [notes] is.
OcptProjectVersionPayload _withTakes(
  OcptProjectVersionPayload payload,
  List<OcptTakeRow> takes, {
  List<OcptTakeSceneRow>? scenes,
  List<OcptTakeTagRow>? tags,
  List<OcptOnSetNoteRow>? notes,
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
  takes: takes,
  recordingDevices: payload.recordingDevices,
  recordingInputs: payload.recordingInputs,
  mediaCards: payload.mediaCards,
  onSetSettings: payload.onSetSettings,
  mediaLoads: payload.mediaLoads,
  takeMedia: payload.takeMedia,
  takeScenes: scenes ?? payload.takeScenes,
  takeTags: tags ?? payload.takeTags,
  onSetNotes: notes ?? payload.onSetNotes,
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
