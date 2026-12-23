// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';

/// Every localized string the exported script supervisor's report carries.
///
/// The PDF service has no `Tr` of its own: the mode resolves every word and hands them in here,
/// the way it does for the other schedule documents.
class OcptScriptReportLabels {
  /// Suffix of the file name, the localized word telling this document apart.
  final String fileNameSuffix;

  /// Name of the document, in the running head and on the title page.
  final String documentTitle;

  /// Label the moment the document was produced is printed under.
  final String versionLabel;

  /// Prefix of a day tag (`J` before the day number).
  final String dayTagPrefix;

  /// Header of the take number column.
  final String headerNumber;

  /// Header of the clock time column.
  final String headerTime;

  /// Header of the length column.
  final String headerLength;

  /// Header of the script supervisor's verdict column.
  final String headerScript;

  /// Header of the day column, printed when several days share a table.
  final String headerDay;

  /// Header of the notes column.
  final String headerNotes;

  /// Letter of a good take (`G`).
  final String wordGood;

  /// Letters of a take that is no good (`NG`).
  final String wordNoGood;

  /// Script verdict letters of a partly good take.
  final String wordPartial;

  /// Legend line of the ring around a take number.
  final String legendCircled;

  /// Legend line of the verdict letters.
  final String legendVerdict;

  /// Legend line of the question mark after a number.
  final String legendUnverified;

  /// Legend line of the no sound mention.
  final String legendNoSound;

  /// Mention of a take shot without sound.
  final String wordNoSound;

  /// Mention of a shot added on set.
  final String wordAddedOnSet;

  /// Mention of a shot retaken.
  final String wordRetaken;

  /// Mention of a heading that carries on a shot started on the page before.
  final String wordContinued;

  /// Word before the useful time of a shot.
  final String wordUseful;

  /// Word before the planned time, next to the useful time.
  final String wordPlanned;

  /// Word naming a sequence of the screenplay.
  final String wordSequence;

  /// Word naming a shot.
  final String wordShot;

  /// Word naming a location.
  final String wordLocation;

  /// Word naming a set.
  final String wordSet;

  /// Word naming the reel of a camera.
  final String wordReel;

  /// Word naming the folder of a recorder.
  final String wordFolder;

  /// Mention of a sound-only take attached to nothing.
  final String wordNotAttached;

  /// Heading of the part in script order.
  final String partScriptOrder;

  /// Heading of the part in shooting order.
  final String partShootingOrder;

  /// Heading of the continuity notes of a shot.
  final String headingContinuity;

  /// Heading of the closing list of sound-only takes.
  final String headingClosing;

  /// Header of the title column of a sound-only take.
  final String soundHeaderTake;

  /// Header of the nature column of a sound-only take.
  final String soundHeaderNature;

  /// Header of the label column of a sound-only take.
  final String soundHeaderLabel;

  /// Header of the attachment column of a sound-only take.
  final String soundHeaderAttachment;

  /// Header of the file column of a sound-only take.
  final String soundHeaderFile;

  /// Summary item: the first take.
  final String summaryFirstTake;

  /// Summary item: the last take.
  final String summaryLastTake;

  /// Summary item: the shots shot.
  final String summaryShotsShot;

  /// Summary item: the shots retaken.
  final String summaryShotsRetaken;

  /// Summary item: the shots to redo.
  final String summaryShotsToRedo;

  /// Summary item: the shots started and not validated.
  final String summaryShotsStarted;

  /// Summary item: the shots planned and not shot.
  final String summaryPlannedNotShot;

  /// Summary item: the sequences finished.
  final String summarySequencesFinished;

  /// Summary item: the sequences started.
  final String summarySequencesStarted;

  /// Summary item: the useful time.
  final String summaryUsefulTime;

  /// Summary item: the number of takes.
  final String summaryTakes;

  /// Summary item: the false starts.
  final String summaryFalseStarts;

  /// Summary item: the incomplete takes.
  final String summaryIncompletes;

  /// Summary item: the sound-only takes.
  final String summarySoundOnly;

  /// Summary item: the shots added on set.
  final String summaryAddedOnSet;

  /// Summary item: the numbers not verified.
  final String summaryUnverified;

  /// State of a reel still in its device.
  final String reelInDevice;

  /// State of a reel to offload.
  final String reelToOffload;

  /// State of a reel offloaded once.
  final String reelOffloaded;

  /// Sentence printed for a day with no take.
  final String emptyDayNote;

  /// Sentence printed when no day is chosen.
  final String emptyDocumentNote;

  /// Mention of the number of photos of a take.
  final String Function(int count) photosLabel;

  /// State of a reel offloaded several times, from its number of copies.
  final String Function(int count) reelCopiesLabel;

  /// Alert line naming the number of reels still to offload.
  final String Function(int count) reelAlertLabel;

  /// Resolves the date of a day as its title reads it.
  final String Function(DateTime date) dateLabel;

  /// The word of every nature of sound-only take.
  final Map<OcptSoundOnlyKind, String> soundOnlyKindLabels;

  /// The word of every topic of continuity note printed.
  final Map<OcptOnSetTopic, String> topicLabels;

  /// The word of every status of a shot.
  final Map<OcptShotStatus, String> statusLabels;

  /// Class constructor
  const OcptScriptReportLabels({
    required this.fileNameSuffix,
    required this.documentTitle,
    required this.versionLabel,
    required this.dayTagPrefix,
    required this.headerNumber,
    required this.headerTime,
    required this.headerLength,
    required this.headerScript,
    required this.headerDay,
    required this.headerNotes,
    required this.wordGood,
    required this.wordNoGood,
    required this.wordPartial,
    required this.legendCircled,
    required this.legendVerdict,
    required this.legendUnverified,
    required this.legendNoSound,
    required this.wordNoSound,
    required this.wordAddedOnSet,
    required this.wordRetaken,
    required this.wordContinued,
    required this.wordUseful,
    required this.wordPlanned,
    required this.wordSequence,
    required this.wordShot,
    required this.wordLocation,
    required this.wordSet,
    required this.wordReel,
    required this.wordFolder,
    required this.wordNotAttached,
    required this.partScriptOrder,
    required this.partShootingOrder,
    required this.headingContinuity,
    required this.headingClosing,
    required this.soundHeaderTake,
    required this.soundHeaderNature,
    required this.soundHeaderLabel,
    required this.soundHeaderAttachment,
    required this.soundHeaderFile,
    required this.summaryFirstTake,
    required this.summaryLastTake,
    required this.summaryShotsShot,
    required this.summaryShotsRetaken,
    required this.summaryShotsToRedo,
    required this.summaryShotsStarted,
    required this.summaryPlannedNotShot,
    required this.summarySequencesFinished,
    required this.summarySequencesStarted,
    required this.summaryUsefulTime,
    required this.summaryTakes,
    required this.summaryFalseStarts,
    required this.summaryIncompletes,
    required this.summarySoundOnly,
    required this.summaryAddedOnSet,
    required this.summaryUnverified,
    required this.reelInDevice,
    required this.reelToOffload,
    required this.reelOffloaded,
    required this.emptyDayNote,
    required this.emptyDocumentNote,
    required this.photosLabel,
    required this.reelCopiesLabel,
    required this.reelAlertLabel,
    required this.dateLabel,
    required this.soundOnlyKindLabels,
    required this.topicLabels,
    required this.statusLabels,
  });
}
