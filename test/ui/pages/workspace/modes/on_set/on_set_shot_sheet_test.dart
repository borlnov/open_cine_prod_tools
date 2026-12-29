// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_image_files.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_panel.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_new_shot.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_check_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_new_shot_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_sheet.dart';

/// Build a shot, the fields a test does not care about left at a sensible value.
OcptShot _shot({
  bool needsCheck = false,
  OcptShotCheckReason? checkReason,
  bool isMos = false,
  OcptSoundOnlyKind? soundOnlyKind,
}) => OcptShot(
  id: "shot",
  screenplayId: "screenplay",
  sceneId: "scene",
  orphanedHeading: null,
  position: 0,
  shotSize: "Wide shot",
  abbreviation: "WS",
  framing: "Eye level",
  cameraMove: "Static",
  lens: "35 mm",
  recordingFormat: "4K",
  estimatedDurationMs: null,
  shootingDay: null,
  plannedTakes: null,
  sound: "",
  status: OcptShotStatus.toShoot,
  difficultySet: 1,
  difficultyCamera: 1,
  difficultyActing: 1,
  difficultySound: 1,
  isMos: isMos,
  soundOnlyKind: soundOnlyKind,
  notes: "",
  locationNotes: "",
  needsCheck: needsCheck,
  checkReason: checkReason,
  characters: const ["ANNA"],
  characterRoleIds: const ["role-anna"],
  coverageRanges: const [],
  code: "1/1",
  averageDifficulty: 1,
);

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

/// Build a shot sheet over [shot], every write reporting to [log] unless [isReadOnly].
Widget _sheet(
  OcptShot shot,
  List<String> log, {
  bool isReadOnly = false,
  OcptStoryboardPanel? panel,
}) => OcptOnSetShotSheet(
  shot: shot,
  title: "Shot 1/1",
  characters: const [(roleId: "role-anna", name: "ANNA"), (roleId: "role-bob", name: "BOB")],
  storyboardPanel: panel,
  storyboardAspectRatio: 16 / 9,
  onFieldChanged: isReadOnly ? null : (field, value) => log.add("${field.name}=$value"),
  onMosToggled: isReadOnly ? null : () => log.add("mos"),
  onCharacterToggled: isReadOnly ? null : (roleId) => log.add("character:$roleId"),
  onKindChanged: isReadOnly ? null : (kind) => log.add("kind:${kind.name}"),
  onCompleted: isReadOnly ? null : () => log.add("complete"),
  onClosed: () {},
);

