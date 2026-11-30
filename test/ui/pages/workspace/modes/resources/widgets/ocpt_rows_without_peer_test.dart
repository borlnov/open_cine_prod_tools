// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_episode.dart';
import 'package:open_cine_prod_tools/models/ocpt_person_position.dart';
import 'package:open_cine_prod_tools/models/ocpt_scene_element_link.dart';
import 'package:open_cine_prod_tools/models/ocpt_scene_ref.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_element_sheet_scenes_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_person_sheet_positions_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_role_sheet_episodes_card.dart';

/// Wrap [child] with the localization delegates so [Tr.of] lookups resolve.
Widget _wrap(Widget child) => MaterialApp(
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  home: Scaffold(
    body: SizedBox(width: 500, height: 600, child: SingleChildScrollView(child: child)),
  ),
);

/// Run the tests of the rows that compare what they hold with what they last reported, the mode
/// not having reloaded yet and no other device being involved.
void main() {
  const scene = OcptSceneRef(
    id: 's1',
    position: 0,
    heading: 'INT. KITCHEN - DAY',
    sceneNumber: null,
    episodeNumber: null,
  );

  testWidgets('a position typed and typed back before the reload is reported both times', (
    tester,
  ) async {
    final reported = <String>[];
    await tester.pumpWidget(
      _wrap(
        OcptPersonSheetPositionsCard(
          personId: 'p1',
          positions: const [
            OcptPersonPosition(id: 'pos', personId: 'p1', positionId: '', customLabel: 'Grip'),
          ],
          onUpdated: (id, {required positionId, required customLabel, required bases}) =>
              reported.add(customLabel),
          onRemoved: null,
          onAdded: null,
        ),
      ),
    );

    await tester.enterText(find.widgetWithText(TextField, 'Grip'), 'Gaffer');
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.widgetWithText(TextField, 'Gaffer'), 'Grip');
    await tester.pump(const Duration(seconds: 1));

    expect(reported, ['Gaffer', 'Grip']);
  });

  testWidgets('a position typed back to what it held, nothing reported meanwhile, writes nothing', (
    tester,
  ) async {
    final reported = <String>[];
    await tester.pumpWidget(
      _wrap(
        OcptPersonSheetPositionsCard(
          personId: 'p1',
          positions: const [
            OcptPersonPosition(id: 'pos', personId: 'p1', positionId: '', customLabel: 'Grip'),
          ],
          onUpdated: (id, {required positionId, required customLabel, required bases}) =>
              reported.add(customLabel),
          onRemoved: null,
          onAdded: null,
        ),
      ),
    );

    await tester.enterText(find.widgetWithText(TextField, 'Grip'), 'Gaffer');
    await tester.enterText(find.widgetWithText(TextField, 'Gaffer'), 'Grip');
    await tester.pump(const Duration(seconds: 1));

    expect(reported, isEmpty);
  });

  testWidgets('a note typed, reported, then cleared before the reload is reported cleared', (
    tester,
  ) async {
    final reported = <String?>[];
    await tester.pumpWidget(
      _wrap(
        OcptElementSheetScenesCard(
          sceneLinks: const [
            OcptSceneElementLink(id: 'l1', sceneId: 's1', quantity: '1', notes: ''),
          ],
          scenes: const [scene],
          onSceneAssigned: null,
          onLinkUpdated: (id, {quantity, notes, required bases}) => reported.add(notes),
          onLinkRemoved: null,
        ),
      ),
    );

    final notes = find.byType(TextField).last;
    await tester.enterText(notes, 'typed');
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(notes, '');
    await tester.pump(const Duration(seconds: 1));

    expect(reported, ['typed', '']);
  });

  testWidgets('an episode chip toggled twice before the reload reports both sets', (tester) async {
    final reported = <Set<String>>[];
    await tester.pumpWidget(
      _wrap(
        OcptRoleSheetEpisodesCard(
          episodes: const [
            OcptEpisode(id: 'e1', number: 1, title: ''),
            OcptEpisode(id: 'e2', number: 2, title: ''),
          ],
          selectedEpisodeIds: const {},
          onChanged: reported.add,
        ),
      ),
    );

    final chips = find.byType(FilterChip);
    await tester.tap(chips.at(0));
    await tester.pump();
    await tester.tap(chips.at(1));
    await tester.pump();

    expect(reported, [
      {'e1'},
      {'e1', 'e2'},
    ]);
    expect(tester.widgetList<FilterChip>(chips).map((chip) => chip.selected), [true, true]);
  });
}
