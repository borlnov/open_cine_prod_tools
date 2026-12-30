// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_version_codec.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_version_payload.dart';

import 'ocpt_project_version_codec_test_doubles.dart';

/// Run the tests of the project version codec digest changes budget estimates.
void main() {
  // The codec logs through appLogger(), which requires a global manager instance to be set; merely
  // accessing it creates the (otherwise unused) singleton.
  setUpAll(() => OcptGlobalManager.instance);

  const codec = OcptProjectVersionCodec(logger: SilentLogger());

  group('OcptProjectVersionCodec contentDigest', () {
    test("changes when a budget poste's estimate to complete changes", () {
      final payload = buildRichPayload();
      final adjusted = OcptProjectVersionPayload(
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
        budgetAccounts: [
          payload.budgetAccounts.first.copyWith(estimateToCompleteCents: const drift.Value(90000)),
          payload.budgetAccounts.last,
        ],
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
        defaultVatRateBasisPoints: payload.defaultVatRateBasisPoints,
        mealPriceCents: payload.mealPriceCents,
        snackPriceCents: payload.snackPriceCents,
        isBudgetSimplified: payload.isBudgetSimplified,
        roleCandidates: payload.roleCandidates,
        shootingBlockCandidates: payload.shootingBlockCandidates,
      );

      // Two projects agreeing on every quote line but disagreeing on what a human now expects an
      // account to end up costing are not the same project: a digest that left the column out would
      // let the working-copy card claim no drift after a real cost report's own adjustment.
      expect(codec.contentDigest(payload), isNot(codec.contentDigest(adjusted)));
    });

    test('changes when a budget account is renamed', () {
      final payload = buildRichPayload();
      final renamed = OcptProjectVersionPayload(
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
        budgetAccounts: [
          payload.budgetAccounts.first.copyWith(label: "Personnel technique"),
          payload.budgetAccounts.last,
        ],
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
        defaultVatRateBasisPoints: payload.defaultVatRateBasisPoints,
        mealPriceCents: payload.mealPriceCents,
        snackPriceCents: payload.snackPriceCents,
        isBudgetSimplified: payload.isBudgetSimplified,
        roleCandidates: payload.roleCandidates,
        shootingBlockCandidates: payload.shootingBlockCandidates,
      );

      // A digest that left the budget out would let the working-copy card claim no drift after an
      // afternoon spent building the quote.
      expect(codec.contentDigest(payload), isNot(codec.contentDigest(renamed)));
    });
  });
}
