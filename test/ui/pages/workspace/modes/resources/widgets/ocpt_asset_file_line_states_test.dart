// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_file_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_cash_journal_voucher_marker.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_asset_file_line.dart';

/// An owned document whose file is at [localPath].
OcptAssetRef _document(String localPath, {String label = 'A very long signed release name.pdf'}) =>
    OcptAssetRef(
      id: 'd1',
      kind: OcptAssetKind.document,
      path: 'assets/d1/0123456789abcdef.pdf',
      localPath: localPath,
      label: label,
      addedAt: DateTime(2026),
      personId: null,
      locationId: null,
      elementId: null,
      validFrom: null,
      validUntil: null,
    );

/// Run the tests of what a document line and a voucher marker say of where a file stands.
void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Locale locale = const Locale('en'),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
        supportedLocales: Tr.delegate.supportedLocales,
        locale: locale,
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(390, 844),
            textScaler: TextScaler.linear(textScale),
          ),
          // The narrowest card of a sheet on a phone leaves about this much.
          child: Scaffold(
            body: Center(child: SizedBox(width: 280, child: child)),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  OcptAssetFileLine line(
    OcptDocumentFileState? state, {
    String localPath = '/nowhere/a.pdf',
    bool hasOpenFailed = false,
    List<String>? calls,
  }) => OcptAssetFileLine(
    asset: _document(localPath),
    onRemoved: () {},
    fileState: state,
    hasOpenFailed: hasOpenFailed,
    onDownload: () => calls?.add('download'),
    onOpen: (_) => calls?.add('open'),
  );

  for (final textScale in [1.0, 1.3]) {
    for (final locale in const [Locale('en'), Locale('fr')]) {
      testWidgets('every state fits, ${locale.languageCode} at $textScale', (tester) async {
        for (final state in OcptDocumentFileState.values) {
          await pump(
            tester,
            line(state, hasOpenFailed: true),
            locale: locale,
            textScale: textScale,
          );

          expect(tester.takeException(), isNull, reason: state.name);
        }
      });
    }
  }

  testWidgets('offers to download a file that is elsewhere, and says why it failed', (
    tester,
  ) async {
    final calls = <String>[];
    for (final (state, message) in [
      (OcptDocumentFileState.elsewhere, null),
      (OcptDocumentFileState.notOnRelay, 'Not on the relay yet'),
      (OcptDocumentFileState.unreachable, 'The download failed'),
      (OcptDocumentFileState.relayWithoutFiles, 'This relay does not carry files'),
    ]) {
      await pump(tester, line(state, calls: calls));
      await tester.tap(find.text('Download'));

      expect(find.text('Open'), findsNothing);
      if (message != null) {
        expect(find.textContaining(message), findsOneWidget);
      }
    }
    expect(calls, hasLength(4));
  });

  testWidgets('offers to open a file on the device, one of an admitted type only', (tester) async {
    final calls = <String>[];
    await pump(tester, line(OcptDocumentFileState.onDevice, calls: calls));
    await tester.tap(find.text('Open'));
    expect(calls, ['open']);

    await pump(tester, line(OcptDocumentFileState.tooLargeForRelay));
    expect(find.textContaining('does not accept a file this large'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);

    await pump(tester, line(OcptDocumentFileState.onDevice, localPath: '/nowhere/a.sh'));
    expect(find.text('Open'), findsNothing);
  });

  testWidgets('shows a download on its way, and a file nothing can bring', (tester) async {
    await pump(tester, line(OcptDocumentFileState.downloading));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('Download'), findsNothing);

    await pump(tester, line(OcptDocumentFileState.missing));
    expect(find.text('File not found'), findsOneWidget);
    expect(find.text('Download'), findsNothing);
  });

  testWidgets('keeps a file on the disk as there while the transfers say nothing', (tester) async {
    final directory = Directory.systemTemp.createTempSync('ocpt_line_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final path = '${directory.path}/a.pdf';
    File(path).writeAsBytesSync([1]);

    await pump(tester, line(null, localPath: path));

    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('looks for the file again when its state or its opening changes', (tester) async {
    final directory = Directory.systemTemp.createTempSync('ocpt_line_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final path = '${directory.path}/a.pdf';
    File(path).writeAsBytesSync([1]);
    await pump(tester, line(OcptDocumentFileState.onDevice, localPath: path));

    // Deleted by hand, then found missing by the transfers of a project nobody shares.
    File(path).deleteSync();
    await pump(tester, line(OcptDocumentFileState.missing, localPath: path, hasOpenFailed: true));

    expect(find.text('File not found'), findsOneWidget);
    expect(find.text('Open'), findsNothing);
  });

  testWidgets('the voucher marker tells there, elsewhere and missing apart', (tester) async {
    for (final (state, icon) in [
      (OcptDocumentFileState.onDevice, Icons.attach_file),
      (OcptDocumentFileState.elsewhere, Icons.cloud_download_outlined),
      (OcptDocumentFileState.notOnRelay, Icons.cloud_download_outlined),
      (OcptDocumentFileState.missing, Icons.error_outline),
    ]) {
      await pump(
        tester,
        OcptBudgetCashJournalVoucherMarker(asset: _document('/nowhere/a.pdf'), fileState: state),
      );

      expect(find.byIcon(icon), findsOneWidget, reason: state.name);
    }
  });
}
