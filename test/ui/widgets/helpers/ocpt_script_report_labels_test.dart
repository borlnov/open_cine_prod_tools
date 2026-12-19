// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_report_text_rules.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_script_report_labels.dart';
import 'package:pdf/pdf.dart';

/// Run the tests of the words of the script supervisor's report.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('en_GB');
    await initializeDateFormatting('fr');
  });

  for (final (locale, name) in const [(Locale("en", "GB"), "en_GB"), (Locale("fr"), "fr")]) {
    group(name, () {
      test("every word printed has a glyph in the embedded font", () async {
        final tr = await Tr.delegate.load(locale);
        final labels = ocptScriptReportLabelsOf(tr, locale: name);
        final words = [
          labels.fileNameSuffix,
          labels.documentTitle,
          labels.versionLabel,
          labels.headerNumber,
          labels.headerTime,
          labels.headerLength,
          labels.headerScript,
          labels.headerDay,
          labels.headerNotes,
          labels.wordGood,
          labels.wordPartial,
          labels.wordNoGood,
          labels.legendCircled,
          labels.legendVerdict,
          labels.legendUnverified,
          labels.legendNoSound,
          labels.wordNoSound,
          labels.wordAddedOnSet,
          labels.wordRetaken,
          labels.wordContinued,
          labels.wordUseful,
          labels.wordPlanned,
          labels.wordSequence,
          labels.wordShot,
          labels.wordLocation,
          labels.wordSet,
          labels.wordReel,
          labels.wordFolder,
          labels.wordNotAttached,
          labels.partScriptOrder,
          labels.partShootingOrder,
          labels.headingContinuity,
          labels.headingClosing,
          labels.soundHeaderTake,
          labels.soundHeaderNature,
          labels.soundHeaderLabel,
          labels.soundHeaderAttachment,
          labels.soundHeaderFile,
          labels.summaryFirstTake,
          labels.summaryLastTake,
          labels.summaryShotsShot,
          labels.summaryShotsRetaken,
          labels.summaryShotsToRedo,
          labels.summaryShotsStarted,
          labels.summaryPlannedNotShot,
          labels.summarySequencesFinished,
          labels.summarySequencesStarted,
          labels.summaryUsefulTime,
          labels.summaryTakes,
          labels.summaryFalseStarts,
          labels.summaryIncompletes,
          labels.summarySoundOnly,
          labels.summaryAddedOnSet,
          labels.summaryUnverified,
          labels.reelInDevice,
          labels.reelToOffload,
          labels.reelOffloaded,
          labels.emptyDayNote,
          labels.emptyDocumentNote,
          labels.photosLabel(2),
          labels.reelCopiesLabel(3),
          labels.reelAlertLabel(1),
          labels.reelAlertLabel(4),
          labels.dateLabel(DateTime(2026, 12)),
          ...labels.soundOnlyKindLabels.values,
          ...labels.topicLabels.values,
          ...labels.statusLabels.values,
          " · — ? ; : / , . ( ) -",
        ];

        for (final variant in const ["Regular", "Bold", "Italic", "BoldItalic"]) {
          final bytes = File("assets/fonts/courier_prime/CourierPrime-$variant.ttf")
              .readAsBytesSync();
          final parser = TtfParser(bytes.buffer.asByteData());
          final missing = {
            for (final word in words)
              for (final rune in word.runes)
                if (!parser.charToGlyphIndexMap.containsKey(rune)) String.fromCharCode(rune),
          };

          expect(missing, isEmpty, reason: "$name $variant");
        }
      });

      test("the report writes its own short word for each verdict", () async {
        final tr = await Tr.delegate.load(locale);
        final labels = ocptScriptReportLabelsOf(tr, locale: name);

        expect(ocptScriptReportVerdictText(labels, OcptTakeVerdict.good), labels.wordGood);
        expect(ocptScriptReportVerdictText(labels, OcptTakeVerdict.partial), labels.wordPartial);
        expect(ocptScriptReportVerdictText(labels, OcptTakeVerdict.noGood), labels.wordNoGood);
        expect(ocptScriptReportVerdictText(labels, OcptTakeVerdict.undecided), "");
        expect({labels.wordGood, labels.wordPartial, labels.wordNoGood}, hasLength(3));
      });

      test("the words follow the language: a recorder says folder, a reel says reel", () async {
        final tr = await Tr.delegate.load(locale);
        final labels = ocptScriptReportLabelsOf(tr, locale: name);

        expect(labels.wordReel.toLowerCase(), "reel");
        expect(labels.wordFolder, name == "fr" ? "Dossier" : "Folder");
        expect(labels.wordNoGood, name == "fr" ? "PB" : "NG");
        expect(labels.wordPartial, name == "fr" ? "EP" : "PG");
        expect(labels.legendVerdict, contains(labels.wordPartial));
        expect(labels.dayTagPrefix, tr.scheduleDayTagPrefix);
      });

      test("the wording names the day tag and the sound-only words", () async {
        final tr = await Tr.delegate.load(locale);
        final wording = ocptScriptReportWordingOf(tr, tags: const [], media: OcptOnSetMedia.empty);

        expect(wording.dayTagOf(2), "${tr.scheduleDayTagPrefix}2");
        expect(wording.soundOnlyWord, tr.shotListSoundOnlyCodeWord);
      });
    });
  }
}
