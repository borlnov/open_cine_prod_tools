// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// A request to bring the object a conflict is about into view: the card of the `Conflicts` tab
/// emits one, and the mode that edits the object (or the workspace, which switches to that mode
/// first) honours it by selecting the object, and the field when it names one.
class OcptConflictGoToRequest extends Equatable {
  /// The SQL name of the table of the object.
  final String tableName;

  /// The id of the object.
  final String rowId;

  /// The column the conflict is about, spelt as a stamp spells it, or the empty string for the
  /// object as a whole.
  final String columnName;

  /// The id of the conflict card the request comes from.
  final String conflictId;

  /// The mode the object is edited in, or null when it has none.
  final OcptWorkspaceMode? mode;

  /// Class constructor
  const OcptConflictGoToRequest({
    required this.tableName,
    required this.rowId,
    required this.conflictId,
    this.columnName = '',
    this.mode,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [tableName, rowId, columnName, conflictId, mode];
}
