// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/ocpt_specific_colors.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_column.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_storyboard_panel_size.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_sequence_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_table.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_board.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_object_reveal_host.dart';

/// The number of rows every list under test holds.
const _count = 500;

/// Build a shot with the fields the lists read.
OcptShot _shot(int index, {String sceneId = 'scene'}) => OcptShot(
  id: 'shot-$index',
  screenplayId: 'screenplay',
  sceneId: sceneId,
  orphanedHeading: null,
  position: index,
  shotSize: '',
  abbreviation: '',
  framing: '',
  cameraMove: '',
  lens: '',
  recordingFormat: '',
  estimatedDurationMs: null,
  shootingDay: null,
  plannedTakes: null,
  sound: '',
  status: OcptShotStatus.toShoot,
  difficultySet: 1,
  difficultyCamera: 1,
  difficultyActing: 1,
  difficultySound: 1,
  notes: '',
  locationNotes: '',
  needsCheck: false,
  checkReason: null,
  characters: const [],
  coverageRanges: const [],
  code: 'S$index',
  averageDifficulty: 1,
);

/// Build the request revealing shot [index], standing in for its sequence [sceneIndex].
OcptObjectRevealRequest _request(int index, {int? sceneIndex}) => OcptObjectRevealRequest(
  request: OcptConflictGoToRequest(
    tableName: 'shots',
    rowId: 'shot-$index',
    conflictId: 'c',
    steps: [
      if (sceneIndex != null) OcptPlaceStep(tableName: 'scenes', rowId: 'scene-$sceneIndex'),
      OcptPlaceStep(tableName: 'shots', rowId: 'shot-$index'),
    ],
  ),
);

/// Wrap [child] in an app and a host handing over [request].
Widget _wrap(OcptObjectRevealRequest? request, Widget child) => MaterialApp(
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  theme: ThemeData(
    extensions: const [
      OcptSpecificColors(
        previewBackdrop: Color(0xFFFFFFFF),
        projectPosterTints: [Color(0xFF112233)],
        shotStatusShot: Color(0xFF00FF00),
        shotStatusRetake: Color(0xFFFF00FF),
      ),
    ],
  ),
  home: Scaffold(
    body: SizedBox(
      width: 900,
      height: 600,
      child: OcptObjectRevealHost(request: request, isReady: true, onReveal: (_) {}, child: child),
    ),
  ),
);

/// Get the vertical offset of the first scrollable.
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

/// Run the tests of the reveal of an object in the shot list's lists.
void main() {
  final shots = [for (var index = 0; index < _count; index++) _shot(index)];

  OcptShotListTable table({String? selected}) => OcptShotListTable(
    shots: shots,
    sequenceHeading: 'INT. HOUSE',
    visibleColumns: OcptShotListColumn.defaultVisibleColumns,
    selectedShotId: selected,
    placementsByShotId: const {},
    onShotSelected: (_) {},
  );

  group('shot table', () {
    testWidgets('scrolls to the 400th of 500 shots, then leaves the user alone', (tester) async {
      await tester.pumpWidget(_wrap(null, table()));
      expect(find.text('S399'), findsNothing);

      final request = _request(399);
      await tester.pumpWidget(_wrap(request, table()));
      await tester.pumpAndSettle();
      expect(_isInView(tester, find.text('S399')), isTrue);

      await tester.drag(find.byType(Scrollable).first, const Offset(0, 300));
      await tester.pumpAndSettle();
      final moved = _offset(tester);
      await tester.pumpWidget(_wrap(request, table(selected: 'shot-399')));
      await tester.pumpAndSettle();
      expect(_offset(tester), moved);
      await tester.pump(OcptObjectRevealHost.ticketLifetime);
    });

    testWidgets('does not move when the shot is in view', (tester) async {
      await tester.pumpWidget(_wrap(null, table()));
      await tester.pumpWidget(_wrap(_request(1), table()));
      await tester.pumpAndSettle();
      expect(_offset(tester), 0);
      await tester.pump(OcptObjectRevealHost.ticketLifetime);
    });
  });

  group('storyboard board', () {
    OcptStoryboardBoard board() => OcptStoryboardBoard(
      shots: shots,
      roles: const [],
      panelsByShotId: const {},
      panelSize: OcptStoryboardPanelSize.medium,
      selectedShotId: null,
      selectedPanelId: null,
      isReadOnly: false,
      onShotSelected: (_) {},
      onPanelSelected: (_) {},
      onImportRequested: null,
      onReplaceRequested: null,
      onDeleteRequested: null,
      onPanelReordered: null,
      activeAnnotationTool: null,
      selectedAnnotationId: null,
      onAnnotationDrawn: null,
      onLabelPlaced: null,
      onAnnotationSelected: null,
    );

    testWidgets('scrolls to the row of the 400th of 500 shots', (tester) async {
      await tester.pumpWidget(_wrap(null, board()));
      await tester.pumpWidget(_wrap(_request(399), board()));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('shot-399')), findsOneWidget);
      expect(_isInView(tester, find.byKey(const ValueKey('shot-399'))), isTrue);
      await tester.pump(OcptObjectRevealHost.ticketLifetime);
    });
  });

  group('sequence tree', () {
    final sequences = [
      for (var index = 0; index < _count; index++)
        OcptSceneShotSequence(
          sceneId: 'scene-$index',
          heading: 'HEADING $index',
          sceneNumber: null,
          displaySceneNumber: '$index',
          charStart: 0,
          charEnd: 10,
          shots: [_shot(index, sceneId: 'scene-$index')],
        ),
    ];

    OcptShotListSequencePanel panel({String? selectedSequence, String? selectedShot}) =>
        OcptShotListSequencePanel(
          sequences: sequences,
          totalShotCount: _count,
          selectedSequenceId: selectedSequence,
          selectedShotId: selectedShot,
          onSequenceSelected: (_) {},
          onShotSelected: (_) {},
          onShotCreated: null,
          onSoundOnlyCreated: null,
          onOrphanedShotDeleted: null,
        );

    testWidgets('scrolls to the 400th of 500 sequences', (tester) async {
      await tester.pumpWidget(_wrap(null, panel()));
      expect(find.text('HEADING 399'), findsNothing);

      await tester.pumpWidget(_wrap(_request(399, sceneIndex: 399), panel()));
      await tester.pumpAndSettle();

      expect(_isInView(tester, find.text('HEADING 399')), isTrue);
      await tester.pump(OcptObjectRevealHost.ticketLifetime);
    });

    testWidgets('then brings the shot of the expanded sequence into view', (tester) async {
      await tester.pumpWidget(_wrap(null, panel()));
      final request = _request(450, sceneIndex: 450);
      await tester.pumpWidget(_wrap(request, panel()));
      await tester.pumpAndSettle();
      expect(_isInView(tester, find.text('HEADING 450')), isTrue);

      // The mode selected the sequence and the shot, which expands the sequence.
      await tester.pumpWidget(
        _wrap(request, panel(selectedSequence: 'scene-450', selectedShot: 'shot-450')),
      );
      await tester.pumpAndSettle();
      expect(_isInView(tester, find.text('S450')), isTrue);
      await tester.pump(OcptObjectRevealHost.ticketLifetime);
    });
  });
}
