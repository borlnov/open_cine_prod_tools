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
import 'package:open_cine_prod_tools/models/ocpt_budget_account.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_allowance.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_commitment.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_entry.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_resource.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_revenue.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_share.dart';
import 'package:open_cine_prod_tools/models/ocpt_money.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_allowance_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_commitment_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_resource_group_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_resource_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_revenue_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_allowance_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_commitment_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_entry_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_resource_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_revenue_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_share_dialog.dart';

/// A router manager whose [pop] only records that it happened.
class _RecordingRouterManager extends OcptRouterManager {
  /// Whether [pop] was called.
  bool popped = false;

  /// Record the pop without navigating.
  @override
  void pop<Y extends Object?>([Y? result]) => popped = true;
}

/// Wrap [child] with the localization delegates so [Tr.of] lookups resolve in tests.
Widget _wrap(Widget child) => MaterialApp(
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  home: Scaffold(body: child),
);

/// Run the tests of the budget dialogs whose save fails: none closes, none loses what was typed.
void main() {
  late _RecordingRouterManager router;
  var isWritten = false;
  var calls = 0;

  setUpAll(() {
    OcptGlobalManager.instance;
  });

  setUp(() async {
    final managers = globalGetIt();
    if (managers.isRegistered<OcptRouterManager>()) {
      await managers.unregister<OcptRouterManager>();
    }
    router = _RecordingRouterManager();
    managers.registerSingleton<OcptRouterManager>(router);
    isWritten = false;
    calls = 0;
  });

  /// Answer what the write of the dialog under test answers.
  Future<bool> save(Object? fields) async {
    calls++;

    return isWritten;
  }

  /// Pump [dialog] on a tall surface and answer its words.
  Future<Tr> pump(WidgetTester tester, Widget dialog, Type type) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_wrap(dialog));
    await tester.pumpAndSettle();

    return Tr.of(tester.element(find.byType(type)));
  }

  /// Tap the save button, refused first and then accepted, and check what the dialog did.
  Future<void> expectStaysOpenUntilWritten(
    WidgetTester tester,
    Tr tr,
    Finder saveButton,
    Type type,
    String typedText,
  ) async {
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(calls, 1);
    expect(router.popped, isFalse, reason: 'a refused write keeps the dialog open');
    expect(find.byType(type), findsOneWidget);
    expect(find.text(tr.budgetDialogSaveFailed), findsOneWidget);
    expect(find.widgetWithText(TextFormField, typedText), findsOneWidget, reason: 'values kept');

    isWritten = true;
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(calls, 2);
    expect(router.popped, isTrue, reason: 'the dialog closes once the write answered ok');
  }

  testWidgets('the resource dialog stays open on a failed save', (tester) async {
    final tr = await pump(
      tester,
      OcptBudgetResourceDialog(
        existing: const OcptBudgetResource(
          id: 'r',
          groupKind: OcptBudgetResourceGroupKind.subsidy,
          personId: null,
          label: 'Regional grant',
          amountCents: 500000,
          status: OcptBudgetResourceStatus.pending,
          isReimbursable: false,
          notes: '',
          sortKey: 'a0',
        ),
        groupKind: OcptBudgetResourceGroupKind.subsidy,
        people: const [],
        currencyCode: 'EUR',
        accounts: const [],
        isSimplified: false,
        onSave: save,
      ),
      OcptBudgetResourceDialog,
    );

    await expectStaysOpenUntilWritten(
      tester,
      tr,
      find.text(tr.budgetEntryDialogConfirmAction),
      OcptBudgetResourceDialog,
      'Regional grant',
    );
  });

  testWidgets('the revenue dialog stays open on a failed save', (tester) async {
    final tr = await pump(
      tester,
      OcptBudgetRevenueDialog(
        existing: OcptBudgetRevenue(
          id: 'v',
          date: DateTime(2026, 3),
          label: 'Festival prize',
          amountCents: 500000,
          status: OcptBudgetRevenueStatus.expected,
          notes: '',
          sortKey: 'a0',
        ),
        currencyCode: 'EUR',
        onSave: save,
      ),
      OcptBudgetRevenueDialog,
    );

    await expectStaysOpenUntilWritten(
      tester,
      tr,
      find.text(tr.budgetEntryDialogConfirmAction),
      OcptBudgetRevenueDialog,
      'Festival prize',
    );
  });

  testWidgets('the share dialog stays open on a failed save', (tester) async {
    final tr = await pump(
      tester,
      OcptBudgetShareDialog(
        existing: const OcptBudgetShare(
          id: 's',
          personId: null,
          label: 'Production',
          sharePermille: 400,
          reinvestPermille: 0,
          notes: '',
          sortKey: 'a0',
        ),
        people: const [],
        onSave: save,
      ),
      OcptBudgetShareDialog,
    );

    await expectStaysOpenUntilWritten(
      tester,
      tr,
      find.text(tr.budgetEntryDialogConfirmAction),
      OcptBudgetShareDialog,
      'Production',
    );
  });

  testWidgets('the defrayal dialog stays open on a failed save', (tester) async {
    final tr = await pump(
      tester,
      OcptBudgetAllowanceDialog(
        existing: const OcptBudgetAllowance(
          id: 'w',
          personId: null,
          kind: OcptBudgetAllowanceKind.travel,
          label: 'Paris — Rouen',
          date: null,
          endDate: null,
          quantityMilli: 168000,
          unitAmountMilliCents: 52900,
          notes: '',
          sortKey: 'a0',
        ),
        people: const [],
        mileageRates: const [],
        currencyCode: 'EUR',
        onSave: save,
      ),
      OcptBudgetAllowanceDialog,
    );

    await expectStaysOpenUntilWritten(
      tester,
      tr,
      find.text(tr.budgetEntryDialogConfirmAction),
      OcptBudgetAllowanceDialog,
      'Paris — Rouen',
    );
  });

  testWidgets('the commitment dialog stays open on a failed save', (tester) async {
    final tr = await pump(
      tester,
      OcptBudgetCommitmentDialog(
        existing: const OcptBudgetCommitment(
          id: 'c',
          dueDate: null,
          label: 'Camera deposit',
          accountId: 'poste-1',
          amount: OcptMoney(amountCents: 1250, isTaxInclusive: true, vatRateBasisPoints: null),
          status: OcptBudgetCommitmentStatus.quoteAccepted,
          lineId: null,
          sortKey: 'a0',
        ),
        accounts: const [
          OcptBudgetAccount(
            id: 'poste-1',
            code: '1',
            label: 'Camera',
            simpleLabel: null,
            estimateToCompleteCents: null,
            sortKey: 'a0',
            lines: [],
          ),
        ],
        currencyCode: 'EUR',
        defaultVatRateBasisPoints: null,
        isSimplified: false,
        onSave: save,
      ),
      OcptBudgetCommitmentDialog,
    );

    await expectStaysOpenUntilWritten(
      tester,
      tr,
      find.text(tr.budgetEntryDialogConfirmAction),
      OcptBudgetCommitmentDialog,
      'Camera deposit',
    );
  });

  testWidgets('the journal entry dialog stays open on a failed save', (tester) async {
    final tr = await pump(
      tester,
      OcptBudgetEntryDialog(
        existing: OcptBudgetEntry(
          id: 'e',
          date: DateTime(2026, 1, 15),
          label: 'Rent',
          accountId: null,
          debitCents: 5000,
          creditCents: 0,
          isTaxInclusive: true,
          vatRateBasisPoints: null,
          voucherNumber: 'J-007',
          sortKey: 'a0',
          resourceId: null,
          revenueId: null,
          shareId: null,
          commitmentId: null,
          personId: null,
        ),
        accounts: const [],
        resources: const [],
        currencyCode: 'EUR',
        defaultVatRateBasisPoints: null,
        isSimplified: false,
        onSave: save,
      ),
      OcptBudgetEntryDialog,
    );

    await expectStaysOpenUntilWritten(
      tester,
      tr,
      find.byKey(const Key('ocptBudgetEntryWizardSaveButton')),
      OcptBudgetEntryDialog,
      'Rent',
    );
  });
}
