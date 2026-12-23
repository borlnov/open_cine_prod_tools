// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_continuity_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_list_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_note_sheet.dart';

/// Mount [child] on a phone-sized surface.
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

/// Build a continuity sheet with two characters and one note.
OcptOnSetContinuitySheet _continuity({
  required VoidCallback? onNoteRequested,
  ValueChanged<String>? onNoteTapped,
  ValueChanged<String?>? onFilterChanged,
}) => OcptOnSetContinuitySheet(
  title: "Continuity · sequence 2",
  characters: const [(roleId: "r1", name: "Marc"), (roleId: "r2", name: "Lea")],
  selectedRoleId: null,
  sections: const [
    (
      title: "Props",
      photos: [],
      rows: [(id: "n1", body: "Mug in the left hand", shotCode: "2B", character: "Marc")],
    ),
  ],
  emptyLine: null,
  onFilterChanged: onFilterChanged ?? (_) {},
  onNoteTapped: onNoteTapped,
  onNoteRequested: onNoteRequested,
  onPhotoRequested: null,
  onPhotoTapped: null,
  onAllShotsRequested: () {},
  onClosed: () {},
);

/// Run the widget tests of the continuity sheet and of the note sheet.
void main() {
  testWidgets('the continuity sheet shows its chips, its notes and a Note button', (tester) async {
    String? filtered = "none";
    await _mount(
      tester,
      _continuity(onNoteRequested: () {}, onFilterChanged: (id) => filtered = id),
    );

    expect(find.text("All"), findsOneWidget);
    expect(find.text("Marc"), findsWidgets);
    expect(find.text("2B"), findsOneWidget);
    expect(find.text("Note"), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, "Lea"));
    expect(filtered, "r2");
  });

  testWidgets('under a read-only preview the sheet has no Note button and plain rows', (
    tester,
  ) async {
    await _mount(tester, _continuity(onNoteRequested: null));

    expect(find.text("Note"), findsNothing);
    expect(tester.widget<OcptOnSetListRow>(find.byType(OcptOnSetListRow)).onTap, isNull);
  });

  testWidgets('the note sheet proposes earlier texts and fills the field from one', (tester) async {
    String? typed;
    await _mount(
      tester,
      OcptOnSetNoteSheet(
        title: "New note",
        shotSegmentLabel: "This shot (2/3)",
        isWholeSequence: false,
        topic: OcptOnSetTopic.continuity,
        characters: const [],
        roleId: null,
        initialBody: "",
        isEditing: false,
        proposalsFor: (query) => ["Mug in the left hand"],
        onScopeChanged: (_) {},
        onTopicChanged: (_) {},
        onRoleChanged: (_) {},
        onBodyChanged: (body) => typed = body,
        onSaved: () {},
        onDeleteRequested: null,
        onClosed: () {},
      ),
    );

    expect(
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, "Save")).onPressed,
      isNull,
    );

    await tester.enterText(find.byType(TextField), "mu");
    await tester.pump();
    await tester.tap(find.text("Mug in the left hand"));
    await tester.pump();

    expect(typed, "Mug in the left hand");
    expect(find.text("Delete note"), findsNothing);
  });
}
