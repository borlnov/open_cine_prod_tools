// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

/// Ask the person to confirm the decision [state] holds, and send it again, confirmed, when they
/// agree: the workspace page's answer to a card asking for something that cannot be undone
/// (putting the other whole text in place of the screenplay replaces what was written since). The
/// card only asks; the page owns the question.
Future<void> ocptConfirmConflictDecision(BuildContext context, OcptConflictsState state) async {
  final confirmation = state.confirmation;
  if (confirmation == null) {
    return;
  }

  final tr = Tr.of(context);
  final bloc = context.read<OcptConflictsBloc>()
    ..add(const OcptConflictsConfirmationConsumedEvent());
  final confirmed = await OcptConfirmDialog.show(
    context,
    title: tr.conflictTakeOtherWholeTitle,
    message: tr.conflictTakeOtherWholeMessage,
    cancelLabel: tr.conflictEditCancel,
    confirmLabel: tr.conflictTakeOtherWholeConfirm,
    isDestructive: false,
  );
  if (confirmed == true) {
    bloc.add(
      OcptConflictsResolveRequestedEvent(
        group: confirmation.group,
        choice: OcptConflictChoice.takeOther,
        takenDecisionId: confirmation.takenDecisionId,
        isConfirmed: true,
      ),
    );
  }
}
