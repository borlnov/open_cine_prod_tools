// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_card_choice_entry.dart';
import 'package:open_cine_prod_tools/models/ocpt_card_choice_section.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_camera_body_choice.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_list_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_camera_body_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_lens_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_shot_picker_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_character_name_picker_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_copy_blocking_candidate.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_copy_blocking_dialog.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_card_choice_dialog.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_crew_position_pick_result.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_crew_position_picker_dialog.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_popup_sheet.dart';

import 'ocpt_popup_dialog_test_doubles.dart';

/// A test element, of [category] and named [name].
OcptElement _element({
  required String id,
  required String name,
  OcptElementCategory category = OcptElementCategory.prop,
}) => OcptElement(
  status: OcptElementStatus.toFind,
  id: id,
  category: category,
  subCategory: "",
  name: name,
  code: "",
  quantity: "",
  sourceKind: OcptElementSourceKind.owned,
  ownerPersonId: null,
  ownerNotes: "",
  broughtByPersonId: null,
  storageNotes: "",
  isSecured: false,
  isReadyForShoot: false,
  isReturned: false,
  returnDate: null,
  returnMinute: null,
  cost: null,
  purposeNotes: "",
  notes: "",
  photoAssetId: null,
  photo: null,
  sceneLinks: const [],
  roleLinks: const [],
);

/// Builds a shot with the few fields these tests read, everything else neutral.
OcptShot _buildShot({
  required String id,
  required String code,
  String shotSize = "GP",
  String framing = "",
  String cameraMove = "",
  String lens = "",
  List<String> characters = const [],
}) => OcptShot(
  id: id,
  screenplayId: "screenplay-1",
  sceneId: "scene-1",
  orphanedHeading: null,
  position: 0,
  shotSize: shotSize,
  abbreviation: "",
  framing: framing,
  cameraMove: cameraMove,
  lens: lens,
  recordingFormat: "",
  estimatedDurationMs: 150000,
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
  characters: characters,
  coverageRanges: const [],
  code: code,
  averageDifficulty: 0,
);

/// Builds a scene sequence with the few fields these tests read, everything else neutral.
OcptSceneShotSequence _buildSequence({
  required String sceneId,
  required String displaySceneNumber,
  required List<OcptShot> shots,
  String heading = "INT. KITCHEN - DAY",
}) => OcptSceneShotSequence(
  sceneId: sceneId,
  heading: heading,
  sceneNumber: null,
  displaySceneNumber: displaySceneNumber,
  charStart: 0,
  charEnd: 0,
  shots: shots,
);

/// One picker: how to open it, something it shows, what to tap and what it answers.
class _Case {
  /// The name of the picker.
  final String name;

  /// Opens the picker and answers what it popped.
  final Future<Object?> Function(BuildContext context) open;

  /// A text the picker shows.
  final String shows;

  /// The text to tap.
  final String tap;

  /// The answer the tap gives.
  final Object? answer;

  /// Class constructor
  const _Case(this.name, this.open, {required this.shows, required this.tap, required this.answer});
}