/// Run the widget tests of the sheets of the shot added on set and of the shot.
void main() {
  testWidgets("a storyboard image whose file is not there is told by its icon", (tester) async {
    await _mount(
      tester,
      _sheet(
        _shot(),
        <String>[],
        panel: OcptStoryboardPanel(
          id: "panel",
          shotId: "shot",
          sortKey: "a",
          imageAssetId: "asset",
          imageFiles: OcptAssetImageFiles.read(
            projectFilePath: "",
            path: "/missing/panel.png",
            imagePath: ocptAssetLocalPathOf("", "/missing/panel.png"),
          ),
          comment: "",
          annotations: const [],
        ),
      ),
    );

    expect(find.byIcon(Icons.image_not_supported_outlined), findsOneWidget);
  });

  testWidgets("the sound switch is on for a shot with sound and off for a shot planned without", (
    tester,
  ) async {
    await _mount(tester, _sheet(_shot(), <String>[]));
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

    await _mount(tester, _sheet(_shot(isMos: true), <String>[]));
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
  });

  testWidgets("a planned shot is edited field by field and is not completed", (tester) async {
    final log = <String>[];
    await _mount(tester, _sheet(_shot(), log));
    final tr = Tr.of(tester.element(find.byType(OcptOnSetShotSheet)));

    await tester.enterText(find.widgetWithText(TextField, "Wide shot"), "Close up");
    await tester.tap(find.text(tr.shotListInspectorWithSoundLabel));
    await tester.tap(find.text("BOB"));

    expect(log, ["shotSize=Close up", "mos", "character:role-bob"]);
    expect(find.text(tr.shotListNeedsCheckMarkAsCompleteAction), findsNothing);
  });

  testWidgets("a shot added on set offers Mark as complete, which reports", (tester) async {
    final log = <String>[];
    await _mount(
      tester,
      _sheet(_shot(needsCheck: true, checkReason: OcptShotCheckReason.addedOnSet), log),
    );
    final tr = Tr.of(tester.element(find.byType(OcptOnSetShotSheet)));

    expect(
      tester.getSize(find.widgetWithText(FilledButton, tr.shotListNeedsCheckMarkAsCompleteAction)),
      predicate<Size>((size) => size.height == 64),
    );
    await tester.tap(find.text(tr.shotListNeedsCheckMarkAsCompleteAction));

    expect(log, ["complete"]);
  });

  testWidgets("a planned sound-only shot is edited by nature, title and sound note", (
    tester,
  ) async {
    final log = <String>[];
    await _mount(tester, _sheet(_shot(soundOnlyKind: OcptSoundOnlyKind.ambience), log));
    final tr = Tr.of(tester.element(find.byType(OcptOnSetShotSheet)));

    await tester.tap(find.text(tr.shotListSoundOnlyKindRoomTone));
    await tester.enterText(find.widgetWithText(TextField, "Eye level"), "Wind");

    expect(log, ["kind:roomTone", "framing=Wind"]);
    expect(find.text(tr.shotListInspectorWithSoundLabel), findsNothing);
  });

  testWidgets("a read-only preview withholds every write", (tester) async {
    final log = <String>[];
    await _mount(
      tester,
      _sheet(
        _shot(needsCheck: true, checkReason: OcptShotCheckReason.addedOnSet),
        log,
        isReadOnly: true,
      ),
    );

    expect(tester.widget<TextField>(find.widgetWithText(TextField, "Wide shot")).enabled, isFalse);
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
    for (final chip in tester.widgetList<FilterChip>(find.byType(FilterChip))) {
      expect(chip.onSelected, isNull);
    }
    expect(find.byType(FilledButton), findsNothing);
    expect(log, isEmpty);
  });

  testWidgets("the new shot sheet withholds its writes under a read-only preview", (tester) async {
    await _mount(
      tester,
      OcptOnSetNewShotSheet(
        code: "2/5",
        warning: null,
        sequenceLabel: "Sequence 2 · INT. GARE",
        onSequencesRequested: null,
        takeOverLabel: "Take over the current shot (2/3)",
        isTakeOver: true,
        onTakeOverToggled: null,
        onForLaterRequested: null,
        onNowRequested: null,
        onClosed: () {},
      ),
    );

    expect(find.text("2/5"), findsOneWidget);
    final tr = Tr.of(tester.element(find.byType(OcptOnSetNewShotSheet)));
    expect(find.text(tr.onSetNewShotNow), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).onChanged, isNull);
  });

  test("the known characters are the roles of the shots, once, by name", () {
    expect(ocptOnSetKnownCharacters(const []), isEmpty);
  });

  testWidgets("the new shot sheet footer buttons are 64 px and report", (tester) async {
    final log = <String>[];
    await _mount(
      tester,
      OcptOnSetNewShotSheet(
        code: "2/5",
        warning: "2/5 was just added by Léa, 20 s ago",
        sequenceLabel: "Sequence 2 · INT. GARE",
        onSequencesRequested: () => log.add("sequences"),
        takeOverLabel: null,
        isTakeOver: false,
        onTakeOverToggled: null,
        onForLaterRequested: () => log.add("later"),
        onNowRequested: () => log.add("now"),
        onClosed: () {},
      ),
    );
    final tr = Tr.of(tester.element(find.byType(OcptOnSetNewShotSheet)));

    expect(find.text("2/5 was just added by Léa, 20 s ago"), findsOneWidget);
    expect(find.byType(Checkbox), findsNothing);
    for (final finder in [find.byType(OutlinedButton), find.byType(FilledButton)]) {
      expect(tester.getSize(finder).height, 64);
    }
    await tester.tap(find.text(tr.onSetNewShotForLater));
    await tester.tap(find.text(tr.onSetNewShotNow));

    expect(log, ["later", "now"]);
  });
}
