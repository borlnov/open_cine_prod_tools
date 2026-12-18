// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_role.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_field_suggestions.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_check_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_difficulty_axis.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_editable_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_difficulty_rating.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_inspector_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_inspector_panel.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// Wraps [child] with the localization delegates so [Tr.of] lookups resolve.
Widget _wrapInApp(Widget child) => MaterialApp(
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  home: Scaffold(body: SizedBox(width: 320, child: child)),
);

/// Grows the test surface tall enough that the whole (long, scrolling) panel is built and
/// hit-testable without having to scroll it, restoring the default size once the test ends.
Future<void> _useTallSurface(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(320, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

/// Builds a shot with the fields these tests read, everything else left at a neutral value.
OcptShot _buildShot({
  String id = "shot-1",
  String code = "1/1",
  OcptShotStatus status = OcptShotStatus.toShoot,
  List<String> characters = const ["LÉA"],
  List<String> characterRoleIds = const ["role-LÉA"],
  int difficultySet = 1,
  int difficultyCamera = 1,
  int difficultyActing = 1,
  int difficultySound = 1,
  bool needsCheck = false,
  OcptShotCheckReason? checkReason,
  bool isMos = false,
  OcptSoundOnlyKind? soundOnlyKind,
}) => OcptShot(
  id: id,
  screenplayId: "screenplay",
  sceneId: "scene",
  orphanedHeading: null,
  position: 0,
  shotSize: "Wide shot",
  abbreviation: "WS",
  framing: "Eye level",
  cameraMove: "Static",
  lens: "35 mm",
  recordingFormat: "4K · 25 fps",
  estimatedDurationMs: null,
  shootingDay: null,
  plannedTakes: null,
  sound: "",
  status: status,
  difficultySet: difficultySet,
  difficultyCamera: difficultyCamera,
  difficultyActing: difficultyActing,
  difficultySound: difficultySound,
  isMos: isMos,
  soundOnlyKind: soundOnlyKind,
  notes: "",
  locationNotes: "",
  needsCheck: needsCheck,
  checkReason: checkReason,
  characters: characters,
  characterRoleIds: characterRoleIds,
  coverageRanges: const [],
  code: code,
  averageDifficulty: (difficultySet + difficultyCamera + difficultyActing + difficultySound) / 4,
);

/// The text field of the panel's estimated duration row, the one field of the panel bound to
/// something other than free text.
TextField _durationFieldOf(WidgetTester tester) => tester.widget<TextField>(
  find.descendant(
    of: find.ancestor(
      of: find.text("ESTIMATED DURATION (MM:SS)"),
      matching: find.byType(OcptShotInspectorField),
    ),
    matching: find.byType(TextField),
  ),
);

/// Builds a panel with a sensible default of every field, only the fields a given test cares
/// about overridden.
Widget _buildPanel({
  OcptShot? shot,
  List<OcptRole> roles = const [
    OcptRole(
      id: "role-LÉA",
      name: "LÉA",
      personId: null,
      kind: OcptRoleKind.speaking,
      isFromScreenplay: true,
      orphanedName: null,
      castingNotes: "",
      number: 1,
      episodeIds: [],
    ),
  ],
  void Function(OcptShotDifficultyAxis axis, int value)? onDifficultyChanged,
  ValueChanged<bool>? onMosChanged,
  ValueChanged<OcptSoundOnlyKind>? onSoundOnlyKindChanged,
  ValueChanged<String>? onCharacterToggled,
  ValueChanged<String>? onCharacterAdded,
  void Function(OcptShotListEditableField field, String rawValue)? onFieldChanged,
  String Function(OcptShotListEditableField field)? fieldValueOf,
  VoidCallback? onMarkAsChecked,
  VoidCallback? onSelectCoverageRequested,
  VoidCallback? onDeleteRequested,
  bool isReadOnly = false,
}) => OcptShotInspectorPanel(
  shot: shot,
  sequenceHeading: "INT. LÉA'S FLAT - NIGHT",
  sequenceDisplayNumber: "1",
  roles: roles,
  suggestions: const OcptShotFieldSuggestions.empty(),
  coverageLayout: null,
  otherShotsCoverageRanges: const {},
  staleCoverageRangeIds: const {},
  fieldValueOf: fieldValueOf ?? (field) => "",
  onDifficultyChanged: onDifficultyChanged ?? (_, __) {},
  onMosChanged: onMosChanged ?? (_) {},
  onSoundOnlyKindChanged: onSoundOnlyKindChanged ?? (_) {},
  onCharacterToggled: onCharacterToggled ?? (_) {},
  onCharacterAdded: onCharacterAdded ?? (_) {},
  onFieldChanged: onFieldChanged ?? (_, __) {},
  onSelectCoverageRequested: onSelectCoverageRequested ?? () {},
  onCoverageClearAll: () {},
  onMarkAsChecked: onMarkAsChecked ?? () {},
  onDeleteRequested: onDeleteRequested,
  isReadOnly: isReadOnly,
);

/// Run the tests of [OcptShotInspectorPanel].
void main() {
  testWidgets("a read-only panel reads the shot out and withholds every control", (tester) async {
    await _useTallSurface(tester);
    final toggled = <String>[];
    final rated = <int>[];

    await tester.pumpWidget(
      _wrapInApp(
        _buildPanel(
          shot: _buildShot(needsCheck: true, checkReason: OcptShotCheckReason.coveredTextChanged),
          onCharacterToggled: toggled.add,
          onDifficultyChanged: (axis, value) => rated.add(value),
          onDeleteRequested: () {},
          isReadOnly: true,
        ),
      ),
    );

    // What the shot *is* stays on screen, warning included.
    expect(find.text("Shot 1/1"), findsOneWidget);
    expect(find.text("LÉA"), findsOneWidget);
    expect(
      find.text("The screenplay text one of this shot's coverage ranges covers has changed."),
      findsOneWidget,
    );

    // Nothing that would write is left.
    expect(find.text("Delete shot"), findsNothing);
    expect(find.text("Mark as checked"), findsNothing);
    expect(_durationFieldOf(tester).readOnly, isTrue);

    await tester.tap(find.text("LÉA"));
    await tester.tap(find.byType(OcptShotDifficultyRating).first);
    await tester.pump();

    expect(toggled, isEmpty);
    expect(rated, isEmpty);
  });

  testWidgets("shows the empty hint when no shot is selected", (tester) async {
    await tester.pumpWidget(_wrapInApp(_buildPanel()));

    expect(find.text("Select a shot to see its details."), findsOneWidget);
    expect(find.text("Delete shot"), findsNothing);
  });

  testWidgets("renders the selected shot's header, sequence and average difficulty", (
    tester,
  ) async {
    await _useTallSurface(tester);
    await tester.pumpWidget(_wrapInApp(_buildPanel(shot: _buildShot(), onDeleteRequested: () {})));

    expect(find.text("Shot 1/1"), findsOneWidget);
    expect(find.text("INT. LÉA'S FLAT - NIGHT"), findsOneWidget);
    expect(find.text("Difficulty — avg. 1.0"), findsOneWidget);
    expect(find.text("Delete shot"), findsOneWidget);
  });

  testWidgets("toggling a character chip reports the role's id", (tester) async {
    final toggled = <String>[];

    await tester.pumpWidget(
      _wrapInApp(_buildPanel(shot: _buildShot(), onCharacterToggled: toggled.add)),
    );

    await tester.tap(find.text("LÉA"));
    await tester.pump();

    expect(toggled, ["role-LÉA"]);
  });

  testWidgets("the status pill is a read-out, not a control", (tester) async {
    await _useTallSurface(tester);
    await tester.pumpWidget(_wrapInApp(_buildPanel(shot: _buildShot())));

    await tester.tap(find.text("To shoot"));
    await tester.pumpAndSettle();

    expect(find.text("To shoot"), findsOneWidget);
    expect(find.text("Shot"), findsNothing);
    expect(find.text("Retake"), findsNothing);
  });

  testWidgets("the production section leaves the scheduling fields out", (tester) async {
    await _useTallSurface(tester);
    await tester.pumpWidget(_wrapInApp(_buildPanel(shot: _buildShot())));

    expect(find.text("ESTIMATED DURATION (MM:SS)"), findsOneWidget);
    expect(find.text("SHOOTING DAY"), findsNothing);
    expect(find.text("PLANNED TAKES"), findsNothing);
  });

  testWidgets("the estimated duration field accepts nothing but a mm:ss duration", (tester) async {
    await _useTallSurface(tester);
    await tester.pumpWidget(
      _wrapInApp(
        _buildPanel(
          shot: _buildShot(),
          fieldValueOf: (field) =>
              field == OcptShotListEditableField.estimatedDuration ? "1:75" : "",
        ),
      ),
    );

    final field = _durationFieldOf(tester);

    expect(field.inputFormatters, ocptShotDurationInputFormatters);
    expect(field.decoration?.hintText, "mm:ss");
    expect(field.decoration?.errorText, "Use the mm:ss format");
  });

  testWidgets("the estimated duration field shows no error for a duration it accepts", (
    tester,
  ) async {
    await _useTallSurface(tester);
    await tester.pumpWidget(
      _wrapInApp(
        _buildPanel(
          shot: _buildShot(),
          fieldValueOf: (field) =>
              field == OcptShotListEditableField.estimatedDuration ? "01:30" : "",
        ),
      ),
    );

    expect(_durationFieldOf(tester).decoration?.errorText, isNull);
  });

  testWidgets("the fields written as a sentence are as tall as the director's notes", (
    tester,
  ) async {
    await _useTallSurface(tester);
    await tester.pumpWidget(_wrapInApp(_buildPanel(shot: _buildShot())));

    /// The text field of the inspector field labelled [label].
    TextField fieldOf(String label) => tester.widget<TextField>(
      find.descendant(
        of: find.ancestor(of: find.text(label), matching: find.byType(OcptShotInspectorField)),
        matching: find.byType(TextField),
      ),
    );

    for (final label in const ["FRAMING & COMPOSITION", "CAMERA MOVE", "SOUND"]) {
      expect(fieldOf(label).minLines, greaterThan(1), reason: label);
      expect(fieldOf(label).maxLines, isNull, reason: label);
    }

    expect(fieldOf("SHOT SIZE").maxLines, 1);
  });

  testWidgets("the abbreviation sits right under the shot size, in a box of its own width", (
    tester,
  ) async {
    await _useTallSurface(tester);
    await tester.pumpWidget(
      _wrapInApp(
        _buildPanel(
          shot: _buildShot(),
          fieldValueOf: (field) => field == OcptShotListEditableField.abbreviation ? "PM" : "",
        ),
      ),
    );

    /// The rectangle of the text field of the inspector field labelled [label].
    Rect fieldRectOf(String label) => tester.getRect(
      find.descendant(
        of: find.ancestor(of: find.text(label), matching: find.byType(OcptShotInspectorField)),
        matching: find.byType(TextField),
      ),
    );

    final shotSizeRect = fieldRectOf("SHOT SIZE");
    final abbreviationRect = fieldRectOf("ABBREVIATION");

    expect(abbreviationRect.top, greaterThan(shotSizeRect.top));
    expect(abbreviationRect.bottom, lessThan(fieldRectOf("FRAMING & COMPOSITION").top));
    expect(abbreviationRect.width, lessThan(shotSizeRect.width));
    expect(abbreviationRect.left, shotSizeRect.left);

    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.ancestor(
                of: find.text("ABBREVIATION"),
                matching: find.byType(OcptShotInspectorField),
              ),
              matching: find.byType(TextField),
            ),
          )
          .controller
          ?.text,
      "PM",
    );
  });

  testWidgets("clicking a difficulty dot reports the axis and value", (tester) async {
    await _useTallSurface(tester);
    OcptShotDifficultyAxis? reportedAxis;
    int? reportedValue;

    await tester.pumpWidget(
      _wrapInApp(
        _buildPanel(
          shot: _buildShot(),
          onDifficultyChanged: (axis, value) {
            reportedAxis = axis;
            reportedValue = value;
          },
        ),
      ),
    );

    // The four difficulty rows are laid out in axis order: Set, Camera move, Acting, Sound. The
    // third row (Acting) is what this test clicks into, its fifth dot (value 4).
    final actingRow = find.byType(OcptShotDifficultyRating).at(2);
    final dots = find.descendant(of: actingRow, matching: find.byType(InkWell));
    await tester.tap(dots.at(4));
    await tester.pump();

    expect(reportedAxis, OcptShotDifficultyAxis.acting);
    expect(reportedValue, 4);
  });

  testWidgets("clicking delete shot dispatches the delete request", (tester) async {
    await _useTallSurface(tester);
    var deleteRequested = false;

    await tester.pumpWidget(
      _wrapInApp(_buildPanel(shot: _buildShot(), onDeleteRequested: () => deleteRequested = true)),
    );

    await tester.tap(find.text("Delete shot"));
    await tester.pump();

    expect(deleteRequested, isTrue);
  });

  testWidgets("the Needs checking callout is absent when the shot doesn't need checking", (
    tester,
  ) async {
    await _useTallSurface(tester);
    await tester.pumpWidget(_wrapInApp(_buildPanel(shot: _buildShot())));

    expect(find.text("Mark as checked"), findsNothing);
  });

  testWidgets("the Needs checking callout shows the covered-text-changed reason", (tester) async {
    await _useTallSurface(tester);
    await tester.pumpWidget(
      _wrapInApp(
        _buildPanel(
          shot: _buildShot(needsCheck: true, checkReason: OcptShotCheckReason.coveredTextChanged),
        ),
      ),
    );

    expect(
      find.text("The screenplay text one of this shot's coverage ranges covers has changed."),
      findsOneWidget,
    );
    expect(find.text("Mark as checked"), findsOneWidget);
  });

  testWidgets("the Needs checking callout shows the coverage-out-of-bounds reason", (tester) async {
    await _useTallSurface(tester);
    await tester.pumpWidget(
      _wrapInApp(
        _buildPanel(
          shot: _buildShot(needsCheck: true, checkReason: OcptShotCheckReason.coverageOutOfBounds),
        ),
      ),
    );

    expect(
      find.text(
        "One of this shot's coverage ranges no longer fits inside its scene and was clamped.",
      ),
      findsOneWidget,
    );
  });

  testWidgets("the Needs checking callout shows the scene-deleted reason", (tester) async {
    await _useTallSurface(tester);
    await tester.pumpWidget(
      _wrapInApp(
        _buildPanel(
          shot: _buildShot(needsCheck: true, checkReason: OcptShotCheckReason.sceneDeleted),
        ),
      ),
    );

    expect(find.text("This shot's scene was removed from the screenplay."), findsOneWidget);
  });

  testWidgets("the Needs checking callout of a shot added on set says so and can be cleared", (
    tester,
  ) async {
    await _useTallSurface(tester);
    var markedAsChecked = false;

    await tester.pumpWidget(
      _wrapInApp(
        _buildPanel(
          shot: _buildShot(needsCheck: true, checkReason: OcptShotCheckReason.addedOnSet),
          onMarkAsChecked: () => markedAsChecked = true,
        ),
      ),
    );

    expect(
      find.text("This shot was added during the shoot and is still to be completed."),
      findsOneWidget,
    );
    expect(find.text("Mark as checked"), findsNothing);

    await tester.tap(find.text("Mark as complete"));
    await tester.pump();

    expect(markedAsChecked, isTrue);
  });

  testWidgets("Mark as checked is filled with the callout's own warning colour", (tester) async {
    await _useTallSurface(tester);
    await tester.pumpWidget(
      _wrapInApp(
        _buildPanel(
          shot: _buildShot(needsCheck: true, checkReason: OcptShotCheckReason.sceneDeleted),
        ),
      ),
    );

    // A filled button, not a bare label: the action has to carry its own background against the
    // callout's tinted one.
    final button = tester.widget<FilledButton>(
      find.ancestor(of: find.text("Mark as checked"), matching: find.byType(FilledButton)),
    );
    final context = tester.element(find.byType(OcptShotInspectorPanel));
    expect(button.style?.backgroundColor?.resolve({}), ocptWarningColor(context));
  });

  testWidgets("clicking Mark as checked reports it", (tester) async {
    await _useTallSurface(tester);
    var markedAsChecked = false;

    await tester.pumpWidget(
      _wrapInApp(
        _buildPanel(
          shot: _buildShot(needsCheck: true, checkReason: OcptShotCheckReason.sceneDeleted),
          onMarkAsChecked: () => markedAsChecked = true,
        ),
      ),
    );

    await tester.tap(find.text("Mark as checked"));
    await tester.pump();

    expect(markedAsChecked, isTrue);
  });

  testWidgets("the sound segments show the flag and report a switch both ways", (tester) async {
    await _useTallSurface(tester);
    final toggled = <bool>[];

    await tester.pumpWidget(
      _wrapInApp(_buildPanel(shot: _buildShot(isMos: true), onMosChanged: toggled.add)),
    );

    final segments = find.byKey(const ValueKey("shot-inspector-mos-segments"));
    expect(tester.widget<SegmentedButton<bool>>(segments).selected, {true});

    await tester.tap(find.text("With sound"));
    await tester.pump();
    expect(toggled, [false]);

    await tester.pumpWidget(_wrapInApp(_buildPanel(shot: _buildShot(), onMosChanged: toggled.add)));
    expect(tester.widget<SegmentedButton<bool>>(segments).selected, {false});

    await tester.tap(find.text("No sound"));
    await tester.pump();
    expect(toggled, [false, true]);
  });

  testWidgets("a read-only panel reads the sound segments out without a way to change them", (
    tester,
  ) async {
    await _useTallSurface(tester);
    final toggled = <bool>[];

    await tester.pumpWidget(
      _wrapInApp(
        _buildPanel(shot: _buildShot(isMos: true), onMosChanged: toggled.add, isReadOnly: true),
      ),
    );

    final segments = find.byKey(const ValueKey("shot-inspector-mos-segments"));
    expect(tester.widget<SegmentedButton<bool>>(segments).selected, {true});
    expect(tester.widget<SegmentedButton<bool>>(segments).onSelectionChanged, isNull);

    await tester.tap(find.text("With sound"), warnIfMissed: false);
    await tester.pump();

    expect(toggled, isEmpty);
  });

  testWidgets(
    "a shot without sound shows its sound difficulty at 0, disabled, and keeps its note",
    (tester) async {
      await _useTallSurface(tester);
      final rated = <OcptShotDifficultyAxis>[];

      await tester.pumpWidget(
        _wrapInApp(
          _buildPanel(
            shot: _buildShot(isMos: true, difficultySound: 3),
            onDifficultyChanged: (axis, value) => rated.add(axis),
          ),
        ),
      );

      final sound = tester
          .widgetList<OcptShotDifficultyRating>(find.byType(OcptShotDifficultyRating))
          .last;
      expect(sound.value, 0);
      expect(sound.onChanged, isNull);
      expect(sound.isDisabled, isTrue);

      final others = tester.widgetList<OcptShotDifficultyRating>(
        find.byType(OcptShotDifficultyRating),
      );
      expect(others.first.onChanged, isNotNull);

      // The sound note stays editable: playback or wild lines still involve the sound crew.
      final note = find.byType(OcptShotInspectorField);
      expect(note, findsWidgets);
      expect(
        tester
            .widgetList<OcptShotInspectorField>(note)
            .singleWhere((field) => field.label == "Sound")
            .onChanged,
        isNotNull,
      );
    },
  );

  testWidgets("a sound-only take keeps only its five fields and withholds the camera side", (
    tester,
  ) async {
    await _useTallSurface(tester);

    await tester.pumpWidget(
      _wrapInApp(
        _buildPanel(
          shot: _buildShot(code: "1/S1", soundOnlyKind: OcptSoundOnlyKind.ambience),
        ),
      ),
    );

    expect(find.text("1 · Sound only 1"), findsWidgets);
    expect(find.byKey(const ValueKey("shot-inspector-sound-only-kind")), findsOneWidget);
    expect(find.text("Ambience"), findsOneWidget);
    expect(find.text("TITLE"), findsOneWidget);
    expect(find.text("SOUND"), findsOneWidget);
    expect(find.text("LÉA"), findsWidgets);
    expect(find.text("ESTIMATED DURATION (MM:SS)"), findsOneWidget);

    for (final withheld in ["Lens", "Camera move", "Framing", "Scenario coverage"]) {
      expect(find.text(withheld), findsNothing, reason: withheld);
    }
    expect(find.byType(OcptShotDifficultyRating), findsNothing);
    expect(find.byKey(const ValueKey("shot-inspector-mos-segments")), findsNothing);
  });

  testWidgets("a sound-only take's nature is changed through its selector", (tester) async {
    await _useTallSurface(tester);
    final picked = <OcptSoundOnlyKind>[];

    await tester.pumpWidget(
      _wrapInApp(
        _buildPanel(
          shot: _buildShot(code: "1/S1", soundOnlyKind: OcptSoundOnlyKind.ambience),
          onSoundOnlyKindChanged: picked.add,
        ),
      ),
    );
    await tester.tap(find.text("Room tone"));
    await tester.pump();

    expect(picked, [OcptSoundOnlyKind.roomTone]);
  });

  testWidgets("a read-only sound-only take offers no way to change its nature", (tester) async {
    await _useTallSurface(tester);
    final picked = <OcptSoundOnlyKind>[];

    await tester.pumpWidget(
      _wrapInApp(
        _buildPanel(
          shot: _buildShot(code: "1/S1", soundOnlyKind: OcptSoundOnlyKind.ambience),
          onSoundOnlyKindChanged: picked.add,
          isReadOnly: true,
        ),
      ),
    );
    await tester.tap(find.text("Room tone"));
    await tester.pump();

    expect(picked, isEmpty);
  });
}
