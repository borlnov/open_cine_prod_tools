// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_notice.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_package_notice_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/editor_io_notice.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/editor_io_notice_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/ocpt_editor_dialog_flows.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/schedule_io_notice.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/schedule_io_notice_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_view_effects.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_project_package_notice_message.dart';

/// Run the tests of what the notices say of an export saved on the device.
void main() {
  /// Pump an English app and give back a context inside it.
  Future<BuildContext> pumpContext(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale("en", "GB"),
        localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
        supportedLocales: Tr.delegate.supportedLocales,
        home: const Scaffold(),
      ),
    );
    await tester.pumpAndSettle();

    return tester.element(find.byType(Scaffold));
  }

  testWidgets("a saved export names no path", (tester) async {
    final context = await pumpContext(tester);

    expect(
      OcptEditorDialogFlows.ioNoticeMessage(
        context,
        const OcptEditorIoNotice(
          kind: OcptEditorIoNoticeKind.pdfExportSucceeded,
          wasSavedOnDevice: true,
        ),
      ),
      "Saved on this device",
    );
    expect(
      ocptProjectPackageNoticeMessage(
        context,
        const OcptProjectPackageNotice(kind: OcptProjectPackageNoticeKind.exportSavedOnDevice),
      ),
      "Project saved on this device.",
    );
  });

  testWidgets("a partial save counts both sides", (tester) async {
    final context = await pumpContext(tester);

    expect(
      OcptScheduleViewEffects.ioNoticeMessage(
        context,
        const OcptScheduleIoNotice(
          kind: OcptScheduleIoNoticeKind.folderExportPartiallySucceeded,
          folderPath: "/data/cache/x",
          writtenCount: 2,
          failedCount: 1,
          wasSavedOnDevice: true,
        ),
      ),
      "2 files saved on this device. 1 file could not be saved.",
    );
  });
}
