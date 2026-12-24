// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:flutter_test/flutter_test.dart';
// The router the app's manager exposes, which no ACT package re-exports.
// ignore: depend_on_referenced_packages
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/types/ocpt_export_destination.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_export_destination_asker.dart';

/// A [PlatformManager] standing for Android.
class _AndroidPlatformManager extends PlatformManager {
  /// Tell that this is Android.
  @override
  bool get isAndroid => true;
}

/// A router manager over a router of one page.
class _OnePageRouterManager extends OcptRouterManager {
  /// The router the test pumps.
  @override
  final GoRouter router = GoRouter(
    routes: [GoRoute(path: "/", builder: (context, state) => const Scaffold())],
  );

  /// Pop the navigator of the router.
  @override
  void pop<Y extends Object?>([Y? result]) => router.pop<Y>(result);
}

/// Run the tests of the registration of the export question.
void main() {
  late OcptExportManager exportManager;
  late _OnePageRouterManager router;

  setUp(() {
    OcptGlobalManager.instance;
    exportManager = OcptExportManager(
      fileSelectorManager: FileSelectorManager(),
      platformManager: _AndroidPlatformManager(),
    );
    router = _OnePageRouterManager();
    globalGetIt()
      ..registerSingleton<OcptExportManager>(exportManager)
      ..registerSingleton<OcptRouterManager>(router);
  });

  tearDown(() async {
    await globalGetIt().unregister<OcptExportManager>();
    await globalGetIt().unregister<OcptRouterManager>();
  });

  testWidgets("asks with the sheet, over the page on top", (tester) async {
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router.router,
        locale: const Locale("en", "GB"),
        localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
        supportedLocales: Tr.delegate.supportedLocales,
        builder: (context, child) => OcptExportDestinationAsker(child: child!),
      ),
    );
    await tester.pumpAndSettle();

    final answer = exportManager.deviceSaveService.askDestination();
    await tester.pumpAndSettle();
    await tester.tap(find.text("Save on this device"));
    await tester.pumpAndSettle();

    expect(await answer, OcptExportDestination.save);
  });
}
