// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_day.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_block_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_control.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_square_mark.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_next_up_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_row_frame.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_banner.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_row.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_circled_number.dart';

/// Build a take, the fields a test does not care about left at a sensible value.
OcptTake _take(
  int number, {
  OcptTakeVerdict verdict = OcptTakeVerdict.undecided,
  bool isCircled = false,
  bool isMos = false,
  int? durationMs,
}) => OcptTake(
  id: 'take$number',
  shotId: 'shot',
  takeNumber: number,
  shootingDayId: 'day',
  verdict: verdict,
  isCircled: isCircled,
  isMos: isMos,
  durationMs: durationMs,
  recordedAt: DateTime(2099),
);

/// Build the data of a row, the fields a test does not care about left empty.
OcptOnSetTakeRowData _data(
  OcptTake take, {
  bool isTiming = false,
  bool isViewed = false,
  bool hasVerdict = true,
  List<OcptOnSetDeviceSquare> squares = const [],
  String tagsText = '',
  String identityText = '',
}) => (
  take: take,
  isTiming: isTiming,
  isViewed: isViewed,
  hasVerdict: hasVerdict,
  squares: squares,
  tagsText: tagsText,
  identityText: identityText,
);

/// Build a shot of [status] and [code].
OcptShot _shot(String code, OcptShotStatus status, {bool needsCheck = false, bool isMos = false}) =>
    OcptShot(
      id: 'shot$code',
      screenplayId: 'screenplay',
      sceneId: 'scene',
      orphanedHeading: null,
      position: 0,
      shotSize: 'MS',
      abbreviation: 'MS',
      framing: 'Over the shoulder',
      cameraMove: '',
      lens: '',
      recordingFormat: '',
      estimatedDurationMs: null,
      shootingDay: null,
      plannedTakes: null,
      sound: '',
      status: status,
      difficultySet: 1,
      difficultyCamera: 1,
      difficultyActing: 1,
      difficultySound: 1,
      notes: '',
      locationNotes: '',
      needsCheck: needsCheck,
      isMos: isMos,
      checkReason: null,
      characters: const [],
      coverageRanges: const [],
      code: code,
      averageDifficulty: 1,
    );

/// Mount [child] on a [width] wide surface with [textScale], in the on-set theme.
Future<void> _mount(
  WidgetTester tester,
  Widget child, {
  double width = 360,
  double textScale = 1,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      locale: const Locale('en', 'GB'),
      theme: ocptOnSetThemeOf(ThemeData(), OcptOnSetMetrics.touch.scaledBy(textScale)),
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: app!,
      ),
      home: Scaffold(body: child),
    ),
  );
  await tester.pumpAndSettle();
}

/// Get the words of the localizations in scope.
Tr _tr(WidgetTester tester) => Tr.of(tester.element(find.byType(Scaffold)));

