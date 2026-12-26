// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_shooting_slot_timeline.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_shooting_timeline_entry.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_block_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_timetable.dart';

import 'ocpt_schedule_timetable_test_doubles.dart';

/// The sequence a hold or a rehearsal can name.
final _sequence = OcptSceneShotSequence(
  sceneId: "scene-1",
  heading: "INT. HOUSE - DAY",
  sceneNumber: "12",
  displaySceneNumber: "12",
  charStart: 0,
  charEnd: 10,
  shots: const [],
);

/// Builds a shot with the few fields these tests read, everything else neutral.
OcptShot _buildShot({required String id, required String code}) => OcptShot(
  id: id,
  screenplayId: "screenplay-1",
  sceneId: "scene-1",
  orphanedHeading: null,
  position: 0,
  shotSize: "GP",
  abbreviation: "GP",
  framing: "",
  cameraMove: "",
  lens: "",
  recordingFormat: "",
  estimatedDurationMs: null,
  shootingDay: null,
  plannedTakes: null,
  sound: "",
  status: OcptShotStatus.toShoot,
  difficultySet: 0,
  difficultyCamera: 0,
  difficultyActing: 0,
  difficultySound: 0,
  notes: "",
  locationNotes: "",
  needsCheck: false,
  checkReason: null,
  characters: const [],
  coverageRanges: const [],
  code: code,
  averageDifficulty: 0,
);

/// Pump one block of [kind] on a screen [width] wide, with everything it can offer.
Future<void> _pumpBlock(
  WidgetTester tester, {
  required OcptShootingBlockKind kind,
  required double width,
  required double textScale,
  required Locale locale,
  required bool hasSequence,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final isShot = kind == OcptShootingBlockKind.shot;
  final block = buildBlock(
    id: "block-0",
    kind: kind,
    shotId: isShot ? "shot-1" : null,
    sceneId: hasSequence ? "scene-1" : null,
    label: isShot ? "" : "The whole crew meets on the market square",
    anchorMinute: 480,
  );

  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      theme: ocpt_theme.ocptTheme.lightThemeData,
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: OcptScheduleTimetable(
            slotId: "slot-1",
            blocks: [block],
            roles: const [],
            roleCandidateById: const {},
            timeline: const OcptShootingSlotTimeline(
              entries: [
                OcptShootingTimelineEntry(
                  blockId: "block-0",
                  startMinute: 480,
                  endMinute: 600,
                  durationMinutes: 120,
                ),
              ],
              overruns: [],
              startMinute: 480,
              endMinute: 600,
            ),
            shotOf: (shotId) => _buildShot(id: shotId, code: "12A/10"),
            selectedBlockId: null,
            sequences: [_sequence],
            otherSlots: const [("slot-2", "Evening")],
            onBlockSelected: ignoreString,
            onReordered: (_, __) {},
            onDurationChanged: (_, __) {},
            onAnchorChanged: (_, __) {},
            onShotStatusChanged: (_, __) {},
            onHoldSequenceChanged: (_, __) {},
            onCandidateAdded: (_, __) {},
            onCandidateRemoved: ignoreString,
            onDeletionRequested: ignoreString,
            onBlockAdded: (_) {},
            onShotBlockRequested: () {},
            onBlockMovedToSlot: (_, __) {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Load the app's own font, the test font being far wider than the one the app draws with.
Future<void> _loadFont() async {
  final loader = FontLoader("Roboto");
  for (final weight in ["Regular", "Medium", "SemiBold", "Bold"]) {
    loader.addFont(
      Future.value(
        ByteData.sublistView(File("assets/fonts/roboto/Roboto-$weight.ttf").readAsBytesSync()),
      ),
    );
  }
  await loader.load();
}

/// Run the tests of every kind of timetable row on a phone.
void main() {
  setUpAll(_loadFont);

  for (final kind in OcptShootingBlockKind.values) {
    for (final width in [320.0, 360.0, 390.0]) {
      testWidgets("a ${kind.name} row fits $width px", (tester) async {
        for (final textScale in [1.0, 1.3, 2.0]) {
          for (final locale in const [Locale("en", "GB"), Locale("fr")]) {
            for (final hasSequence in [false, true]) {
              await _pumpBlock(
                tester,
                kind: kind,
                width: width,
                textScale: textScale,
                locale: locale,
                hasSequence: hasSequence,
              );

              final reason = "$textScale $locale $hasSequence";
              expect(tester.takeException(), isNull, reason: reason);
              final title = kind == OcptShootingBlockKind.shot
                  ? find.textContaining("12A/10")
                  : find.textContaining("market square");
              expect(tester.getSize(title).width, greaterThan(80), reason: reason);
            }
          }
        }
      });
    }
  }
}
