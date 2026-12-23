// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/models/ocpt_specific_colors.dart';

/// Run the tests of the theme.
void main() {
  group('ocpt_theme.ocptTheme builds both brightnesses', () {
    test('the light theme is built', () {
      expect(ocpt_theme.ocptTheme.lightThemeData, isNotNull);
    });

    test('the dark theme is built', () {
      expect(ocpt_theme.ocptTheme.darkThemeData, isNotNull);
    });
  });

  group('OcptSpecificColors extension', () {
    test('is present on the light theme', () {
      expect(ocpt_theme.ocptTheme.lightThemeData!.extension<OcptSpecificColors>(), isNotNull);
    });

    test('is present on the dark theme', () {
      expect(ocpt_theme.ocptTheme.darkThemeData!.extension<OcptSpecificColors>(), isNotNull);
    });
  });

  group('the dense text theme keeps non-null colors', () {
    // The slots _buildTextTheme overrides in lib/constants/ocpt_theme.dart: every one of them
    // must keep the brightness-correct default color Material 3 derived for it, which is only
    // true if the override went through TextTheme.copyWith rather than a hand-built TextTheme.
    const overriddenSlots = [
      'headlineSmall',
      'titleMedium',
      'titleSmall',
      'bodyLarge',
      'bodyMedium',
      'bodySmall',
      'labelLarge',
      'labelMedium',
      'labelSmall',
    ];

    TextStyle? styleOf(TextTheme textTheme, String slot) => switch (slot) {
      'headlineSmall' => textTheme.headlineSmall,
      'titleMedium' => textTheme.titleMedium,
      'titleSmall' => textTheme.titleSmall,
      'bodyLarge' => textTheme.bodyLarge,
      'bodyMedium' => textTheme.bodyMedium,
      'bodySmall' => textTheme.bodySmall,
      'labelLarge' => textTheme.labelLarge,
      'labelMedium' => textTheme.labelMedium,
      'labelSmall' => textTheme.labelSmall,
      _ => throw ArgumentError('Unknown slot: $slot'),
    };

    for (final brightness in Brightness.values) {
      final themeData = brightness == Brightness.light
          ? ocpt_theme.ocptTheme.lightThemeData!
          : ocpt_theme.ocptTheme.darkThemeData!;

      test('every overridden slot has a non-null color in $brightness', () {
        for (final slot in overriddenSlots) {
          expect(styleOf(themeData.textTheme, slot)?.color, isNotNull, reason: slot);
        }
      });
    }
  });

  group('component themes read their colors from the scheme', () {
    for (final brightness in Brightness.values) {
      final themeData = brightness == Brightness.light
          ? ocpt_theme.ocptTheme.lightThemeData!
          : ocpt_theme.ocptTheme.darkThemeData!;
      final colorScheme = themeData.colorScheme;

      test('the card border color equals outlineVariant in $brightness', () {
        final shape = themeData.cardTheme.shape as RoundedRectangleBorder?;
        expect(shape?.side.color, colorScheme.outlineVariant);
      });

      test('the card fill color equals surfaceContainerLow in $brightness', () {
        expect(themeData.cardTheme.color, colorScheme.surfaceContainerLow);
      });

      test('the outlined button border color equals outline in $brightness', () {
        final side = themeData.outlinedButtonTheme.style?.side?.resolve(<WidgetState>{});
        expect(side?.color, colorScheme.outline);
      });

      test('the popup menu color equals surfaceContainerHigh in $brightness', () {
        expect(themeData.popupMenuTheme.color, colorScheme.surfaceContainerHigh);
      });

      test('the divider color equals outlineVariant in $brightness', () {
        expect(themeData.dividerTheme.color, colorScheme.outlineVariant);
      });

      test('the scrollbar thumb color equals outline in $brightness', () {
        expect(themeData.scrollbarTheme.thumbColor?.resolve(<WidgetState>{}), colorScheme.outline);
      });

      test('the selected icon button background is primary at the selected-state alpha '
          'in $brightness', () {
        final style = themeData.iconButtonTheme.style!;
        final selectedBackground = style.backgroundColor?.resolve(<WidgetState>{
          WidgetState.selected,
        });
        expect(
          selectedBackground,
          colorScheme.primary.withValues(alpha: ocpt_theme.ocptSelectedStateAlpha),
        );

        final unselectedBackground = style.backgroundColor?.resolve(<WidgetState>{});
        expect(unselectedBackground, Colors.transparent);
      });
    }
  });

  group('clickable controls show the hand cursor', () {
    // Material's own defaults resolve to the plain arrow outside the web, so every control that
    // reads its cursor from the theme must be handed [ocpt_theme.ocptClickableCursor] here: a
    // missing entry is a control that silently stops looking clickable on Linux and Windows.
    for (final brightness in Brightness.values) {
      final themeData = brightness == Brightness.light
          ? ocpt_theme.ocptTheme.lightThemeData!
          : ocpt_theme.ocptTheme.darkThemeData!;

      /// The cursor [style] resolves for an enabled control.
      MouseCursor? enabledCursorOf(ButtonStyle? style) =>
          style?.mouseCursor?.resolve(<WidgetState>{});

      test('every button style resolves to the click cursor in $brightness', () {
        expect(enabledCursorOf(themeData.filledButtonTheme.style), SystemMouseCursors.click);
        expect(enabledCursorOf(themeData.outlinedButtonTheme.style), SystemMouseCursors.click);
        expect(enabledCursorOf(themeData.textButtonTheme.style), SystemMouseCursors.click);
        expect(enabledCursorOf(themeData.iconButtonTheme.style), SystemMouseCursors.click);
        expect(enabledCursorOf(themeData.menuButtonTheme.style), SystemMouseCursors.click);
      });

      test('a disabled button keeps the plain arrow in $brightness', () {
        final disabledCursor = themeData.filledButtonTheme.style?.mouseCursor?.resolve(
          <WidgetState>{WidgetState.disabled},
        );
        expect(disabledCursor, SystemMouseCursors.basic);
      });

      test('menu, popup and tick-box themes resolve to the click cursor in $brightness', () {
        expect(
          themeData.popupMenuTheme.mouseCursor?.resolve(<WidgetState>{}),
          SystemMouseCursors.click,
        );
        expect(
          themeData.menuTheme.style?.mouseCursor?.resolve(<WidgetState>{}),
          SystemMouseCursors.click,
        );
        expect(
          themeData.dropdownMenuTheme.menuStyle?.mouseCursor?.resolve(<WidgetState>{}),
          SystemMouseCursors.click,
        );
        expect(
          themeData.checkboxTheme.mouseCursor?.resolve(<WidgetState>{}),
          SystemMouseCursors.click,
        );
        expect(
          themeData.radioTheme.mouseCursor?.resolve(<WidgetState>{}),
          SystemMouseCursors.click,
        );
        expect(
          themeData.switchTheme.mouseCursor?.resolve(<WidgetState>{}),
          SystemMouseCursors.click,
        );
      });
    }
  });

  group('ocpt_theme.buildOcptThemeModel scaler parametrisation', () {
    // These assertions build the theme model directly, without ScreenUtilInit: the scalers below
    // are plain functions, not flutter_screenutil's `.sp`/`.w`/`.r`, so the theme's own
    // parametrisation is exercised independently of ScreenUtil ever being initialised.
    test('the identity default leaves the dense headlineSmall size at 22', () {
      expect(
        ocpt_theme.buildOcptThemeModel().lightThemeData!.textTheme.headlineSmall!.fontSize,
        22,
      );
    });

    test('a doubling sp scaler doubles the dense headlineSmall size to 44', () {
      final model = ocpt_theme.buildOcptThemeModel(sp: (v) => v * 2);
      expect(model.lightThemeData!.textTheme.headlineSmall!.fontSize, 44);
    });

    test('a doubling w scaler doubles the icon button minimum size to 56', () {
      final model = ocpt_theme.buildOcptThemeModel(w: (v) => v * 2);
      final minimumSize = model.lightThemeData!.iconButtonTheme.style!.minimumSize!.resolve(
        <WidgetState>{},
      );
      expect(minimumSize, const Size(56, 56));
    });

    test('a doubling r scaler doubles the card corner radius', () {
      final identityShape =
          ocpt_theme.ocptTheme.lightThemeData!.cardTheme.shape as RoundedRectangleBorder?;
      final identityRadius = (identityShape?.borderRadius as BorderRadius?)?.topLeft.x;

      final model = ocpt_theme.buildOcptThemeModel(r: (v) => v * 2);
      final scaledShape = model.lightThemeData!.cardTheme.shape as RoundedRectangleBorder?;
      final scaledRadius = (scaledShape?.borderRadius as BorderRadius?)?.topLeft.x;

      expect(scaledRadius, identityRadius! * 2);
    });
  });
  group('the on-set theme centres the label of a small control', () {
    for (final metrics in [OcptOnSetMetrics.pointer, OcptOnSetMetrics.touch]) {
      testWidgets('a chip and a segment are ${metrics.small} high, their label centred', (
        tester,
      ) async {
        Widget probe(Widget child, String key, {required bool isBoxed}) => Padding(
          padding: const EdgeInsets.all(4),
          child: isBoxed
              ? SizedBox(key: Key(key), height: metrics.small, child: child)
              : KeyedSubtree(key: Key(key), child: child),
        );
        final controls = <String, Widget>{
          'input': InputChip(
            visualDensity: ocpt_theme.ocptOnSetSmallDensity(metrics),
            label: const Text('input'),
            onDeleted: () {},
          ),
          'choice': ChoiceChip(
            visualDensity: ocpt_theme.ocptOnSetSmallDensity(metrics),
            label: const Text('choice'),
            selected: false,
            onSelected: (_) {},
          ),
          'segment': SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [ButtonSegment(value: 1, label: Text('segment'))],
            selected: const {1},
            onSelectionChanged: (_) {},
          ),
        };
        await tester.pumpWidget(
          MaterialApp(
            theme: ocpt_theme.ocptOnSetThemeOf(ocpt_theme.ocptTheme.lightThemeData!, metrics),
            home: Scaffold(
              body: Wrap(
                children: [
                  for (final entry in controls.entries) ...[
                    probe(entry.value, 'boxed ${entry.key}', isBoxed: true),
                    probe(entry.value, 'free ${entry.key}', isBoxed: false),
                  ],
                ],
              ),
            ),
          ),
        );

        for (final name in controls.keys) {
          for (final key in ['boxed $name', 'free $name']) {
            final outer = tester.getRect(find.byKey(Key(key)));
            final label = tester.getRect(
              find.descendant(of: find.byKey(Key(key)), matching: find.text(name)),
            );
            expect(outer.height, metrics.small, reason: key);
            expect(label.center.dy, closeTo(outer.center.dy, 0.5), reason: key);
          }
        }
      });
    }
  });
}
