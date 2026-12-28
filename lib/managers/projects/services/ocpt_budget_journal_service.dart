// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/ocpt_database_result_abort.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_file_content.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_store.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_referenced_file_access.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_commitment.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_entry.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/ocpt_owned_document.dart';
import 'package:open_cine_prod_tools/models/ocpt_staged_receipt.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_fractional_key.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_commitment_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:uuid/uuid.dart';

/// CRUD over the budget mode's cash journal: the `budget_entries` movements and the
/// `budget_commitments` still owed against an account.
///
/// {@macro open_cine_prod_tools.tombstones}
///
/// **`budget_entries` is ordered chronologically** ([loadEntries]: `date` ascending, then `sortKey`
/// ascending) — a journal is read day by day, and `sortKey` is only there to settle two entries
/// recorded on the same day, exactly the role it plays as a tie-breaker rather than the primary
/// order. **`budget_commitments` is ordered by `dueDate` ascending with the undated ones last**
/// ([loadCommitments]), then `sortKey`: a commitment nobody has dated yet is not due sooner than
/// every dated one, which is what SQLite's own default (nulls first) would otherwise claim.
///
/// Both tables still carry a flat `sortKey` of their own, read exactly as
/// `OcptBudgetAccountsTable`'s own catalogue is: [createEntry]/[createCommitment] append to it and
/// [reorderEntry]/ [reorderCommitment] move a single row within it, independently of the
/// chronological or due-date order [loadEntries]/[loadCommitments] actually display rows in.
class OcptBudgetJournalService extends AbsOcptService {
  /// The prefix every voucher number [createEntry] mints starts with: `J-001`, `J-002`, …, growing
  /// past three digits rather than wrapping once a project needs a fourth.
  ///
  /// **Deliberately not localized.** A voucher number is an accounting reference stored in the data
  /// and printed on the voucher itself — a stapled receipt, an invoice — so it has to read the same
  /// whatever language the UI happens to be shown in that day; that is also why this service and
  /// every other one under `lib/managers/` stays free of `Tr` (`AGENTS.md`).
  static const _voucherNumberPrefix = 'J-';

  /// The shape [_nextVoucherNumber] recognises a voucher number by: [_voucherNumberPrefix] followed
  /// by one or more digits, captured. A `budget_entries.voucherNumber` that doesn't match this —
  /// the user typed their own reference instead of keeping the minted one — is simply ignored by
  /// the scan rather than corrected.
  static final RegExp _voucherNumberPattern = RegExp(
    '^${RegExp.escape(_voucherNumberPrefix)}(\\d+)\$',
  );

  /// Resolves the device id every stamp this service's own writes carry — see
  /// [OcptDeviceIdGetter]. [_tombstoneEntryReceipt] never calls it: it writes inside a caller's own
  /// transaction, and takes that caller's own [OcptRowStampService] instead.
  final OcptDeviceIdGetter deviceId;

  /// The reader of the projects this device joined.
  final OcptJoinedProjectsGetter joinedProjects;

  /// The service used to mint and tombstone the `assets` rows of a voucher file.
  final OcptAssetsService _assetsService;

  /// What writes a voucher file beside the project.
  final OcptOwnedImageStore _store;