/// Run the tests of the pickers that are sheets on a phone.
void main() {
  late PoppingRouterManager router;
  late List<Object?> answers;

  setUpAll(() => OcptGlobalManager.instance);

  setUp(() async {
    router = await registerPoppingRouter();
    answers = [];
  });

  final sequence = _buildSequence(
    sceneId: 'scene-1',
    displaySceneNumber: '4',
    shots: [_buildShot(id: 'shot-1', code: '4/1')],
  );
  final cases = [
    _Case(
      'card choice',
      (context) => OcptCardChoiceDialog.show<String>(
        context,
        title: 'Export',
        message: 'Choose one.',
        sections: const [
          OcptCardChoiceSection(
            entries: [
              OcptCardChoiceEntry(
                value: 'pdf',
                title: 'Screenplay',
                description: 'The script.',
                formatLabel: '.pdf',
              ),
            ],
          ),
        ],
      ),
      shows: 'Choose one.',
      tap: 'Screenplay',
      answer: 'pdf',
    ),
    _Case(
      'crew position',
      (context) => OcptCrewPositionPickerDialog.show(context, allowCustomLabel: true),
      shows: 'Director',
      tap: 'Custom label…',
      answer: const OcptCrewPositionPickResult.custom(),
    ),
    _Case(
      'shot',
      (context) => OcptScheduleShotPickerDialog.show(
        context,
        shotListSnapshots: [
          OcptShotListSnapshot.build(screenplayId: 'screenplay-1', sequences: [sequence]),
        ],
        episodes: const [],
        placedDayNumbersByShotId: const {},
        storyboardThumbnailPathByShotId: const {},
      ),
      shows: 'INT. KITCHEN - DAY',
      tap: '4/1',
      answer: 'shot-1',
    ),
    _Case(
      'camera body',
      (context) => ocptOnSetAskCameraBody(
        context,
        choices: [_element(id: 'body-1', name: 'Alexa', category: OcptElementCategory.camera)],
        mountedElementId: null,
      ),
      shows: 'Alexa',
      tap: 'Alexa',
      answer: const OcptOnSetCameraBodyPicked(elementId: 'body-1'),
    ),
    _Case(
      'lens',
      (context) => ocptOnSetAskLens(context, initialText: '', knownLenses: ['35 mm']),
      shows: 'Lens',
      tap: '35 mm',
      answer: '35 mm',
    ),
    _Case(
      'blocking copy',
      (context) => OcptFloorPlanCopyBlockingDialog.show(
        context,
        candidates: const [OcptFloorPlanCopyBlockingCandidate(shotId: 'shot-1', shotCode: '4/1')],
      ),
      shows: '4/1',
      tap: '4/1',
      answer: 'shot-1',
    ),
    _Case(
      'character name',
      (context) => OcptFloorPlanCharacterNamePickerDialog.show(
        context,
        initialValue: '',
        suggestedNames: ['MARC'],
      ),
      shows: 'MARC',
      tap: 'MARC',
      answer: 'MARC',
    ),
  ];

  for (final picker in cases) {
    Future<void> open(WidgetTester tester, Size size) => openFromButton(
      tester,
      size: size,
      router: router,
      onPressed: (context) async => answers.add(await picker.open(context)),
    );

    testWidgets('the ${picker.name} picker is a sheet on a phone', (tester) async {
      await open(tester, phoneSize);

      expect(find.byType(OcptPopupSheet), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining(picker.shows), findsWidgets);
      await tester.ensureVisible(find.text(picker.tap).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(picker.tap).last);
      await tester.pumpAndSettle();
      expect(answers, [picker.answer]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the ${picker.name} picker stays a dialog on a wide window', (tester) async {
      await open(tester, desktopSize);

      expect(find.byType(OcptPopupSheet), findsNothing);
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('the ${picker.name} picker answers null when swiped away', (tester) async {
      await open(tester, phoneSize);
      await tester.tapAt(const Offset(20, 10));
      await tester.pumpAndSettle();

      expect(answers, [null]);
    });

    testWidgets('the ${picker.name} picker fits under a keyboard', (tester) async {
      await open(tester, phoneSize);
      tester.view.viewInsets = const FakeViewPadding(bottom: 336);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a text prompt proposing nothing stays a dialog on a phone', (tester) async {
    await openFromButton(
      tester,
      size: phoneSize,
      router: router,
      onPressed: (context) async =>
          answers.add(await ocptOnSetAskLens(context, initialText: '', knownLenses: const [])),
    );

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.byType(OcptPopupSheet), findsNothing);
  });

  testWidgets('a name prompt proposing nothing stays a dialog on a phone', (tester) async {
    await openFromButton(
      tester,
      size: phoneSize,
      router: router,
      onPressed: (context) async => answers.add(
        await OcptFloorPlanCharacterNamePickerDialog.show(
          context,
          initialValue: '',
          suggestedNames: const [],
        ),
      ),
    );

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.byType(OcptPopupSheet), findsNothing);
  });

  testWidgets('a long list of shots scrolls in the sheet above the keyboard', (tester) async {
    await openFromButton(
      tester,
      size: phoneSize,
      router: router,
      onPressed: (context) async => OcptScheduleShotPickerDialog.show(
        context,
        shotListSnapshots: [
          OcptShotListSnapshot.build(
            screenplayId: 'screenplay-1',
            sequences: [
              _buildSequence(
                sceneId: 'scene-1',
                displaySceneNumber: '4',
                shots: [for (var i = 1; i <= 30; i++) _buildShot(id: 'shot-$i', code: '4/$i')],
              ),
            ],
          ),
        ],
        episodes: const [],
        placedDayNumbersByShotId: const {},
        storyboardThumbnailPathByShotId: const {},
      ),
    );
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
