// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_bar_style.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The contrast of [first] against [second], from 1 to 21.
double _contrast(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

/// Run the contrast tests of the timeline's colours.
void main() {
  final themes = {
    "light": ocpt_theme.ocptTheme.lightThemeData,
    "dark": ocpt_theme.ocptTheme.darkThemeData,
  };

  for (final entry in themes.entries) {
    testWidgets("bars and marks stand out in the ${entry.key} theme", (tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          theme: entry.value,
          home: Builder(
            builder: (built) {
              context = built;
              return const SizedBox();
            },
          ),
        ),
      );
      final theme = entry.value!;
      final scheme = theme.colorScheme;

      // A shape is told apart by its outline: 3 to 1 against what it lies on.
      for (final status in OcptTaskStatus.values) {
        for (final isLate in const [false, true]) {
          final style = OcptProductionTimelineBarStyle.of(
            context,
            status: status,
            isLate: isLate,
            isAfterMilestone: true,
          );
          expect(
            _contrast(style.border, scheme.surface),
            greaterThanOrEqualTo(3),
            reason: "$status late: $isLate",
          );
          expect(_contrast(style.afterMilestone!, scheme.surface), greaterThanOrEqualTo(3));
        }
      }

      // The words of a mark are written in the text colour over its tint: 4.5 to 1.
      for (final color in [scheme.error, ocptWarningColor(context)]) {
        final tint = Color.alphaBlend(color.withValues(alpha: 0.14), scheme.surface);
        expect(_contrast(scheme.onSurface, tint), greaterThanOrEqualTo(4.5));
        expect(_contrast(color, scheme.surface), greaterThanOrEqualTo(3));
      }
    });
  }
}
