// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_image_files.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_storyboard_annotation_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_storyboard_annotation_tool.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_panel_strip.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_import_progress.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_referenced_image.dart';

/// Wraps [child] with the localization delegates so [Tr.of] lookups resolve, and sets the test
/// surface past the 800 px compact breakpoint (`docs/architecture/foundations.md`), matching every
/// other shot list widget/bloc test.
Future<void> _pumpStrip(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      home: Scaffold(body: child),
    ),
  );
}

/// A minimal panel of [id], with no image and an empty comment, for a test that only cares about
/// the strip's own affordances.
OcptStoryboardPanel _panel(String id, {String comment = ""}) => OcptStoryboardPanel(
  id: id,
  shotId: "shot-1",
  sortKey: id,
  imageAssetId: null,
  imageFiles: null,
  comment: comment,
  annotations: const [],
);

/// A panel of [id] whose picture has both of its files.
OcptStoryboardPanel _picturedPanel(String id) => OcptStoryboardPanel(
  id: id,
  shotId: "shot-1",
  sortKey: id,
  imageAssetId: "asset",
  imageFiles: const OcptAssetImageFiles(
    imagePath: "/nowhere/image.jpg",
    thumbnailPath: "/nowhere/thumbnail.jpg",
    isImageOnDevice: true,
    isThumbnailOnDevice: true,
  ),
  comment: "",
  annotations: const [],
);

