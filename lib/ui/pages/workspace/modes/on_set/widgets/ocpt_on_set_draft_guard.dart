// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_notes_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

/// Tell whether the sheet open in [state] holds a draft that leaving it would throw away: a new
/// continuity note with something typed, or a photo just taken that is not saved.
bool ocptOnSetHasDraft(BuildContext context, OcptOnSetState state) => switch (state.panel) {
  OcptOnSetPanel.note => _hasNoteDraft(context),
  OcptOnSetPanel.photo => context.read<OcptOnSetPhotosBloc>().state.draft != null,
  _ => false,
};

/// Run [leave] at once when the sheet open in [state] holds no draft, and otherwise ask through
/// `OcptConfirmDialog` whether the draft may be abandoned, running [leave] only when it may. On a
/// refusal nothing happens and the sheet stays whole.
Future<void> ocptOnSetLeaveAfterAsking(
  BuildContext context,
  OcptOnSetState state,
  VoidCallback leave,
) async {
  if (!ocptOnSetHasDraft(context, state)) {
    leave();
    return;
  }

  final tr = Tr.of(context);
  final confirmed = await OcptConfirmDialog.show(
    context,
    title: tr.onSetDiscardDraftTitle,
    message: tr.onSetDiscardDraftMessage,
    cancelLabel: tr.onSetCancelAction,
    confirmLabel: tr.onSetDiscardDraftAction,
  );
  if (confirmed == true) {
    leave();
  }
}

/// Tell whether the notes bloc holds a new note with something typed.
bool _hasNoteDraft(BuildContext context) {
  final notes = context.read<OcptOnSetNotesBloc>().state;

  return notes.editedNoteId == null && notes.body.trim().isNotEmpty;
}
