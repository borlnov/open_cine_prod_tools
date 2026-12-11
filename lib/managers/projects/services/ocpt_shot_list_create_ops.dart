// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_list_rows.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_fractional_key.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_check_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:uuid/uuid.dart';

/// The one place a new shot row is built and written: what `OcptShotListService.createShot` and
/// the on-set mode's own creation both append through.
abstract final class OcptShotListCreateOps {
  /// Append a new shot at the end of the group [sceneId] names (a scene, or the orphan group when
  /// null) of screenplay [screenplayId], inside the caller's transaction and stamped through
  /// [stamps], and return its freshly generated id. The shots already in the group keep their key,
  /// so nobody is renumbered.
  ///
  /// A [soundOnlyKind] makes it a planned sound-only take of that nature. A [template] hands it the
  /// shot size, the abbreviation, the lens, the recording format, the sound note and the
  /// `isMos` flag of that shot, and nothing else: no coverage, no storyboard, no estimated
  /// duration and no status. A [checkReason] sets `needsCheck` along with it.
  ///
  /// Every column the shots table declares a default for is spelled out here to match it exactly:
  /// [OcptRowStampService.writeAndStamp] stamps a fresh insert from the full row it is handed,
  /// never from what SQLite would fill in on its own.
  static Future<String> appendShot({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required String screenplayId,
    required String? sceneId,
    OcptSoundOnlyKind? soundOnlyKind,
    OcptShotRow? template,
    OcptShotCheckReason? checkReason,
  }) async {
    final existing = await OcptShotListRows.shotRowsOfGroup(
      database: database,
      screenplayId: screenplayId,
      sceneId: sceneId,
    );

    final id = const Uuid().v4();
    final row = OcptShotRow(
      id: id,
      screenplayId: screenplayId,
      sceneId: sceneId,
      position: existing.length,
      sortKey: ocptFractionalKeyBetween(before: existing.isEmpty ? null : existing.last.sortKey),
      shotSize: template?.shotSize ?? "",
      abbreviation: template?.abbreviation ?? "",
      framing: "",
      cameraMove: "",
      lens: template?.lens ?? "",
      recordingFormat: template?.recordingFormat ?? "",
      sound: template?.sound ?? "",
      status: OcptShotStatus.toShoot,
      difficultySet: 1,
      difficultyCamera: 1,
      difficultyActing: 1,
      difficultySound: 1,
      isMos: template?.isMos ?? false,
      soundOnlyKind: soundOnlyKind,
      notes: "",
      locationNotes: "",
      needsCheck: checkReason != null,
      checkReason: checkReason,
      isDeleted: false,
    );

    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptShotsTable,
      rowId: id,
      current: null,
      next: row,
      stamps: stamps,
    );

    return id;
  }
}
