// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_slot_crew_section.dart';

/// Run the tests of the crew section of a slot.
void main() {
  for (final locale in const [Locale('en', 'GB'), Locale('fr')]) {
    testWidgets('keeps its add button inside a narrow column, in '
        '$locale', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
          supportedLocales: Tr.delegate.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 140,
                child: OcptScheduleSlotCrewSection(
                  crew: const [],
                  personById: const {},
                  people: const [],
                  cardWidth: 100,
                  onCrewMemberAdded: (_) {},
                  onCrewMemberPositionChanged: (_, _) {},
                  onCrewMemberRemoved: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  }
}
