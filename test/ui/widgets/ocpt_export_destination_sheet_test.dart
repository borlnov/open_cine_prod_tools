// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/types/ocpt_export_destination.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_export_destination_sheet.dart';

/// A router manager closing the sheet through the navigator of the test.
class _NavigatorRouterManager extends OcptRouterManager {
  /// The key of the navigator the test pumps.
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  /// Pop the navigator of the test.
  @override
  void pop<Y extends Object?>([Y? result]) => navigatorKey.currentState!.pop<Y>(result);
}

/// Run the tests of the sheet asking where an export goes.
void main() {
  final router = _NavigatorRouterManager();

  setUpAll(() {
    OcptGlobalManager.instance;
    globalGetIt().registerSingleton<OcptRouterManager>(router);
  });

  tearDownAll(() async => globalGetIt().unregister<OcptRouterManager>());

  /// Pump an app of [size] and open the sheet, giving back the future of its answer.
  Future<Future<OcptExportDestination?>> open(
    WidgetTester tester,
    Size size, [
    Locale locale = const Locale("fr"),
  ]) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: router.navigatorKey,
        locale: locale,
        localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
        supportedLocales: Tr.delegate.supportedLocales,
        home: const Scaffold(),
      ),
    );
    final answer = OcptExportDestinationSheet.show(router.navigatorKey.currentContext!);
    await tester.pumpAndSettle();

    return answer;
  }

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets("lays out both choices at $size", (tester) async {
      await open(tester, size);

      expect(find.text("Enregistrer sur l'appareil"), findsOneWidget);
      expect(find.text("Partager"), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(OcptExportDestinationSheet)).width, lessThanOrEqualTo(560));
    });
  }

  testWidgets("answers the choice that is tapped", (tester) async {
    var answer = await open(tester, const Size(390, 844), const Locale("en", "GB"));
    await tester.tap(find.text("Save on this device"));
    await tester.pumpAndSettle();
    expect(await answer, OcptExportDestination.save);

    answer = await open(tester, const Size(390, 844), const Locale("en", "GB"));
    await tester.tap(find.text("Share"));
    await tester.pumpAndSettle();
    expect(await answer, OcptExportDestination.share);
  });

  testWidgets("answers nothing when dismissed", (tester) async {
    final answer = await open(tester, const Size(390, 844));
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(await answer, isNull);
  });
}
