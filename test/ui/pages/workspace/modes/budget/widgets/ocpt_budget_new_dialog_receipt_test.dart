// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_commitment.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_entry_form_fields.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_new_outcome.dart';
import 'package:open_cine_prod_tools/models/ocpt_money.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_commitment_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_gesture.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_new_dialog.dart';

import '../../../../../../on_set_photo_test_doubles.dart';
import 'ocpt_budget_new_dialog_test_doubles.dart';
import 'ocpt_budget_receipt_test_doubles.dart';

/// Run the tests of the receipt picked in the capture wizard.
void main() {
  late RecordingRouterManager routerManager;

  setUpAll(() {
    OcptGlobalManager.instance;
  });

  setUp(() async {
    final managers = globalGetIt();
    if (managers.isRegistered<OcptRouterManager>()) {
      await managers.unregister<OcptRouterManager>();
    }
    routerManager = RecordingRouterManager();
    managers.registerSingleton<OcptRouterManager>(routerManager);
  });

  /// Pump the wizard on the form of a payment of 250.00, with a commitment of the same amount, and
  /// pick [file] as its receipt.
  Future<Tr> pumpAndPick(WidgetTester tester, SlowReceiptFile file) async {
    await registerReceiptFile(file);
    await tester.pumpWidget(
      wrap(
        OcptBudgetNewDialog(
          initialGesture: OcptBudgetGesture.recordExpense,
          entryPrefill: OcptBudgetEntryFormFields(
            date: DateTime(2026, 1, 5),
            label: "Atelier",
            accountId: "p1",
            resourceId: null,
            revenueId: null,
            shareId: null,
            isDebit: true,
            amountCents: 25000,
            isTaxInclusive: true,
            vatRateBasisPoints: null,
            voucherNumber: null,
            pickedReceipt: null,
            isReceiptDetached: false,
          ),
          accounts: [testAccount(id: "p1", label: "Camera")],
          resources: const [],
          revenues: const [],
          shares: const [],
          people: const [],
          unpricedElements: const [],
          commitments: const [
            OcptBudgetCommitment(
              id: "c1",
              dueDate: null,
              label: "Atelier",
              accountId: "p1",
              amount: OcptMoney(amountCents: 25000, isTaxInclusive: true, vatRateBasisPoints: null),
              status: OcptBudgetCommitmentStatus.quoteAccepted,
              lineId: null,
              sortKey: "a0",
            ),
          ],
          entries: const [],
          allowances: const [],
          mileageRates: const [],
          receivedByResourceId: const {},
          receivedByRevenueId: const {},
          reimbursedByPersonId: const {},
          currencyCode: "EUR",
          defaultVatRateBasisPoints: null,
          isSimplified: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tr = Tr.of(tester.element(find.byType(OcptBudgetNewDialog)));

    await tester.ensureVisible(find.text(tr.budgetEntryDialogReceiptAttachAction));
    await tester.tap(find.text(tr.budgetEntryDialogReceiptAttachAction));
    await tester.pump();
    await tester.pump();

    return tr;
  }

  /// Release [file], wait for it to be read, and save the wizard.
  Future<OcptBudgetEntryWizardResult> releaseAndSave(
    WidgetTester tester,
    SlowReceiptFile file,
  ) async {
    file.release();
    await testPumpUntil(tester, () => find.text("ticket.pdf").evaluate().isNotEmpty);
    await tester.tap(find.byKey(const Key("ocptBudgetNewSaveButton")));
    await tester.pumpAndSettle();

    return routerManager.poppedValue! as OcptBudgetEntryWizardResult;
  }

  testWidgets("a picked receipt is saved with the movement", (tester) async {
    final file = SlowReceiptFile();
    await pumpAndPick(tester, file);

    final outcome = await releaseAndSave(tester, file);

    expect(outcome.fields.pickedReceipt?.originalName, "ticket.pdf");
    expect(outcome.fields.pickedReceipt?.bytes, [1, 2, 3]);
  });

  testWidgets("a picked receipt goes with the matched movement accepted", (tester) async {
    final file = SlowReceiptFile();
    await pumpAndPick(tester, file);
    await tester.ensureVisible(find.byKey(const Key("ocptBudgetNewMatchingCandidate0")));
    await tester.tap(find.byKey(const Key("ocptBudgetNewMatchingCandidate0")));
    await tester.pump();

    final outcome = await releaseAndSave(tester, file);

    expect(outcome.acceptedSuggestion, isNotNull);
    expect(outcome.fields.pickedReceipt?.originalName, "ticket.pdf");
  });

  testWidgets("saving is disabled while a file is being read", (tester) async {
    final file = SlowReceiptFile();
    await pumpAndPick(tester, file);
    ButtonStyleButton save() => tester.widget<ButtonStyleButton>(
      find.descendant(
        of: find.byKey(const Key("ocptBudgetNewSaveButton")),
        matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
        matchRoot: true,
      ),
    );

    expect(save().onPressed, isNull);

    file.release();
    await testPumpUntil(tester, () => find.text("ticket.pdf").evaluate().isNotEmpty);
    expect(save().onPressed, isNotNull);
  });
}
