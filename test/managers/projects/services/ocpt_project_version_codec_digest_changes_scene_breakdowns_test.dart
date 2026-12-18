// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_version_codec.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_version_payload.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_scene_status.dart';

import 'ocpt_project_version_codec_test_doubles.dart';

/// Run the tests of the project version codec digest changes scene breakdowns.
void main() {
  // The codec logs through appLogger(), which requires a global manager instance to be set; merely
  // accessing it creates the (otherwise unused) singleton.
  setUpAll(() => OcptGlobalManager.instance);

  const codec = OcptProjectVersionCodec(logger: SilentLogger());

  group('OcptProjectVersionCodec contentDigest', () {
    test("changes when a scene breakdown's status changes", () {
      final payload = buildRichPayload();
      final marked = OcptProjectVersionPayload(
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
        recordingDevices: payload.recordingDevices,
        recordingInputs: payload.recordingInputs,
        mediaCards: payload.mediaCards,
        onSetSettings: payload.onSetSettings,
        mediaLoads: payload.mediaLoads,
        takeMedia: payload.takeMedia,
        takeScenes: payload.takeScenes,
        takeTags: payload.takeTags,
        onSetNotes: payload.onSetNotes,
        assets: payload.assets,
        breakdownTags: payload.breakdownTags,
        sceneBreakdowns: [
          payload.sceneBreakdowns.first.copyWith(status: OcptBreakdownSceneStatus.done),
          ...payload.sceneBreakdowns.skip(1),
        ],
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

      expect(codec.contentDigest(payload), isNot(codec.contentDigest(marked)));
    });
  });
}
