// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_mic_wearer.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_input.dart';

import 'package:open_cine_prod_tools/types/ocpt_mic_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_microphone_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_microphones_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sound_control.dart';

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

/// Run the widget tests of the sound side of a take.
void main() {
  testWidgets('the sound control hands the position over and says what the shot list planned', (
    tester,
  ) async {
    final answers = <bool>[];
    await _mount(
      tester,
      OcptOnSetSoundControl(hasSound: true, isPlannedWithoutSound: true, onChanged: answers.add),
    );
    final tr = Tr.of(tester.element(find.byType(OcptOnSetSoundControl)));

    expect(find.text(tr.onSetSoundPlanned), findsOneWidget);
    expect(tester.getSize(find.widgetWithText(FilledButton, tr.onSetSoundWith)).height, 64);
    await tester.tap(find.text(tr.onSetSoundWithout));

    expect(answers, [false]);
  });

  testWidgets('a read-only sound control withholds its positions', (tester) async {
    await _mount(
      tester,
      const OcptOnSetSoundControl(hasSound: true, isPlannedWithoutSound: false, onChanged: null),
    );
    final tr = Tr.of(tester.element(find.byType(OcptOnSetSoundControl)));

    expect(find.text(tr.onSetSoundPlanned), findsNothing);
    final without = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, tr.onSetSoundWithout),
    );
    expect(without.onPressed, isNull);
  });

  testWidgets('the microphones sheet says when none is declared', (tester) async {
    await _mount(
      tester,
      OcptOnSetMicrophonesSheet(
        recorderLabel: 'Son',
        inputs: const [],
        wearerNameOf: (_) => null,
        onInputPressed: (_) {},
        onAddRequested: () {},
        onClosed: () {},
      ),
    );
    final tr = Tr.of(tester.element(find.byType(OcptOnSetMicrophonesSheet)));

    expect(find.text(tr.onSetMicrophonesEmpty), findsOneWidget);
    expect(find.text(tr.onSetMicrophonesAdd), findsOneWidget);
  });

  testWidgets('the microphones sheet lists the microphones with their wearer, read-only withheld', (
    tester,
  ) async {
    await _mount(
      tester,
      OcptOnSetMicrophonesSheet(
        recorderLabel: 'Son',
        inputs: const [
          OcptRecordingInput(
            id: 'i1',
            deviceId: 'd',
            label: 'HF Nora',
            kind: OcptMicKind.lavalier,
            roleId: 'r1',
            sortKey: 'a0',
          ),
        ],
        wearerNameOf: (id) => id == 'r1' ? 'NORA' : null,
        onInputPressed: null,
        onAddRequested: null,
        onClosed: () {},
      ),
    );
    final tr = Tr.of(tester.element(find.byType(OcptOnSetMicrophonesSheet)));

    expect(find.text('HF Nora'), findsOneWidget);
    expect(find.textContaining('NORA'), findsWidgets);
    expect(find.text(tr.onSetMicrophonesAdd), findsNothing);
  });

  testWidgets('the microphone sheet suggests a name from the wearer and hands the mic over', (
    tester,
  ) async {
    ({String label, OcptMicKind kind, String? roleId})? saved;
    await _mount(
      tester,
      OcptOnSetMicrophoneSheet(
        initialLabel: '',
        initialKind: OcptMicKind.other,
        initialRoleId: null,
        wearers: const [OcptMicWearer(roleId: 'r1', name: 'NORA')],
        isNew: true,
        onSaved: (label, kind, roleId) => saved = (label: label, kind: kind, roleId: roleId),
        onRemoveRequested: null,
        onClosed: () {},
      ),
    );
    final tr = Tr.of(tester.element(find.byType(OcptOnSetMicrophoneSheet)));

    expect(find.text('NORA'), findsNothing);
    await tester.tap(find.text(tr.onSetMicKindLavalier));
    await tester.pumpAndSettle();
    await tester.tap(find.text('NORA'));
    await tester.pumpAndSettle();
    expect(find.text(tr.onSetMicrophoneSuggestedName('NORA')), findsOneWidget);
    expect(find.text(tr.onSetMicrophoneRemoveAction), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, tr.onSetSaveAction));

    expect(saved, (label: 'HF NORA', kind: OcptMicKind.lavalier, roleId: 'r1'));
  });
}