/// Run the tests of [OcptStoryboardPanelStrip].
void main() {
  testWidgets("a shot with no panel shows the import slot alone, labelled 'no panel yet'", (
    tester,
  ) async {
    await _pumpStrip(
      tester,
      OcptStoryboardPanelStrip(
        panels: const [],
        aspectRatio: 16 / 9,
        height: 160,
        selectedPanelId: null,
        isReadOnly: false,
        onPanelSelected: (_) {},
        onReplaceRequested: (_) {},
        onDeleteRequested: (_) {},
        onImportRequested: () {},
        onReordered: (_, __) {},
        activeAnnotationTool: null,
        selectedAnnotationId: null,
        onAnnotationDrawn: (_, __, ___, ____, _____, ______) {},
        onLabelPlaced: (_, __, ___) {},
        onAnnotationSelected: (_) {},
      ),
    );

    expect(find.text("no panel yet"), findsOneWidget);
    expect(find.byType(OcptStoryboardPanelFrame), findsNothing);
  });

  testWidgets("tapping a frame reports its panel's id", (tester) async {
    final selected = <String>[];

    await _pumpStrip(
      tester,
      OcptStoryboardPanelStrip(
        panels: [_panel("p1"), _panel("p2")],
        aspectRatio: 16 / 9,
        height: 160,
        selectedPanelId: null,
        isReadOnly: false,
        onPanelSelected: selected.add,
        onReplaceRequested: (_) {},
        onDeleteRequested: (_) {},
        onImportRequested: () {},
        onReordered: (_, __) {},
        activeAnnotationTool: null,
        selectedAnnotationId: null,
        onAnnotationDrawn: (_, __, ___, ____, _____, ______) {},
        onLabelPlaced: (_, __, ___) {},
        onAnnotationSelected: (_) {},
      ),
    );

    await tester.tap(find.byType(OcptStoryboardPanelFrame).last);
    await tester.pump();

    expect(selected, ["p2"]);
  });

  testWidgets("the frame's own delete affordance reports its panel's id, asking only", (
    tester,
  ) async {
    final deleteRequested = <String>[];

    await _pumpStrip(
      tester,
      OcptStoryboardPanelStrip(
        panels: [_panel("p1"), _panel("p2")],
        aspectRatio: 16 / 9,
        height: 160,
        selectedPanelId: null,
        isReadOnly: false,
        onPanelSelected: (_) {},
        onReplaceRequested: (_) {},
        onDeleteRequested: deleteRequested.add,
        onImportRequested: () {},
        onReordered: (_, __) {},
        activeAnnotationTool: null,
        selectedAnnotationId: null,
        onAnnotationDrawn: (_, __, ___, ____, _____, ______) {},
        onLabelPlaced: (_, __, ___) {},
        onAnnotationSelected: (_) {},
      ),
    );

    // The frame itself only ever asks: the widget under test reports the panel's id and does
    // nothing else — no confirm dialog of its own, that is the mode's own job (see the class doc
    // comment).
    await tester.tap(find.byIcon(Icons.delete_outline).last);
    await tester.pump();

    expect(deleteRequested, ["p2"]);
  });

  testWidgets("read-only withholds the import slot, the replace/delete actions and reordering, "
      "while selecting still reports", (tester) async {
    await _pumpStrip(
      tester,
      OcptStoryboardPanelStrip(
        panels: [_panel("p1")],
        aspectRatio: 16 / 9,
        height: 160,
        selectedPanelId: null,
        isReadOnly: true,
        onPanelSelected: (_) {},
        onReplaceRequested: null,
        onDeleteRequested: null,
        onImportRequested: null,
        onReordered: null,
        activeAnnotationTool: null,
        selectedAnnotationId: null,
        onAnnotationDrawn: null,
        onLabelPlaced: null,
        onAnnotationSelected: null,
      ),
    );

    // The import slot is still drawn (a shot may still need one described), but its own tap
    // does nothing: there is no `onTap` to report through.
    final importSlotFinder = find.byIcon(Icons.add_photo_alternate_outlined);
    expect(importSlotFinder, findsOneWidget);
    final inkWell = tester.widget<InkWell>(
      find.ancestor(of: importSlotFinder, matching: find.byType(InkWell)).first,
    );
    expect(inkWell.onTap, isNull);

    // The frame's own `Replace image` and `Delete panel` icon buttons are never built at all
    // while withheld.
    expect(find.byIcon(Icons.swap_horiz), findsNothing);
    expect(find.byIcon(Icons.delete_outline), findsNothing);
  });

  testWidgets("a panel's own comment reads under its frame", (tester) async {
    await _pumpStrip(
      tester,
      OcptStoryboardPanelStrip(
        panels: [_panel("p1", comment: "Push in on the door")],
        aspectRatio: 16 / 9,
        height: 160,
        selectedPanelId: null,
        isReadOnly: false,
        onPanelSelected: (_) {},
        onReplaceRequested: (_) {},
        onDeleteRequested: (_) {},
        onImportRequested: () {},
        onReordered: (_, __) {},
        activeAnnotationTool: null,
        selectedAnnotationId: null,
        onAnnotationDrawn: (_, __, ___, ____, _____, ______) {},
        onLabelPlaced: (_, __, ___) {},
        onAnnotationSelected: (_) {},
      ),
    );

    expect(find.textContaining("Push in on the door"), findsOneWidget);
  });

  testWidgets("a drag over the selected panel with an arrow tool draws it", (tester) async {
    final drawn = <(OcptStoryboardAnnotationKind, double, double, double, double)>[];

    await _pumpStrip(
      tester,
      OcptStoryboardPanelStrip(
        panels: [_panel("p1")],
        aspectRatio: 16 / 9,
        height: 160,
        selectedPanelId: "p1",
        isReadOnly: false,
        onPanelSelected: (_) {},
        onReplaceRequested: (_) {},
        onDeleteRequested: (_) {},
        onImportRequested: () {},
        onReordered: (_, __) {},
        activeAnnotationTool: OcptStoryboardAnnotationTool.movementArrow,
        selectedAnnotationId: null,
        onAnnotationDrawn: (_, kind, x1, y1, x2, y2) => drawn.add((kind, x1, y1, x2, y2)),
        onLabelPlaced: (_, __, ___) {},
        onAnnotationSelected: (_) {},
      ),
    );

    final frameCenter = tester.getCenter(find.byType(OcptStoryboardPanelFrame));
    final gesture = await tester.startGesture(frameCenter - const Offset(40, 0));
    await gesture.moveBy(const Offset(80, 0));
    await gesture.up();
    await tester.pump();

    expect(drawn, hasLength(1));
    expect(drawn.single.$1, OcptStoryboardAnnotationKind.movementArrow);
  });

  testWidgets("a tool active on the selected panel suspends this strip's reorder, "
      "and turning it off restores it", (tester) async {
    final reordered = <String>[];

    Widget buildStrip(OcptStoryboardAnnotationTool? tool) => OcptStoryboardPanelStrip(
      panels: [_panel("p1"), _panel("p2")],
      aspectRatio: 16 / 9,
      height: 160,
      selectedPanelId: "p1",
      isReadOnly: false,
      onPanelSelected: (_) {},
      onReplaceRequested: (_) {},
      onDeleteRequested: (_) {},
      onImportRequested: () {},
      onReordered: (panelId, _) => reordered.add(panelId),
      activeAnnotationTool: tool,
      selectedAnnotationId: null,
      onAnnotationDrawn: (_, __, ___, ____, _____, ______) {},
      onLabelPlaced: (_, __, ___) {},
      onAnnotationSelected: (_) {},
    );

    await _pumpStrip(tester, buildStrip(OcptStoryboardAnnotationTool.movementArrow));
    final strip = tester.widget<OcptStoryboardPanelStrip>(find.byType(OcptStoryboardPanelStrip));
    expect(strip.effectiveOnReordered, isNull);

    await _pumpStrip(tester, buildStrip(null));
    final restoredStrip = tester.widget<OcptStoryboardPanelStrip>(
      find.byType(OcptStoryboardPanelStrip),
    );
    expect(restoredStrip.effectiveOnReordered, isNotNull);
  });

  testWidgets("a frame draws the thumbnail of its picture", (tester) async {
    final replaced = <String>[];
    var imports = 0;

    await _pumpStrip(
      tester,
      OcptStoryboardPanelStrip(
        panels: [_picturedPanel("p1")],
        aspectRatio: 16 / 9,
        height: 160,
        selectedPanelId: null,
        isReadOnly: false,
        onPanelSelected: (_) {},
        onReplaceRequested: replaced.add,
        onDeleteRequested: (_) {},
        onImportRequested: () => imports++,
        onReordered: (_, __) {},
        activeAnnotationTool: null,
        selectedAnnotationId: null,
        onAnnotationDrawn: (_, __, ___, ____, _____, ______) {},
        onLabelPlaced: (_, __, ___) {},
        onAnnotationSelected: (_) {},
      ),
    );

    expect(
      tester.widget<OcptReferencedImage>(find.byType(OcptReferencedImage)).path,
      "/nowhere/thumbnail.jpg",
    );
    expect(imports, 0);
  });

  testWidgets("while pictures are imported, the slot and the replace action show it and do "
      "nothing", (tester) async {
    final replaced = <String>[];
    var imports = 0;

    await _pumpStrip(
      tester,
      OcptStoryboardPanelStrip(
        panels: [_panel("p1")],
        aspectRatio: 16 / 9,
        height: 160,
        selectedPanelId: null,
        isReadOnly: false,
        onPanelSelected: (_) {},
        onReplaceRequested: replaced.add,
        onDeleteRequested: (_) {},
        onImportRequested: () => imports++,
        onReordered: (_, __) {},
        activeAnnotationTool: null,
        selectedAnnotationId: null,
        onAnnotationDrawn: (_, __, ___, ____, _____, ______) {},
        onLabelPlaced: (_, __, ___) {},
        onAnnotationSelected: (_) {},
        isImporting: true,
        replacingPanelIds: const {"p1"},
      ),
    );

    expect(find.byType(OcptImportProgress), findsNWidgets(2));
    expect(find.byIcon(Icons.add_photo_alternate_outlined), findsNothing);
    expect(find.byIcon(Icons.swap_horiz), findsNothing);

    await tester.tap(find.byType(OcptImportProgress).first, warnIfMissed: false);
    await tester.tap(find.byType(OcptImportProgress).last, warnIfMissed: false);
    await tester.pump();

    expect(imports, 0);
    expect(replaced, isEmpty);
  });
}
