// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_index_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_consistency_snapshot_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_object_place_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_project_info_table.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alert.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alerts.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_consistency_report.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';

/// Reads the consistency alerts of a project and answers them (`ocptComputeConsistencyAlerts`).
///
/// An alert is computed from the rows and **never stored**; nothing here ever changes a row on
/// its own. The two things a person can do with one are the whole of the actions: say it is no
/// problem ([dismiss]), and fold two roles added by hand into one ([mergeRoles], through the merge
/// the roles already have).
///
/// A caller that keeps the fingerprint of what it shows is answered only when something the rules
/// read changed. A project that is not paired with a relay has no alert.
class OcptConsistencyService extends AbsOcptService {
  /// The role service whose merge two duplicate roles are folded through.
  ///
  /// Borrowed from the projects manager, which owns and disposes it.
  final OcptRoleIndexService roleIndexService;

  /// Resolves the device id this replica's own writes are stamped with.
  final OcptDeviceIdGetter deviceId;

  /// Class constructor
  const OcptConsistencyService({
    required super.logger,
    required this.roleIndexService,
    required this.deviceId,
  });

  /// Get the fingerprint of the rows [database]'s alerts are read from: cheap, and the same for
  /// the same rows.
  @useResult
  Future<OcptDatabaseResult<String>> readFingerprint({required OcptProjectDatabase database}) =>
      guardResult("readConsistencyFingerprint", () => _fingerprint(database));

  /// Load the consistency alerts of [database], or answer `null` when its fingerprint is
  /// [knownFingerprint]: what the caller shows is up to date.
  @useResult
  Future<OcptDatabaseResult<OcptConsistencyReport?>> load({
    required OcptProjectDatabase database,
    String? knownFingerprint,
  }) => guardResult("loadConsistency", () async {
    final fingerprint = await _fingerprint(database);
    if (fingerprint == knownFingerprint) {
      return null;
    }
    if (!await OcptConsistencySnapshotOps.isPaired(database)) {
      return OcptConsistencyReport(
        fingerprint: fingerprint,
        alerts: const [],
        places: const {},
        isPaired: false,
      );
    }

    final dismissed = {
      for (final row
          in await database
              .customSelect('SELECT alert_key FROM dismissed_alerts WHERE is_deleted = 0')
              .get())
        row.read<String>('alert_key'),
    };
    final snapshot = await OcptConsistencySnapshotOps.load(database);
    final alerts = [
      for (final alert in ocptComputeConsistencyAlerts(snapshot))
        if (!dismissed.contains(alert.key)) alert,
    ];
    final keys = <OcptRowKey>{for (final alert in alerts) ...alert.rows};

    final info = await database.select(database.ocptProjectInfoTable).getSingleOrNull();

    return OcptConsistencyReport(
      fingerprint: fingerprint,
      currencyCode: info?.currencyCode ?? ocptDefaultCurrencyCode,
      alerts: alerts,
      places: await OcptObjectPlaceOps.load(database: database, keys: keys),
      details: {
        for (final row in snapshot.allRows)
          if (keys.contains(row.row))
            ocptPlaceKey(row.row.$1, row.row.$2): OcptConsistencyRowDetail(
              creatorDeviceId: row.creatorDeviceId,
              fields: row.fields,
            ),
      },
    );
  });

  /// Say that the alert [alertKey] is no problem: it is not shown again, on any replica, until one
  /// of its rows changes (its key is made of the values it compared).
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> dismiss({
    required OcptProjectDatabase database,
    required String alertKey,
  }) => guardOutcome("dismissAlert", () async {
    if (database.refusesUserWrite("dismissAlert")) {
      return;
    }

    await database.transaction(() async {
      final existing = await (database.select(
        database.ocptDismissedAlertsTable,
      )..where((table) => table.alertKey.equals(alertKey))).getSingleOrNull();
      if (existing != null) {
        return;
      }

      // The people the alert compared, so that erasing one of them takes the dismissal away.
      final alert = ocptComputeConsistencyAlerts(await OcptConsistencySnapshotOps.load(database))
          .where((alert) => alert.key == alertKey)
          .firstOrNull;
      final personTags = [
        for (final row in alert?.rows ?? const <OcptRowKey>[])
          if (row.$1 == 'people') ocptPersonTag(row.$2),
      ];

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptDismissedAlertsTable,
        rowId: alertKey,
        current: null,
        next: OcptDismissedAlertRow(
          alertKey: alertKey,
          personTags: personTags.join(' '),
          dismissedAt: DateTime.now().toUtc(),
          isDeleted: false,
        ),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Fold the role [mergedRoleId] into the role [keptRoleId], both live and of one origin (added by
  /// hand, or both introduced by the text), through
  /// `OcptRoleIndexService.mergeRole`. Answers [OcptConflictResolveOutcome.nothingToResolve], and
  /// writes nothing, for two roles that are not both live ones of one origin.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<OcptConflictResolveOutcome>> mergeRoles({
    required OcptProjectDatabase database,
    required String keptRoleId,
    required String mergedRoleId,
  }) => guardResult("mergeDuplicateRoles", () async {
    if (database.refusesUserWrite("mergeDuplicateRoles")) {
      return OcptConflictResolveOutcome.readOnly;
    }

    final roles = await (database.select(
      database.ocptRolesTable,
    )..where((table) => table.id.isIn([keptRoleId, mergedRoleId]))).get();
    if (keptRoleId == mergedRoleId ||
        roles.length != 2 ||
        roles.any((role) => role.isDeleted) ||
        roles.first.isFromScreenplay != roles.last.isFromScreenplay) {
      return OcptConflictResolveOutcome.nothingToResolve;
    }

    final merged = await roleIndexService.mergeRole(
      database: database,
      sourceRoleId: mergedRoleId,
      targetRoleId: keptRoleId,
    );

    return merged.status.isSuccess
        ? OcptConflictResolveOutcome.resolved
        : OcptConflictResolveOutcome.nothingToResolve;
  });

  /// Get the fingerprint of the rows the rules read, and whether the project is paired.
  Future<String> _fingerprint(OcptProjectDatabase database) async {
    final isPaired = await OcptConsistencySnapshotOps.isPaired(database);
    final stamped = await OcptConsistencySnapshotOps.fingerprint(database);

    return '${isPaired ? 'paired' : 'alone'}:$stamped';
  }
}
