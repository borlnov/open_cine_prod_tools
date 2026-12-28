// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_entry.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_file_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_document_files_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_entry_dialog.dart';

import '../../../blocs/ocpt_document_files_test_doubles.dart';

/// The voucher of the entry, which is not on this device.
final _receipt = OcptAssetRef(
  id: 'd1',
  kind: OcptAssetKind.receipt,
  path: 'assets/d1/0123456789abcdef.pdf',
  localPath: '/nowhere/0123456789abcdef.pdf',
  label: 'invoice from the van rental company.pdf',
  addedAt: DateTime(2026),
  personId: null,
  locationId: null,
  elementId: null,
  validFrom: null,
  validUntil: null,
);

/// Run the test of the voucher of the entry dialog, downloaded from it.
void main() {
  testWidgets('downloads the voucher without losing what is typed', (tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final syncManager = DocumentFilesSyncManager();
    final bloc = OcptDocumentFilesBloc(
      projectsManager: DocumentFilesProjectsManager(),
      syncManager: syncManager,
      isMobile: true,
    );
    addTearDown(bloc.close);

    late BuildContext host;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
        supportedLocales: Tr.delegate.supportedLocales,
        home: Builder(
          builder: (context) {
            host = context;

            return const Scaffold();
          },
        ),
      ),
    );
    OcptBudgetEntryDialog.show(
      host,
      existing: OcptBudgetEntry(
        id: 'e1',
        date: DateTime(2026),
        label: 'Van',
        voucherNumber: '1',
        debitCents: 100,
        creditCents: 0,
        isTaxInclusive: true,
        vatRateBasisPoints: null,
        accountId: null,
        resourceId: null,
        commitmentId: null,
        personId: null,
        revenueId: null,
        shareId: null,
        sortKey: 'a',
      ),
      existingReceipt: _receipt,
      accounts: const [],
      resources: const [],
      currencyCode: 'EUR',
      defaultVatRateBasisPoints: null,
      isSimplified: true,
      filesBloc: bloc,
    ).ignore();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Van and fuel');

    await tester.ensureVisible(find.text('Download'));
    await tester.tap(find.text('Download'));
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    syncManager.files = {'d1': OcptDocumentFileState.onDevice};
    syncManager.request.complete(OcptBlobStatus.ok);
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Van and fuel'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
