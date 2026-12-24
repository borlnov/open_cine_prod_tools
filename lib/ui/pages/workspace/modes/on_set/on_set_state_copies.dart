// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_active_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/ocpt_episode.dart';
import 'package:open_cine_prod_tools/models/ocpt_floor_plan_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_note.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_photo.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_places.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_schedule_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_list_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_tag.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_pending_take.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_prep_segment.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_selection_cause.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';

/// The named copies of an `OcptOnSetState`: each one is a change the bloc makes, spelled out with
/// every field the change affects.
extension OcptOnSetStateCopiesExtension on OcptOnSetState {
  /// Copy this state as loaded from the open project: everything read, the day chosen and nothing
  /// looked at.
  OcptOnSetState copyToLoaded({
    required String title,
    required bool isReadOnly,
    required OcptScheduleSnapshot schedule,
    required List<OcptShotListSnapshot> shotLists,
    required List<OcptEpisode> episodes,
    required Map<String, String> storyboardThumbnailPathByShotId,
    required Map<String, List<String>> storyboardPanelPathsByShotId,
    List<OcptFloorPlanSnapshot> floorPlans = const [],
    List<OcptElement> elements = const [],
    required Map<String, OcptActiveShot> activeShots,
    required Map<String, List<OcptTake>> takesByShotId,
    required List<OcptTake> soundOnlyTakes,
    required OcptOnSetPlaces places,
    List<OcptTakeTag> tags = const [],
    required OcptOnSetMedia media,
    List<OcptOnSetNote> notes = const [],
    List<OcptOnSetPhoto> photos = const [],
    String projectFilePath = "",
    Map<String, String> scriptTexts = const {},
    OcptPageSetup pageSetup = const OcptPageSetup.standard(),
    required String? selectedDayId,
    required OcptOnSetTextSize textSize,
    required OcptOnSetRole role,
  }) => copyWith(
    isLoading: false,
    title: title,
    isReadOnly: isReadOnly,
    schedule: schedule,
    shotLists: shotLists,
    episodes: episodes,
    storyboardThumbnailPathByShotId: storyboardThumbnailPathByShotId,
    storyboardPanelPathsByShotId: storyboardPanelPathsByShotId,
    floorPlans: floorPlans,
    elements: elements,
    activeShots: activeShots,
    takesByShotId: takesByShotId,
    soundOnlyTakes: soundOnlyTakes,
    places: places,
    tags: tags,
    media: media,
    notes: notes,
    photos: photos,
    projectFilePath: projectFilePath,
    scriptTexts: scriptTexts,
    pageSetup: pageSetup,
    selectedDayId: selectedDayId,
    forceSelectedDayIdValue: true,
    forceConsultedShotIdValue: true,
    textSize: textSize,
    role: role,
    reloadEpoch: reloadEpoch + 1,
    selectionEpoch: selectionEpoch + 1,
    selectionCause: OcptOnSetSelectionCause.load,
  );

  /// Copy this state as loaded when no project is open: nothing to follow.
  OcptOnSetState copyToLoadedWithoutProject({
    required OcptOnSetTextSize textSize,
    required OcptOnSetRole role,
  }) => copyWith(
    isLoading: false,
    forceSelectedDayIdValue: true,
    forceConsultedShotIdValue: true,
    textSize: textSize,
    role: role,
    reloadEpoch: reloadEpoch + 1,
    selectionEpoch: selectionEpoch + 1,
    selectionCause: OcptOnSetSelectionCause.load,
  );

  /// Copy this state with the schedule and the shot lists a reload read, each given part
  /// replacing its counterpart.
  ///
  /// The day gives way to [replacementDayId] when [isDayDropped], and only then; the shot looked at
  /// goes when [isConsultedShotDropped]. Dropping either moves the selection with the cause
  /// [OcptOnSetSelectionCause.dropped].
  OcptOnSetState copyWithReloadedPlan({
    required OcptScheduleSnapshot? schedule,
    required List<OcptShotListSnapshot>? shotLists,
    required List<OcptEpisode>? episodes,
    required Map<String, String>? storyboardThumbnailPathByShotId,
    required Map<String, List<String>>? storyboardPanelPathsByShotId,
    List<OcptFloorPlanSnapshot>? floorPlans,
    List<OcptElement>? elements,
    Map<String, String>? scriptTexts,
    OcptPageSetup? pageSetup,
    required String? replacementDayId,
    required bool isDayDropped,
    required bool isConsultedShotDropped,
  }) {
    final isSelectionDropped = isDayDropped || isConsultedShotDropped;

    return copyWith(
      schedule: schedule,
      shotLists: shotLists,
      episodes: episodes,
      storyboardThumbnailPathByShotId: storyboardThumbnailPathByShotId,
      storyboardPanelPathsByShotId: storyboardPanelPathsByShotId,
      floorPlans: floorPlans,
      elements: elements,
      scriptTexts: scriptTexts,
      pageSetup: pageSetup,
      selectedDayId: isDayDropped ? replacementDayId : null,
      forceSelectedDayIdValue: isDayDropped,
      forceConsultedShotIdValue: isSelectionDropped,
      reloadEpoch: reloadEpoch + 1,
      selectionEpoch: isSelectionDropped ? selectionEpoch + 1 : null,
      selectionCause: isSelectionDropped ? OcptOnSetSelectionCause.dropped : null,
    );
  }

