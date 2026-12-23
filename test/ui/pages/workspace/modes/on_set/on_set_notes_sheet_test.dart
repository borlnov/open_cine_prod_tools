// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_tag_question.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_control.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_notes_sheet.dart';

/// Build the choice of the seeded phrase [key].
OcptTakeTagChoice _phrase(String key) => OcptTakeTagChoice.phrase(ocptTakeTagPhraseOf(key)!);

/// Mount a notes sheet on a phone surface, with the state the test gives it.
Future<
  ({
    List<String> picked,
    List<String> removed,
    List<OcptOnSetNotesAnswer> answers,
    List<OcptTakeTagFamily?> families,
    List<bool> typing,
  })
>
_mount(
  WidgetTester tester, {
  OcptTakeTagFamily? family,
  bool isTyping = false,
  OcptOnSetTagQuestion question = OcptOnSetTagQuestion.none,
  List<OcptOnSetNotesAnswer> answers = const [],
  List<OcptOnSetNotesOffer> familyLines = const [],
  List<OcptOnSetNotesProposal> Function(String)? proposals,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final picked = <String>[];
  final removed = <String>[];
  final answered = <OcptOnSetNotesAnswer>[];
  final families = <OcptTakeTagFamily?>[];
  final typing = <bool>[];
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      locale: const Locale('en', 'GB'),
      theme: ocptOnSetThemeOf(ThemeData(), OcptOnSetMetrics.touch),
      home: Scaffold(
        body: OcptOnSetNotesSheet(
          title: 'Notes · take 1',
          placedTags: const [(id: 't1', text: 'Blur')],
          mostUsed: [
            (choice: _phrase('falseStart'), text: 'False start', isNoted: false),
            (choice: _phrase('incomplete'), text: 'Incomplete', isNoted: true),
          ],
          roleFamily: OcptTakeTagFamily.continuity,
          openedFamily: family,
          familyLines: familyLines,
          isTyping: isTyping,
          proposalsFor: proposals ?? (query) => const [],
          question: question,
          answers: answers,
          onClosed: () {},
          onFamilyOpened: families.add,
          onTypingChanged: typing.add,
          onChoicePicked: (choice) => picked.add(choice.key),
          onChoiceRemoved: removed.add,
          onTyped: (text) => picked.add('typed:$text'),
          onTagRemoved: removed.add,
          onAnswered: answered.add,
          onQuestionDismissed: () {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  return (picked: picked, removed: removed, answers: answered, families: families, typing: typing);
}

/// Run the widget tests of the notes sheet.
void main() {
  testWidgets('not typing: the tag on the take, the chips, and the family first in accent', (
    tester,
  ) async {
    final calls = await _mount(tester);
    final tr = Tr.of(tester.element(find.byType(OcptOnSetNotesSheet)));

    expect(find.text('Blur'), findsOneWidget);
    expect(find.text(tr.onSetNotesMostUsed), findsOneWidget);
    // A noted chip is greyed.
    expect(
      tester.widget<ActionChip>(find.widgetWithText(ActionChip, 'Incomplete')).onPressed,
      isNull,
    );
    await tester.tap(find.text('False start'));
    expect(calls.picked, ['phrase:falseStart']);

    // Eight family buttons, the role's family before the others.
    expect(find.text(tr.onSetTagFamilyContinuity), findsOneWidget);
    final first = tester.getTopLeft(find.text(tr.onSetTagFamilyContinuity));
    final other = tester.getTopLeft(find.text(tr.onSetTagFamilyImage));
    expect(first.dy <= other.dy, isTrue);
    await tester.tap(find.text(tr.onSetTagFamilyImage));
    expect(calls.families, [OcptTakeTagFamily.image]);
  });

  testWidgets('a family lists its phrases as 56 px lines, a noted one is taken off', (
    tester,
  ) async {
    final calls = await _mount(
      tester,
      family: OcptTakeTagFamily.image,
      familyLines: [
        (choice: _phrase('blur'), text: 'Blur', isNoted: true),
        (choice: _phrase('framing'), text: 'Framing', isNoted: false),
      ],
    );

    expect(tester.getSize(find.widgetWithText(OcptOnSetControl, 'Framing')).height, 56);
    await tester.tap(find.text('Blur'));
    await tester.tap(find.text('Framing'));

    expect(calls.removed, ['phrase:blur']);
    expect(calls.picked, ['phrase:framing']);
  });

  testWidgets('typing: proposals with their family, and a line creating the typed text', (
    tester,
  ) async {
    final calls = await _mount(
      tester,
      isTyping: true,
      proposals: (query) => [
        (choice: _phrase('boomNoise'), text: 'Boom noise', familyLabel: 'Sound'),
        (choice: _phrase('boomShadow'), text: 'Boom shadow', familyLabel: 'Image'),
      ],
    );
    final tr = Tr.of(tester.element(find.byType(OcptOnSetNotesSheet)));

    await tester.enterText(find.byType(TextField), 'boom');
    await tester.pumpAndSettle();

    expect(find.text('Boom noise'), findsOneWidget);
    expect(find.text('Sound'), findsOneWidget);
    expect(find.text(tr.onSetNotesCreate('boom')), findsOneWidget);
    expect(tester.getSize(find.widgetWithText(OcptOnSetControl, 'Boom noise')).height, 56);

    await tester.tap(find.text(tr.onSetNotesCreate('boom')));
    await tester.pumpAndSettle();
    expect(calls.picked, ['typed:boom']);
  });

  testWidgets('the question of the dialogue is "Who?" with the characters and a way out', (
    tester,
  ) async {
    final calls = await _mount(
      tester,
      question: OcptOnSetTagQuestion.who,
      answers: const [
        (label: 'Marc', roleId: 'r1', deviceId: null, inputId: null),
        (label: 'Unspecified', roleId: null, deviceId: null, inputId: null),
      ],
    );
    final tr = Tr.of(tester.element(find.byType(OcptOnSetNotesSheet)));

    expect(find.text(tr.onSetNotesWho), findsOneWidget);
    for (final button in tester.widgetList(find.byType(OutlinedButton))) {
      expect(tester.getSize(find.byWidget(button)).height, greaterThanOrEqualTo(64));
    }
    await tester.tap(find.text('Marc'));
    expect(calls.answers.single.roleId, 'r1');
  });

  testWidgets('the questions of the camera and of the microphone have their own titles', (
    tester,
  ) async {
    await _mount(
      tester,
      question: OcptOnSetTagQuestion.camera,
      answers: const [(label: 'A', roleId: null, deviceId: 'cam', inputId: null)],
    );
    final tr = Tr.of(tester.element(find.byType(OcptOnSetNotesSheet)));
    expect(find.text(tr.onSetNotesWhichCamera), findsOneWidget);

    await _mount(
      tester,
      question: OcptOnSetTagQuestion.microphone,
      answers: const [(label: 'Boom', roleId: null, deviceId: null, inputId: 'mic')],
    );
    expect(find.text(tr.onSetNotesWhichMicrophone), findsOneWidget);
  });
}
