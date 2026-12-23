// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:intl/intl.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_report_labels.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_tag.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_wording.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_take_tag_labels.dart';

/// Build every localized string the exported script supervisor's report carries.
///
/// The report is a document of paper: its words are resolved here, once, so that the model that
/// builds it and the service that draws it never see a `Tr`. [locale] formats the dates.
OcptScriptReportLabels ocptScriptReportLabelsOf(Tr tr, {required String locale}) =>
    OcptScriptReportLabels(
      versionLabel: tr.scheduleExportVersionLabel,
      dayTagPrefix: tr.scheduleDayTagPrefix,
      fileNameSuffix: tr.scriptReportFileNameSuffix,
      documentTitle: tr.scriptReportDocumentTitle,
      headerNumber: tr.scriptReportHeaderNumber,
      headerTime: tr.scriptReportHeaderTime,
      headerLength: tr.scriptReportHeaderLength,
      headerScript: tr.scriptReportHeaderScript,
      headerDay: tr.scriptReportHeaderDay,
      headerNotes: tr.scriptReportHeaderNotes,
      wordGood: tr.scriptReportWordGood,
      wordNoGood: tr.scriptReportWordNoGood,
      wordPartial: tr.scriptReportWordPartial,
      legendCircled: tr.scriptReportLegendCircled,
      legendVerdict: tr.scriptReportLegendVerdict,
      legendUnverified: tr.scriptReportLegendUnverified,
      legendNoSound: tr.scriptReportLegendNoSound,
      wordNoSound: tr.scriptReportWordNoSound,
      wordAddedOnSet: tr.scriptReportWordAddedOnSet,
      wordRetaken: tr.scriptReportWordRetaken,
      wordContinued: tr.scriptReportWordContinued,
      wordUseful: tr.scriptReportWordUseful,
      wordPlanned: tr.scriptReportWordPlanned,
      wordSequence: tr.scriptReportWordSequence,
      wordShot: tr.scriptReportWordShot,
      wordLocation: tr.scriptReportWordLocation,
      wordSet: tr.scriptReportWordSet,
      wordReel: tr.scriptReportWordReel,
      wordFolder: tr.scriptReportWordFolder,
      wordNotAttached: tr.scriptReportWordNotAttached,
      partScriptOrder: tr.scriptReportPartScriptOrder,
      partShootingOrder: tr.scriptReportPartShootingOrder,
      headingContinuity: tr.scriptReportHeadingContinuity,
      headingClosing: tr.scriptReportHeadingClosing,
      soundHeaderTake: tr.scriptReportSoundHeaderTake,
      soundHeaderNature: tr.scriptReportSoundHeaderNature,
      soundHeaderLabel: tr.scriptReportSoundHeaderLabel,
      soundHeaderAttachment: tr.scriptReportSoundHeaderAttachment,
      soundHeaderFile: tr.scriptReportSoundHeaderFile,
      summaryFirstTake: tr.scriptReportSummaryFirstTake,
      summaryLastTake: tr.scriptReportSummaryLastTake,
      summaryShotsShot: tr.scriptReportSummaryShotsShot,
      summaryShotsRetaken: tr.scriptReportSummaryShotsRetaken,
      summaryShotsToRedo: tr.scriptReportSummaryShotsToRedo,
      summaryShotsStarted: tr.scriptReportSummaryShotsStarted,
      summaryPlannedNotShot: tr.scriptReportSummaryPlannedNotShot,
      summarySequencesFinished: tr.scriptReportSummarySequencesFinished,
      summarySequencesStarted: tr.scriptReportSummarySequencesStarted,
      summaryUsefulTime: tr.scriptReportSummaryUsefulTime,
      summaryTakes: tr.scriptReportSummaryTakes,
      summaryFalseStarts: tr.scriptReportSummaryFalseStarts,
      summaryIncompletes: tr.scriptReportSummaryIncompletes,
      summarySoundOnly: tr.scriptReportSummarySoundOnly,
      summaryAddedOnSet: tr.scriptReportSummaryAddedOnSet,
      summaryUnverified: tr.scriptReportSummaryUnverified,
      reelInDevice: tr.scriptReportReelInDevice,
      reelToOffload: tr.scriptReportReelToOffload,
      reelOffloaded: tr.scriptReportReelOffloaded,
      emptyDayNote: tr.scriptReportEmptyDayNote,
      emptyDocumentNote: tr.scriptReportEmptyDocumentNote,
      photosLabel: tr.scriptReportPhotos,
      reelCopiesLabel: tr.scriptReportReelCopies,
      reelAlertLabel: tr.scriptReportReelAlert,
      dateLabel: DateFormat.yMMMMEEEEd(locale).format,
      soundOnlyKindLabels: ocptSoundOnlyKindLabelsOf(tr),
      topicLabels: {
        for (final topic in const [
          OcptOnSetTopic.dialogue,
          OcptOnSetTopic.axis,
          OcptOnSetTopic.editing,
        ])
          topic: ocptOnSetTopicLabel(tr, topic),
      },
      statusLabels: {
        OcptShotStatus.toShoot: tr.scriptReportWordNotValidated,
        OcptShotStatus.shot: tr.onSetStatusValidated,
        OcptShotStatus.retake: tr.onSetRedoShot,
      },
    );

/// Build the words the model of the script supervisor's report is built with: the prefix of a day
/// tag, the words naming a sound-only take, and every tag of [tags] as the screen words it, which
/// needs [media] for the name of its camera or microphone.
OcptScriptReportWording ocptScriptReportWordingOf(
  Tr tr, {
  required List<OcptTakeTag> tags,
  required OcptOnSetMedia media,
}) => OcptScriptReportWording(
  dayTagPrefix: tr.scheduleDayTagPrefix,
  soundOnlyWord: tr.shotListSoundOnlyCodeWord,
  tagTextById: {for (final tag in tags) tag.id: ocptTakeTagText(tr, tag, media)},
);
