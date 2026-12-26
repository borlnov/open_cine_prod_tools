// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day_block.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_shooting_slot_timeline.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_shooting_timeline_entry.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_block_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_timetable.dart';

import 'ocpt_schedule_timetable_test_doubles.dart';

/// A label long enough to need the whole width of a phone.
const _label = "Lunch break with the whole crew on the square";

/// Build the blocks of the timetable: [count] labelled meals.
List<OcptShootingDayBlock> _blocks(int count) => [
  for (var index = 0; index < count; index++)
    buildBlock(
      id: "block-$index",
      kind: OcptShootingBlockKind.meal,
      label: index == 0 ? _label : "Block $index",
      anchorMinute: index == 0 ? 480 : null,
    ),
];

/// Build the timeline of [blocks].
OcptShootingSlotTimeline _timelineOf(List<OcptShootingDayBlock> blocks) => OcptShootingSlotTimeline(
  entries: [
    for (var index = 0; index < blocks.length; index++)
      OcptShootingTimelineEntry(
        blockId: blocks[index].id,
        startMinute: 480 + index * 30,
        endMinute: 510 + index * 30,
        durationMinutes: 30,
      ),
  ],
  overruns: const [],
  startMinute: 480,
  endMinute: 480 + blocks.length * 30,
);

/// Pump a timetable of [count] blocks on a screen [width] wide, with everything it can offer.
Future<ScrollController> _pumpTimetable(
  WidgetTester tester, {
  required double width,
  int count = 1,
  double textScale = 1,
  void Function(String, int)? onReordered,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = ScrollController();
  addTearDown(controller.dispose);
  final blocks = _blocks(count);

  await tester.pumpWidget(
    MaterialApp(
      theme: ocpt_theme.ocptTheme.lightThemeData,
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          controller: controller,
          padding: const EdgeInsets.all(24),
          child: OcptScheduleTimetable(
            slotId: "slot-1",
            blocks: blocks,
            roles: const [],
            roleCandidateById: const {},
            timeline: _timelineOf(blocks),
            shotOf: noShot,
            selectedBlockId: null,
            sequences: const [],
            otherSlots: const [("slot-2", "Evening")],
            onBlockSelected: ignoreString,
            onReordered: onReordered ?? (_, __) {},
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

  return controller;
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

/// Run the tests of the schedule timetable on a phone.
void main() {
  setUpAll(_loadFont);

  for (final textScale in [1.0, 1.3]) {
    testWidgets("sets a row on two lines on a phone, at text scale $textScale", (tester) async {
      await _pumpTimetable(tester, width: 390, textScale: textScale);

      final title = find.textContaining("Lunch break");
      expect(tester.getSize(title).width, greaterThan(100));
      final cross = tester.getRect(find.byIcon(Icons.close));
      expect(cross.right, lessThanOrEqualTo(390 - 24));
      expect(cross.center.dy, greaterThan(tester.getRect(title).bottom));
    });
  }

  for (final width in [700.0, 1200.0]) {
    testWidgets("keeps a row on one line $width px wide", (tester) async {
      await _pumpTimetable(tester, width: width);

      expect(
        tester.getCenter(find.byIcon(Icons.close)).dy,
        closeTo(tester.getCenter(find.textContaining("Lunch break")).dy, 4),
      );
    });
  }

  testWidgets("a vertical swipe over a row scrolls the list on a phone", (tester) async {
    final controller = await _pumpTimetable(tester, width: 390, count: 20);

    await tester.drag(find.textContaining("Block 2"), const Offset(0, -200));
    await tester.pumpAndSettle();

    expect(controller.offset, greaterThan(100));
  });

  testWidgets("a long press on a row still starts moving it on a phone", (tester) async {
    final controller = await _pumpTimetable(tester, width: 390, count: 20);

    final gesture = await tester.startGesture(tester.getCenter(find.textContaining("Block 2")));
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await gesture.moveBy(const Offset(0, -80));
    await tester.pump();

    // The feedback under the finger is a second copy of the title.
    expect(find.textContaining("Block 2"), findsNWidgets(2));
    expect(controller.offset, 0);
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets("a mouse moves a row at once on a phone width", (tester) async {
    final controller = await _pumpTimetable(tester, width: 390, count: 20);

    final gesture = await tester.startGesture(
      tester.getCenter(find.textContaining("Block 2")),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(0, -80));
    await tester.pump();

    expect(find.textContaining("Block 2"), findsNWidgets(2));
    expect(controller.offset, 0);
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets("a long-pressed row is dropped into another slot", (tester) async {
    final moves = <(String, String)>[];
    final blocks = _blocks(2);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      wrapInApp(
        SingleChildScrollView(
          child: Column(
            children: [
              for (final slotId in ["slot-1", "slot-2"])
                OcptScheduleTimetable(
                  slotId: slotId,
                  blocks: slotId == "slot-1" ? blocks : const [],
                  roles: const [],
                  roleCandidateById: const {},
                  timeline: slotId == "slot-1" ? _timelineOf(blocks) : null,
                  shotOf: noShot,
                  selectedBlockId: null,
                  sequences: const [],
                  otherSlots: [(slotId == "slot-1" ? "slot-2" : "slot-1", "Evening")],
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
                  onBlockMovedToSlot: (blockId, target) => moves.add((blockId, target)),
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(tester.getCenter(find.textContaining("Block 1")));
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    final target = tester.getRect(find.byType(OcptScheduleTimetable).last);
    await gesture.moveTo(target.center);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(moves, [("block-1", "slot-2")]);
  });

  testWidgets("the handle reorders a row on a phone", (tester) async {
    final reorders = <(String, int)>[];
    await _pumpTimetable(
      tester,
      width: 390,
      count: 4,
      onReordered: (id, position) => reorders.add((id, position)),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byIcon(Icons.drag_indicator).at(1)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    for (var step = 0; step < 6; step++) {
      await gesture.moveBy(const Offset(0, 40));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    expect(reorders.single.$1, "block-1");
    expect(reorders.single.$2, greaterThan(1));
  });
}