  /// Class constructor
  const OcptBudgetJournalService({
    required super.logger,
    required this._assetsService,
    required this.deviceId,
    required this.joinedProjects,
    this._store = const OcptOwnedImageStore(),
  });

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  ///
  /// Initialises the services this one owns, in the order they are listed in its constructor.
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    await _assetsService.initLifeCycle();
  }

  /// Load every live entry of [database], in `date` order, `sortKey` breaking a tie between two
  /// entries recorded on the same day.
  @useResult
  Future<OcptDatabaseResult<List<OcptBudgetEntry>>> loadEntries({
    required OcptProjectDatabase database,
  }) => guardResult("loadEntries", () async {
    final rows =
        await (database.select(database.ocptBudgetEntriesTable)
              ..where((table) => table.isDeleted.not())
              ..orderBy([
                (table) => OrderingTerm.asc(table.date),
                (table) => OrderingTerm.asc(table.sortKey),
              ]))
            .get();

    return [for (final row in rows) OcptBudgetEntry.fromRow(row)];
  });

  /// Load every live commitment of [database], in `dueDate` order with the undated ones **last**,
  /// `sortKey` breaking a tie between two commitments sharing a due date (or sharing no due date at
  /// all).
  ///
  /// SQLite sorts `NULL` before every other value by default, which would put every commitment
  /// nobody has dated yet at the very top — the opposite of what "still owed, but nobody has said
  /// when" should read as. Ordering by `dueDate.isNull()` first (`false` sorts before `true`) is
  /// what puts every dated commitment ahead of the undated ones, in their own date order, before
  /// `dueDate` itself is asked to order anything.
  @useResult
  Future<OcptDatabaseResult<List<OcptBudgetCommitment>>> loadCommitments({
    required OcptProjectDatabase database,
  }) => guardResult("loadCommitments", () async {
    final rows =
        await (database.select(database.ocptBudgetCommitmentsTable)
              ..where((table) => table.isDeleted.not())
              ..orderBy([
                (table) => OrderingTerm.asc(table.dueDate.isNull()),
                (table) => OrderingTerm.asc(table.dueDate),
                (table) => OrderingTerm.asc(table.sortKey),
              ]))
            .get();

    return [for (final row in rows) OcptBudgetCommitment.fromRow(row)];
  });

  /// Load every live voucher of [database] — `OcptAssetKind.receipt`, `assets.budgetEntryId`
  /// naming the journal entry it evidences — keyed by that entry's own id.
  ///
  /// **At most one per entry**, mirroring `OcptLocationsService.loadLocations`' own
  /// `permitDocument` join but reading `assets` directly rather than through a stored owning
  /// column: `budget_entries` carries no `receiptAssetId` of its own, `assets.budgetEntryId` being
  /// the only place the link is recorded (`setEntryReceipt`'s own doc comment argues why a second,
  /// redundant column on the entry itself would only be one more copy of the same fact to keep in
  /// step).
  @useResult
  Future<OcptDatabaseResult<Map<String, OcptAssetRef>>> loadReceipts({
    required OcptProjectDatabase database,
    required String projectFilePath,
  }) => guardResult("loadReceipts", () async {
    final rows =
        await (database.select(database.ocptAssetsTable)..where(
              (table) => table.kind.equalsValue(OcptAssetKind.receipt) & table.isDeleted.not(),
            ))
            .get();

    final access = await OcptReferencedFileAccess.load(
      database: database,
      projectFilePath: projectFilePath,
      deviceId: await deviceId(),
      joinedProjects: joinedProjects,
    );

    return {
      for (final row in rows)
        if (row.budgetEntryId case final entryId?)
          entryId: OcptAssetRef.fromRow(row, localPath: access.localPathOf(row)),
    };
  });

  /// Create a new journal entry dated [date], appended at the end of the journal's own flat
  /// `sortKey` order, and return its freshly generated id.
  ///
  /// Mints `OcptBudgetEntriesTable.voucherNumber` itself, through [_nextVoucherNumber]: the caller
  /// never types one in for a fresh entry, only [updateEntry] can change it afterwards.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<String>> createEntry({
    required OcptProjectDatabase database,
    required DateTime date,
    required String label,
    String? accountId,
    String? resourceId,
    String? revenueId,
    String? shareId,
    String? commitmentId,
    String? personId,
    int debitCents = 0,
    int creditCents = 0,
    bool isTaxInclusive = true,
    int? vatRateBasisPoints,
  }) => guardResult("createEntry", () async {
    if (database.refusesUserWrite("createEntry")) {
      return null;
    }

    return database.transaction(() async {
      final existing = await _liveEntryRows(database);
      final id = const Uuid().v4();
      final voucherNumber = await _nextVoucherNumber(database);

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptBudgetEntriesTable,
        rowId: id,
        current: null,
        next: OcptBudgetEntryRow(
          id: id,
          sortKey: ocptFractionalKeyBetween(
            before: existing.isEmpty ? null : existing.last.sortKey,
          ),
          isDeleted: false,
          date: date,
          label: label,
          accountId: accountId,
          resourceId: resourceId,
          revenueId: revenueId,
          shareId: shareId,
          commitmentId: commitmentId,
          personId: personId,
          debitCents: debitCents,
          creditCents: creditCents,
          isTaxInclusive: isTaxInclusive,
          vatRateBasisPoints: vatRateBasisPoints,
          voucherNumber: voucherNumber,
        ),
        stamps: stamps,
      );
      await stamps.flush(database);

      return id;
    });
  });

  /// Update the fields of entry [entryId] in [database] that are passed as something other than
  /// [Value.absent], [voucherNumber] included: unlike `OcptBudgetLinesTable`'s `accountId`, a
  /// voucher number is exactly the kind of field a user is expected to retype once the number
  /// [createEntry] minted doesn't match the paper trail (a supplier's own reference, say). Never
  /// touches `sortKey` or `isDeleted`: those only change through [reorderEntry] and [deleteEntry].
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> updateEntry({
    required OcptProjectDatabase database,
    required String entryId,
    Value<DateTime> date = const Value.absent(),
    Value<String> label = const Value.absent(),
    Value<String?> accountId = const Value.absent(),
    Value<String?> resourceId = const Value.absent(),
    Value<String?> revenueId = const Value.absent(),
    Value<String?> shareId = const Value.absent(),
    Value<String?> commitmentId = const Value.absent(),
    Value<String?> personId = const Value.absent(),
    Value<int> debitCents = const Value.absent(),
    Value<int> creditCents = const Value.absent(),
    Value<bool> isTaxInclusive = const Value.absent(),
    Value<int?> vatRateBasisPoints = const Value.absent(),
    Value<String> voucherNumber = const Value.absent(),
  }) => guardOutcome("updateEntry", () async {
    if (database.refusesUserWrite("updateEntry")) {
      return;
    }

    final companion = OcptBudgetEntriesTableCompanion(
      date: date,
      label: label,
      accountId: accountId,
      resourceId: resourceId,
      revenueId: revenueId,
      shareId: shareId,
      commitmentId: commitmentId,
      personId: personId,
      debitCents: debitCents,
      creditCents: creditCents,
      isTaxInclusive: isTaxInclusive,
      vatRateBasisPoints: vatRateBasisPoints,
      voucherNumber: voucherNumber,
    );

    await database.transaction(() async {
      final current = await _liveEntryRowOrNull(database: database, entryId: entryId);
      if (current == null) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptBudgetEntriesTable,
        rowId: entryId,
        current: current,
        next: current.copyWithCompanion(companion),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Move entry [entryId] to [newPosition] (0-based) within the journal's own flat `sortKey`
  /// order, by giving it a `sortKey` sitting between the two entries it lands between. Writes
  /// **exactly one row**.
  ///
  /// This is independent of the chronological order [loadEntries] displays rows in: two entries
  /// recorded on the same day still need a `sortKey` to settle between them, and this is what
  /// moves it.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> reorderEntry({
    required OcptProjectDatabase database,
    required String entryId,
    required int newPosition,
  }) => guardOutcome("reorderEntry", () async {
    if (database.refusesUserWrite("reorderEntry")) {
      return;
    }

    await database.transaction(() async {
      final current = await _liveEntryRowOrNull(database: database, entryId: entryId);
      if (current == null) {
        return;
      }

      final others = (await _liveEntryRows(database))..removeWhere((row) => row.id == entryId);

      final clampedPosition = newPosition < 0
          ? 0
          : (newPosition > others.length ? others.length : newPosition);

      final sortKey = ocptFractionalKeyBetween(
        before: clampedPosition > 0 ? others[clampedPosition - 1].sortKey : null,
        after: clampedPosition < others.length ? others[clampedPosition].sortKey : null,
      );

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptBudgetEntriesTable,
        rowId: entryId,
        current: current,
        next: current.copyWith(sortKey: sortKey),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Tombstone entry [entryId] and, in the same transaction, tombstone every live `assets` row
  /// naming it as its `OcptAssetKind.receipt` ([_tombstoneEntryReceipt]): the voucher goes with the
  /// entry it stood for, exactly as `OcptElementsService` tombstones an element's photo alongside
  /// the element.
  ///
  /// **No commitment needs correcting here any more.** A settled commitment used to name its own
  /// settling entry (`settledEntryId`), so deleting that entry had to clear the link back to null
  /// or leave a commitment pointing at a row that no longer existed. Settlement is read off
  /// `budget_entries.commitmentId` now: tombstoning this entry is enough on its own, since every
  /// read already filters tombstones out (`{@macro open_cine_prod_tools.tombstones}`) — a
  /// commitment this entry used to pay simply stops seeing it summed against it.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> deleteEntry({
    required OcptProjectDatabase database,
    required String entryId,
  }) => guardOutcome("deleteEntry", () async {
    if (database.refusesUserWrite("deleteEntry")) {
      return;
    }

    await database.transaction(() async {
      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());

      await _tombstoneEntryReceipt(database: database, entryId: entryId, stamps: stamps);

      final current = await _liveEntryRowOrNull(database: database, entryId: entryId);
      if (current != null) {
        await OcptRowStampService.writeAndStamp(
          database: database,
          table: database.ocptBudgetEntriesTable,
          rowId: entryId,
          current: current,
          next: current.copyWith(isDeleted: true),
          stamps: stamps,
        );
      }

      await stamps.flush(database);
    });
  });

  /// Copy [document] into the project whose file is [projectFilePath] as journal entry
  /// [entryId]'s own voucher, replacing whichever receipt it had — tombstoned in the same
  /// transaction, since an entry has at most one voucher and a row nothing points at any more is
  /// not history worth keeping, it is an orphan. Return the freshly generated id of the `assets`
  /// row, or null when nothing was written, which is the case of an entry that is gone. The row is
  /// labelled with the document's own name.
  ///
  /// The files are written first, so a failure never leaves a row without its file (see
  /// `docs/adr/0045-storyboard-images-and-underlays-are-owned.md`).
  ///
  /// **No `receiptAssetId` column exists on `budget_entries` to write back**: `assets
  /// .budgetEntryId` is the only place this link is recorded — a second, redundant column on the
  /// entry itself would only be one more copy of the same fact to keep in step, which is exactly
  /// the argument `OcptBudgetAccountsTable`'s own doc comment already makes against a stored
  /// `quotedAmount`.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<String>> setEntryReceipt({
    required OcptProjectDatabase database,
    required String entryId,
    required String projectFilePath,
    required OcptOwnedDocument document,
  }) => guardResult("setEntryReceipt", () async {
    if (database.refusesUserWrite("setEntryReceipt") ||
        await _liveEntryRowOrNull(database: database, entryId: entryId) == null) {
      return null;
    }

    final staged = await _writeReceiptFile(projectFilePath: projectFilePath, document: document);
    String? writtenId;
    try {
      writtenId = await _writeReceiptRow(database: database, entryId: entryId, staged: staged);
    } finally {
      if (writtenId == null) {
        await discardStagedReceipt(projectFilePath: projectFilePath, staged: staged);
      }
    }

    return writtenId;
  });

  /// Write the file of [document] into the project whose file is [projectFilePath], ahead of the
  /// row [attachEntryReceipt] writes, so that the database is not held while the file is written.
  /// Answer null when the database refuses writes. A caller whose write then fails takes the file
  /// back with [discardStagedReceipt].
  @useResult
  Future<OcptDatabaseResult<OcptStagedReceipt>> stageEntryReceipt({
    required OcptProjectDatabase database,
    required String projectFilePath,
    required OcptOwnedDocument document,
  }) => guardResult("stageEntryReceipt", () async {
    if (database.refusesUserWrite("stageEntryReceipt")) {
      return null;
    }

    return _writeReceiptFile(projectFilePath: projectFilePath, document: document);
  });

  /// Write the `assets` row of [staged] as journal entry [entryId]'s voucher, replacing the one it
  /// had. Return its id, or null when the entry is gone.
  @useResult
  Future<OcptDatabaseResult<String>> attachEntryReceipt({
    required OcptProjectDatabase database,
    required String entryId,
    required OcptStagedReceipt staged,
  }) => guardResult("attachEntryReceipt", () async {
    if (database.refusesUserWrite("attachEntryReceipt")) {
      return null;
    }

    return _writeReceiptRow(database: database, entryId: entryId, staged: staged);
  });

  /// Take back the file of [staged], which no row ended up naming.
  Future<void> discardStagedReceipt({
    required String projectFilePath,
    required OcptStagedReceipt staged,
  }) => _store.takeBack(
    projectFilePath: projectFilePath,
    relativePaths: [OcptOwnedDocumentContent(staged.document).relativePathOf(staged.assetId)],
  );

  /// Drop journal entry [entryId]'s own voucher: the `assets` row is tombstoned.
  /// The file itself is never touched.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> clearEntryReceipt({
    required OcptProjectDatabase database,
    required String entryId,
  }) => guardOutcome("clearEntryReceipt", () async {
    if (database.refusesUserWrite("clearEntryReceipt")) {
      return;
    }

    await database.transaction(() async {
      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await _tombstoneEntryReceipt(database: database, entryId: entryId, stamps: stamps);
      await stamps.flush(database);
    });
  });

  /// Create a new commitment against [accountId], appended at the end of the commitment list's own
  /// flat `sortKey` order, and return its freshly generated id.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<String>> createCommitment({
    required OcptProjectDatabase database,
    required String accountId,
    required String label,
    DateTime? dueDate,
    int amountCents = 0,
    bool isTaxInclusive = true,
    int? vatRateBasisPoints,
    OcptBudgetCommitmentStatus status = OcptBudgetCommitmentStatus.quoteAccepted,
    String? lineId,
  }) => guardResult("createCommitment", () async {
    if (database.refusesUserWrite("createCommitment")) {
      return null;
    }

    final existing = await _liveCommitmentRows(database);
    final id = const Uuid().v4();

    await database.transaction(() async {
      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptBudgetCommitmentsTable,
        rowId: id,
        current: null,
        next: OcptBudgetCommitmentRow(
          id: id,
          sortKey: ocptFractionalKeyBetween(
            before: existing.isEmpty ? null : existing.last.sortKey,
          ),
          isDeleted: false,
          accountId: accountId,
          label: label,
          dueDate: dueDate,
          amountCents: amountCents,
          isTaxInclusive: isTaxInclusive,
          vatRateBasisPoints: vatRateBasisPoints,
          status: status,
          lineId: lineId,
        ),
        stamps: stamps,
      );
      await stamps.flush(database);
    });

    return id;
  });

  /// Pay quote line [lineId] directly, in one transaction: create the commitment of the line's full
  /// quoted total ([commitmentAmountCents], in the line's own tax basis and rate, naming the line
  /// and filed under [commitmentAccountId]), then the journal entry that settles it, then — when
  /// [receipt] is given — the entry's receipt, copied into the project
  /// whose file is [projectFilePath]. Return the entry's id and its receipt's, null without one.
  ///
  /// Either all of it is written or none of it: a failure on the entry or on the receipt rolls the
  /// commitment back too, so a second attempt never finds a commitment already standing on the
  /// line.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<({String entryId, String? receiptAssetId})>> payLineDirectly({
    required OcptProjectDatabase database,
    required String lineId,
    required String commitmentAccountId,
    required String commitmentLabel,
    required int commitmentAmountCents,
    required bool commitmentIsTaxInclusive,
    required int? commitmentVatRateBasisPoints,
    required DateTime date,
    required String label,
    String? accountId,
    String? resourceId,
    String? revenueId,
    String? shareId,
    int debitCents = 0,
    int creditCents = 0,
    bool isTaxInclusive = true,
    int? vatRateBasisPoints,
    required String projectFilePath,
    OcptOwnedDocument? receipt,
  }) => guardResult("payLineDirectly", () async {
    if (database.refusesUserWrite("payLineDirectly")) {
      return null;
    }

    // The voucher's file is written before the transaction, and taken back unless it is kept.
    final staged = receipt == null
        ? null
        : await _writeReceiptFile(projectFilePath: projectFilePath, document: receipt);

    ({String entryId, String? receiptAssetId})? paid;
    try {
      paid = await database.transaction(() async {
        final commitmentId = await createCommitment(
          database: database,
          accountId: commitmentAccountId,
          label: commitmentLabel,
          amountCents: commitmentAmountCents,
          isTaxInclusive: commitmentIsTaxInclusive,
          vatRateBasisPoints: commitmentVatRateBasisPoints,
          lineId: lineId,
        ).valueOrAbort();
        if (commitmentId == null) {
          return null;
        }

        final entryId = await createEntry(
          database: database,
          date: date,
          label: label,
          accountId: accountId,
          resourceId: resourceId,
          revenueId: revenueId,
          shareId: shareId,
          commitmentId: commitmentId,
          debitCents: debitCents,
          creditCents: creditCents,
          isTaxInclusive: isTaxInclusive,
          vatRateBasisPoints: vatRateBasisPoints,
        ).valueOrAbort();
        if (entryId == null) {
          return null;
        }

        String? receiptAssetId;
        if (staged != null) {
          receiptAssetId = await _writeReceiptRow(
            database: database,
            entryId: entryId,
            staged: staged,
          );
        }

        return (entryId: entryId, receiptAssetId: receiptAssetId);
      });
    } finally {
      if (staged != null && paid?.receiptAssetId == null) {
        await discardStagedReceipt(projectFilePath: projectFilePath, staged: staged);
      }
    }

    return paid;
  });

  /// Update the fields of commitment [commitmentId] in [database] that are passed as something
  /// other than [Value.absent]. **Settlement is never written here any more** — it is read off
  /// `budget_entries.commitmentId`, not stored on this row at all: writing a payment is
  /// [OcptBudgetJournalService.createEntry] naming this commitment, and undoing one is clearing
  /// that link back to null on the entry that named it ([updateEntry]). Never touches `sortKey` or
  /// `isDeleted`: those only change through [reorderCommitment] and [deleteCommitment].
  ///
  /// **[accountId] *is* updatable here, unlike `OcptBudgetQuoteService.updateLine`'s own.** That
  /// method withholds it because a line's `sortKey` is fractional **within its own `accountId`**,
  /// so moving a line to another account would need its position recomputed against a different
  /// group entirely — a real second operation wearing the name of a field write. This table's
  /// `sortKey` is flat, so no such thing is true of a commitment, and a commitment's account is
  /// exactly the field somebody gets wrong: it is an attribution typed once against a ten-account
  /// nomenclature, not the parent that gives the row its place. Refusing it would leave a mistyped
  /// commitment correctable only by deleting it — and a delete here is a tombstone kept forever
  /// (ADR 0010), which is a heavy price for a slip of the mouse.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> updateCommitment({
    required OcptProjectDatabase database,
    required String commitmentId,
    Value<DateTime?> dueDate = const Value.absent(),
    Value<String> label = const Value.absent(),
    Value<String> accountId = const Value.absent(),
    Value<int> amountCents = const Value.absent(),
    Value<bool> isTaxInclusive = const Value.absent(),
    Value<int?> vatRateBasisPoints = const Value.absent(),
    Value<OcptBudgetCommitmentStatus> status = const Value.absent(),
    Value<String?> lineId = const Value.absent(),
  }) => guardOutcome("updateCommitment", () async {
    if (database.refusesUserWrite("updateCommitment")) {
      return;
    }

    final companion = OcptBudgetCommitmentsTableCompanion(
      dueDate: dueDate,
      label: label,
      accountId: accountId,
      amountCents: amountCents,
      isTaxInclusive: isTaxInclusive,
      vatRateBasisPoints: vatRateBasisPoints,
      status: status,
      lineId: lineId,
    );

    await database.transaction(() async {
      final current = await _liveCommitmentRowOrNull(
        database: database,
        commitmentId: commitmentId,
      );
      if (current == null) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptBudgetCommitmentsTable,
        rowId: commitmentId,
        current: current,
        next: current.copyWithCompanion(companion),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Move commitment [commitmentId] to [newPosition] (0-based) within the commitment list's own
  /// flat `sortKey` order, by giving it a `sortKey` sitting between the two commitments it lands
  /// between. Writes **exactly one row**.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> reorderCommitment({
    required OcptProjectDatabase database,
    required String commitmentId,
    required int newPosition,
  }) => guardOutcome("reorderCommitment", () async {
    if (database.refusesUserWrite("reorderCommitment")) {
      return;
    }

    await database.transaction(() async {
      final current = await _liveCommitmentRowOrNull(
        database: database,
        commitmentId: commitmentId,
      );
      if (current == null) {
        return;
      }

      final others = (await _liveCommitmentRows(database))
        ..removeWhere((row) => row.id == commitmentId);

      final clampedPosition = newPosition < 0
          ? 0
          : (newPosition > others.length ? others.length : newPosition);

      final sortKey = ocptFractionalKeyBetween(
        before: clampedPosition > 0 ? others[clampedPosition - 1].sortKey : null,
        after: clampedPosition < others.length ? others[clampedPosition].sortKey : null,
      );

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptBudgetCommitmentsTable,
        rowId: commitmentId,
        current: current,
        next: current.copyWith(sortKey: sortKey),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Tombstone commitment [commitmentId]. Nothing else in the schema ever names a commitment, so
  /// unlike [deleteEntry] there is no dangling reference to clear.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> deleteCommitment({
    required OcptProjectDatabase database,
    required String commitmentId,
  }) => guardOutcome("deleteCommitment", () async {
    if (database.refusesUserWrite("deleteCommitment")) {
      return;
    }

    await database.transaction(() async {
      final current = await _liveCommitmentRowOrNull(
        database: database,
        commitmentId: commitmentId,
      );
      if (current == null) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptBudgetCommitmentsTable,
        rowId: commitmentId,
        current: current,
        next: current.copyWith(isDeleted: true),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Write the file of [document] under a new asset id.
  Future<OcptStagedReceipt> _writeReceiptFile({
    required String projectFilePath,
    required OcptOwnedDocument document,
  }) async {
    final staged = OcptStagedReceipt(assetId: const Uuid().v4(), document: document);
    final content = OcptOwnedDocumentContent(document);
    await content.write(
      store: _store,
      projectFilePath: projectFilePath,
      relativePath: content.relativePathOf(staged.assetId),
    );

    return staged;
  }

  /// Write the row of [staged] as entry [entryId]'s voucher, in one transaction, and return its id,
  /// or null when the entry is gone.
  Future<String?> _writeReceiptRow({
    required OcptProjectDatabase database,
    required String entryId,
    required OcptStagedReceipt staged,
  }) async {
    String? writtenId;
    await database.transaction(() async {
      if (await _liveEntryRowOrNull(database: database, entryId: entryId) == null) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());

      await _tombstoneEntryReceipt(database: database, entryId: entryId, stamps: stamps);

      writtenId = await _assetsService.insertOwnedAsset(
        database: database,
        assetId: staged.assetId,
        kind: OcptAssetKind.receipt,
        content: OcptOwnedDocumentContent(staged.document),
        label: staged.document.originalName,
        budgetEntryId: entryId,
        stamps: stamps,
      );

      await stamps.flush(database);
    });

    return writtenId;
  }

  /// Tombstone every live `assets` row naming [entryId] as its `OcptAssetKind.receipt` voucher —
  /// shared by [deleteEntry]'s own cascade, [setEntryReceipt] (replacing one) and
  /// [clearEntryReceipt] (dropping one outright). Unguarded, like `OcptLocationsService
  /// ._tombstonePermitDocument`: every caller has already refused the write on a previewed
  /// database itself, or is running inside another guarded method's own transaction. Stamps through
  /// [stamps] — the caller's own instance — rather than resolving a device id of its own.
  Future<void> _tombstoneEntryReceipt({
    required OcptProjectDatabase database,
    required String entryId,
    required OcptRowStampService? stamps,
  }) async {
    final vouchers = await (database.select(
      database.ocptAssetsTable,
    )..where((table) => table.budgetEntryId.equals(entryId) & table.isDeleted.not())).get();
    for (final voucher in vouchers) {
      await _assetsService.tombstoneAsset(database: database, assetId: voucher.id, stamps: stamps);
    }
  }

  /// Get the next voucher number [createEntry] mints: one above the highest number parsed off any
  /// `budget_entries.voucherNumber` matching [_voucherNumberPattern] in [database], **tombstones
  /// included** — a number is never reused once handed out, even once the entry it named has since
  /// been deleted, so a fresh voucher never collides with one a paper trail elsewhere still names.
  /// A row whose voucher number doesn't match the pattern at all (the user typed their own instead
  /// of keeping the minted one) is simply ignored by the scan.
  Future<String> _nextVoucherNumber(OcptProjectDatabase database) async {
    final rows = await database.select(database.ocptBudgetEntriesTable).get();

    var highest = 0;
    for (final row in rows) {
      final match = _voucherNumberPattern.firstMatch(row.voucherNumber);
      if (match == null) {
        continue;
      }

      final parsed = int.tryParse(match.group(1)!);
      if (parsed != null && parsed > highest) {
        highest = parsed;
      }
    }

    return _voucherNumberOf(highest + 1);
  }

  /// Get every live entry row of [database], ordered by `sortKey`.
  Future<List<OcptBudgetEntryRow>> _liveEntryRows(OcptProjectDatabase database) =>
      (database.select(database.ocptBudgetEntriesTable)
            ..where((table) => table.isDeleted.not())
            ..orderBy([(table) => OrderingTerm.asc(table.sortKey)]))
          .get();

  /// Get the live entry row [entryId], or null if it doesn't exist or has been tombstoned.
  Future<OcptBudgetEntryRow?> _liveEntryRowOrNull({
    required OcptProjectDatabase database,
    required String entryId,
  }) => (database.select(
    database.ocptBudgetEntriesTable,
  )..where((table) => table.id.equals(entryId) & table.isDeleted.not())).getSingleOrNull();

  /// Get every live commitment row of [database], ordered by `sortKey`.
  Future<List<OcptBudgetCommitmentRow>> _liveCommitmentRows(OcptProjectDatabase database) =>
      (database.select(database.ocptBudgetCommitmentsTable)
            ..where((table) => table.isDeleted.not())
            ..orderBy([(table) => OrderingTerm.asc(table.sortKey)]))
          .get();

  /// Get the live commitment row [commitmentId], or null if it doesn't exist or has been
  /// tombstoned.
  Future<OcptBudgetCommitmentRow?> _liveCommitmentRowOrNull({
    required OcptProjectDatabase database,
    required String commitmentId,
  }) => (database.select(
    database.ocptBudgetCommitmentsTable,
  )..where((table) => table.id.equals(commitmentId) & table.isDeleted.not())).getSingleOrNull();

  /// Get [number], formatted as [_voucherNumberPrefix] followed by three digits at least — `J-001`,
  /// `J-002`, …, growing past three digits (`J-1000`) rather than wrapping once a project needs a
  /// fourth.
  static String _voucherNumberOf(int number) =>
      '$_voucherNumberPrefix${number.toString().padLeft(3, '0')}';

  /// {@macro act_life_cycle.MixinWithLifeCycleDispose.disposeLifeCycle}
  ///
  /// Disposes the services this one owns, in the reverse order they were initialised.
  @override
  Future<void> disposeLifeCycle() async {
    await _assetsService.disposeLifeCycle();

    return super.disposeLifeCycle();
  }
}
