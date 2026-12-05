// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_decisions.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';

/// Get how the decision [record] reads in a resolved card's history line (`Julie kept…`), given
/// the label [who] of its author. [isField] tells a decision about a field or an object, whose kept
/// version is the one in place rather than the one in the text.
String ocptConflictDecisionLine(
  Tr tr,
  OcptConflictDecision record,
  String who, {
  bool isField = false,
}) => switch (record.choice) {
  OcptConflictChoice.keep =>
    isField ? tr.conflictResolvedKeepField(who) : tr.conflictResolvedKeep(who),
  OcptConflictChoice.takeOther => tr.conflictResolvedTakeOther(who),
  OcptConflictChoice.edit => tr.conflictResolvedEdit(who),
  OcptConflictChoice.restore => tr.conflictResolvedRestore(who),
  OcptConflictChoice.leaveDeleted => tr.conflictResolvedLeaveDeleted(who),
};
