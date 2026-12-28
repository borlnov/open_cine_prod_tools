// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_entry.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_entry_form_fields.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_gesture.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_file_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_document_files_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_entry_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_entry_receipt_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_entry_vat_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_new_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_vat_receipt_fields.dart';

import '../../../../../widgets/ocpt_dialogs_phone_width_test_doubles.dart' show loadUiFont;
import '../../../blocs/ocpt_document_files_test_doubles.dart';
import 'ocpt_budget_new_dialog_test_doubles.dart';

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

/// Run the tests of the voucher of the entry dialog, downloaded from it.
void main() {
  setUpAll(loadUiFont);

  for (final (width, textScale) in [(900.0, 1.0), (390.0, 1.0), (390.0, 1.3)]) {
    testWidgets('downloads the voucher at $width px, text scaled $textScale', (tester) async {
      await _downloadsTheVoucher(tester, width: width, textScale: textScale);
    });
  }

  for (final (width, isUnder) in [(900.0, false), (390.0, true)]) {
    testWidgets('the movement form at $width px puts the receipt in its place', (tester) async {
      await _openMovementForm(tester, width: width);

      final fields = tester.widget<OcptBudgetVatReceiptFields>(
        find.byType(OcptBudgetVatReceiptFields),
      );
      final vat = tester.getRect(find.byWidget(fields.vat));
      final receipt = tester.getRect(find.byWidget(fields.receipt));
      expect(receipt.top >= vat.bottom, isUnder);
      expect(tester.takeException(), isNull);
    });
  }

  for (final locale in Tr.delegate.supportedLocales) {
    for (final textScale in [1.0, 1.3]) {
      testWidgets('on a phone the receipt lies under the VAT, $locale at $textScale', (
        tester,
      ) async {
        await _putsTheReceiptUnderTheVat(tester, locale: locale, textScale: textScale);
      });
    }
  }
}

/// Open the capture wizard on its movement form, [width] wide.
Future<void> _openMovementForm(WidgetTester tester, {required double width}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: ocptTheme.lightThemeData,
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      home: Scaffold(
        body: OcptBudgetNewDialog(
          initialGesture: OcptBudgetGesture.recordExpense,
          entryPrefill: OcptBudgetEntryFormFields(
            date: DateTime(2026, 1, 5),
            label: 'Van',
            accountId: 'p1',
            resourceId: null,
            revenueId: null,
            shareId: null,
            isDebit: true,
            amountCents: 100,
            isTaxInclusive: true,
            vatRateBasisPoints: null,
            voucherNumber: null,
            pickedReceipt: null,
            isReceiptDetached: false,
          ),
          accounts: [testAccount(id: 'p1', label: 'Camera')],
          resources: const [],
          revenues: const [],
          shares: const [],
          people: const [],
          unpricedElements: const [],
          commitments: const [],
          entries: const [],
          allowances: const [],
          mileageRates: const [],
          receivedByResourceId: const {},
          receivedByRevenueId: const {},
          reimbursedByPersonId: const {},
          currencyCode: 'EUR',
          defaultVatRateBasisPoints: null,
          isSimplified: false,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Open the entry dialog on a phone in [locale] and check where its receipt is.
Future<void> _putsTheReceiptUnderTheVat(
  WidgetTester tester, {
  required Locale locale,
  required double textScale,
}) async {
  tester.view.physicalSize = const Size(390, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final bloc = OcptDocumentFilesBloc(
    projectsManager: DocumentFilesProjectsManager(),
    syncManager: DocumentFilesSyncManager(),
    isMobile: true,
  );
  addTearDown(bloc.close);
  await _openDialog(tester, bloc: bloc, locale: locale);
  final tr = Tr.of(tester.element(find.byType(TextFormField).first));
  final download = find.text(tr.documentFileDownloadAction);
  await tester.ensureVisible(download);
  await tester.pump();

  final paragraph = tester.renderObject<RenderParagraph>(download);
  final lines = paragraph.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: tr.documentFileDownloadAction.length),
  );
  expect({for (final box in lines) box.top}, hasLength(1));
  final vat = tester.getRect(find.byType(OcptBudgetEntryVatField));
  final receipt = tester.getRect(find.byType(OcptBudgetEntryReceiptField));
  expect(receipt.top, greaterThan(vat.bottom));
  expect(receipt.width, vat.width);
  expect(tester.takeException(), isNull);
}

/// Download the voucher from the entry dialog [width] wide, without losing what is typed.
Future<void> _downloadsTheVoucher(
  WidgetTester tester, {
  required double width,
  required double textScale,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final syncManager = DocumentFilesSyncManager();
  final bloc = OcptDocumentFilesBloc(
    projectsManager: DocumentFilesProjectsManager(),
    syncManager: syncManager,
    isMobile: true,
  );
  addTearDown(bloc.close);

  await _openDialog(tester, bloc: bloc);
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
}

/// Open the entry dialog on the entry whose voucher [bloc] tells of, in [locale].
Future<void> _openDialog(
  WidgetTester tester, {
  required OcptDocumentFilesBloc bloc,
  Locale locale = const Locale('en'),
}) async {
  late BuildContext host;
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      theme: ocptTheme.lightThemeData,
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
}
