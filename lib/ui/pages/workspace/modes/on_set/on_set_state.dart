// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/models/ocpt_active_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/ocpt_episode.dart';
import 'package:open_cine_prod_tools/models/ocpt_floor_plan_sheet.dart';
import 'package:open_cine_prod_tools/models/ocpt_floor_plan_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card_alert.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card_state.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_cards_summary.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_note.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_photo.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_places.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_pending_take.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_notice.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_report.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_target.dart';
import 'package:open_cine_prod_tools/models/ocpt_schedule_plan_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_schedule_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day_block.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_slot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_list_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_tag.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_media_card_rules.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_new_take_plan.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_floor_plan.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_lens.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_prep.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_progress.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_pending_take.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_prep_segment.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_selection_cause.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mixin_ocpt_mode_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mixin_ocpt_project_package_state.dart';

export 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state_copies.dart';

/// The state of `OcptOnSetBloc`: everything the on-set mode reads from the project, the day and the
/// shot it follows, and its chrome.
///
/// The mode follows **one day at a time** ([selectedDayId]) and, on that day, **one shot**: the
/// current one ([liveShot], what the crew designated) or, while somebody looks at another
/// ([consultedShotId]), the one looked at. The current shot is the day's `active_shots` row, shared
/// with every device; the shot looked at is this device's alone.
class OcptOnSetState extends BlocStateForMixin<OcptOnSetState>
    with MixinOcptModeState<OcptOnSetState>, MixinOcptProjectPackageState<OcptOnSetState> {
  /// Whether the mode is still reading the project.
  final bool isLoading;

  /// The name of the open project.
  @override
  final String title;

  /// Whether what the mode shows is a version previewed read-only: what writes is then withheld.
  final bool isReadOnly;

  /// The project's whole schedule, or null before the first read.
  final OcptScheduleSnapshot? schedule;

  /// Every episode's own shot list, in the order of [episodes].
  final List<OcptShotListSnapshot> shotLists;

  /// The project's live episodes.
  final List<OcptEpisode> episodes;

  /// The path of the image of the first storyboard panel of each shot that has one, by shot id.
  final Map<String, String> storyboardThumbnailPathByShotId;

  /// The paths of the images of the storyboard panels of each shot that has some, in the panels'
  /// order, by shot id.
  final Map<String, List<String>> storyboardPanelPathsByShotId;

  /// The floor plan sets of each episode's sequences, in the order of [episodes].
  final List<OcptFloorPlanSnapshot> floorPlans;

  /// Every live element of the breakdown, with the sequences and the characters it is linked to.
  final List<OcptElement> elements;

  /// The shot being shot on each day, keyed by the day's id.
  final Map<String, OcptActiveShot> activeShots;

  /// The live takes of each shot, keyed by the shot's id, in take number order: the takes of its
  /// picture and, for a planned sound-only shot, of its sound. A sound-only take improvised on set
  /// is never one of them, whatever shot it is attached to ([soundOnlyTakes]).
  final Map<String, List<OcptTake>> takesByShotId;

  /// The live sound-only takes improvised on set, whatever the day, in the order they were made.
  final List<OcptTake> soundOnlyTakes;

  /// The locations and sets a sound can be attached to.
  final OcptOnSetPlaces places;

  /// Every live tag of every take, in the order they sit on their take.
  final List<OcptTakeTag> tags;

  /// The recording devices, their reels and what each recorded of each take.
  final OcptOnSetMedia media;

  /// Every live continuity note of the project, in the order they were written.
  final List<OcptOnSetNote> notes;

  /// Every live on-set photo of the project, in the order they were added.
  final List<OcptOnSetPhoto> photos;

  /// The path of the project file, which the relative path of a photo is resolved against, or empty
  /// when no project is open.
  final String projectFilePath;

  /// The Fountain text of each episode, by the episode's id: what the text view reads.
  final Map<String, String> scriptTexts;

  /// The first takes, ready and not saved, the sheets about a take were opened on since the first
  /// of them opened: one, or a second one when a sheet opened over another after the shot being
  /// shot changed.
  ///
  /// A sheet keeps the take it was opened on until it closes, whatever the day does meanwhile (the
  /// shot being shot may change under it): what is typed in the sheet is written on that take, and
  /// the sheet goes on reading it. They are only read while a sheet about a take is open.
  final List<OcptPendingTake> retainedPendingTakes;

  /// The number the next take was asked to start at (`Skip to number…`), a choice of this device
  /// the takes view owns and tells the mode about, so that the pending take carries it; null for
  /// none.
  final int? askedTakeNumber;

  /// The id of the shot being shot when [askedTakeNumber] was asked, which the number belongs to.
  final String? askedTakeShotId;

  /// The id of the day the mode follows, or null while the project has none.
  final String? selectedDayId;

  /// The id of the shot looked at, or null while the mode shows the current one.
  final String? consultedShotId;

  /// The sheet shown over the banner and the body, if any.
  final OcptOnSetPanel panel;

  /// The size of the text, a preference of this device.
  final OcptOnSetTextSize textSize;

  /// The role the mode is shown for, a preference of this device.
  final OcptOnSetRole role;

  /// The segment of the preparation body of the hair, make-up and costume and the set and props
  /// roles, a choice of this view that is never stored.
  final OcptOnSetPrepSegment prepSegment;

  /// Whether the takes sheet, when it is the open one, opens on its sound-only segment.
  final bool isTakesOnSounds;

  /// The index of the storyboard panel the full-screen view opens on.
  final int viewedStoryboardIndex;

  /// {@macro open_cine_prod_tools.MixinOcptModeState.reloadEpoch}
  @override
  final int reloadEpoch;

  /// {@macro open_cine_prod_tools.MixinOcptModeState.selectionEpoch}
  @override
  final int selectionEpoch;

  /// Why the selection moved last.
  final OcptOnSetSelectionCause selectionCause;

  /// The page format and margins the exported documents are typeset with.
  final OcptPageSetup pageSetup;

  /// {@macro open_cine_prod_tools.MixinOcptProjectPackageState.projectPackagePendingExport}
  @override
  final OcptProjectPackagePreflight? projectPackagePendingExport;

  /// {@macro open_cine_prod_tools.MixinOcptProjectPackageState.projectPackageNotice}
  @override
  final OcptProjectPackageNotice? projectPackageNotice;

  /// {@macro open_cine_prod_tools.MixinOcptProjectPackageState.projectPackagePendingExportTarget}
  @override
  final OcptProjectPackageTarget? projectPackagePendingExportTarget;

  /// What the schedule and the shot lists give together, built once on first read.
  ///
  /// The catalogues the schedule's own alerts read (locations, cast, address book) are left empty:
  /// this mode only reads the day's blocks, their hours and their shots.
  late final OcptSchedulePlanSnapshot? plan = schedule == null
      ? null
      : OcptSchedulePlanSnapshot.build(
          schedule: schedule!,
          shotLists: shotLists,
          episodes: episodes,
          locations: const [],
          roles: const [],
          people: const [],
          elements: const [],
          minimumRestMinutes: null,
        );

  /// What the selected day holds, in the order the schedule runs it.
  late final List<OcptOnSetLine> lines = selectedDayId == null || plan == null
      ? const []
      : ocptOnSetLinesOfDay(plan!, selectedDayId!);

  /// What the selected day has done: the shots it shot, retook, must redo and complete.
  late final OcptOnSetDayProgress progress = ocptOnSetDayProgress(
    dayShots: dayShots,
    takesByShotId: takesByShotId,
    dayId: selectedDayId ?? "",
    dayRankById: {for (final (index, day) in days.indexed) day.id: index},
  );

  /// What the trades prepare around the shot being shot: its own sequence, the following
  /// sequences and the next blocks that are not shots.
  late final OcptOnSetPrep prep = plan == null || selectedDayId == null
      ? OcptOnSetPrep.empty
      : ocptOnSetPrep(
          lines: lines,
          currentShotId: liveShot?.id,
          currentSceneId: liveShot?.sceneId,
          sequenceBySceneId: plan!.sceneSequenceBySceneId,
          elements: elements,
          blocks: plan!.schedule.blocksByDayId[selectedDayId] ?? const <OcptShootingDayBlock>[],
          slots: plan!.schedule.slotsByDayId[selectedDayId] ?? const <OcptShootingSlot>[],
        );

  /// Where every physical card stands, in the order the list of the cards shows them.
  late final List<OcptMediaCardState> mediaCardStates = ocptMediaCardStates(
    cards: media.cards,
    loads: media.loads,
    devices: media.devices,
  );

  /// The lenses the project already knows, to propose them again when one is typed: the mounted
  /// ones, the most used first, then the ones the shot lists plan.
  late final List<String> knownLenses = ocptKnownLenses(
    lines: media.lines,
    shots: [for (final list in shotLists) ...list.shotsById.values],
  );

  /// The elements of [elements], by id.
  late final Map<String, OcptElement> elementById = {
    for (final element in elements) element.id: element,
  };

  /// The date of each shooting day, by the day's id.
  late final Map<String, DateTime> dayDates = {for (final day in days) day.id: day.date};

  /// The first take of the shot being shot while it has none, shown ready and written by nothing,
  /// or null when there is none to show.
  ///
  /// It is **planned from what this state holds**, by the very rule the creation plans with from
  /// what its transaction reads (`ocptPlanNewTake`), so that what is shown is what the first
  /// gesture writes, and looking reads nothing and writes nothing. It is not one of the shot's
  /// takes: no count, no log and no report ever reads it.
  late final OcptPendingTake? pendingTake = _planPendingTake();

  /// Whether the last shot of the selected day, in the order the schedule runs it, is validated.
  late final bool isLastShotValidated =
      lines.whereType<OcptOnSetShotLine>().lastOrNull?.shot.status == OcptShotStatus.shot;

  /// What the script supervisor and the director are alerted of about the offload of the cards, or
  /// null when there is nothing to say or the crew does not track its cards.
  late final OcptMediaCardAlert? mediaCardAlert = ocptMediaCardAlert(
    tracksMediaOffload: media.tracksMediaOffload,
    loads: media.loads,
    currentDayId: selectedDayId,
    dayDates: dayDates,
    isLastShotValidated: isLastShotValidated,
  );

  /// The ids of the cards still in their device that ring the alert of the offload, which the list
  /// of the cards marks as it marks the cards to offload.
  late final Set<String> alertingCardIds = {
    for (final state in mediaCardStates)
      if (tracksMediaOffload &&
          ocptIsMediaCardAlerting(
            state,
            currentDayId: selectedDayId,
            currentDate: followedDate,
            dayDates: dayDates,
            isLastShotValidated: isLastShotValidated,
          ))
        state.card.id,
  };

  /// What the cards of the cameras ask of the crew, in one reading.
  late final OcptMediaCardsSummary _cameraCardsSummary = _cardsSummaryOf(
    OcptRecordingDeviceKind.camera,
  );

  /// What the cards of the sound recorders ask of the crew, in one reading.
  late final OcptMediaCardsSummary _recorderCardsSummary = _cardsSummaryOf(
    OcptRecordingDeviceKind.soundRecorder,
  );

  /// Get the sound-only takes improvised on the selected day, in the order they were made.
  List<OcptTake> get soundOnlyTakesOfDay => [
    for (final take in soundOnlyTakes)
      if (take.shootingDayId == selectedDayId) take,
  ];

  /// Tell whether the project holds a take at all, of a shot or improvised sound only.
  bool get hasAnyTake =>
      soundOnlyTakes.isNotEmpty || takesByShotId.values.any((takes) => takes.isNotEmpty);

  /// Get the live shooting days that hold at least one take, in day order.
  List<OcptShootingDay> get daysWithTakes {
    final dayIds = {
      for (final takes in takesByShotId.values)
        for (final take in takes) take.shootingDayId,
      for (final take in soundOnlyTakes) take.shootingDayId,
    };

    return [
      for (final day in days)
        if (dayIds.contains(day.id)) day,
    ];
  }

  /// Get the live shooting days, in day order.
  List<OcptShootingDay> get days => schedule?.days ?? const [];

  /// Get the date of the day followed, or null when no day is.
  DateTime? get followedDate => selectedDayId == null ? null : dayDates[selectedDayId];

  /// Get whether the crew notes the offload of its cards in the application.
  bool get tracksMediaOffload => media.tracksMediaOffload;

  /// Get the day the mode follows, or null.
  OcptShootingDay? get selectedDay =>
      selectedDayId == null ? null : schedule?.daysById[selectedDayId];

  /// Get the shot being shot on the selected day, or null when none was designated or the
  /// designated one is gone.
  OcptShot? get liveShot {
    final shotId = activeShots[selectedDayId]?.shotId;

    return shotId == null ? null : plan?.shotsById[shotId];
  }

  /// Get the shot looked at, or null while the mode shows the current one (or when the shot looked
  /// at is gone).
  OcptShot? get consultedShot => consultedShotId == null ? null : plan?.shotsById[consultedShotId];

  /// Tell whether another shot than the current one is looked at.
  bool get isConsulting => consultedShot != null && consultedShot!.id != liveShot?.id;

  /// Get the shot the banner and the body are about.
  OcptShot? get shownShot => isConsulting ? consultedShot : liveShot;

  /// Get the shot lines of the selected day, once per shot.
  List<OcptShot> get dayShots {
    final seen = <String>{};

    return [
      for (final line in lines)
        if (line is OcptOnSetShotLine && seen.add(line.shot.id)) line.shot,
    ];
  }

  /// Get how many shots of the selected day are validated.
  int get validatedShotCount => dayShots.where((shot) => shot.status == OcptShotStatus.shot).length;

  /// Get the pending take of the shot shown, or null: there is one only for the current shot, which
  /// has no take yet, never for a shot that is only looked at.
  OcptPendingTake? get shownPendingTake {
    final pending = pendingTake;
    final shot = shownShot;

    return pending != null && !isConsulting && shot != null && pending.take.shotId == shot.id
        ? pending
        : null;
  }

  /// Get the shot the central gesture shoots while none is being shot, or null when nothing is left
  /// to shoot on the selected day.
  OcptShot? get firstShotToShoot =>
      ocptOnSetFirstShotToShoot(lines: lines, takesByShotId: takesByShotId, dayId: selectedDayId);

  /// Class constructor
  ///
  /// Not `const`: [plan] and [lines] are `late final` fields.
  OcptOnSetState({
    required this.isLoading,
    required this.title,
    required this.isReadOnly,
    required this.schedule,
    required this.shotLists,
    required this.episodes,
    this.storyboardThumbnailPathByShotId = const {},
    this.storyboardPanelPathsByShotId = const {},
    this.floorPlans = const [],
    this.elements = const [],
    required this.activeShots,
    required this.takesByShotId,
    this.soundOnlyTakes = const [],
    this.places = OcptOnSetPlaces.empty,
    this.tags = const [],
    required this.media,
    this.notes = const [],
    this.photos = const [],
    this.projectFilePath = "",
    this.scriptTexts = const {},
    this.pageSetup = const OcptPageSetup.standard(),
    this.projectPackagePendingExport,
    this.projectPackageNotice,
    this.projectPackagePendingExportTarget,
    this.retainedPendingTakes = const [],
    this.askedTakeNumber,
    this.askedTakeShotId,
    required this.selectedDayId,
    required this.consultedShotId,
    required this.panel,
    required this.textSize,
    this.role = OcptOnSetRole.scriptSupervisor,
    this.prepSegment = OcptOnSetPrepSegment.prepare,
    this.isTakesOnSounds = false,
    this.viewedStoryboardIndex = 0,
    required this.reloadEpoch,
    required this.selectionEpoch,
    required this.selectionCause,
  });

  /// Init class constructor
  OcptOnSetState.init()
    : isLoading = true,
      title = "",
      isReadOnly = false,
      schedule = null,
      shotLists = const [],
      episodes = const [],
      storyboardThumbnailPathByShotId = const {},
      storyboardPanelPathsByShotId = const {},
      floorPlans = const [],
      elements = const [],
      activeShots = const {},
      takesByShotId = const {},
      soundOnlyTakes = const [],
      places = OcptOnSetPlaces.empty,
      tags = const [],
      media = OcptOnSetMedia.empty,
      notes = const [],
      photos = const [],
      projectFilePath = "",
      scriptTexts = const {},
      pageSetup = const OcptPageSetup.standard(),
      projectPackagePendingExport = null,
      projectPackageNotice = null,
      projectPackagePendingExportTarget = null,
      retainedPendingTakes = const [],
      askedTakeNumber = null,
      askedTakeShotId = null,
      selectedDayId = null,
      consultedShotId = null,
      panel = OcptOnSetPanel.none,
      textSize = OcptOnSetTextSize.normal,
      role = OcptOnSetRole.scriptSupervisor,
      prepSegment = OcptOnSetPrepSegment.prepare,
      isTakesOnSounds = false,
      viewedStoryboardIndex = 0,
      reloadEpoch = 0,
      selectionEpoch = 0,
      selectionCause = OcptOnSetSelectionCause.none;

  /// Get the live take [takeId], or null when it is gone.
  OcptTake? takeById(String takeId) {
    for (final takes in takesByShotId.values) {
      for (final take in takes) {
        if (take.id == takeId) {
          return take;
        }
      }
    }
    for (final take in soundOnlyTakes) {
      if (take.id == takeId) {
        return take;
      }
    }

    // The take the first gesture will create is the one its gestures are about until then.
    return pendingTakeFor(takeId)?.take;
  }

  /// Get the pending take whose id is [takeId], or null: the one shown, or the one the sheet open
  /// over the shot was opened on. A take that exists by now is no pending take.
  OcptPendingTake? pendingTakeFor(String takeId) {
    if (isReadOnly || _isSaved(takeId)) {
      return null;
    }

    final shown = shownPendingTake;
    if (shown != null && shown.take.id == takeId) {
      return shown;
    }

    return ocptOnSetPanelIsAboutTake(panel)
        ? retainedPendingTakes.where((pending) => pending.take.id == takeId).firstOrNull
        : null;
  }

  /// Get the recording devices the take [takeId] reads: those as its creation will leave them for
  /// the pending take, the project's own for any other.
  OcptOnSetMedia mediaForTake(String takeId) => pendingTakeFor(takeId)?.media ?? media;

  /// Get the sequence the shot [shotId] belongs to, or null when the shot is gone or its sequence
  /// was deleted.
  OcptSceneShotSequence? sequenceOfShot(String shotId) {
    for (final list in shotLists) {
      for (final sequence in list.sequences) {
        if (sequence is OcptSceneShotSequence && sequence.shots.any((shot) => shot.id == shotId)) {
          return sequence;
        }
      }
    }

    return null;
  }

  /// Get the shot list, and so the episode, that holds the shot [shotId], or null when it is gone.
  OcptShotListSnapshot? shotListOfShot(String shotId) {
    for (final list in shotLists) {
      if (list.shotsById.containsKey(shotId)) {
        return list;
      }
    }

    return null;
  }

  /// Get the floor plan drawn for the shot [shotId], or null when its sequence has none.
  OcptFloorPlanSheet? floorPlanSheetOf(String shotId) {
    final sequence = sequenceOfShot(shotId);
    final shotList = shotListOfShot(shotId);
    if (sequence == null || shotList == null) {
      return null;
    }

    for (final snapshot in floorPlans) {
      if (snapshot.screenplayId == shotList.screenplayId) {
        return ocptOnSetFloorPlanSheetOf(snapshot: snapshot, sequence: sequence, shotId: shotId);
      }
    }

    return null;
  }

  /// Get the live tags of the take [takeId], in the order they sit on it.
  List<OcptTakeTag> tagsOf(String takeId) => [
    for (final tag in tags)
      if (tag.takeId == takeId) tag,
  ];

  /// Get when the take [takeId] was recorded, the epoch when it is gone.
  DateTime recordedAtOf(String takeId) =>
      takeById(takeId)?.recordedAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  /// Get the live takes of the shot [shotId], in take number order.
  List<OcptTake> takesOf(String shotId) => takesByShotId[shotId] ?? const [];

  /// Get the element [id] names, or null when there is no id or the element is gone.
  OcptElement? elementOf(String? id) => id == null ? null : elementById[id];

  /// Get what the cards of [kind] ask of the crew, in one reading, computed once.
  OcptMediaCardsSummary cardsSummaryOf(OcptRecordingDeviceKind kind) =>
      kind == OcptRecordingDeviceKind.camera ? _cameraCardsSummary : _recorderCardsSummary;

  /// Get how many cards are to be offloaded: those of [kind] when it is given, all of them
  /// otherwise.
  ///
  /// A card still in its device that rings the alert counts, as the row of a role counts it.
  int toOffloadCount({OcptRecordingDeviceKind? kind}) => [
    for (final state in mediaCardStates)
      if ((kind == null || state.card.kind == kind) &&
          (state.status == OcptMediaCardStatus.toOffload ||
              alertingCardIds.contains(state.card.id)))
        state,
  ].length;

  /// Copy this state, replacing the given fields. A nullable field is cleared by its `force…Value`
  /// flag, since null alone means "keep".
  @override
  OcptOnSetState copyWith({
    bool? isLoading,
    String? title,
    bool? isReadOnly,
    OcptScheduleSnapshot? schedule,
    List<OcptShotListSnapshot>? shotLists,
    List<OcptEpisode>? episodes,
    Map<String, String>? storyboardThumbnailPathByShotId,
    Map<String, List<String>>? storyboardPanelPathsByShotId,
    List<OcptFloorPlanSnapshot>? floorPlans,
    List<OcptElement>? elements,
    Map<String, OcptActiveShot>? activeShots,
    Map<String, List<OcptTake>>? takesByShotId,
    List<OcptTake>? soundOnlyTakes,
    OcptOnSetPlaces? places,
    List<OcptTakeTag>? tags,
    OcptOnSetMedia? media,
    List<OcptOnSetNote>? notes,
    List<OcptOnSetPhoto>? photos,
    String? projectFilePath,
    Map<String, String>? scriptTexts,
    OcptPageSetup? pageSetup,
    OcptProjectPackagePreflight? projectPackagePendingExport,
    bool forceProjectPackagePendingExportValue = false,
    OcptProjectPackageNotice? projectPackageNotice,
    bool forceProjectPackageNoticeValue = false,
    OcptProjectPackageTarget? projectPackagePendingExportTarget,
    bool forceProjectPackagePendingExportTargetValue = false,
    List<OcptPendingTake>? retainedPendingTakes,
    int? askedTakeNumber,
    String? askedTakeShotId,
    bool forceAskedTakeNumberValue = false,
    String? selectedDayId,
    bool forceSelectedDayIdValue = false,
    String? consultedShotId,
    bool forceConsultedShotIdValue = false,
    OcptOnSetPanel? panel,
    OcptOnSetTextSize? textSize,
    OcptOnSetRole? role,
    OcptOnSetPrepSegment? prepSegment,
    bool? isTakesOnSounds,
    int? viewedStoryboardIndex,
    int? reloadEpoch,
    int? selectionEpoch,
    OcptOnSetSelectionCause? selectionCause,
  }) => OcptOnSetState(
    isLoading: isLoading ?? this.isLoading,
    title: title ?? this.title,
    isReadOnly: isReadOnly ?? this.isReadOnly,
    schedule: schedule ?? this.schedule,
    shotLists: shotLists ?? this.shotLists,
    episodes: episodes ?? this.episodes,
    storyboardThumbnailPathByShotId:
        storyboardThumbnailPathByShotId ?? this.storyboardThumbnailPathByShotId,
    storyboardPanelPathsByShotId: storyboardPanelPathsByShotId ?? this.storyboardPanelPathsByShotId,
    floorPlans: floorPlans ?? this.floorPlans,
    elements: elements ?? this.elements,
    activeShots: activeShots ?? this.activeShots,
    takesByShotId: takesByShotId ?? this.takesByShotId,
    soundOnlyTakes: soundOnlyTakes ?? this.soundOnlyTakes,
    places: places ?? this.places,
    tags: tags ?? this.tags,
    media: media ?? this.media,
    notes: notes ?? this.notes,
    photos: photos ?? this.photos,
    projectFilePath: projectFilePath ?? this.projectFilePath,
    scriptTexts: scriptTexts ?? this.scriptTexts,
    pageSetup: pageSetup ?? this.pageSetup,
    projectPackagePendingExport:
        projectPackagePendingExport ??
        (forceProjectPackagePendingExportValue ? null : this.projectPackagePendingExport),
    projectPackageNotice:
        projectPackageNotice ?? (forceProjectPackageNoticeValue ? null : this.projectPackageNotice),
    projectPackagePendingExportTarget:
        projectPackagePendingExportTarget ??
        (forceProjectPackagePendingExportTargetValue
            ? null
            : this.projectPackagePendingExportTarget),
    retainedPendingTakes: retainedPendingTakes ?? this.retainedPendingTakes,
    askedTakeNumber: forceAskedTakeNumberValue
        ? askedTakeNumber
        : (askedTakeNumber ?? this.askedTakeNumber),
    askedTakeShotId: forceAskedTakeNumberValue
        ? askedTakeShotId
        : (askedTakeShotId ?? this.askedTakeShotId),
    selectedDayId: forceSelectedDayIdValue ? selectedDayId : (selectedDayId ?? this.selectedDayId),
    consultedShotId: forceConsultedShotIdValue
        ? consultedShotId
        : (consultedShotId ?? this.consultedShotId),
    panel: panel ?? this.panel,
    textSize: textSize ?? this.textSize,
    role: role ?? this.role,
    prepSegment: prepSegment ?? this.prepSegment,
    isTakesOnSounds: isTakesOnSounds ?? this.isTakesOnSounds,
    viewedStoryboardIndex: viewedStoryboardIndex ?? this.viewedStoryboardIndex,
    reloadEpoch: reloadEpoch ?? this.reloadEpoch,
    selectionEpoch: selectionEpoch ?? this.selectionEpoch,
    selectionCause: selectionCause ?? this.selectionCause,
  );

  /// Copy this state with [number] as the take number asked for, null for none, and everything
  /// else untouched.
  OcptOnSetState copyWithAskedTakeNumber(int? number) => copyWith(
    askedTakeNumber: number,
    askedTakeShotId: number == null ? null : liveShot?.id,
    forceAskedTakeNumberValue: true,
  );

  /// Copy this state with [title] as the name of the project, and everything else untouched.
  @override
  OcptOnSetState copyWithTitle({required String title}) => copyWith(title: title);

  /// {@macro open_cine_prod_tools.MixinOcptProjectPackageState.copyProjectPackageState}
  @override
  OcptOnSetState copyProjectPackageState({
    OcptProjectPackagePreflight? projectPackagePendingExport,
    bool forceProjectPackagePendingExportValue = false,
    OcptProjectPackageNotice? projectPackageNotice,
    bool forceProjectPackageNoticeValue = false,
    OcptProjectPackageTarget? projectPackagePendingExportTarget,
    bool forceProjectPackagePendingExportTargetValue = false,
  }) => copyWith(
    projectPackagePendingExport: projectPackagePendingExport,
    forceProjectPackagePendingExportValue: forceProjectPackagePendingExportValue,
    projectPackageNotice: projectPackageNotice,
    forceProjectPackageNoticeValue: forceProjectPackageNoticeValue,
    projectPackagePendingExportTarget: projectPackagePendingExportTarget,
    forceProjectPackagePendingExportTargetValue: forceProjectPackagePendingExportTargetValue,
  );

  /// Tell whether the take [takeId] is a live take of a shot or an improvised sound-only one.
  bool _isSaved(String takeId) =>
      takesByShotId.values.any((takes) => takes.any((take) => take.id == takeId)) ||
      soundOnlyTakes.any((take) => take.id == takeId);

  /// Sum up what the cards of [kind] ask of the crew against the day followed.
  OcptMediaCardsSummary _cardsSummaryOf(OcptRecordingDeviceKind kind) => ocptMediaCardsSummaryOf(
    mediaCardStates,
    kind: kind,
    dayDates: dayDates,
    currentDate: followedDate,
    currentDayId: selectedDayId,
    isLastShotValidated: isLastShotValidated,
  );

  /// Plan the first take of the shot being shot, or null when it has none to show.
  OcptPendingTake? _planPendingTake() {
    final live = liveShot;
    final target = ocptPendingTakeTarget(
      liveShot: live,
      dayId: selectedDayId,
      liveTakes: live == null ? const [] : takesOf(live.id),
      isReadOnly: isReadOnly,
      askedNumber: askedTakeShotId == live?.id ? askedTakeNumber : null,
    );
    if (target == null) {
      return null;
    }

    final plan = ocptPlanNewTake(
      shot: (
        id: target.shot.id,
        isMos: target.shot.isMos,
        soundOnlyKind: target.shot.soundOnlyKind,
        framing: target.shot.framing,
        sceneId: target.shot.sceneId,
      ),
      slateCode: target.shot.code,
      shotTakes: const [],
      shootingDayId: target.dayId,
      takeNumber: target.takeNumber,
      basis: (
        media: media,
        recordedAtByTakeId: {
          for (final takes in takesByShotId.values)
            for (final take in takes) take.id: take.recordedAt,
          for (final take in soundOnlyTakes) take.id: take.recordedAt,
        },
        dayDate: followedDate,
        now: DateTime.now().toUtc(),
      ),
    );

    return OcptPendingTake(take: plan.take, media: plan.media, slateCode: target.shot.code);
  }

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    isLoading,
    title,
    isReadOnly,
    schedule,
    shotLists,
    episodes,
    storyboardThumbnailPathByShotId,
    storyboardPanelPathsByShotId,
    floorPlans,
    elements,
    activeShots,
    takesByShotId,
    soundOnlyTakes,
    places,
    tags,
    media,
    notes,
    photos,
    projectFilePath,
    scriptTexts,
    pageSetup,
    retainedPendingTakes,
    askedTakeNumber,
    askedTakeShotId,
    selectedDayId,
    consultedShotId,
    panel,
    textSize,
    role,
    prepSegment,
    isTakesOnSounds,
    viewedStoryboardIndex,
    reloadEpoch,
    selectionEpoch,
    selectionCause,
  ];
}
