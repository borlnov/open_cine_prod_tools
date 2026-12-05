// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/settings/widgets/ocpt_settings_sync_section.dart';

/// Run the tests of the settings section holding the name of the device.
void main() {
  Future<List<String>> pumpSection(WidgetTester tester, {String deviceName = ''}) async {
    final names = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
        supportedLocales: Tr.delegate.supportedLocales,
        home: Scaffold(
          body: OcptSettingsSyncSection(deviceName: deviceName, onDeviceNameChanged: names.add),
        ),
      ),
    );

    return names;
  }

  testWidgets('shows the name stored for this device', (tester) async {
    await pumpSection(tester, deviceName: 'Julie');

    expect(find.widgetWithText(TextField, 'Julie'), findsOneWidget);
  });

  testWidgets('hands the name over when the field is submitted', (tester) async {
    final names = await pumpSection(tester);

    await tester.enterText(find.byType(TextField), 'Tablette régie');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(names, ['Tablette régie']);
  });
}
