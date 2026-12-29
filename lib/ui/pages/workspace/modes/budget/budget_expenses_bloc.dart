// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart' show useResult;
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_budget_journal_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_budget_quote_service.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_account.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_line.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_selection.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_budget_totals.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_budget_vat.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_cost_amount.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_pending_edits.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_selection_cause.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_pending_writes_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_announce_asset_added.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_view_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/budget_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/budget_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/budget_expenses_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/budget_saved_run.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/budget_state.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_budget_labels.dart';

/// This is the bloc class for the budget mode's expenses view: the accounts and the quote lines,
/// the free-text fields typed into them and the `Pay` action of a line.
///
/// The quote is the mode's data, in `OcptBudgetState.snapshot`, and which row is selected is the
/// mode's too. This bloc owns what the expenses view does with them: every write (the service, then
/// `await modeBloc.reload(…)`, then, for an account or a line it created, the mode's selection of
/// it) and the edits typed and not yet written ([OcptBudgetExpensesState.pendingFieldEdits]), which
/// it writes [OcptBudgetBloc.defaultFieldEditDebounce] after the last keystroke, on a timer of its
/// own; the mode flushes them ahead of anything that needs the database to be up to date.
///
/// **Reacting.** A row being selected clears nothing here, and an ordinary re-read after a write
/// leaves the typed edits alone: an edit typed into a row that was deleted meanwhile is written
/// like any other, as it always was. When the mode reads everything again (entry, a version
/// preview, a restore) every pending edit is dropped, since the database underneath may be another
/// one.
///
/// **A write that fails is not caught.** The service's error stops the handler, the edit stays
/// pending and on screen, the database is unchanged, and the debounce is gone until the next
/// keystroke, which writes everything again. A flush that fails reports it to the mode, which then
/// does not carry out the selection, the preview or the export it flushed for.
class OcptBudgetExpensesBloc
    extends AbsOcptViewBloc<OcptBudgetExpensesState, OcptBudgetState, OcptBudgetBloc> {
  /// The manager used to access the project currently open.
  final OcptProjectsManager _projectsManager;

  /// The service used to write the quote: the accounts and their lines.
  final OcptBudgetQuoteService _budgetQuoteService;

  /// The service used to write the commitment and the entry a line paid directly leaves behind.
  final OcptBudgetJournalService _budgetJournalService;

  /// The delay between the last field edit and its autosave write.
  final Duration _fieldEditDebounce;

  /// What the files of a new voucher are sent through, or null for the registered sync manager.
  final OcptSyncManager? _syncManager;

  /// {@macro open_cine_prod_tools.viewBlocConstructorWithDebounce}
  OcptBudgetExpensesBloc({
    required super.modeBloc,
    OcptProjectsManager? projectsManager,
    OcptBudgetQuoteService? budgetQuoteService,
    OcptBudgetJournalService? budgetJournalService,
    this._fieldEditDebounce = OcptBudgetBloc.defaultFieldEditDebounce,
    this._syncManager,
  }) : _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _budgetQuoteService =
           budgetQuoteService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).budgetQuoteService,
       _budgetJournalService =
           budgetJournalService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).budgetJournalService,
       super(const OcptBudgetExpensesState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptBudgetAccountCreatedEvent>(_onAccountCreated);
    on<OcptBudgetAccountReorderedEvent>(_onAccountReordered);
    on<OcptBudgetAccountDeletionConfirmedEvent>(_onAccountDeletionConfirmed);
    on<OcptBudgetAccountEstimateToCompleteDerivedRequestedEvent>(
      _onAccountEstimateToCompleteDerivedRequested,
    );
    on<OcptBudgetLineCreatedEvent>(
      (event, emitter) => ocptBudgetRunSaving(event.saved, () => _onLineCreated(event, emitter)),
    );
    on<OcptBudgetLineCreatedFromElementEvent>(_onLineCreatedFromElement);
    on<OcptBudgetLineDeletionConfirmedEvent>(_onLineDeletionConfirmed);
    on<OcptBudgetLineTaxInclusiveChangedEvent>(_onLineTaxInclusiveChanged);
    on<OcptBudgetLineVatRateInheritedRequestedEvent>(_onLineVatRateInheritedRequested);
    on<OcptBudgetLinePaidDirectlyEvent>(
      (event, emitter) =>
          ocptBudgetRunSaving(event.saved, () => _onLinePaidDirectly(event, emitter)),
    );
    on<OcptBudgetFieldChangedEvent>(_onFieldChanged);
    on<OcptBudgetFieldEditFlushRequestedEvent>(_onFieldEditFlushRequested);
  }

  /// Drop the edits the mode's fresh read makes meaningless.
  ///
  /// When the mode read everything again (`OcptBudgetSelectionCause.load`: entry, a version preview
  /// or a restore) every pending edit goes, whichever row it was typed into: the database
  /// underneath may be another one, and the mode flushed first whenever losing an edit would
  /// matter. Nothing else clears anything here: a selection move leaves the edits alone, and an
  /// ordinary re-read after a write only brings newer rows.
  ///
  /// Reads the cause from the state that moved the epoch (`event.modeState`). Waits for nothing:
  /// the mode's change and this reaction must land in the same turn of the event loop.
  @override
  Future<void> onModeStateChanged(
    OcptViewModeStateChangedEvent<OcptBudgetState> event,
    Emitter<OcptBudgetExpensesState> emitter,
  ) async {
    final isLoaded =
        event.hasSelectionMoved && event.modeState.selectionCause == OcptBudgetSelectionCause.load;
    if (!isLoaded) {
      return;
    }

    cancelDebounce();
    if (state.pendingFieldEdits.isNotEmpty) {
      emitter(state.copyWithFieldEditsCleared());
    }
  }

  /// Write every pending field edit immediately: cancels the debounce timer (a no-op if it already
  /// fired or there was none), writes each one, then has the mode read the snapshot again — which
  /// also reconciles the selection and refreshes the working-copy card if the `Versions` tab is
  /// open — and only then forgets what it wrote, so what a field shows never falls back to a stale
  /// stored value between the two. A no-op while nothing is pending.
  /// Answers `nothingToWrite` when nothing was pending.
  ///
  /// A failed write leaves the edit pending, and so does a mode that could not read the snapshot
  /// again, which answers `failed`: the edits were written, but what is on screen is still the
  /// older data.
  ///
  /// Called by the debounce firing, and by the mode ahead of every action that needs the database
  /// to be up to date.
  @override
  Future<OcptPendingWritesStatus> onFlushRequested(Emitter<OcptBudgetExpensesState> emitter) async {
    cancelDebounce();

    final pending = state.pendingFieldEdits;
    if (pending.isEmpty) {
      return OcptPendingWritesStatus.nothingToWrite;
    }

    final project = _projectsManager.currentProject;
    if (project == null) {
      emitter(state.copyWithFieldEditsCleared());
      return OcptPendingWritesStatus.ok;
    }

    final written = await _writeAllPendingFieldEdits(project, pending);
    if (written.isError) {
      return OcptPendingWritesStatus.failed;
    }

    if (!await modeBloc.reload({OcptBudgetReloadScope.snapshot})) {
      // The write landed but the mode could not read it back: answering that all went well
      // would let a preview, an export or a restore run on the snapshot from before the write, so
      // the flush answers that it failed. The edit stays pending, and the next flush writes it
      // again.
      return OcptPendingWritesStatus.failed;
    }

    emitter(
      state.copyWithFieldEditsWritten(
        pendingFieldEdits: ocptPendingEditsAfterWrite(
          current: state.pendingFieldEdits,
          written: pending,
        ),
      ),
    );
    return OcptPendingWritesStatus.ok;
  }

  /// Write every pending field edit directly to the database, bypassing both the debounce timer
  /// and the bloc's own event queue.
  ///
  /// Called by the mode's own `deactivate()` (through the flushers it registered): `deactivate()`
  /// runs before `dispose()` for every removal from the tree, so triggering the write here — rather
  /// than dispatching an event, which would only be processed on a later microtask this widget
  /// might not survive to see — is what guarantees the last [_fieldEditDebounce] worth of typing
  /// isn't lost. Unlike [onFlushRequested], this never touches [state]: `emit` may only be called
  /// from inside a registered `on<Event>` handler, and by the time this runs the widget tree that
  /// would show a fresh state is already gone anyway. A failure here leaves the edit to be written
  /// again by the next flush.
  @override
  Future<void> flushPendingWritesWithoutState() async {
    cancelDebounce();

    final edits = state.pendingFieldEdits;
    if (edits.isEmpty) {
      return;
    }

    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final _ = await flushEditsWithoutState(
      edits,
      (unwritten) => _writeAllPendingFieldEdits(project, unwritten),
    );
  }

  /// Create a new, unnamed account, appended at the end of the catalogue, and select it.
  Future<void> _onAccountCreated(
    OcptBudgetAccountCreatedEvent event,
    Emitter<OcptBudgetExpensesState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final created = await _budgetQuoteService.createAccount(database: project.database, label: "");
    if (created.isError) {
      return;
    }

    if (!await modeBloc.reload({OcptBudgetReloadScope.snapshot})) {
      return;
    }

    final accountId = created.value;
    if (accountId != null) {
      await addToModeAndWait(
        OcptBudgetSelectionCreatedEvent(
          selection: OcptBudgetAccountSelection(accountId),
          opensInspector: true,
        ),
      );
    }
  }

  /// Move account `event.accountId` to `event.newPosition` within the catalogue's flat order.
  Future<void> _onAccountReordered(
    OcptBudgetAccountReorderedEvent event,
    Emitter<OcptBudgetExpensesState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final moved = await _budgetQuoteService.reorderAccount(
      database: project.database,
      accountId: event.accountId,
      newPosition: event.newPosition,
    );
    if (moved.isError) {
      return;
    }

    await modeBloc.reload({OcptBudgetReloadScope.snapshot});
  }

  /// Delete account `event.accountId` for good, along with every quote line it holds, confirmed by
  /// the mode's own `OcptConfirmDialog`.
  Future<void> _onAccountDeletionConfirmed(
    OcptBudgetAccountDeletionConfirmedEvent event,
    Emitter<OcptBudgetExpensesState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final deleted = await _budgetQuoteService.deleteAccount(
      database: project.database,
      accountId: event.accountId,
    );
    if (deleted.isError) {
      return;
    }

    await modeBloc.reload({OcptBudgetReloadScope.snapshot});
  }

  /// Put account `event.accountId`'s own estimate to complete back to being derived, immediately —
  /// see `OcptBudgetAccountEstimateToCompleteDerivedRequestedEvent`'s own doc comment.
  Future<void> _onAccountEstimateToCompleteDerivedRequested(
    OcptBudgetAccountEstimateToCompleteDerivedRequestedEvent event,
    Emitter<OcptBudgetExpensesState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final updated = await _budgetQuoteService.updateAccount(
      database: project.database,
      accountId: event.accountId,
      estimateToCompleteCents: const Value(null),
    );
    if (updated.isError) {
      return;
    }

    await modeBloc.reload({OcptBudgetReloadScope.snapshot});
  }

  /// Create a new quote line inside account `event.accountId`, appended at the end of its own
  /// lines, and select it, opening the right dock on the `Inspector` tab — a line is now selected
  /// rather than expanded, mirroring `OcptBudgetBloc`'s own selection of a line.
  ///
  /// **`event.fields` null keeps this handler's own original write**: an unnamed line, every other
  /// figure left at `OcptBudgetLinesTable`'s own defaults, for the tree's own inline editor to fill
  /// in — see `OcptBudgetLineCreatedEvent`'s own doc comment. Non-null writes the line born filled,
  /// in the one `createLine` call this handler has always made.
  Future<void> _onLineCreated(
    OcptBudgetLineCreatedEvent event,
    Emitter<OcptBudgetExpensesState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final fields = event.fields;
    final created = await _budgetQuoteService.createLine(
      database: project.database,
      accountId: event.accountId,
      label: fields?.label ?? "",
      quantityMilli: fields == null ? const Value.absent() : Value(fields.quantityMilli),
      unit: fields == null ? const Value.absent() : Value(fields.unit),
      unitAmountCents: fields == null ? const Value.absent() : Value(fields.unitAmountCents),
    );
    if (created.isError) {
      return;
    }

    event.saved?.complete(true);

    if (!await modeBloc.reload({OcptBudgetReloadScope.snapshot})) {
      return;
    }

    final lineId = created.value;
    if (lineId != null) {
      await addToModeAndWait(
        OcptBudgetSelectionCreatedEvent(
          selection: OcptBudgetLineSelection(lineId),
          opensInspector: true,
        ),
      );
    }
  }

  /// Create a new quote line inside account `event.accountId` **from** breakdown element
  /// `event.elementId`, and select it — dispatched by the capture wizard's own breakdown selector,
  /// once per row created. An element id naming no live element of [OcptBudgetState.elements] is
  /// ignored: the selector only ever offers a live one, so this should not happen outside a stale
  /// dialog result.
  ///
  /// Mints the line with `OcptElement.name` as its own label and `elementId` naming the element —
  /// **never a price**, whatever `OcptElement.cost` happens to hold: "the breakdown says what, not
  /// how much" (`docs/architecture/budget.md`) is the whole reason this event's only caller
  /// is a selector, not a form. `event.quantityMilli` seeds `quantityMilli`, passed on as
  /// [Value.absent] rather than defaulted while it is null.
  Future<void> _onLineCreatedFromElement(
    OcptBudgetLineCreatedFromElementEvent event,
    Emitter<OcptBudgetExpensesState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    OcptElement? element;
    for (final candidate in modeBloc.state.elements) {
      if (candidate.id == event.elementId) {
        element = candidate;
        break;
      }
    }
    if (element == null) {
      return;
    }

    final quantityMilli = event.quantityMilli;
    final created = await _budgetQuoteService.createLine(
      database: project.database,
      accountId: event.accountId,
      label: element.name,
      elementId: Value(element.id),
      quantityMilli: quantityMilli == null ? const Value.absent() : Value(quantityMilli),
    );
    if (created.isError) {
      return;
    }

    if (!await modeBloc.reload({OcptBudgetReloadScope.snapshot})) {
      return;
    }

    final lineId = created.value;
    if (lineId != null) {
      await addToModeAndWait(
        OcptBudgetSelectionCreatedEvent(
          selection: OcptBudgetLineSelection(lineId),
          opensInspector: true,
        ),
      );
    }
  }

  /// Delete quote line `event.lineId` for good, confirmed by the mode's own `OcptConfirmDialog`.
  Future<void> _onLineDeletionConfirmed(
    OcptBudgetLineDeletionConfirmedEvent event,
    Emitter<OcptBudgetExpensesState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final deleted = await _budgetQuoteService.deleteLine(
      database: project.database,
      lineId: event.lineId,
    );
    if (deleted.isError) {
      return;
    }

    await modeBloc.reload({OcptBudgetReloadScope.snapshot});
  }

  /// Write a new including/excluding-tax basis onto line `event.lineId`'s own unit price
  /// immediately — a pick, not typing.
  Future<void> _onLineTaxInclusiveChanged(
    OcptBudgetLineTaxInclusiveChangedEvent event,
    Emitter<OcptBudgetExpensesState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final updated = await _budgetQuoteService.updateLine(
      database: project.database,
      lineId: event.lineId,
      isTaxInclusive: Value(event.isTaxInclusive),
    );
    if (updated.isError) {
      return;
    }

    await modeBloc.reload({OcptBudgetReloadScope.snapshot});
  }

  /// Put line `event.lineId`'s own VAT rate back to inheriting the project's default, immediately
  /// — see `OcptBudgetLineVatRateInheritedRequestedEvent`'s own doc comment for why this is a
  /// dedicated event rather than something an empty field submission could trigger.
  Future<void> _onLineVatRateInheritedRequested(
    OcptBudgetLineVatRateInheritedRequestedEvent event,
    Emitter<OcptBudgetExpensesState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final updated = await _budgetQuoteService.updateLine(
      database: project.database,
      lineId: event.lineId,
      vatRateBasisPoints: const Value(null),
    );
    if (updated.isError) {
      return;
    }

    await modeBloc.reload({OcptBudgetReloadScope.snapshot});
  }

  /// Pay quote line `event.lineId` directly, promoting it into a commitment in the same gesture —
  /// the line's own `Pay` action (`OcptBudgetLinePaidDirectlyEvent`). Creates the commitment from
  /// the line first — its full quoted total, in the line's own tax basis and rate, naming the line
  /// — then records `event.fields` as the debit that settles it, naming that fresh commitment: the
  /// two writes `_onCommitmentCreationConfirmed` and `_onCommitmentSettlementConfirmed` do apart,
  /// done here as one so the engagement stays transparent to a reader who only quoted and paid. A
  /// partial payment leaves the commitment standing with its own outstanding, read back off the
  /// link like any other.
  Future<void> _onLinePaidDirectly(
    OcptBudgetLinePaidDirectlyEvent event,
    Emitter<OcptBudgetExpensesState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    OcptBudgetAccount? account;
    OcptBudgetLine? line;
    for (final candidate in modeBloc.state.accounts) {
      final match = candidate.lines.where((candidate) => candidate.id == event.lineId).firstOrNull;
      if (match != null) {
        account = candidate;
        line = match;
        break;
      }
    }
    if (account == null || line == null) {
      return;
    }

    final fields = event.fields;
    // One transaction (commitment, entry, receipt): a failure leaves nothing behind. The snapshot
    // is read again either way, so the screen shows what the database holds.
    final paid = await _budgetJournalService.payLineDirectly(
      database: project.database,
      lineId: line.id,
      commitmentAccountId: account.id,
      commitmentLabel: line.label,
      commitmentAmountCents: ocptBudgetLineTotalCents(line),
      commitmentIsTaxInclusive: line.unitPrice.isTaxInclusive,
      commitmentVatRateBasisPoints: line.unitPrice.vatRateBasisPoints,
      date: fields.date,
      label: fields.label,
      accountId: fields.accountId,
      resourceId: fields.resourceId,
      revenueId: fields.revenueId,
      shareId: fields.shareId,
      debitCents: fields.isDebit ? fields.amountCents : 0,
      creditCents: fields.isDebit ? 0 : fields.amountCents,
      isTaxInclusive: fields.isTaxInclusive,
      vatRateBasisPoints: fields.vatRateBasisPoints,
      projectFilePath: project.path,
      receipt: fields.pickedReceipt,
    );
    if (paid.isError) {
      await modeBloc.reload({OcptBudgetReloadScope.snapshot});
      return;
    }

    final receiptAssetId = paid.value?.receiptAssetId;
    if (receiptAssetId != null) {
      ocptAnnounceAssetAdded(receiptAssetId, syncManager: _syncManager);
    }

    event.saved?.complete(true);
    await modeBloc.reload({OcptBudgetReloadScope.snapshot});
  }

  /// Record the raw text just typed into a field as a pending edit, visible immediately, and
  /// (re)starts the field-edit debounce.
  Future<void> _onFieldChanged(
    OcptBudgetFieldChangedEvent event,
    Emitter<OcptBudgetExpensesState> emitter,
  ) async {
    _rememberFieldBase(event.targetId, event.field);
    final pending = Map<OcptBudgetPendingFieldKey, String>.of(state.pendingFieldEdits)
      ..[(event.targetId, event.field)] = event.rawValue;
    emitter(state.copyWithFieldEditTyped(pendingFieldEdits: pending));

    restartDebounce(_fieldEditDebounce, const OcptBudgetFieldEditFlushRequestedEvent());
  }

  /// Remember the value [field] of the row [targetId] holds now, as the base of the edit that
  /// starts: the text of a text field, and the number a numeric field is parsed to before it is
  /// written.
  void _rememberFieldBase(String targetId, OcptBudgetField field) {
    final isAccount =
        field == OcptBudgetField.accountLabel ||
        field == OcptBudgetField.accountCode ||
        field == OcptBudgetField.accountSimpleLabel ||
        field == OcptBudgetField.accountEstimateToComplete;

    rememberEditBase(
      (targetId, field),
      table: isAccount ? 'budget_postes' : 'budget_lines',
      rowId: targetId,
      column: switch (field) {
        OcptBudgetField.accountLabel || OcptBudgetField.lineLabel => 'label',
        OcptBudgetField.accountCode => 'code',
        OcptBudgetField.accountSimpleLabel => 'simpleLabel',
        OcptBudgetField.accountEstimateToComplete => 'estimateToCompleteCents',
        OcptBudgetField.lineQuantity => 'quantityMilli',
        OcptBudgetField.lineUnit => 'unit',
        OcptBudgetField.lineUnitAmount => 'unitAmountCents',
        OcptBudgetField.lineVatRateOverride => 'vatRateBasisPoints',
        OcptBudgetField.lineNotes => 'notes',
      },
      stored: () {
        final accounts = modeBloc.state.accounts;
        if (isAccount) {
          final account = accounts.firstWhereOrNull((account) => account.id == targetId);

          return switch (field) {
            _ when account == null => null,
            OcptBudgetField.accountLabel => account.label,
            OcptBudgetField.accountCode => account.code,
            OcptBudgetField.accountEstimateToComplete => account.estimateToCompleteCents,
            _ => account.simpleLabel,
          };
        }

        final line = accounts
            .expand((account) => account.lines)
            .firstWhereOrNull((line) => line.id == targetId);

        return switch (field) {
          _ when line == null => null,
          OcptBudgetField.lineLabel => line.label,
          OcptBudgetField.lineQuantity => line.quantityMilli,
          OcptBudgetField.lineUnit => line.unit,
          OcptBudgetField.lineUnitAmount => line.unitPrice.amountCents,
          OcptBudgetField.lineVatRateOverride => line.unitPrice.vatRateBasisPoints,
          _ => line.notes,
        };
      },
    );
  }

  /// Write every pending field edit once the field-edit debounce timer fires.
  Future<void> _onFieldEditFlushRequested(
    OcptBudgetFieldEditFlushRequestedEvent event,
    Emitter<OcptBudgetExpensesState> emitter,
  ) async {
    await onFlushRequested(emitter);
  }

  /// Tell whether [field] targets a quote line that is an in-kind counterpart line (its
  /// `inKindResourceId` is set) — such a line's fields follow the contribution it balances and are
  /// never a direct edit's to write (`docs/architecture/budget.md`, "A balanced in-kind
  /// contribution"). Defensive only: `OcptBudgetDetail` already withholds a counterpart line's
  /// editable fields, so this guards against a future edit path reaching one.
  bool _isInKindCounterpartLineField(OcptBudgetField field, String targetId) {
    const lineFields = {
      OcptBudgetField.lineLabel,
      OcptBudgetField.lineQuantity,
      OcptBudgetField.lineUnit,
      OcptBudgetField.lineUnitAmount,
      OcptBudgetField.lineVatRateOverride,
    };
    if (!lineFields.contains(field)) {
      return false;
    }

    for (final account in modeBloc.state.accounts) {
      for (final line in account.lines) {
        if (line.id == targetId) {
          return line.inKindResourceId != null;
        }
      }
    }
    return false;
  }

  /// Write every one of [edits] to [project]'s database, one write per entry — the shared write
  /// loop [onFlushRequested] and [flushPendingWritesWithoutState] both run, so the switch over
  /// [OcptBudgetField] is written once.
  ///
  /// The four numeric fields ([OcptBudgetField.accountEstimateToComplete],
  /// [OcptBudgetField.lineQuantity], [OcptBudgetField.lineUnitAmount],
  /// [OcptBudgetField.lineVatRateOverride]) are parsed here, and a submission that doesn't parse is
  /// **skipped** rather than written: `quantityMilli` and `unitAmountCents` are never nullable, so
  /// there is no null they could legitimately become, and an estimate's or an override's own
  /// empty/unparseable reading is deliberately not "clear it" (`OcptBudgetField`'s own doc comment)
  /// — the field simply reverts to whatever the database already holds on the next read.
  @useResult
  Future<OcptDatabaseOutcome> _writeAllPendingFieldEdits(
    OcptOpenProjectModel project,
    Map<OcptBudgetPendingFieldKey, String> edits,
  ) => writeEachEdit<OcptBudgetPendingFieldKey, String>(edits, (key, value) async {
    final (targetId, field) = key;

    // A counterpart line's own fields follow the in-kind contribution it balances, never a direct
    // edit's — the detail panel withholds them, so reaching here would be a bug; skip rather than
    // let a line drift away from the resource it must equal.
    if (_isInKindCounterpartLineField(field, targetId)) {
      return null;
    }

    OcptDatabaseOutcome? written;
    switch (field) {
      case OcptBudgetField.accountLabel:
        written = await _budgetQuoteService.updateAccount(
          database: project.database,
          accountId: targetId,
          label: Value(value),
        );
      case OcptBudgetField.accountCode:
        written = await _budgetQuoteService.updateAccount(
          database: project.database,
          accountId: targetId,
          code: Value(value),
        );
      case OcptBudgetField.accountSimpleLabel:
        written = await _budgetQuoteService.updateAccount(
          database: project.database,
          accountId: targetId,
          simpleLabel: Value(value.isEmpty ? null : value),
        );
      case OcptBudgetField.accountEstimateToComplete:
        final amountCents = ocptCostCentsOf(value);
        if (amountCents != null) {
          written = await _budgetQuoteService.updateAccount(
            database: project.database,
            accountId: targetId,
            estimateToCompleteCents: Value(amountCents),
          );
        }
      case OcptBudgetField.lineLabel:
        written = await _budgetQuoteService.updateLine(
          database: project.database,
          lineId: targetId,
          label: Value(value),
        );
      case OcptBudgetField.lineQuantity:
        final quantityMilli = ocptBudgetQuantityMilliOf(value);
        if (quantityMilli != null) {
          written = await _budgetQuoteService.updateLine(
            database: project.database,
            lineId: targetId,
            quantityMilli: Value(quantityMilli),
          );
        }
      case OcptBudgetField.lineUnit:
        written = await _budgetQuoteService.updateLine(
          database: project.database,
          lineId: targetId,
          unit: Value(value),
        );
      case OcptBudgetField.lineUnitAmount:
        final amountCents = ocptCostCentsOf(value);
        if (amountCents != null) {
          written = await _budgetQuoteService.updateLine(
            database: project.database,
            lineId: targetId,
            unitAmountCents: Value(amountCents),
          );
        }
      case OcptBudgetField.lineVatRateOverride:
        final basisPoints = ocptVatRateBasisPointsOf(value);
        if (basisPoints != null) {
          written = await _budgetQuoteService.updateLine(
            database: project.database,
            lineId: targetId,
            vatRateBasisPoints: Value(basisPoints),
          );
        }
      case OcptBudgetField.lineNotes:
        written = await _budgetQuoteService.updateLine(
          database: project.database,
          lineId: targetId,
          notes: Value(value),
        );
    }

    return written;
  });
}
