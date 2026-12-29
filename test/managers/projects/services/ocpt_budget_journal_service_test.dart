// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_budget_journal_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_budget_quote_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_budget_projection.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_commitment_status.dart';
import 'package:path/path.dart' as p;

import '../../../ocpt_result_expectations.dart';
import '../../../owned_file_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// Run the tests of [OcptBudgetJournalService].
void main() {
  // Refusing a write on a previewed version logs through appLogger(), which requires a global
  // manager instance to be set; merely accessing it creates the (otherwise unused) singleton.
  setUpAll(() => OcptGlobalManager.instance);

  Future<String> testDeviceId() async => "test-device";
  final assetsService = OcptAssetsService(logger: const SilentLogger(), deviceId: testDeviceId);
  final service = OcptBudgetJournalService(
    logger: const SilentLogger(),
    assetsService: assetsService,
    deviceId: testDeviceId,
    joinedProjects: _noneJoined,
  );
  final quoteService = OcptBudgetQuoteService(logger: const SilentLogger(), deviceId: testDeviceId);

  late OcptProjectDatabase database;
  late Directory projectDir;
  late String projectFilePath;
  late String accountId;

  setUp(() async {
    projectDir = await Directory.systemTemp.createTemp("ocpt_journal_test_");
    projectFilePath = p.join(projectDir.path, "movie.ocpt");
    database = OcptProjectDatabase.memory();
    accountId = (await quoteService
        .createAccount(database: database, label: "Personnel")
        .valueOrFail);
  });

  tearDown(() async {
    await database.close();
    await projectDir.delete(recursive: true);
  });

  /// Every version stamp the project currently holds, keyed by `<table>/<row>/<column>` — the same
  /// shape `OcptShotListService`'s own stamping tests read `row_field_versions` back through.
  Future<Map<String, OcptRowFieldVersionRow>> readStamps() async => {
    for (final stamp in await database.select(database.ocptRowFieldVersionsTable).get())
      "${stamp.targetTableName}/${stamp.rowId}/${stamp.columnName}": stamp,
  };

  group("entry CRUD", () {
    test("createEntry mints a sequential voucher number and appends at the end", () async {
      final firstId = await service
          .createEntry(
            database: database,
            date: DateTime.utc(2026, 2, 20),
            label: "Location camion",
            accountId: accountId,
            debitCents: 15000,
          )
          .maybeValueOrFail;
      final secondId = await service
          .createEntry(
            database: database,
            date: DateTime.utc(2026, 3, 2),
            label: "Acompte subvention",
            creditCents: 200000,
          )
          .maybeValueOrFail;

      final entries = await service.loadEntries(database: database).valueOrFail;
      expect(entries.map((entry) => entry.id), [firstId, secondId]);
      expect(entries.first.voucherNumber, "J-001");
      expect(entries.last.voucherNumber, "J-002");
      expect(entries.first.accountId, accountId);
      expect(entries.first.debitCents, 15000);
      expect(entries.first.isTaxInclusive, isTrue);
      expect(entries.first.vatRateBasisPoints, isNull);
      // Money coming in with no account is a real fact, not an omission.
      expect(entries.last.accountId, isNull);
      expect(entries.last.creditCents, 200000);
    });

    test(
      "createEntry never reuses a voucher number once handed out, even after a deletion",
      () async {
        final firstId = (await service
            .createEntry(database: database, date: DateTime.utc(2026, 3, 6), label: "A")
            .valueOrFail);
        await service
            .createEntry(database: database, date: DateTime.utc(2026, 3, 2), label: "B")
            .maybeValueOrFail;

        await service.deleteEntry(database: database, entryId: firstId).okOrFail;

        final thirdId = (await service
            .createEntry(database: database, date: DateTime.utc(2026, 3, 3), label: "C")
            .valueOrFail);

        final thirdRow = await (database.select(
          database.ocptBudgetEntriesTable,
        )..where((table) => table.id.equals(thirdId))).getSingle();
        expect(thirdRow.voucherNumber, "J-003");
      },
    );

    test("createEntry ignores a hand-typed voucher number when computing the next one", () async {
      await database
          .into(database.ocptBudgetEntriesTable)
          .insert(
            OcptBudgetEntriesTableCompanion.insert(
              id: "hand-typed",
              date: DateTime.utc(2026, 1, 6),
              label: "Typed by hand",
              voucherNumber: const Value("FACTURE-2026-42"),
            ),
          );

      final id = (await service
          .createEntry(database: database, date: DateTime.utc(2026, 3, 6), label: "Fresh one")
          .valueOrFail);

      final row = await (database.select(
        database.ocptBudgetEntriesTable,
      )..where((table) => table.id.equals(id))).getSingle();
      expect(row.voucherNumber, "J-001");
    });

    test("createEntry grows the voucher number past three digits", () async {
      // A hand-planted row standing in for 999 prior entries, so the scan has to grow past three
      // digits rather than wrap.
      await database
          .into(database.ocptBudgetEntriesTable)
          .insert(
            OcptBudgetEntriesTableCompanion.insert(
              id: "many",
              date: DateTime.utc(2026, 1, 6),
              label: "Nine hundred ninety nine",
              voucherNumber: const Value("J-999"),
            ),
          );

      final id = (await service
          .createEntry(database: database, date: DateTime.utc(2026, 3, 6), label: "One thousand")
          .valueOrFail);

      final row = await (database.select(
        database.ocptBudgetEntriesTable,
      )..where((table) => table.id.equals(id))).getSingle();
      expect(row.voucherNumber, "J-1000");
    });

    test("updateEntry writes every field passed, voucherNumber included", () async {
      final id = (await service
          .createEntry(database: database, date: DateTime.utc(2026, 3, 6), label: "A")
          .valueOrFail);

      await service
          .updateEntry(
            database: database,
            entryId: id,
            date: Value(DateTime.utc(2026, 3, 5)),
            label: const Value("Renamed"),
            accountId: Value(accountId),
            debitCents: const Value(5000),
            isTaxInclusive: const Value(false),
            vatRateBasisPoints: const Value(550),
            voucherNumber: const Value("J-custom"),
          )
          .okOrFail;

      final row = await (database.select(
        database.ocptBudgetEntriesTable,
      )..where((table) => table.id.equals(id))).getSingle();
      expect(row.date, DateTime.utc(2026, 3, 5));
      expect(row.label, "Renamed");
      expect(row.accountId, accountId);
      expect(row.debitCents, 5000);
      expect(row.isTaxInclusive, isFalse);
      expect(row.vatRateBasisPoints, 550);
      expect(row.voucherNumber, "J-custom");
    });

    test("reorderEntry moves an entry and writes exactly one row", () async {
      final firstId = (await service
          .createEntry(database: database, date: DateTime.utc(2026, 3, 6), label: "A")
          .valueOrFail);
      final secondId = (await service
          .createEntry(database: database, date: DateTime.utc(2026, 3, 6), label: "B")
          .valueOrFail);
      final thirdId = (await service
          .createEntry(database: database, date: DateTime.utc(2026, 3, 6), label: "C")
          .valueOrFail);

      final before = {
        for (final row in await database.select(database.ocptBudgetEntriesTable).get())
          row.id: row.sortKey,
      };

      await service.reorderEntry(database: database, entryId: thirdId, newPosition: 0).okOrFail;

      final rows = await database.select(database.ocptBudgetEntriesTable).get();
      final byId = {for (final row in rows) row.id: row};
      expect((rows..sort((a, b) => a.sortKey.compareTo(b.sortKey))).map((row) => row.id), [
        thirdId,
        firstId,
        secondId,
      ]);

      final unchanged = rows.where((row) => row.id != thirdId);
      expect(unchanged.every((row) => row.sortKey == before[row.id]), isTrue);
      expect(byId[thirdId]!.sortKey, isNot(before[thirdId]));
    });

    test("deleteEntry tombstones the entry, filtered back out of loadEntries", () async {
      final id = (await service
          .createEntry(database: database, date: DateTime.utc(2026, 3, 6), label: "A")
          .valueOrFail);

      await service.deleteEntry(database: database, entryId: id).okOrFail;

      final row = await (database.select(
        database.ocptBudgetEntriesTable,
      )..where((table) => table.id.equals(id))).getSingle();
      expect(row.isDeleted, isTrue);
      expect(await service.loadEntries(database: database).valueOrFail, isEmpty);
    });

    test(
      "deleteEntry tombstones the entry, so the commitment it named reads unsettled again",
      () async {
        final commitmentId = (await service
            .createCommitment(
              database: database,
              accountId: accountId,
              label: "Assurance tournage",
              amountCents: 30000,
            )
            .valueOrFail);
        final entryId = (await service
            .createEntry(
              database: database,
              date: DateTime.utc(2026, 3, 6),
              label: "Paiement assurance",
              accountId: accountId,
              commitmentId: commitmentId,
              debitCents: 30000,
            )
            .valueOrFail);

        final settled = (await service.loadCommitments(database: database).valueOrFail).single;
        expect(
          ocptBudgetCommitmentIsSettledOf(
            settled,
            await service.loadEntries(database: database).valueOrFail,
            projectVatRateBasisPoints: null,
          ),
          isTrue,
        );

        await service.deleteEntry(database: database, entryId: entryId).okOrFail;

        final commitment = (await service.loadCommitments(database: database).valueOrFail).single;
        expect(
          ocptBudgetCommitmentIsSettledOf(
            commitment,
            await service.loadEntries(database: database).valueOrFail,
            projectVatRateBasisPoints: null,
          ),
          isFalse,
        );
      },
    );

    test("deleteEntry tombstones every live receipt asset naming the entry", () async {
      final entryId = (await service
          .createEntry(
            database: database,
            date: DateTime.utc(2026, 3, 6),
            label: "Essence",
            debitCents: 6000,
          )
          .valueOrFail);
      final assetId = await assetsService.insertAsset(
        database: database,
        kind: OcptAssetKind.receipt,
        path: "/tmp/receipt.pdf",
        budgetEntryId: entryId,
        stamps: null,
      );

      await service.deleteEntry(database: database, entryId: entryId).okOrFail;

      final assetRow = await (database.select(
        database.ocptAssetsTable,
      )..where((table) => table.id.equals(assetId))).getSingle();
      expect(assetRow.isDeleted, isTrue);
    });

    test("createEntry is refused on the database of a version being previewed", () async {
      final preview = OcptProjectDatabase.memory(isPreview: true);

      final id = await service
          .createEntry(database: preview, date: DateTime.utc(2026, 3, 6), label: "A")
          .maybeValueOrFail;

      expect(id, isNull);
      expect(await preview.select(preview.ocptBudgetEntriesTable).get(), isEmpty);

      await preview.close();
    });

    test("updateEntry, reorderEntry and deleteEntry are all refused on a preview", () async {
      final preview = OcptProjectDatabase.memory(isPreview: true);
      await preview
          .into(preview.ocptBudgetEntriesTable)
          .insert(
            OcptBudgetEntriesTableCompanion.insert(
              id: "entry1",
              date: DateTime.utc(2026, 3, 6),
              label: "A",
            ),
          );

      await service
          .updateEntry(database: preview, entryId: "entry1", label: const Value("Renamed"))
          .okOrFail;
      await service.reorderEntry(database: preview, entryId: "entry1", newPosition: 0).okOrFail;
      await service.deleteEntry(database: preview, entryId: "entry1").okOrFail;

      final row = await preview.select(preview.ocptBudgetEntriesTable).getSingle();
      expect(row.label, "A");
      expect(row.isDeleted, isFalse);

      await preview.close();
    });

    test("loadEntries orders by date, then by sortKey within the same day", () async {
      final sameDayFirst = (await service
          .createEntry(database: database, date: DateTime.utc(2026, 3, 5), label: "Recorded first")
          .valueOrFail);
      final earlierDay = (await service
          .createEntry(database: database, date: DateTime.utc(2026, 2, 20), label: "Earlier day")
          .valueOrFail);
      final sameDaySecond = (await service
          .createEntry(database: database, date: DateTime.utc(2026, 3, 5), label: "Recorded second")
          .valueOrFail);

      final entries = await service.loadEntries(database: database).valueOrFail;
      expect(entries.map((entry) => entry.id), [earlierDay, sameDayFirst, sameDaySecond]);
    });
  });

  group("vouchers", () {
    test("setEntryReceipt copies a fresh voucher in and loadReceipts reads it back", () async {
      final entryId = (await service
          .createEntry(
            database: database,
            date: DateTime.utc(2026, 3, 6),
            label: "Essence",
            debitCents: 6000,
          )
          .valueOrFail);

      final assetId = await service
          .setEntryReceipt(
            database: database,
            entryId: entryId,
            projectFilePath: projectFilePath,
            document: testOwnedDocument("receipt.pdf"),
          )
          .maybeValueOrFail;
      expect(assetId, isNotNull);

      final receipts = await service
          .loadReceipts(database: database, projectFilePath: '/projects/test.ocpt')
          .valueOrFail;
      expect(receipts, hasLength(1));
      expect(receipts[entryId]?.id, assetId);
      expect(receipts[entryId]?.label, "receipt.pdf");
      expect(receipts[entryId]?.kind, OcptAssetKind.receipt);
    });

    test("a voucher is written beside the project, and none for an entry that is gone", () async {
      final entryId = (await service
          .createEntry(database: database, date: DateTime.utc(2026, 3, 6), label: "Essence")
          .valueOrFail);
      final document = testOwnedDocument("ticket.pdf");

      final assetId = (await service
          .setEntryReceipt(
            database: database,
            entryId: entryId,
            projectFilePath: projectFilePath,
            document: document,
          )
          .valueOrFail);

      final row = await (database.select(
        database.ocptAssetsTable,
      )..where((table) => table.id.equals(assetId))).getSingle();
      expect(row.path, "assets/$assetId/${document.contentDigest.substring(0, 16)}.pdf");
      expect(row.byteLength, document.byteLength);
      expect(row.thumbnailDigest, isNull);
      expect(File(p.join(projectDir.path, row.path)).readAsBytesSync(), document.bytes);

      await service.deleteEntry(database: database, entryId: entryId).okOrFail;
      expect(
        await service
            .setEntryReceipt(
              database: database,
              entryId: entryId,
              projectFilePath: projectFilePath,
              document: testOwnedDocument("late.pdf"),
            )
            .maybeValueOrFail,
        isNull,
      );
      expect(projectDir.listSync(recursive: true).whereType<File>(), hasLength(1));
    });

    test(
      "setEntryReceipt replaces whatever the entry already referenced, tombstoning it",
      () async {
        final entryId = (await service
            .createEntry(
              database: database,
              date: DateTime.utc(2026, 3, 6),
              label: "Essence",
              debitCents: 6000,
            )
            .valueOrFail);

        final firstAssetId = await service
            .setEntryReceipt(
              database: database,
              entryId: entryId,
              projectFilePath: projectFilePath,
              document: testOwnedDocument("first.pdf"),
            )
            .maybeValueOrFail;
        final secondAssetId = await service
            .setEntryReceipt(
              database: database,
              entryId: entryId,
              projectFilePath: projectFilePath,
              document: testOwnedDocument("second.pdf"),
            )
            .maybeValueOrFail;

        final receipts = await service
            .loadReceipts(database: database, projectFilePath: '/projects/test.ocpt')
            .valueOrFail;
        expect(receipts, hasLength(1));
        expect(receipts[entryId]?.id, secondAssetId);
        expect(receipts[entryId]?.label, "second.pdf");

        final firstRow = await (database.select(
          database.ocptAssetsTable,
        )..where((table) => table.id.equals(firstAssetId!))).getSingle();
        expect(firstRow.isDeleted, isTrue);
      },
    );

    test("clearEntryReceipt drops the reference, the file untouched", () async {
      final entryId = (await service
          .createEntry(
            database: database,
            date: DateTime.utc(2026, 3, 6),
            label: "Essence",
            debitCents: 6000,
          )
          .valueOrFail);
      final assetId = await service
          .setEntryReceipt(
            database: database,
            entryId: entryId,
            projectFilePath: projectFilePath,
            document: testOwnedDocument("receipt.pdf"),
          )
          .maybeValueOrFail;

      await service.clearEntryReceipt(database: database, entryId: entryId).okOrFail;

      final receipts = await service
          .loadReceipts(database: database, projectFilePath: '/projects/test.ocpt')
          .valueOrFail;
      expect(receipts, isEmpty);
      final row = await (database.select(
        database.ocptAssetsTable,
      )..where((table) => table.id.equals(assetId!))).getSingle();
      expect(row.isDeleted, isTrue);
      // The path itself is untouched — only the reference is dropped.
      expect(row.path, startsWith("assets/$assetId/"));
    });

    test("setEntryReceipt and clearEntryReceipt are both refused on a preview", () async {
      final preview = OcptProjectDatabase.memory(isPreview: true);
      await preview
          .into(preview.ocptBudgetEntriesTable)
          .insert(
            OcptBudgetEntriesTableCompanion.insert(
              id: "entry1",
              date: DateTime.utc(2026, 3, 6),
              label: "A",
            ),
          );

      final assetId = await service
          .setEntryReceipt(
            database: preview,
            entryId: "entry1",
            projectFilePath: projectFilePath,
            document: testOwnedDocument("receipt.pdf"),
          )
          .maybeValueOrFail;
      expect(assetId, isNull);
      expect(await preview.select(preview.ocptAssetsTable).get(), isEmpty);

      await service.clearEntryReceipt(database: preview, entryId: "entry1").okOrFail;
      // Nothing to clear, and nothing thrown either.

      await preview.close();
    });
  });

  group("commitment CRUD", () {
    test("createCommitment appends at the end and defaults to quoteAccepted", () async {
      final firstId = await service
          .createCommitment(
            database: database,
            accountId: accountId,
            label: "Assurance",
            amountCents: 20000,
          )
          .maybeValueOrFail;
      final secondId = await service
          .createCommitment(database: database, accountId: accountId, label: "Location véhicule")
          .maybeValueOrFail;

      final commitments = await service.loadCommitments(database: database).valueOrFail;
      expect(commitments.map((c) => c.id), [firstId, secondId]);
      expect(commitments.first.status, OcptBudgetCommitmentStatus.quoteAccepted);
      expect(commitments.first.amount.amountCents, 20000);
      expect(
        ocptBudgetCommitmentIsSettledOf(
          commitments.first,
          const [],
          projectVatRateBasisPoints: null,
        ),
        isFalse,
      );
    });

    test("updateCommitment writes every field passed", () async {
      final id = (await service
          .createCommitment(database: database, accountId: accountId, label: "Assurance")
          .valueOrFail);

      await service
          .updateCommitment(
            database: database,
            commitmentId: id,
            dueDate: Value(DateTime.utc(2026, 4, 6)),
            label: const Value("Assurance tournage"),
            amountCents: const Value(45000),
            isTaxInclusive: const Value(false),
            vatRateBasisPoints: const Value(2000),
            status: const Value(OcptBudgetCommitmentStatus.contractSigned),
          )
          .okOrFail;

      final commitment = (await service.loadCommitments(database: database).valueOrFail).single;
      expect(commitment.dueDate, DateTime.utc(2026, 4, 6));
      expect(commitment.label, "Assurance tournage");
      expect(commitment.amount.amountCents, 45000);
      expect(commitment.amount.isTaxInclusive, isFalse);
      expect(commitment.amount.vatRateBasisPoints, 2000);
      expect(commitment.status, OcptBudgetCommitmentStatus.contractSigned);
    });

    test("updateCommitment moves a commitment to another account", () async {
      final otherAccountId = (await quoteService
          .createAccount(database: database, label: "Moyens techniques")
          .valueOrFail);
      final id = (await service
          .createCommitment(database: database, accountId: accountId, label: "Location optiques")
          .valueOrFail);

      await service
          .updateCommitment(database: database, commitmentId: id, accountId: Value(otherAccountId))
          .okOrFail;

      final commitment = (await service.loadCommitments(database: database).valueOrFail).single;
      expect(commitment.accountId, otherAccountId);
    });

    test("an entry naming a commitment settles it, and clearing that link unsettles it", () async {
      final commitmentId = (await service
          .createCommitment(
            database: database,
            accountId: accountId,
            label: "Assurance",
            amountCents: 10000,
          )
          .valueOrFail);
      final entryId = (await service
          .createEntry(
            database: database,
            date: DateTime.utc(2026, 3, 6),
            label: "Paiement",
            commitmentId: commitmentId,
            debitCents: 10000,
          )
          .valueOrFail);

      expect(
        ocptBudgetCommitmentIsSettledOf(
          (await service.loadCommitments(database: database).valueOrFail).single,
          await service.loadEntries(database: database).valueOrFail,
          projectVatRateBasisPoints: null,
        ),
        isTrue,
      );

      await service
          .updateEntry(database: database, entryId: entryId, commitmentId: const Value(null))
          .okOrFail;
      expect(
        ocptBudgetCommitmentIsSettledOf(
          (await service.loadCommitments(database: database).valueOrFail).single,
          await service.loadEntries(database: database).valueOrFail,
          projectVatRateBasisPoints: null,
        ),
        isFalse,
      );
    });

    test("reorderCommitment moves a commitment and writes exactly one row", () async {
      final firstId = (await service
          .createCommitment(database: database, accountId: accountId, label: "A")
          .valueOrFail);
      final secondId = (await service
          .createCommitment(database: database, accountId: accountId, label: "B")
          .valueOrFail);
      final thirdId = (await service
          .createCommitment(database: database, accountId: accountId, label: "C")
          .valueOrFail);

      final before = {
        for (final row in await database.select(database.ocptBudgetCommitmentsTable).get())
          row.id: row.sortKey,
      };

      await service
          .reorderCommitment(database: database, commitmentId: firstId, newPosition: 2)
          .okOrFail;

      final rows = await database.select(database.ocptBudgetCommitmentsTable).get();
      final byId = {for (final row in rows) row.id: row};
      expect((rows..sort((a, b) => a.sortKey.compareTo(b.sortKey))).map((row) => row.id), [
        secondId,
        thirdId,
        firstId,
      ]);
      final unchanged = rows.where((row) => row.id != firstId);
      expect(unchanged.every((row) => row.sortKey == before[row.id]), isTrue);
      expect(byId[firstId]!.sortKey, isNot(before[firstId]));
    });

    test("deleteCommitment tombstones it, filtered back out of loadCommitments", () async {
      final id = (await service
          .createCommitment(database: database, accountId: accountId, label: "A")
          .valueOrFail);

      await service.deleteCommitment(database: database, commitmentId: id).okOrFail;

      final row = await (database.select(
        database.ocptBudgetCommitmentsTable,
      )..where((table) => table.id.equals(id))).getSingle();
      expect(row.isDeleted, isTrue);
      expect(await service.loadCommitments(database: database).valueOrFail, isEmpty);
    });

    test("createCommitment is refused on the database of a version being previewed", () async {
      final preview = OcptProjectDatabase.memory(isPreview: true);
      await preview
          .into(preview.ocptBudgetAccountsTable)
          .insert(OcptBudgetAccountsTableCompanion.insert(id: "poste1", label: "Personnel"));

      final id = await service
          .createCommitment(database: preview, accountId: "poste1", label: "A")
          .maybeValueOrFail;

      expect(id, isNull);
      expect(await preview.select(preview.ocptBudgetCommitmentsTable).get(), isEmpty);

      await preview.close();
    });

    test("loadCommitments orders by dueDate ascending, with the undated ones last", () async {
      final undated = (await service
          .createCommitment(database: database, accountId: accountId, label: "Undated")
          .valueOrFail);
      final later = (await service
          .createCommitment(
            database: database,
            accountId: accountId,
            label: "Later",
            dueDate: DateTime.utc(2026, 5, 6),
          )
          .valueOrFail);
      final sooner = (await service
          .createCommitment(
            database: database,
            accountId: accountId,
            label: "Sooner",
            dueDate: DateTime.utc(2026, 4, 6),
          )
          .valueOrFail);

      final commitments = await service.loadCommitments(database: database).valueOrFail;
      expect(commitments.map((c) => c.id), [sooner, later, undated]);
    });
  });

  group("stamping", () {
    test("createEntry stamps every column of the new row", () async {
      final entryId = (await service
          .createEntry(
            database: database,
            date: DateTime.utc(2026, 3, 6),
            label: "Essence",
            accountId: accountId,
            debitCents: 6000,
          )
          .valueOrFail);

      final stamps = await readStamps();
      final row = await (database.select(
        database.ocptBudgetEntriesTable,
      )..where((table) => table.id.equals(entryId))).getSingle();
      final ownStamps = {
        for (final entry in stamps.entries)
          if (entry.key.startsWith("budget_entries/$entryId/")) entry.key: entry.value,
      };

      expect(ownStamps.keys, hasLength(row.toJson().length));
      for (final column in row.toJson().keys) {
        final stamp = ownStamps["budget_entries/$entryId/$column"];
        expect(stamp, isNotNull, reason: "$column should be stamped");
        // The device clock already ticked once creating `accountId` in setUp, so this entry's own
        // transaction reserves the next tick, not the first one.
        expect(stamp!.version, 2);
      }
    });

    test("updateEntry stamps only the columns that actually changed", () async {
      final entryId = (await service
          .createEntry(database: database, date: DateTime.utc(2026, 3, 6), label: "A")
          .valueOrFail);
      await database.delete(database.ocptRowFieldVersionsTable).go();

      await service
          .updateEntry(
            database: database,
            entryId: entryId,
            label: const Value("Renamed"),
            debitCents: const Value(5000),
          )
          .okOrFail;

      final stamps = await readStamps();
      final ownKeys = stamps.keys
          .where((key) => key.startsWith("budget_entries/$entryId/"))
          .toSet();
      expect(ownKeys, {"budget_entries/$entryId/label", "budget_entries/$entryId/debitCents"});
    });

    test("deleteEntry stamps isDeleted on the entry", () async {
      final entryId = (await service
          .createEntry(database: database, date: DateTime.utc(2026, 3, 6), label: "A")
          .valueOrFail);
      await database.delete(database.ocptRowFieldVersionsTable).go();

      await service.deleteEntry(database: database, entryId: entryId).okOrFail;

      final stamps = await readStamps();
      expect(stamps["budget_entries/$entryId/isDeleted"]!.version, 1);
    });

    test("createCommitment stamps every column of the new row", () async {
      final commitmentId = (await service
          .createCommitment(
            database: database,
            accountId: accountId,
            label: "Assurance",
            amountCents: 20000,
          )
          .valueOrFail);

      final stamps = await readStamps();
      final row = await (database.select(
        database.ocptBudgetCommitmentsTable,
      )..where((table) => table.id.equals(commitmentId))).getSingle();
      final ownStamps = {
        for (final entry in stamps.entries)
          if (entry.key.startsWith("budget_commitments/$commitmentId/")) entry.key: entry.value,
      };

      expect(ownStamps.keys, hasLength(row.toJson().length));
      for (final column in row.toJson().keys) {
        final stamp = ownStamps["budget_commitments/$commitmentId/$column"];
        expect(stamp, isNotNull, reason: "$column should be stamped");
        // The device clock already ticked once creating `accountId` in setUp, so this commitment's
        // own transaction reserves the next tick, not the first one.
        expect(stamp!.version, 2);
      }
    });

    test("updateCommitment stamps only the columns that actually changed", () async {
      final commitmentId = (await service
          .createCommitment(database: database, accountId: accountId, label: "Assurance")
          .valueOrFail);
      await database.delete(database.ocptRowFieldVersionsTable).go();

      await service
          .updateCommitment(
            database: database,
            commitmentId: commitmentId,
            label: const Value("Assurance tournage"),
            amountCents: const Value(45000),
          )
          .okOrFail;

      final stamps = await readStamps();
      final ownKeys = stamps.keys
          .where((key) => key.startsWith("budget_commitments/$commitmentId/"))
          .toSet();
      expect(ownKeys, {
        "budget_commitments/$commitmentId/label",
        "budget_commitments/$commitmentId/amountCents",
      });
    });

    test("deleteCommitment stamps isDeleted on the commitment", () async {
      final commitmentId = (await service
          .createCommitment(database: database, accountId: accountId, label: "A")
          .valueOrFail);
      await database.delete(database.ocptRowFieldVersionsTable).go();

      await service.deleteCommitment(database: database, commitmentId: commitmentId).okOrFail;

      final stamps = await readStamps();
      expect(stamps["budget_commitments/$commitmentId/isDeleted"]!.version, 1);
    });

    test("setEntryReceipt stamps the receipt asset it mints — previously left unstamped", () async {
      final entryId = (await service
          .createEntry(
            database: database,
            date: DateTime.utc(2026, 3, 6),
            label: "Essence",
            debitCents: 6000,
          )
          .valueOrFail);
      await database.delete(database.ocptRowFieldVersionsTable).go();

      final assetId = (await service
          .setEntryReceipt(
            database: database,
            entryId: entryId,
            projectFilePath: projectFilePath,
            document: testOwnedDocument("receipt.pdf"),
          )
          .valueOrFail);

      final stamps = await readStamps();
      final row = await (database.select(
        database.ocptAssetsTable,
      )..where((table) => table.id.equals(assetId))).getSingle();
      final ownStamps = {
        for (final entry in stamps.entries)
          if (entry.key.startsWith("assets/$assetId/")) entry.key: entry.value,
      };

      expect(ownStamps.keys, hasLength(row.toJson().length));
      for (final column in row.toJson().keys) {
        final stamp = ownStamps["assets/$assetId/$column"];
        expect(stamp, isNotNull, reason: "$column should be stamped");
      }
    });

    test(
      "setEntryReceipt stamps isDeleted on the receipt it replaces — previously left unstamped",
      () async {
        final entryId = (await service
            .createEntry(
              database: database,
              date: DateTime.utc(2026, 3, 6),
              label: "Essence",
              debitCents: 6000,
            )
            .valueOrFail);
        final firstAssetId = (await service
            .setEntryReceipt(
              database: database,
              entryId: entryId,
              projectFilePath: projectFilePath,
              document: testOwnedDocument("first.pdf"),
            )
            .valueOrFail);
        await database.delete(database.ocptRowFieldVersionsTable).go();

        await service
            .setEntryReceipt(
              database: database,
              entryId: entryId,
              projectFilePath: projectFilePath,
              document: testOwnedDocument("second.pdf"),
            )
            .maybeValueOrFail;

        final stamps = await readStamps();
        expect(stamps["assets/$firstAssetId/isDeleted"]!.version, 1);
      },
    );

    test("clearEntryReceipt stamps isDeleted on the receipt — previously left unstamped", () async {
      final entryId = (await service
          .createEntry(
            database: database,
            date: DateTime.utc(2026, 3, 6),
            label: "Essence",
            debitCents: 6000,
          )
          .valueOrFail);
      final assetId = (await service
          .setEntryReceipt(
            database: database,
            entryId: entryId,
            projectFilePath: projectFilePath,
            document: testOwnedDocument("receipt.pdf"),
          )
          .valueOrFail);
      await database.delete(database.ocptRowFieldVersionsTable).go();

      await service.clearEntryReceipt(database: database, entryId: entryId).okOrFail;

      final stamps = await readStamps();
      expect(stamps["assets/$assetId/isDeleted"]!.version, 1);
    });

    test("deleteEntry stamps isDeleted on its own live receipt asset too", () async {
      final entryId = (await service
          .createEntry(
            database: database,
            date: DateTime.utc(2026, 3, 6),
            label: "Essence",
            debitCents: 6000,
          )
          .valueOrFail);
      final assetId = (await service
          .setEntryReceipt(
            database: database,
            entryId: entryId,
            projectFilePath: projectFilePath,
            document: testOwnedDocument("receipt.pdf"),
          )
          .valueOrFail);
      await database.delete(database.ocptRowFieldVersionsTable).go();

      await service.deleteEntry(database: database, entryId: entryId).okOrFail;

      final stamps = await readStamps();
      expect(stamps["assets/$assetId/isDeleted"]!.version, 1);
      expect(stamps["budget_entries/$entryId/isDeleted"]!.version, 1);
    });
  });
}