  /// Copy this state with the designations and the takes a reload read, each given part replacing
  /// its counterpart.
  OcptOnSetState copyWithReloadedOnSet({
    required Map<String, OcptActiveShot>? activeShots,
    required Map<String, List<OcptTake>>? takesByShotId,
    required List<OcptTake>? soundOnlyTakes,
    required OcptOnSetPlaces? places,
    List<OcptTakeTag>? tags,
    required OcptOnSetMedia? media,
    List<OcptOnSetNote>? notes,
    List<OcptOnSetPhoto>? photos,
  }) => copyWith(
    activeShots: activeShots,
    takesByShotId: takesByShotId,
    soundOnlyTakes: soundOnlyTakes,
    places: places,
    tags: tags,
    media: media,
    notes: notes,
    photos: photos,
    reloadEpoch: reloadEpoch + 1,
  );

  /// Copy this state with [panel] open, or no sheet when it is already the open one.
  OcptOnSetState copyWithPanelToggled({required OcptOnSetPanel panel}) {
    final next = this.panel == panel ? OcptOnSetPanel.none : panel;
    final shown = shownPendingTake;

    return copyWith(
      panel: next,
      isTakesOnSounds: false,
      // A sheet about a take keeps the pending take it was opened on. Opening over another one, it
      // may be about the take of that one or about the one shown now: both are kept.
      retainedPendingTakes: [
        if (ocptOnSetPanelIsAboutTake(next)) ...[
          if (ocptOnSetPanelIsAboutTake(this.panel))
            for (final pending in retainedPendingTakes)
              if (pending.take.id != shown?.take.id) pending,
          ?shown,
        ],
      ],
    );
  }

  /// Copy this state with the takes sheet open on its sound-only segment.
  OcptOnSetState copyWithTakesOnSounds() =>
      copyWith(panel: OcptOnSetPanel.takes, isTakesOnSounds: true);

  /// Copy this state with the full-screen storyboard open on the panel [index].
  OcptOnSetState copyWithStoryboardViewed({required int index}) =>
      copyWith(panel: OcptOnSetPanel.storyboard, viewedStoryboardIndex: index);

  /// Copy this state with no sheet open.
  OcptOnSetState copyWithPanelClosed() =>
      copyWith(panel: OcptOnSetPanel.none, isTakesOnSounds: false, retainedPendingTakes: const []);

  /// Copy this state following day [dayId], nothing looked at and no sheet open.
  OcptOnSetState copyWithDaySelected({required String dayId}) => copyWith(
    selectedDayId: dayId,
    forceConsultedShotIdValue: true,
    panel: OcptOnSetPanel.none,
    selectionEpoch: selectionEpoch + 1,
    selectionCause: OcptOnSetSelectionCause.day,
  );

  /// Copy this state looking at shot [shotId], with no sheet open.
  OcptOnSetState copyWithShotConsulted({required String shotId}) => copyWith(
    consultedShotId: shotId,
    forceConsultedShotIdValue: true,
    panel: OcptOnSetPanel.none,
    selectionEpoch: selectionEpoch + 1,
    selectionCause: OcptOnSetSelectionCause.consulted,
  );

  /// Copy this state back on the current shot, nothing looked at.
  OcptOnSetState copyWithLiveRestored() => copyWith(
    forceConsultedShotIdValue: true,
    panel: OcptOnSetPanel.none,
    selectionEpoch: selectionEpoch + 1,
    selectionCause: OcptOnSetSelectionCause.live,
  );

  /// Copy this state with the text size chosen.
  OcptOnSetState copyWithTextSize({required OcptOnSetTextSize textSize}) =>
      copyWith(textSize: textSize);

  /// Copy this state with the role chosen.
  OcptOnSetState copyWithRole({required OcptOnSetRole role}) => copyWith(role: role);

  /// Copy this state with the segment chosen in the body of a department that prepares the
  /// sequences to come.
  OcptOnSetState copyWithPrepSegment({required OcptOnSetPrepSegment segment}) =>
      copyWith(prepSegment: segment);
}
