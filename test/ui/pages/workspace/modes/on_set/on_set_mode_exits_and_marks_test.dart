// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_all_shots_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_all_shots_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_square_mark.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_list_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_neighbour_chip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_note_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_notes_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_row_frame.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_frame.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_area.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_banner.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_text_sheet.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// The day the scenarios follow.
final _day = DateTime(2099, 3);

/// Compute the contrast ratio of two opaque colours.
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;

  return (hi + 0.05) / (lo + 0.05);
}

/// Run the tests of the corrections made to the on-set sheets, the banner, the verdict row and the
/// semantics of the mode.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(() async {
    await harness.setUpAll();
    // The real face, so that the widths measured are the ones a screen shows.
    const fonts = 'assets/fonts/roboto';
    final loader = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(
        Future.value(ByteData.sublistView(File('$fonts/Roboto-$weight.ttf').readAsBytesSync())),
      );
    }
    await loader.load();
  });
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Seed a day with two shots, the first of [status] being shot, with a take, and mount the mode
  /// on [size] with [textSize] and [role].
  Future<List<String>> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    OcptOnSetTextSize textSize = OcptOnSetTextSize.normal,
    OcptOnSetRole role = OcptOnSetRole.scriptSupervisor,
    OcptShotStatus status = OcptShotStatus.toShoot,
    int takeCount = 1,
    bool isMobile = true,
  }) async {
    await harness.propertiesManager.onSetTextSize.store(textSize);
    await harness.propertiesManager.onSetRole.store(role);
    final shotIds = await harness.seedShots(2);
    await harness.projectsManager.shotListService
        .updateShot(database: harness.database, shotId: shotIds.first, status: Value(status))
        .okOrFail;
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
    for (var index = 0; index < takeCount; index++) {
      await harness.seedTake(dayId, shotIds.first);
    }
    await harness.mount(tester, size: size, isMobile: isMobile);

    return shotIds;
  }

  group('the banner', () {
    testWidgets('keeps its status tag a tag in a stretching wide head', (tester) async {
      await open(tester, size: const Size(1440, 900), isMobile: false);
      final tr = harness.trOf(tester);
      final tag = find.ancestor(
        of: find.text(tr.onSetStatusInProgress),
        matching: find.byType(DecoratedBox),
      );

      expect(tester.getSize(tag.first).height, lessThanOrEqualTo(32));
    });

    for (final status in [OcptShotStatus.toShoot, OcptShotStatus.retake]) {
      testWidgets('writes the pill word of a ${status.name} shot in the text colour', (
        tester,
      ) async {
        await open(tester, status: status);
        final tr = harness.trOf(tester);
        final word = status == OcptShotStatus.retake ? tr.onSetRedoShot : tr.onSetStatusInProgress;
        final text = tester.widget<Text>(find.text(word).first);
        final scheme = Theme.of(tester.element(find.text(word).first)).colorScheme;

        expect(text.style?.color, scheme.onSurface, reason: word);
      });
    }

    testWidgets('keeps the pill word readable on its tinted fill in both themes', (tester) async {
      await open(tester);
      final context = tester.element(find.byType(OcptOnSetShotBanner));
      for (final theme in [ocptTheme.lightThemeData!, ocptTheme.darkThemeData!]) {
        final scheme = theme.colorScheme;
        // The pill's fills: the accent at a fifth, the warning colour at 14 %.
        for (final (tint, alpha) in [(scheme.primary, 0.2), (ocptWarningColor(context), 0.14)]) {
          final fill = Color.alphaBlend(tint.withValues(alpha: alpha), scheme.surface);
          expect(_contrast(scheme.onSurface, fill), greaterThanOrEqualTo(4.5), reason: '$tint');
        }
      }
    });

    for (final role in OcptOnSetRole.values) {
      testWidgets('offers its menu to the script supervisor and the director only: ${role.name}', (
        tester,
      ) async {
        await open(tester, role: role, status: OcptShotStatus.shot);
        final tr = harness.trOf(tester);
        final isDecider = role == OcptOnSetRole.scriptSupervisor || role == OcptOnSetRole.director;

        expect(
          find.ancestor(
            of: find.text(tr.onSetStatusValidated),
            matching: find.byType(PopupMenuButton<VoidCallback>),
          ),
          isDecider ? findsOneWidget : findsNothing,
        );
      });
    }
  });

  group('the verdict row and the title', () {
    for (final textSize in OcptOnSetTextSize.values) {
      testWidgets('never cut a word at 360, ${textSize.name} text', (tester) async {
        await open(tester, size: const Size(360, 740), textSize: textSize);
        final tr = harness.trOf(tester);

        for (final word in [tr.onSetVerdictGood, tr.onSetVerdictNoGood]) {
          final paragraph = tester.renderObject<RenderParagraph>(find.text(word));
          // A label breaks between its words only: never more lines than words.
          expect(
            paragraph
                .getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: word.length))
                .length,
            lessThanOrEqualTo(word.split(' ').length),
            reason: word,
          );
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('keep the title whole in the largest size beside a panel at 720', (tester) async {
      await open(tester, size: const Size(720, 1000), textSize: OcptOnSetTextSize.extraLarge);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.text(tr.onSetTakesAccess).last);

      final titles = find.text(tr.onSetTakeTitle(1));
      expect(titles, findsWidgets);
      for (final element in titles.evaluate()) {
        final title = element.renderObject! as RenderParagraph;
        expect(
          title.size.width,
          greaterThanOrEqualTo(title.getMaxIntrinsicWidth(double.infinity) - 0.5),
        );
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('the segmented controls', () {
    testWidgets('fill the whole height of their segment in the largest size', (tester) async {
      await open(tester, size: const Size(360, 740), textSize: OcptOnSetTextSize.extraLarge);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.text(tr.onSetTakesAccess).last);
      final segments = find
          .byWidgetPredicate(
            (widget) => widget.runtimeType.toString().startsWith('SegmentedButton<'),
          )
          .first;

      final bar = tester.getSize(segments).height;
      final buttons = find.descendant(of: segments, matching: find.byType(TextButton));
      expect(buttons, findsWidgets);
      for (final element in buttons.evaluate()) {
        expect(tester.getSize(find.byWidget(element.widget)).height, bar);
      }
    });
  });

  group('the segment labels', () {
    testWidgets('stay whole at 360 in the largest size', (tester) async {
      await open(tester, size: const Size(360, 740), textSize: OcptOnSetTextSize.extraLarge);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.text(tr.onSetTakesAccess).last);

      for (final label in [
        tr.onSetTakesSegmentShot,
        tr.onSetTakesSegmentSequence,
        tr.onSetTakesSegmentSounds,
      ]) {
        final paragraph = tester.renderObject<RenderParagraph>(find.text(label));
        expect(
          paragraph.size.width,
          greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5),
          reason: label,
        );
      }
    });
  });

  group('the marks', () {
    testWidgets('carry the opinion by a bar and a spoken label as well as by colour', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        harness.wrap(
          const Row(
            children: [
              OcptOnSetDeviceSquareMark(square: (label: 'A', opinion: OcptTakeVerdict.good)),
              OcptOnSetDeviceSquareMark(square: (label: 'B', opinion: OcptTakeVerdict.noGood)),
              OcptOnSetDeviceSquareMark(square: (label: 'C', opinion: OcptTakeVerdict.undecided)),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      CustomPaint barOf(String label) => tester.widget<CustomPaint>(
        find
            .descendant(
              of: find.ancestor(
                of: find.text(label),
                matching: find.byType(OcptOnSetDeviceSquareMark),
              ),
              matching: find.byType(CustomPaint),
            )
            .last,
      );
      expect(barOf('B').foregroundPainter, isNotNull);
      expect(barOf('A').foregroundPainter, isNull);
      expect(barOf('C').foregroundPainter, isNull);
      expect(find.bySemanticsLabel(RegExp('^Device B')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Device A')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('read the same in the legend as in the take rows', (tester) async {
      await open(tester);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.text(tr.onSetTakesAccess).last);
      await harness.tap(tester, find.byTooltip(tr.onSetMarksLegend));

      expect(find.byType(OcptOnSetDeviceSquareMark), findsWidgets);
      expect(find.text('A'), findsWidgets);
    });
  });

  group('the all shots list', () {
    testWidgets('calls the live shot by the word of the banner', (tester) async {
      await open(tester);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.byTooltip(tr.onSetAllShotsTitle).first);

      expect(find.text(tr.onSetStatusInProgress), findsWidgets);
      expect(find.text(tr.onSetStatusToShoot), findsNothing);
    });

    for (final (panel, comesBack) in [
      (OcptOnSetPanel.takes, OcptOnSetPanel.takes),
      (OcptOnSetPanel.continuity, OcptOnSetPanel.continuity),
      (OcptOnSetPanel.notes, OcptOnSetPanel.none),
      (OcptOnSetPanel.note, OcptOnSetPanel.none),
      (OcptOnSetPanel.shotSheet, OcptOnSetPanel.none),
    ]) {
      testWidgets('returns to ${comesBack.name} when opened from ${panel.name}', (tester) async {
        final shotIds = await harness.seedShots(2);
        final dayId = await harness.seedDayWithShots(_day, shotIds);
        await harness.designate(dayId, shotIds.first);
        final modeBloc = OcptOnSetBloc(
          projectsManager: harness.projectsManager,
          propertiesManager: harness.propertiesManager,
          routerManager: harness.routerManager,
        );
        addTearDown(modeBloc.close);
        await modeBloc.stream
            .firstWhere((state) => !state.isLoading)
            .timeout(const Duration(seconds: 5));
        final bloc = OcptOnSetAllShotsBloc(modeBloc: modeBloc);
        addTearDown(bloc.close);

        modeBloc.add(OcptOnSetPanelToggledEvent(panel: panel));
        await modeBloc.stream.firstWhere((OcptOnSetState state) => state.panel == panel);
        bloc.add(const OcptOnSetAllShotsOpenedEvent());
        await bloc.stream.firstWhere((state) => state.isShotOnly);

        expect(bloc.state.returnPanel, comesBack);
      });
    }
  });

  group('a draft note', () {
    /// Open the new note sheet and type [text] in it, or nothing when it is null.
    Future<void> openNote(WidgetTester tester, {String? text}) async {
      await open(tester);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.text(tr.onSetContinuityAccess).last);
      await harness.tap(tester, find.text(tr.onSetContinuityNote).last);
      if (text != null) {
        await tester.enterText(find.byType(TextField), text);
        await tester.pump();
      }
    }

    final ways = <String, Future<void> Function(WidgetTester, Tr)>{
      'the scrim': (tester, tr) async {
        final scrim = tester.getRect(find.byKey(const ValueKey('on-set-sheet-scrim')));
        await tester.tapAt(scrim.topCenter + const Offset(0, 8));
        await tester.pumpAndSettle();
      },
      'a drag down': (tester, tr) async {
        await tester.drag(find.byType(OcptOnSetSheetHeader).last, const Offset(0, 200));
        await tester.pumpAndSettle();
      },
      'the system back': (tester, tr) async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      },
      'the Escape key': (tester, tr) async {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      },
      'the cross': (tester, tr) =>
          harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip).last),
      'another access': (tester, tr) => harness.tap(tester, find.text(tr.onSetTakesAccess).last),
    };

    for (final entry in ways.entries) {
      testWidgets('asks before ${entry.key} drops it, and stays whole on a refusal', (
        tester,
      ) async {
        await openNote(tester, text: 'Scarf on the left');
        final tr = harness.trOf(tester);

        await entry.value(tester, tr);

        expect(find.byType(OcptConfirmDialog), findsOneWidget);
        expect(find.text(tr.onSetDiscardDraftTitle), findsOneWidget);
        await harness.tap(tester, find.text(tr.onSetCancelAction));
        expect(find.byType(OcptConfirmDialog), findsNothing);
        expect(find.byType(OcptOnSetNoteSheet), findsOneWidget);
        expect(find.text('Scarf on the left'), findsOneWidget);

        await entry.value(tester, tr);
        await harness.tap(tester, find.text(tr.onSetDiscardDraftAction));
        expect(find.byType(OcptOnSetNoteSheet), findsNothing);
      });

      testWidgets('lets an empty one go with no question through ${entry.key}', (tester) async {
        await openNote(tester);
        final tr = harness.trOf(tester);

        await entry.value(tester, tr);

        expect(find.byType(OcptConfirmDialog), findsNothing);
        expect(find.byType(OcptOnSetNoteSheet), findsNothing);
      });
    }
  });

  testWidgets('holding the Escape key asks about a draft once', (tester) async {
    await open(tester);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetContinuityAccess).last);
    await harness.tap(tester, find.text(tr.onSetContinuityNote).last);
    await tester.enterText(find.byType(TextField), 'Scarf on the left');
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(OcptConfirmDialog), findsOneWidget);
    await harness.tap(tester, find.text(tr.onSetCancelAction));
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(OcptConfirmDialog), findsNothing);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
    expect(find.byType(OcptOnSetNoteSheet), findsOneWidget);
  });

  group('the notes sheet', () {
    final ways = <String, Future<void> Function(WidgetTester, Tr)>{
      'the scrim': (tester, tr) async {
        final scrim = tester.getRect(find.byKey(const ValueKey('on-set-sheet-scrim')));
        await tester.tapAt(scrim.topCenter + const Offset(0, 8));
        await tester.pumpAndSettle();
      },
      'a drag down': (tester, tr) async {
        await tester.drag(find.byType(OcptOnSetSheetHeader).last, const Offset(0, 200));
        await tester.pumpAndSettle();
      },
      'the system back': (tester, tr) async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      },
      'the Escape key': (tester, tr) async {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      },
      'the cross': (tester, tr) =>
          harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip).last),
    };

    for (final entry in ways.entries) {
      testWidgets('closes the sheet itself through ${entry.key}, opened from the text', (
        tester,
      ) async {
        await open(tester);
        final tr = harness.trOf(tester);
        await harness.tap(tester, find.text(tr.onSetTextAccess).last);
        await harness.tap(tester, find.text(tr.onSetScriptNoteTextChange));
        await harness.pumpUntil(
          tester,
          () => find.byType(OcptOnSetNotesSheet).evaluate().isNotEmpty,
        );

        await entry.value(tester, tr);

        // Back to the sheet it was opened from, not to the previous sheet's own way out.
        expect(find.byType(OcptOnSetNotesSheet), findsNothing);
        expect(find.byType(OcptOnSetTextSheet), findsOneWidget);
      });

      testWidgets('closes the sheet itself through ${entry.key}, opened from the take', (
        tester,
      ) async {
        await open(tester);
        final tr = harness.trOf(tester);
        await harness.tap(tester, find.text(tr.onSetNotesAdd));
        expect(find.byType(OcptOnSetNotesSheet), findsOneWidget);

        await entry.value(tester, tr);

        expect(find.byType(OcptOnSetNotesSheet), findsNothing);
      });
    }
  });

  group('the semantics', () {
    testWidgets('read a control and a tappable row as buttons, and label the scrim', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      final tr = harness.trOf(tester);

      final add = find.bySemanticsLabel(tr.onSetNotesAdd);
      expect(tester.getSemantics(add.first).getSemanticsData().flagsCollection.isButton, isTrue);
      await harness.tap(tester, find.text(tr.onSetNextUpTitle).last);
      expect(find.bySemanticsLabel(tr.onSetSheetCloseTooltip), findsWidgets);
      final scrim = find.byKey(const ValueKey('on-set-sheet-scrim'));
      expect(tester.getSemantics(scrim).getSemanticsData().flagsCollection.isButton, isTrue);
      handle.dispose();
    });

    testWidgets('leave the shot area out of the semantics while a phone sheet covers it', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      final tr = harness.trOf(tester);

      ExcludeSemantics shotAreaGuard() => tester.widget<ExcludeSemantics>(
        find
            .ancestor(of: find.byType(OcptOnSetShotArea), matching: find.byType(ExcludeSemantics))
            .first,
      );
      expect(shotAreaGuard().excluding, isFalse);
      await harness.tap(tester, find.text(tr.onSetTakesAccess).last);
      expect(shotAreaGuard().excluding, isTrue);
      expect(
        tester
            .widget<ExcludeFocus>(
              find
                  .ancestor(of: find.byType(OcptOnSetShotArea), matching: find.byType(ExcludeFocus))
                  .first,
            )
            .excluding,
        isTrue,
      );
      expect(find.byType(OcptOnSetShotArea), findsOneWidget);
      handle.dispose();
    });
  });

  group('the next up sheet', () {
    testWidgets('builds only the rows in view, however many shots follow', (tester) async {
      final shotIds = await harness.seedShots(60);
      final dayId = await harness.seedDayWithShots(_day, shotIds);
      await harness.designate(dayId, shotIds.first);
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      await harness.tap(tester, find.text(tr.onSetNextUpTitle).last);

      expect(find.byType(OcptOnSetRowFrame), findsWidgets);
      expect(find.byType(OcptOnSetRowFrame).evaluate().length, lessThan(40));
    });
  });

  group('a non-tappable row', () {
    testWidgets('writes its title and its icon grey, and a tappable one in the text colour', (
      tester,
    ) async {
      await tester.pumpWidget(
        harness.wrap(
          Column(
            children: [
              const OcptOnSetListRow(
                leading: Icon(Icons.restaurant),
                title: Text('Lunch'),
                onTap: null,
              ),
              OcptOnSetListRow(
                leading: const Icon(Icons.movie),
                title: const Text('Shot'),
                onTap: () {},
              ),
            ],
          ),
        ),
      );
      final scheme = Theme.of(tester.element(find.text('Lunch'))).colorScheme;

      Color? titleColor(String word) =>
          DefaultTextStyle.of(tester.element(find.text(word))).style.color;
      Color? iconColor(IconData icon) => IconTheme.of(tester.element(find.byIcon(icon))).color;

      expect(
        tester.widget<Text>(find.text('Lunch')).style?.color ?? titleColor('Lunch'),
        scheme.onSurfaceVariant,
      );
      expect(iconColor(Icons.restaurant), scheme.onSurfaceVariant);
      expect(iconColor(Icons.movie), isNot(scheme.onSurfaceVariant));
    });
  });

  group('the neighbour chip', () {
    testWidgets('keeps a touch target at least 48 wide', (tester) async {
      await open(tester, takeCount: 3);
      final chips = find.byType(OcptOnSetNeighbourChip);

      expect(chips, findsWidgets);
      for (final element in chips.evaluate()) {
        expect(tester.getSize(find.byWidget(element.widget)).width, greaterThanOrEqualTo(48));
      }
    });
  });

  group('the text sheet handle', () {
    testWidgets('resizes the sheet as its heading does', (tester) async {
      await open(tester);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.text(tr.onSetTextAccess).last);
      final before = tester.getSize(find.byType(OcptOnSetTextSheet)).height;

      await tester.drag(find.byType(OcptOnSetSheetDragZone).first, const Offset(0, -300));
      await tester.pumpAndSettle();
      final grown = tester.getSize(find.byType(OcptOnSetTextSheet)).height;
      expect(grown, greaterThan(before));

      await tester.drag(find.byType(OcptOnSetSheetDragZone).first, const Offset(0, 120));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(OcptOnSetTextSheet)).height, lessThan(grown));
      expect(find.byType(OcptOnSetTextSheet), findsOneWidget);
    });
  });
}
