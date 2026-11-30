// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_texts.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_wired_card.dart';

/// Get what the person is told of [notice], read from [state], in the language [tr] speaks
/// ([localeName] is its code, such as `fr`): how a decision ended when it did not simply succeed,
/// or what arrived, naming the field and the object when the batch is a single conflict about one.
String ocptConflictsNoticeMessage(
  Tr tr,
  OcptConflictsState state,
  OcptConflictsNotice notice,
  String localeName,
) {
  final otherDeviceId = notice.otherDeviceId;
  final tableName = notice.tableName;
  final rowId = notice.rowId;

  return switch (notice) {
    OcptConflictsNotice(outcome: OcptConflictResolveOutcome.changed) => tr.conflictChangedNotice,
    OcptConflictsNotice(outcome: OcptConflictResolveOutcome.passageNotFound) =>
      tr.conflictResolvePassageGone,
    OcptConflictsNotice(outcome: OcptConflictResolveOutcome.resolvedWithoutPlacing) =>
      tr.conflictResolvedWithoutPlacing,
    OcptConflictsNotice(outcome: OcptConflictResolveOutcome.parentStillDeleted) =>
      tr.conflictRestoreParentDeleted,
    OcptConflictsNotice(outcome: OcptConflictResolveOutcome.referenceDeleted) =>
      tr.conflictReferenceDeleted,
    OcptConflictsNotice(outcome: OcptConflictResolveOutcome.readOnly) => tr.conflictResolveReadOnly,
    OcptConflictsNotice(outcome: OcptConflictResolveOutcome.nothingToResolve) =>
      tr.conflictResolveNothing,
    OcptConflictsNotice(outcome: OcptConflictResolveOutcome.rowDeleted) =>
      tr.conflictResolveRowDeleted,
    OcptConflictsNotice(isFailure: true) => tr.conflictResolveFailed,
    OcptConflictsNotice(count: 1)
        when otherDeviceId != null && tableName != null && rowId != null =>
      _fieldMessage(tr, state, notice, localeName, otherDeviceId, tableName, rowId),
    OcptConflictsNotice(count: 1) when otherDeviceId != null => tr.conflictsNewNoticeOne(
      ocptConflictDeviceLabel(tr, state, otherDeviceId),
    ),
    OcptConflictsNotice(:final count) => tr.conflictsNewNoticeMany(count),
  };
}

/// Get the message telling that [otherDeviceId] changed, or deleted, the object [rowId] of the
/// table [tableName] at the same time as this device edited it.
String _fieldMessage(
  Tr tr,
  OcptConflictsState state,
  OcptConflictsNotice notice,
  String localeName,
  String otherDeviceId,
  String tableName,
  String rowId,
) {
  final texts = OcptConflictFieldTexts(tr: tr, state: state, localeName: localeName);
  final who = ocptConflictDeviceLabel(tr, state, otherDeviceId);
  final object = texts.objectLabel(tableName, rowId);

  if (notice.isReopening) {
    return tr.conflictsNewNoticeReopened(who, object);
  }
  if (notice.columnName.isEmpty) {
    return notice.isOwnDeletion
        ? tr.conflictsNewNoticeDeletedByYou(who, object)
        : tr.conflictsNewNoticeDeleted(who, object);
  }

  return tr.conflictsNewNoticeField(who, texts.fieldLabel(tableName, notice.columnName), object);
}
