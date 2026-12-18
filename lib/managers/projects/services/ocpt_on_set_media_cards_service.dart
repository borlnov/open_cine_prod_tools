// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_take_media_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_link_id.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_fractional_key.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_media_card_rules.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';

/// Writes what the crew notes about its physical cards: whether it tracks their
/// offload, the cards it declares, the card a device holds, and the offload of a reel.
///
/// A card carries no state of its own: where it stands is read from its latest reel
/// (`ocptMediaCardStateOf`), so putting a card in a device writes a reel and offloading a card
/// writes the reel that sits on it. The reels themselves are read with
/// `OcptOnSetMediaService.loadMedia`. Nothing here is ever deleted: a card that is taken off is
/// buried.
class OcptOnSetMediaCardsService extends AbsOcptService {
  /// Resolves the device id every stamp a write makes carries — see [OcptDeviceIdGetter].
  final OcptDeviceIdGetter deviceId;

  /// Class constructor
  const OcptOnSetMediaCardsService({required super.logger, required this.deviceId});

  /// Write whether the crew tracks the offload of its cards, for the whole team. Turning it off
  /// when it never was on writes nothing, and nor does saying what it already is.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> setTracksMediaOffload({
    required OcptProjectDatabase database,
    required bool tracks,
  }) => guardOutcome("setTracksMediaOffload", () async {
    if (database.refusesUserWrite("setTracksMediaOffload")) {
      return;
    }

    await database.transaction(() async {
      final id = settingsId();
      final current = await (database.select(
        database.ocptOnSetSettingsTable,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      final isOn = current != null && !current.isDeleted && current.tracksMediaOffload;
      if (isOn == tracks) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptOnSetSettingsTable,
        rowId: id,
        current: current,
        next:
            current?.copyWith(tracksMediaOffload: tracks, isDeleted: false) ??
            OcptOnSetSettingsRow(id: id, tracksMediaOffload: tracks, isDeleted: false),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Declare a card of [kind] called [label], after the others. The label is trimmed, and an empty
  /// one writes nothing. A card of the same id that was deleted is not brought back: the new card
  /// takes the next free ordinal of its kind.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> createCard({
    required OcptProjectDatabase database,
    required OcptRecordingDeviceKind kind,
    required String label,
  }) => guardOutcome("createCard", () async {
    if (database.refusesUserWrite("createCard")) {
      return;
    }

    final name = label.trim();
    if (name.isEmpty) {
      return;
    }

    await database.transaction(() async {
      final taken = {
        for (final row in await database.select(database.ocptMediaCardsTable).get()) row.id,
      };
      var ordinal = 0;
      while (taken.contains(cardId(kind, ordinal))) {
        ordinal++;
      }

      final lastLive =
          await (database.select(database.ocptMediaCardsTable)
                ..where((table) => table.isDeleted.equals(false))
                ..orderBy([(table) => OrderingTerm.desc(table.sortKey)])
                ..limit(1))
              .getSingleOrNull();
      final id = cardId(kind, ordinal);
      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptMediaCardsTable,
        rowId: id,
        current: null,
        next: OcptMediaCardRow(
          id: id,
          kind: kind,
          label: name,
          sortKey: ocptFractionalKeyBetween(before: lastLive?.sortKey),
          isDeleted: false,
        ),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Rename the card [cardId] to [label], trimmed: an empty label writes nothing.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> renameCard({
    required OcptProjectDatabase database,
    required String cardId,
    required String label,
  }) => guardOutcome("renameCard", () async {
    if (database.refusesUserWrite("renameCard")) {
      return;
    }

    final name = label.trim();
    await database.transaction(() async {
      final current = await _liveCard(database, cardId);
      if (current == null || name.isEmpty || current.label == name) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptMediaCardsTable,
        rowId: cardId,
        current: current,
        next: current.copyWith(label: name),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Delete the card [cardId], and answer whether it was: a card that has ever held a reel, even a
  /// buried one, is kept, since its history would lose the card.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<bool>> deleteCard({
    required OcptProjectDatabase database,
    required String cardId,
  }) => guardResult("deleteCard", () async {
    if (database.refusesUserWrite("deleteCard")) {
      return null;
    }

    return database.transaction<bool?>(() async {
      final current = await _liveCard(database, cardId);
      if (current == null) {
        return false;
      }

      final reels = await (database.select(
        database.ocptMediaLoadsTable,
      )..where((table) => table.cardId.equals(cardId))).get();
      if (reels.isNotEmpty) {
        return false;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptMediaCardsTable,
        rowId: cardId,
        current: current,
        next: current.copyWith(isDeleted: true),
        stamps: stamps,
      );
      await stamps.flush(database);

      return true;
    });
  });

  /// Put the card [cardId] in the device [deviceId], or no card at all when [cardId] is null: the
  /// reel the device shoots is [reelLabel].
  ///
  /// With a take [takeId], the take's line goes on the reel:
  ///
  /// - When the device's current reel has no card and [reelLabel] is that very reel, the card is
  ///   attached to it and nothing else moves.
  /// - When the line of the take already sits on the reel [reelLabel], only its card is set.
  /// - Otherwise the reel [reelLabel] is opened with the card and the take's line moves to it,
  ///   unverified again, its counter restarting as `startNewReel` does.
  /// - With [isNotFormatted], [reelLabel] is not read: the card goes back to its latest reel, which
  ///   carries on instead of a new one opening and is the device's latest reel again. A reel that
  ///   was offloaded is no longer, since it receives files again.
  ///   A card with no reel writes nothing.
  ///
  /// Without a take ([takeId] null), a card is changed between two takes and no line moves:
  ///
  /// - When [reelLabel] is the device's current reel, its card is set, even when it already had
  ///   another (the reel mounted by mistake is corrected) or when [cardId] is null, which removes
  ///   it.
  /// - Otherwise the reel [reelLabel] is opened with the card and no shooting day: the first take
  ///   that puts a line on it gives it its day.
  /// - With [isNotFormatted], the card's latest reel is refreshed (mounted now, its offload
  ///   cleared) when it is the device's own, and its label is opened on this device otherwise.
  ///
  /// A card of another kind than the device, a card or device that is gone, and a take that is gone
  /// or has no line for the device write nothing.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> putCardInDevice({
    required OcptProjectDatabase database,
    required String? takeId,
    required String deviceId,
    required String? cardId,
    required String reelLabel,
    bool isNotFormatted = false,
  }) => guardOutcome("putCardInDevice", () async {
    if (database.refusesUserWrite("putCardInDevice")) {
      return;
    }

    await database.transaction(() async {
      final device =
          await (database.select(database.ocptRecordingDevicesTable)
                ..where((table) => table.id.equals(deviceId) & table.isDeleted.equals(false)))
              .getSingleOrNull();
      final take = takeId == null
          ? null
          : await (database.select(database.ocptTakesTable)
                  ..where((table) => table.id.equals(takeId) & table.isDeleted.equals(false)))
                .getSingleOrNull();
      final line = takeId == null ? null : await _liveLine(database, takeId, deviceId);
      final card = cardId == null ? null : await _liveCard(database, cardId);
      if (device == null ||
          (takeId != null && (take == null || line == null)) ||
          (cardId != null && (card == null || card.kind != device.kind))) {
        return;
      }

      final stamps = await OcptRowStampService.seed(
        database: database,
        deviceId: await this.deviceId(),
      );
      final label = reelLabel.trim();
      final bool wrote;
      if (take == null || line == null) {
        wrote = await _putBetweenTakes(database, stamps, device, card, label, isNotFormatted);
      } else if (isNotFormatted) {
        wrote = await _goBackToLatestReel(database, stamps, device, take, line, card);
      } else {
        wrote = await _putOnReel(database, stamps, device, take, line, card, label);
      }
      if (wrote) {
        await stamps.flush(database);
      }
    });
  });

  /// Note that the reel [reelId] was offloaded: now, by [offloadedBy], with one copy. A reel that
  /// is gone or was offloaded already writes nothing.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> markReelOffloaded({
    required OcptProjectDatabase database,
    required String reelId,
    required String offloadedBy,
  }) => guardOutcome(
    "markReelOffloaded",
    () => _updateReel(
      "markReelOffloaded",
      database,
      reelId,
      (row) => row.offloadedAt != null
          ? row
          : row.copyWith(
              offloadedAt: Value(DateTime.now().toUtc()),
              offloadedBy: offloadedBy.trim(),
              backupCount: 1,
            ),
    ),
  );

  /// Note one more copy of the reel [reelId]. A reel that was not offloaded has nothing to copy:
  /// the first copy is [markReelOffloaded]'s, so this writes nothing.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> addReelCopy({
    required OcptProjectDatabase database,
    required String reelId,
  }) => guardOutcome(
    "addReelCopy",
    () => _updateReel(
      "addReelCopy",
      database,
      reelId,
      (row) => row.offloadedAt == null ? row : row.copyWith(backupCount: row.backupCount + 1),
    ),
  );

  /// Correct who offloaded the reel [reelId]. A reel that was not offloaded has nobody to correct,
  /// so this writes nothing.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> setReelOffloadedBy({
    required OcptProjectDatabase database,
    required String reelId,
    required String offloadedBy,
  }) => guardOutcome(
    "setReelOffloadedBy",
    () => _updateReel(
      "setReelOffloadedBy",
      database,
      reelId,
      (row) => row.offloadedAt == null ? row : row.copyWith(offloadedBy: offloadedBy.trim()),
    ),
  );

  /// Undo the last thing noted about the offload of the reel [reelId]: a copy is taken back while
  /// there are two or more, then the offload itself, which leaves the reel as it was before. A reel
  /// that was not offloaded has nothing to undo.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> undoLastReelAction({
    required OcptProjectDatabase database,
    required String reelId,
  }) => guardOutcome(
    "undoLastReelAction",
    () => _updateReel("undoLastReelAction", database, reelId, (row) {
      if (row.offloadedAt == null) {
        return row;
      }

      return row.backupCount >= 2
          ? row.copyWith(backupCount: row.backupCount - 1)
          : row.copyWith(offloadedAt: const Value(null), offloadedBy: '', backupCount: 0);
    }),
  );

  /// Put the card in the device between two takes, inside the caller's transaction, and answer
  /// whether something was written: no line moves. See [putCardInDevice] for the ways it goes.
  Future<bool> _putBetweenTakes(
    OcptProjectDatabase database,
    OcptRowStampService stamps,
    OcptRecordingDeviceRow device,
    OcptMediaCardRow? card,
    String label,
    bool isNotFormatted,
  ) async {
    if (isNotFormatted) {
      return card != null && await _remountLatestReel(database, stamps, device, card);
    }

    if (label.isEmpty) {
      return false;
    }

    final loads = await OcptTakeMediaOps.liveLoadsOf(database, device.id);
    final current = ocptCurrentReelOf(device.id, loads);
    if (current != null && current.label == label) {
      return current.cardId != card?.id &&
          await _attachCard(database, stamps, current.id, card?.id);
    }

    await OcptTakeMediaOps.writeLoad(
      database: database,
      stamps: stamps,
      deviceId: device.id,
      label: label,
      shootingDayId: null,
      cardId: card?.id,
    );

    return true;
  }

  /// Mount the latest reel of [card] again, between two takes, inside the caller's transaction, and
  /// answer whether something was written: its own device takes it back as its latest reel,
  /// offload cleared, and another device opens a reel of the same label. A card with no reel writes
  /// nothing.
  Future<bool> _remountLatestReel(
    OcptProjectDatabase database,
    OcptRowStampService stamps,
    OcptRecordingDeviceRow device,
    OcptMediaCardRow card,
  ) async {
    final latest = await _latestReelOf(database, card.id);
    if (latest == null) {
      return false;
    }

    if (latest.deviceId != device.id) {
      await OcptTakeMediaOps.writeLoad(
        database: database,
        stamps: stamps,
        deviceId: device.id,
        label: latest.label,
        shootingDayId: null,
        cardId: card.id,
      );

      return true;
    }

    await _remount(database, stamps, (await _liveReel(database, latest.id))!);

    return true;
  }

  /// Get the latest live reel that sits on the card [cardId], or null when it has held none.
  Future<OcptMediaLoad?> _latestReelOf(OcptProjectDatabase database, String cardId) async {
    final rows = await (database.select(
      database.ocptMediaLoadsTable,
    )..where((table) => table.cardId.equals(cardId) & table.isDeleted.equals(false))).get();

    return ocptLatestReel(rows.map(OcptMediaLoad.fromRow));
  }

  /// Write the reel [reel] as the latest of its device again: mounted now, its offload cleared.
  Future<void> _remount(
    OcptProjectDatabase database,
    OcptRowStampService stamps,
    OcptMediaLoadRow reel,
  ) => OcptRowStampService.writeAndStamp(
    database: database,
    table: database.ocptMediaLoadsTable,
    rowId: reel.id,
    current: reel,
    next: reel.copyWith(
      mountedAt: DateTime.now().toUtc(),
      offloadedAt: const Value(null),
      offloadedBy: '',
      backupCount: 0,
    ),
    stamps: stamps,
  );

  /// Put the card on the reel [label] of the device, inside the caller's transaction, and answer
  /// whether something was written. See [putCardInDevice] for the three ways it goes.
  Future<bool> _putOnReel(
    OcptProjectDatabase database,
    OcptRowStampService stamps,
    OcptRecordingDeviceRow device,
    OcptTakeRow take,
    OcptTakeMediaRow line,
    OcptMediaCardRow? card,
    String label,
  ) async {
    if (label.isEmpty) {
      return false;
    }

    final targetId = OcptTakeMediaOps.loadId(device.id, label);
    final loads = await OcptTakeMediaOps.liveLoadsOf(database, device.id);
    final current = ocptCurrentReelOf(device.id, loads);
    if (current != null && current.cardId == null && current.label == label) {
      return card != null && await _attachCard(database, stamps, current.id, card.id);
    }

    if (line.loadId == targetId) {
      final onTarget = loads.where((load) => load.id == targetId).firstOrNull;

      return card != null &&
          onTarget != null &&
          onTarget.cardId != card.id &&
          await _attachCard(database, stamps, targetId, card.id);
    }

    await OcptTakeMediaOps.moveLineToReel(
      database: database,
      stamps: stamps,
      line: line,
      device: device,
      take: take,
      reelLabel: label,
      cardId: card?.id,
    );

    return true;
  }

  /// Put the card back on its latest reel, inside the caller's transaction, and answer whether
  /// something was written. See [putCardInDevice].
  Future<bool> _goBackToLatestReel(
    OcptProjectDatabase database,
    OcptRowStampService stamps,
    OcptRecordingDeviceRow device,
    OcptTakeRow take,
    OcptTakeMediaRow line,
    OcptMediaCardRow? card,
  ) async {
    if (card == null) {
      return false;
    }

    final latest = await _latestReelOf(database, card.id);
    if (latest == null) {
      return false;
    }

    // The counter carries on from the last file of that reel, which the take's own line may not
    // follow when the device was on another reel meanwhile.
    final fileNumber = device.kind == OcptRecordingDeviceKind.camera
        ? await OcptTakeMediaOps.numberAfterLastFileOf(
                database,
                latest.id,
                exceptTakeId: line.takeId,
              ) ??
              line.fileNumber
        : line.fileNumber;
    if (latest.deviceId != device.id) {
      await OcptTakeMediaOps.moveLineToReel(
        database: database,
        stamps: stamps,
        line: line,
        device: device,
        take: take,
        reelLabel: latest.label,
        cardId: card.id,
        fileNumber: fileNumber,
      );

      return true;
    }

    final reel = (await _liveReel(database, latest.id))!;
    // The card enters the device again, so its reel is the device's latest one from now on.
    await _remount(database, stamps, reel);
    await OcptTakeMediaOps.claimReelDay(
      database: database,
      stamps: stamps,
      reelId: reel.id,
      shootingDayId: take.shootingDayId,
    );
    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptTakeMediaTable,
      rowId: line.id,
      current: line,
      next: line.copyWith(loadId: Value(reel.id), fileNumber: fileNumber, isVerified: false),
      stamps: stamps,
    );

    return true;
  }

  /// Set the card of the reel [reelId] to [cardId], or to none when it is null, inside the caller's
  /// transaction, and answer whether the reel was found live.
  Future<bool> _attachCard(
    OcptProjectDatabase database,
    OcptRowStampService stamps,
    String reelId,
    String? cardId,
  ) async {
    final reel = await _liveReel(database, reelId);
    if (reel == null) {
      return false;
    }

    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptMediaLoadsTable,
      rowId: reelId,
      current: reel,
      next: reel.copyWith(cardId: Value(cardId)),
      stamps: stamps,
    );

    return true;
  }

  /// Write what [change] makes of the live reel [reelId], in one transaction, for the write called
  /// [operation]. A reel that is gone, or that [change] leaves as it is, writes nothing.
  Future<void> _updateReel(
    String operation,
    OcptProjectDatabase database,
    String reelId,
    OcptMediaLoadRow Function(OcptMediaLoadRow row) change,
  ) async {
    if (database.refusesUserWrite(operation)) {
      return;
    }

    await database.transaction(() async {
      final current = await _liveReel(database, reelId);
      if (current == null) {
        return;
      }

      final next = change(current);
      if (next == current) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptMediaLoadsTable,
        rowId: reelId,
        current: current,
        next: next,
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  }

  /// Read the live card [cardId], or null when it is gone.
  Future<OcptMediaCardRow?> _liveCard(OcptProjectDatabase database, String cardId) =>
      (database.select(database.ocptMediaCardsTable)
            ..where((table) => table.id.equals(cardId) & table.isDeleted.equals(false)))
          .getSingleOrNull();

  /// Read the live reel [reelId], or null when it is gone.
  Future<OcptMediaLoadRow?> _liveReel(OcptProjectDatabase database, String reelId) =>
      (database.select(database.ocptMediaLoadsTable)
            ..where((table) => table.id.equals(reelId) & table.isDeleted.equals(false)))
          .getSingleOrNull();

  /// Read the live line of the device [deviceId] on the take [takeId], or null when it has none.
  Future<OcptTakeMediaRow?> _liveLine(
    OcptProjectDatabase database,
    String takeId,
    String deviceId,
  ) =>
      (database.select(database.ocptTakeMediaTable)..where(
            (table) =>
                table.takeId.equals(takeId) &
                table.deviceId.equals(deviceId) &
                table.isDeleted.equals(false),
          ))
          .getSingleOrNull();

  /// Get the deterministic id of the one row of the crew's choices about the on-set mode.
  static String settingsId() =>
      ocptDeterministicLinkId(tableName: 'on_set_settings', parentIds: const []);

  /// Get the deterministic id of the card of [kind] at [ordinal] (0 for the first of its kind).
  static String cardId(OcptRecordingDeviceKind kind, int ordinal) =>
      ocptDeterministicLinkId(tableName: 'media_cards', parentIds: [kind.name, '$ordinal']);
}
