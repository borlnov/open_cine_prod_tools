// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_attach_scenes_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_attach_shot_takes_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_attachments.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_control.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sound_only_kinds_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_takes_sheet.dart';

/// Mount [child] on a phone surface, in the on-set theme.
Future<void> _mount(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      locale: const Locale('en', 'GB'),
      theme: ocptOnSetThemeOf(ThemeData(), OcptOnSetMetrics.touch),
      home: Scaffold(body: child),
    ),
  );
  await tester.pumpAndSettle();
}

/// Read the localizations of the first widget of type [T].
Tr _tr<T extends Widget>(WidgetTester tester) => Tr.of(tester.element(find.byType(T)));

/// Run the widget tests of the sheets of the sound-only takes.
void main() {
  testWidgets('the natures are four 64 px buttons, and the lines one carries its subtitle', (
    tester,
  ) async {
    final chosen = <OcptSoundOnlyKind>[];
    await _mount(
      tester,
      OcptOnSetSoundOnlyKindsSheet(
        title: 'Sound only 1',
        onKindSelected: chosen.add,
        onClosed: () {},
      ),
    );
    final tr = _tr<OcptOnSetSoundOnlyKindsSheet>(tester);

    expect(find.byType(OutlinedButton), findsNWidgets(4));
    for (final button in tester.widgetList(find.byType(OutlinedButton))) {
      expect(tester.getSize(find.byWidget(button)).height, greaterThanOrEqualTo(64));
    }
    expect(find.text(tr.onSetSoundOnlyKindsHintLines), findsOneWidget);
    await tester.tap(find.text(tr.shotListSoundOnlyKindRoomTone));

    expect(chosen, [OcptSoundOnlyKind.roomTone]);
  });

  testWidgets('a read-only natures sheet withholds its choices', (tester) async {
    await _mount(
      tester,
      OcptOnSetSoundOnlyKindsSheet(title: 'Sound only 1', onKindSelected: null, onClosed: () {}),
    );

    for (final button in tester.widgetList<OutlinedButton>(find.byType(OutlinedButton))) {
      expect(button.onPressed, isNull);
    }
  });

  testWidgets('the takes sheet has three segments, and the sound-only one starts with the button', (
    tester,
  ) async {
    var requested = 0;
    var opened = 0;
    await _mount(
      tester,
      OcptOnSetTakesSheet(
        shotCode: '2/3',
        takeRows: const [],
        sequenceRows: [
          (
            code: '2/4',
            value: 'MS',
            status: 'Validated',
            summary: '3 takes · take 3 circled',
            onTap: () {},
          ),
        ],
        soundOnlyRows: [
          (
            title: 'Sound only 2 · Ambience',
            duration: '1:02',
            attachedTo: 'Pier',
            label: 'Gulls',
            onTap: () => opened++,
          ),
        ],
        onNewSoundOnlyRequested: () => requested++,
        onTakeSelected: (_) {},
        onLegendRequested: () {},
        onClosed: () {},
      ),
    );
    final tr = _tr<OcptOnSetTakesSheet>(tester);

    expect(find.text(tr.onSetTakesEmpty), findsOneWidget);

    await tester.tap(find.text(tr.onSetTakesSegmentSequence));
    await tester.pumpAndSettle();
    expect(find.textContaining('2/4', findRichText: true), findsOneWidget);
    expect(find.text('3 takes · take 3 circled'), findsOneWidget);

    await tester.tap(find.text(tr.onSetTakesSegmentSounds));
    await tester.pumpAndSettle();
    expect(find.text('Sound only 2 · Ambience'), findsOneWidget);
    expect(find.text('Gulls · Pier'), findsOneWidget);
    await tester.tap(find.text(tr.onSetNewSoundOnly));
    await tester.tap(find.text('Sound only 2 · Ambience'));

    expect(requested, 1);
    expect(opened, 1);
  });

  testWidgets('a read-only takes sheet has no button for a new sound only', (tester) async {
    await _mount(
      tester,
      OcptOnSetTakesSheet(
        shotCode: '2/3',
        takeRows: const [],
        onTakeSelected: (_) {},
        onLegendRequested: () {},
        onClosed: () {},
      ),
    );
    final tr = _tr<OcptOnSetTakesSheet>(tester);
    await tester.tap(find.text(tr.onSetTakesSegmentSounds));
    await tester.pumpAndSettle();

    expect(find.text(tr.onSetNewSoundOnly), findsNothing);
    expect(find.text(tr.onSetSoundOnlyEmpty), findsOneWidget);
  });

  testWidgets('the attachments say when there are none, and each chip has its cross', (
    tester,
  ) async {
    var removed = 0;
    var attach = 0;
    await _mount(tester, OcptOnSetAttachments(chips: const [], onAttachRequested: () => attach++));
    final tr = _tr<OcptOnSetAttachments>(tester);

    expect(find.text(tr.onSetSoundOnlyAttachedToNothing), findsOneWidget);
    await tester.tap(find.text(tr.onSetSoundOnlyAttach));
    expect(attach, 1);

    await _mount(
      tester,
      OcptOnSetAttachments(
        chips: [(label: 'Pier', onRemoved: () => removed++)],
        onAttachRequested: null,
      ),
    );
    expect(find.text(tr.onSetSoundOnlyAttachedTo), findsOneWidget);
    expect(find.text(tr.onSetSoundOnlyAttach), findsNothing);
    tester.widget<InputChip>(find.byType(InputChip)).onDeleted!();
    expect(removed, 1);
  });

  testWidgets('the sequences are ticked and confirmed with OK', (tester) async {
    final toggled = <String>[];
    var confirmed = 0;
    await _mount(
      tester,
      OcptOnSetAttachScenesSheet(
        scenes: const [(id: 's1', label: '1 · KITCHEN'), (id: 's2', label: '2 · GARDEN')],
        ticked: const {'s2'},
        onSceneToggled: toggled.add,
        onConfirmed: () => confirmed++,
        onClosed: () {},
      ),
    );
    final tr = _tr<OcptOnSetAttachScenesSheet>(tester);

    final garden = tester.widget<Checkbox>(
      find.descendant(
        of: find.widgetWithText(OcptOnSetControl, '2 · GARDEN'),
        matching: find.byType(Checkbox),
      ),
    );
    expect(garden.value, isTrue);
    await tester.tap(find.text('1 · KITCHEN'));
    await tester.tap(find.text(tr.onSetSoundOnlyConfirm));

    expect(toggled, ['s1']);
    expect(confirmed, 1);
  });

  testWidgets('the takes of a shot are offered as chips, with any take first', (tester) async {
    final picked = <int?>[];
    await _mount(
      tester,
      OcptOnSetAttachShotTakesSheet(
        shotCode: '2/3',
        takeNumbers: const [1, 2],
        onTakePicked: picked.add,
        onClosed: () {},
      ),
    );
    final tr = _tr<OcptOnSetAttachShotTakesSheet>(tester);

    await tester.tap(find.text('2'));
    await tester.tap(find.text(tr.onSetSoundOnlyAnyTake));

    expect(picked, [2, null]);
  });
}
