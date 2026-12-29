// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_version_codec.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_version_payload.dart';

import 'ocpt_project_version_codec_test_doubles.dart';

/// Run the tests of the stability of the project version codec's digest.
void main() {
  // The codec logs through appLogger(), which requires a global manager instance to be set; merely
  // accessing it creates the (otherwise unused) singleton.
  setUpAll(() => OcptGlobalManager.instance);

  const codec = OcptProjectVersionCodec(logger: SilentLogger());

  group('OcptProjectVersionCodec contentDigest', () {
    test('is stable across two captures of the same unchanged state', () {
      expect(codec.contentDigest(buildRichPayload()), codec.contentDigest(buildRichPayload()));
    });

    test('is insensitive to the order SQLite happened to return rows in', () {
      final payload = buildRichPayload();
      final reordered = OcptProjectVersionPayload(
        screenplays: payload.screenplays.reversed.toList(),
        scenes: payload.scenes.reversed.toList(),
        shots: payload.shots.reversed.toList(),
        shotCharacters: payload.shotCharacters.reversed.toList(),
        shotCoverages: payload.shotCoverages.reversed.toList(),
        people: payload.people.reversed.toList(),
        personPositions: payload.personPositions.reversed.toList(),
        personSkills: payload.personSkills.reversed.toList(),
        personUnavailabilities: payload.personUnavailabilities.reversed.toList(),
        roles: payload.roles.reversed.toList(),
        roleEpisodes: payload.roleEpisodes.reversed.toList(),
        locations: payload.locations.reversed.toList(),
        locationAvailabilities: payload.locationAvailabilities.reversed.toList(),
        sets: payload.sets.reversed.toList(),
        sceneSets: payload.sceneSets.reversed.toList(),
        elements: payload.elements.reversed.toList(),
        sceneElements: payload.sceneElements.reversed.toList(),
        roleElements: payload.roleElements.reversed.toList(),
        roleCandidates: payload.roleCandidates.reversed.toList(),
        budgetAccounts: payload.budgetAccounts.reversed.toList(),
        budgetLines: payload.budgetLines.reversed.toList(),
        budgetEntries: payload.budgetEntries.reversed.toList(),
        budgetCommitments: payload.budgetCommitments.reversed.toList(),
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
        milestones: payload.milestones.reversed.toList(),
        tasks: payload.tasks.reversed.toList(),
        taskAssignees: payload.taskAssignees.reversed.toList(),
        assets: payload.assets.reversed.toList(),
        breakdownTags: payload.breakdownTags.reversed.toList(),
        sceneBreakdowns: payload.sceneBreakdowns.reversed.toList(),
        shootingDays: payload.shootingDays.reversed.toList(),
        shootingSlots: payload.shootingSlots.reversed.toList(),
        shootingSlotCrew: payload.shootingSlotCrew.reversed.toList(),
        shootingSlotCast: payload.shootingSlotCast.reversed.toList(),
        shootingDayBlocks: payload.shootingDayBlocks.reversed.toList(),
        shootingSlotGuests: payload.shootingSlotGuests.reversed.toList(),
        shootingDayEvents: payload.shootingDayEvents.reversed.toList(),
        projectDictionaryWords: payload.projectDictionaryWords.reversed.toList(),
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

      expect(codec.contentDigest(payload), codec.contentDigest(reordered));
    });

    test('ignores rowFieldVersions: the per-column stamps play no part in the content', () {
      final payload = buildRichPayload();
      final withDifferentStamps = OcptProjectVersionPayload(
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
        rowFieldVersions: const [
          OcptRowFieldVersionRow(
            targetTableName: "shots",
            rowId: "shot-1",
            columnName: "framing",
            version: 99,
            deviceId: "device-9",
          ),
        ],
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

      expect(codec.contentDigest(payload), codec.contentDigest(withDifferentStamps));
    });

    test('ignores the page margins: only the page format is project content', () {
      final payload = buildRichPayload();
      final withDifferentMargins = OcptProjectVersionPayload(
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
        pageSetup: OcptPageSetup(
          format: payload.pageSetup.format,
          margins: const FountainPageMargins(
            leftInches: 2,
            rightInches: 2,
            topInches: 2,
            bottomInches: 2,
          ),
        ),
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

      expect(codec.contentDigest(payload), codec.contentDigest(withDifferentMargins));
    });
  });
}
