// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_resolution_record.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// What the people concerned see of a conflict: one card, built from every `sync_conflicts` row
/// about the same lost passage (a step of the merge that a later leaf superseded can leave a
/// second row for the passage a later step repeats), resolved together.
class OcptConflictGroup extends Equatable {
  /// The ids of every row of the card, in id order: what one resolution is written to.
  final List<String> rowIds;

  /// What kind of disagreement the card is about.
  final OcptSyncConflictKind kind;

  /// The SQL name of the table of the row the conflict is about.
  final String targetTableName;

  /// The id of the row the conflict is about.
  final String rowId;

  /// The column the conflict is about, or the empty string for a passage of a text.
  final String columnName;

  /// The screenplay the conflict is about, or the empty string.
  final String screenplayId;

  /// The index of the first line of the kept passage when the conflict was detected: a hint.
  final int startLine;

  /// The passage as the common ancestor held it.
  final String baseText;

  /// The passage that stays in the text.
  final String winnerText;

  /// The passage that was set aside.
  final String loserText;

  /// The lines before the kept passage.
  final String contextBefore;

  /// The lines after the kept passage.
  final String contextAfter;

  /// The device whose version stayed.
  final String winnerDeviceId;

  /// The device whose version was set aside.
  final String loserDeviceId;

  /// When the conflict was detected.
  final DateTime detectedAt;

  /// The latest decision about the card, or null while nobody decided.
  final OcptConflictResolutionRecord? record;

  /// Tell whether the card still waits for a decision: one of its rows does.
  final bool isOpen;

  /// Tell whether the passage that stayed can be found in the text now, which "take the other"
  /// needs to know where to put the version set aside.
  final bool canTakeOther;

  /// Get the production mode the conflict is shown in, or null when it has none.
  final OcptWorkspaceMode? mode;

  /// The id of the scene the passage is in, or the empty string when it is before the first scene
  /// heading or the card is not about a passage.
  final String sceneId;

  /// The number of that scene, counted from one, or 0 for none.
  final int sceneNumber;

  /// The heading of that scene, or the empty string.
  final String sceneHeading;

  /// Tell whether the card is about a whole text rather than a passage.
  bool get isFullText => kind == OcptSyncConflictKind.screenplayFullText;

  /// Get the card identified by its first row.
  String get id => rowIds.first;

  /// Class constructor
  const OcptConflictGroup({
    required this.rowIds,
    required this.kind,
    required this.targetTableName,
    required this.rowId,
    required this.columnName,
    required this.screenplayId,
    required this.startLine,
    required this.baseText,
    required this.winnerText,
    required this.loserText,
    required this.contextBefore,
    required this.contextAfter,
    required this.winnerDeviceId,
    required this.loserDeviceId,
    required this.detectedAt,
    required this.record,
    required this.isOpen,
    required this.canTakeOther,
    required this.mode,
    this.sceneId = '',
    this.sceneNumber = 0,
    this.sceneHeading = '',
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    rowIds,
    kind,
    targetTableName,
    rowId,
    columnName,
    screenplayId,
    startLine,
    baseText,
    winnerText,
    loserText,
    contextBefore,
    contextAfter,
    winnerDeviceId,
    loserDeviceId,
    detectedAt,
    record,
    isOpen,
    canTakeOther,
    mode,
    sceneId,
    sceneNumber,
    sceneHeading,
  ];
}
