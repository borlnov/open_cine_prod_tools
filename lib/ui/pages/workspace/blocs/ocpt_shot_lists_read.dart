// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:meta/meta.dart' show useResult;
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_screenplay_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_list_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_storyboard_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_episode.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_list_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_panel.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_scene_display_number.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';

/// What a mode that reads the whole project's shots reads in one go: the project's live episodes,
/// each one's own shot list in the same order, and the image path of every shot's first storyboard
/// panel, keyed by shot id (a shot whose first panel has no image has no entry), and all of a
/// shot's panels that have an image, in their order (a shot with none has no entry).
typedef OcptShotListsRead = ({
  List<OcptEpisode> episodes,
  List<OcptShotListSnapshot> shotLists,
  Map<String, String> storyboardThumbnailPathByShotId,
  Map<String, List<OcptStoryboardPanel>> storyboardPanelsByShotId,
});

/// Read every live episode's own whole shot list, in the same order — a mode reading across the
/// whole project rather than one screenplay (`docs/adr/0019`): a shooting day belongs to no
/// episode, and regularly places shots of more than one.
///
/// The episodes are read through [screenplayService] (never through [shotListService], which
/// `OcptScreenplayService` already depends on), each with its own number from
/// `ocptEpisodePrefixNumberOf` (null on a single-episode project), and answered alongside their
/// shot lists: a second read right after could disagree with this one if an episode was renamed or
/// reordered in between. Each episode's storyboard is read right after its shot list, and only the
/// first panel's image of every shot is kept: it is what a shot row draws as its thumbnail.
/// Answers the first failure met in place of the episodes and their shot lists.
@useResult
Future<OcptDatabaseResult<OcptShotListsRead>> ocptReadShotLists({
  required OcptOpenProjectModel project,
  required OcptScreenplayService screenplayService,
  required OcptShotListService shotListService,
  required OcptStoryboardService storyboardService,
}) async {
  final database = project.database;
  final episodesRead = await screenplayService.loadEpisodes(database: database);
  if (episodesRead.isError) {
    return OcptDatabaseResult(status: episodesRead.status, extraInfo: episodesRead.extraInfo);
  }

  final episodes = episodesRead.value!;
  final shotLists = <OcptShotListSnapshot>[];
  final thumbnailPathByShotId = <String, String>{};
  final panelsByShotId = <String, List<OcptStoryboardPanel>>{};
  for (final episode in episodes) {
    final shotListRead = await shotListService.loadShotList(
      database: database,
      screenplayId: episode.id,
      episodeNumber: ocptEpisodePrefixNumberOf(episodes: episodes, screenplayId: episode.id),
    );
    if (shotListRead.isError) {
      return OcptDatabaseResult(status: shotListRead.status, extraInfo: shotListRead.extraInfo);
    }

    shotLists.add(shotListRead.value!);

    final storyboardRead = await storyboardService.loadStoryboard(
      database: database,
      screenplayId: episode.id,
    );
    if (storyboardRead.isError) {
      return OcptDatabaseResult(status: storyboardRead.status, extraInfo: storyboardRead.extraInfo);
    }

    for (final entry in storyboardRead.value!.panelsByShotId.entries) {
      final imagePath = entry.value.firstOrNull?.imagePath;
      if (imagePath != null) {
        thumbnailPathByShotId[entry.key] = imagePath;
      }

      final panels = [
        for (final panel in entry.value)
          if (panel.imagePath != null) panel,
      ];
      if (panels.isNotEmpty) {
        panelsByShotId[entry.key] = panels;
      }
    }
  }

  return OcptDatabaseResult(
    status: OcptDatabaseStatus.ok,
    value: (
      episodes: episodes,
      shotLists: shotLists,
      storyboardThumbnailPathByShotId: thumbnailPathByShotId,
      storyboardPanelsByShotId: panelsByShotId,
    ),
  );
}
