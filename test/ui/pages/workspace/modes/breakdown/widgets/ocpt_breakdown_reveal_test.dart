// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_breakdown_scene.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_breakdown_scene_bars.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_scene_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_scene_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_script_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_object_reveal_host.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_reveal_anchor.dart';

/// The number of scenes of the scene list.
const _listCount = 500;

/// The number of scenes of the script, which typesets every one of them.
const _scriptCount = 120;

/// The text of one scene.
const _sceneText = "INT. ROOM - DAY\n\nA lamp sits on the desk.\n";

/// Build the scene [index], sliced out of a screenplay that repeats [_sceneText].
OcptBreakdownScene _scene(int index) => OcptBreakdownScene(
  id: 'scene-$index',
  position: index,
  heading: 'HEADING $index',
  sceneNumber: null,
  charStart: index * _sceneText.length,
  charEnd: (index + 1) * _sceneText.length,
  status: OcptBreakdownSceneStatus.toDo,
  notes: '',
  tags: const [],
  episodeNumber: null,
);

/// Build the request revealing the object of table [table] and row [row], standing in for scene
/// [index].
OcptObjectRevealRequest _request(int index) => OcptObjectRevealRequest(
  request: OcptConflictGoToRequest(tableName: 'scenes', rowId: 'scene-$index', conflictId: 'c'),
);

/// Wrap [child] in an app and a host handing over [request].
Widget _wrap(OcptObjectRevealRequest? request, Widget child) => MaterialApp(
  theme: ocpt_theme.ocptTheme.lightThemeData,
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  home: Scaffold(
    body: OcptObjectRevealHost(request: request, isReady: true, onReveal: (_) {}, child: child),
  ),
);

/// Get the offset of the first scrollable.
double _offset(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;

/// Tell whether [finder] is built and inside the first scrollable.
bool _isInView(WidgetTester tester, Finder finder) {
  if (finder.evaluate().isEmpty) {
    return false;
  }
  final rect = tester.getRect(finder.first);
  final viewport = tester.getRect(find.byType(Scrollable).first);

  return rect.top >= viewport.top - 0.5 && rect.bottom <= viewport.bottom + 0.5;
}

/// Run the tests of the reveal of a scene in the breakdown's list and script.
void main() {
  testWidgets('the scene list scrolls to the 400th of 500 scenes, once', (tester) async {
    await tester.binding.setSurfaceSize(const Size(300, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final scenes = [for (var index = 0; index < _listCount; index++) _scene(index)];
    Widget panel() => OcptBreakdownScenePanel(
      scenes: scenes,
      targetById: ocptBreakdownTargetsById(const []),
      selectedSceneId: null,
      onSceneSelected: (_) {},
      onWarningTapped: (_) {},
      legendEntries: const [],
      hiddenLegendKeys: const {},
      onLegendEntryToggled: (_) {},
      onShowAllLegendKeysRequested: () {},
    );

    await tester.pumpWidget(_wrap(null, panel()));
    expect(find.text('HEADING 399'), findsNothing);
    final request = _request(399);
    await tester.pumpWidget(_wrap(request, panel()));
    await tester.pumpAndSettle();
    expect(_isInView(tester, find.text('HEADING 399')), isTrue);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, 200));
    await tester.pumpAndSettle();
    final moved = _offset(tester);
    await tester.pumpWidget(_wrap(request, panel()));
    await tester.pumpAndSettle();
    expect(_offset(tester), moved);
    await tester.pump(OcptObjectRevealHost.ticketLifetime);
  });

  testWidgets('the scene list does not move for a scene in view', (tester) async {
    await tester.binding.setSurfaceSize(const Size(300, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final scenes = [for (var index = 0; index < _listCount; index++) _scene(index)];
    Widget panel() => OcptBreakdownScenePanel(
      scenes: scenes,
      targetById: ocptBreakdownTargetsById(const []),
      selectedSceneId: null,
      onSceneSelected: (_) {},
      onWarningTapped: (_) {},
      legendEntries: const [],
      hiddenLegendKeys: const {},
      onLegendEntryToggled: (_) {},
      onShowAllLegendKeysRequested: () {},
    );

    await tester.pumpWidget(_wrap(null, panel()));
    await tester.pumpWidget(_wrap(_request(1), panel()));
    await tester.pumpAndSettle();
    expect(_offset(tester), 0);
    await tester.pump(OcptObjectRevealHost.ticketLifetime);
  });

  testWidgets('the script scrolls to a scene far down the sheet', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final scenes = [for (var index = 0; index < _scriptCount; index++) _scene(index)];
    Widget script() => OcptBreakdownScriptView(
      screenplayText: _sceneText * _scriptCount,
      scenes: scenes,
      targetById: ocptBreakdownTargetsById(const []),
      pageSetup: const OcptPageSetup.standard(),
      selectedSceneId: null,
      onSceneSelected: (_) {},
      hiddenLegendKeys: const {},
      selectedTargetRef: null,
      onTargetSelected: (_, __, ___) {},
      onWordClicked: (_, __, ___) {},
      pendingTagAnchor: null,
      pendingTagRange: null,
      candidates: const [],
      onSelectionCancelled: () {},
      onPopoverCancelled: () {},
      onPopoverTargetLinked: (_, __) {},
      onPopoverElementCreationRequested: (_, __) {},
      locations: const [],
      onPopoverSetCreationRequested: (_, __) {},
      onOpenInResourcesRequested: () {},
    );

    await tester.pumpWidget(_wrap(null, script()));
    expect(_offset(tester), 0);
    await tester.pumpWidget(_wrap(_request(100), script()));
    await tester.pumpAndSettle();

    expect(_offset(tester), greaterThan(0));
    final sheet = find.byWidgetPredicate(
      (widget) => widget is OcptRevealAnchor && widget.rowId == 'scene-100',
    );
    final rect = tester.getRect(sheet);
    final viewport = tester.getRect(find.byType(Scrollable).first);
    expect(rect.top, greaterThanOrEqualTo(viewport.top));
    expect(rect.bottom, lessThanOrEqualTo(viewport.bottom));
    await tester.pump(OcptObjectRevealHost.ticketLifetime);
  });
}
