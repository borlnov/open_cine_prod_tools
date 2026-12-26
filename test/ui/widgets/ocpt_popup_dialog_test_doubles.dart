// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';

/// The width of a phone window.
const phoneSize = Size(390, 844);

/// The width of a desktop window.
const desktopSize = Size(1200, 900);

/// A router manager whose [pop] closes the top route of the app under test.
class PoppingRouterManager extends OcptRouterManager {
  /// The navigator of the app under test.
  final GlobalKey<NavigatorState> navigator = GlobalKey<NavigatorState>();

  /// Close the top route with [result].
  @override
  void pop<Y extends Object?>([Y? result]) => navigator.currentState!.pop(result);
}

/// Register a [PoppingRouterManager] in the global manager.
Future<PoppingRouterManager> registerPoppingRouter() async {
  final managers = globalGetIt();
  if (managers.isRegistered<OcptRouterManager>()) {
    await managers.unregister<OcptRouterManager>();
  }
  final router = PoppingRouterManager();
  managers.registerSingleton<OcptRouterManager>(router);

  return router;
}

/// Set the window of [tester] to [size].
void setWindow(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Mount an app of [size] with a button calling [onPressed], and tap it.
Future<void> openFromButton(
  WidgetTester tester, {
  required Size size,
  required PoppingRouterManager router,
  required Future<void> Function(BuildContext context) onPressed,
  Locale locale = const Locale('en', 'GB'),
}) async {
  setWindow(tester, size);
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: router.navigator,
      locale: locale,
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) =>
              TextButton(onPressed: () async => onPressed(context), child: const Text('open')),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}
