// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_state.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_show_notice.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

/// Ask the person to confirm the merge of roles [state] holds, and send it, confirmed, when they
/// agree: the workspace page's answer to a card asking for something that deletes roles. The card
/// only asks; the page owns the question.
Future<void> ocptConfirmConsistencyMerge(BuildContext context, OcptConsistencyState state) async {
  final confirmation = state.confirmation;
  if (confirmation == null) {
    return;
  }

  final tr = Tr.of(context);
  final bloc = context.read<OcptConsistencyBloc>()
    ..add(const OcptConsistencyConfirmationConsumedEvent());
  final confirmed = await OcptConfirmDialog.show(
    context,
    title: tr.consistencyMergeTitle,
    message: tr.consistencyMergeMessage(
      confirmation.mergedRoleIds.length + 1,
      confirmation.roleName,
    ),
    cancelLabel: tr.conflictEditCancel,
    confirmLabel: tr.consistencyMergeConfirm,
  );
  if (confirmed == true) {
    bloc.add(
      OcptConsistencyMergeConfirmedEvent(
        keptRoleId: confirmation.keptRoleId,
        mergedRoleIds: confirmation.mergedRoleIds,
      ),
    );
  }
}

/// Tell the person of the notice [state] holds, and mark it told.
void ocptShowConsistencyNotice(BuildContext context, OcptConsistencyState state) {
  final notice = state.notice;
  if (notice == null) {
    return;
  }

  final tr = Tr.of(context);
  ocptShowNotice(
    context,
    notice.isFailure ? tr.consistencyNoticeFailed : tr.consistencyNoticeNothingToMerge,
    isError: notice.isFailure,
  );
  context.read<OcptConsistencyBloc>().add(const OcptConsistencyNoticeConsumedEvent());
}