/// Run the tests of the rows of the take log and of the list of what the day still holds.
void main() {
  setUpAll(() async {
    // The real face of the shot codes, so that the widths measured are the ones a screen shows.
    final loader = FontLoader('RobotoMono');
    for (final weight in ['Regular', 'Medium', 'Bold']) {
      final bytes = File('assets/fonts/roboto_mono/RobotoMono-$weight.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  });

  group('the shot banner', () {
    for (final textSize in OcptOnSetTextSize.values) {
      testWidgets('keeps a long shot code whole beside two tags at 360, ${textSize.name} text', (
        tester,
      ) async {
        await _mount(
          tester,
          OcptOnSetShotBanner(
            shot: _shot('12/34', OcptShotStatus.toShoot, isMos: true),
            isConsulted: true,
            onTap: () {},
            onAllShotsRequested: () {},
          ),
          textScale: textSize.scale,
        );
        final tr = _tr(tester);

        expect(find.text(tr.onSetConsulted), findsOneWidget);
        expect(find.text(tr.onSetShotSheetWithoutSound), findsOneWidget);
        final code = tester.renderObject<RenderParagraph>(find.text('12/34'));
        expect(code.didExceedMaxLines, isFalse);
        expect(
          code.size.width,
          greaterThanOrEqualTo(code.getMaxIntrinsicWidth(double.infinity) - 0.5),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('a take row', () {
    testWidgets('gives the number, the verdict, a square per device and the duration', (
      tester,
    ) async {
      var selected = 0;
      await _mount(
        tester,
        OcptOnSetTakeRow(
          data: _data(
            _take(3, verdict: OcptTakeVerdict.good, isCircled: true, durationMs: 61000),
            squares: const [
              (label: 'A', opinion: OcptTakeVerdict.good),
              (label: 'B', opinion: OcptTakeVerdict.noGood),
              (label: 'Son', opinion: OcptTakeVerdict.undecided),
            ],
            tagsText: 'Blur',
            identityText: 'A001 · C004',
          ),
          onTakeSelected: (number) => selected = number,
        ),
      );
      final tr = _tr(tester);

      expect(find.text('3'), findsOneWidget);
      expect(tester.widget<OcptCircledNumber>(find.byType(OcptCircledNumber)).isCircled, isTrue);
      expect(find.text(tr.onSetVerdictGood), findsOneWidget);
      for (final label in ['A', 'B', 'Son']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('1:01'), findsOneWidget);
      // The tags take the second line, which then has no room for what identifies the take.
      expect(find.text('Blur'), findsOneWidget);
      expect(find.text('A001 · C004'), findsNothing);

      await tester.tap(find.byType(OcptOnSetTakeRow));
      expect(selected, 3);
    });

    testWidgets('names what identifies the take when it has no tag, and nothing otherwise', (
      tester,
    ) async {
      await _mount(
        tester,
        Column(
          children: [
            OcptOnSetTakeRow(
              data: _data(_take(1), identityText: '35 mm · A001 · C004'),
              onTakeSelected: (_) {},
            ),
            OcptOnSetTakeRow(data: _data(_take(2)), onTakeSelected: (_) {}),
          ],
        ),
      );

      expect(find.text('35 mm · A001 · C004'), findsOneWidget);
      final rows = find.byType(OcptOnSetTakeRow);
      expect(tester.getSize(rows.at(1)).height, lessThan(tester.getSize(rows.at(0)).height));
    });

    testWidgets('says an undecided take has no verdict, and a timed one is in progress', (
      tester,
    ) async {
      await _mount(
        tester,
        Column(
          children: [
            OcptOnSetTakeRow(data: _data(_take(1)), onTakeSelected: (_) {}),
            OcptOnSetTakeRow(data: _data(_take(2), isTiming: true), onTakeSelected: (_) {}),
          ],
        ),
      );
      final tr = _tr(tester);

      expect(find.text(tr.onSetVerdictUndecided), findsOneWidget);
      expect(find.text(tr.onSetStatusInProgress), findsOneWidget);
    });

    testWidgets('marks the take looked at, and tells a take without sound', (tester) async {
      await _mount(
        tester,
        Column(
          children: [
            OcptOnSetTakeRow(data: _data(_take(1), isViewed: true), onTakeSelected: (_) {}),
            OcptOnSetTakeRow(data: _data(_take(2)), onTakeSelected: (_) {}),
            OcptOnSetTakeRow(data: _data(_take(3, isMos: true)), onTakeSelected: (_) {}),
          ],
        ),
      );
      final tr = _tr(tester);
      Color fillOf(int index) => tester
          .widget<Material>(
            find
                .descendant(
                  of: find.byType(OcptOnSetTakeRow).at(index),
                  matching: find.byType(Material),
                )
                .first,
          )
          .color!;

      expect(fillOf(0), isNot(fillOf(1)));
      expect(fillOf(1), fillOf(2));
      expect(find.text(tr.onSetShotSheetWithoutSound), findsOneWidget);
    });

    testWidgets('has no verdict to give on a sound-only shot', (tester) async {
      await _mount(
        tester,
        OcptOnSetTakeRow(
          data: _data(
            _take(1),
            hasVerdict: false,
            squares: const [(label: 'Son', opinion: OcptTakeVerdict.good)],
          ),
          onTakeSelected: (_) {},
        ),
      );
      final tr = _tr(tester);

      expect(find.text(tr.onSetVerdictUndecided), findsNothing);
      expect(find.text('Son'), findsOneWidget);
    });

    for (final size in OcptOnSetTextSize.values) {
      testWidgets('holds at 360 px with three cameras and a recorder, ${size.name} text', (
        tester,
      ) async {
        await _mount(
          tester,
          OcptOnSetTakeRow(
            data: _data(
              _take(12, verdict: OcptTakeVerdict.noGood, isCircled: true, durationMs: 125000),
              squares: const [
                (label: 'A', opinion: OcptTakeVerdict.good),
                (label: 'B', opinion: OcptTakeVerdict.noGood),
                (label: 'C', opinion: OcptTakeVerdict.undecided),
                (label: 'Son', opinion: OcptTakeVerdict.good),
              ],
              identityText: '35 mm · A001 · C004 · B001 · 990301 · 0004 · C002 · 0009',
            ),
            onTakeSelected: (_) {},
          ),
          textScale: size.scale,
        );

        expect(tester.takeException(), isNull);
        expect(tester.getRect(find.byType(OcptOnSetTakeRow)).right, lessThanOrEqualTo(360));
      });
    }
  });

  group('the next-up list', () {
    final lines = <OcptOnSetLine>[
      OcptOnSetShotLine(blockId: 'b1', startMinute: 480, shot: _shot('1/1', OcptShotStatus.shot)),
      OcptOnSetShotLine(
        blockId: 'b2',
        startMinute: 510,
        shot: _shot('1/2', OcptShotStatus.toShoot),
      ),
      OcptOnSetShotLine(blockId: 'b3', startMinute: 540, shot: _shot('1/3', OcptShotStatus.retake)),
    ];

    Widget sheet(List<OcptOnSetLine> shown, {List<String>? selected}) => OcptOnSetNextUpSheet(
      lines: shown,
      liveShotId: 'shot1/2',
      onShotSelected: (id) => selected?.add(id),
      onClosed: () {},
      onNewShotRequested: () {},
    );

    testWidgets('folds the validated shots and the shots to redo, which unfold on a tap', (
      tester,
    ) async {
      await _mount(tester, sheet(lines));
      final tr = _tr(tester);

      // A validated shot leaves the main list, a shot to redo stays in it and in its group.
      expect(find.textContaining('1/1', findRichText: true), findsNothing);
      expect(find.textContaining('1/2', findRichText: true), findsOneWidget);
      expect(find.textContaining('1/3', findRichText: true), findsOneWidget);
      expect(find.text(tr.onSetNextUpShotGroup(1)), findsOneWidget);
      expect(find.text(tr.onSetNextUpRedoGroup(1)), findsOneWidget);

      await tester.tap(find.text(tr.onSetNextUpShotGroup(1)));
      await tester.pumpAndSettle();
      expect(find.textContaining('1/1', findRichText: true), findsOneWidget);

      await tester.tap(find.text(tr.onSetNextUpRedoGroup(1)));
      await tester.pumpAndSettle();
      expect(find.textContaining('1/3', findRichText: true), findsNWidgets(2));
    });

    testWidgets('has no group at zero, and bare grey lines for what is not a shot', (tester) async {
      await _mount(
        tester,
        sheet([
          lines[1],
          const OcptOnSetOtherLine(
            blockId: 'meal',
            startMinute: 720,
            kind: OcptShootingBlockKind.meal,
            label: 'Lunch',
          ),
        ]),
      );
      final tr = _tr(tester);

      expect(find.text(tr.onSetNextUpShotGroup(1)), findsNothing);
      expect(find.text(tr.onSetNextUpRedoGroup(1)), findsNothing);
      // The new shot and the shot are framed rows; the meal is bare.
      expect(find.byType(OcptOnSetRowFrame), findsNWidgets(3));
      final lunchFrame = find.ancestor(
        of: find.text('Lunch'),
        matching: find.byType(OcptOnSetRowFrame),
      );
      expect(lunchFrame, findsOneWidget);
      expect(find.descendant(of: lunchFrame, matching: find.byType(InkWell)), findsNothing);
      expect(
        find.descendant(of: lunchFrame, matching: find.byType(OcptOnSetControl)),
        findsNothing,
      );
    });

    testWidgets('looks at a shot when its row is tapped', (tester) async {
      final selected = <String>[];
      await _mount(tester, sheet(lines, selected: selected));

      await tester.tap(find.textContaining('1/2', findRichText: true));

      expect(selected, ['shot1/2']);
    });
  });
}
