// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_global_manager/act_global_manager.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_dialog_save.dart';

/// The state of a budget dialog that closes only once what it collected was written: it hands it to
/// the dialog's save (see [ocptBudgetDialogSave]) and pops it when the write answered ok.
mixin OcptBudgetDialogSaving<W extends StatefulWidget> on State<W> {
  /// Whether the dialog is being written: a second confirmation meanwhile is ignored.
  bool _isSaving = false;

  /// Hand [draft] to [onSave] and close the dialog with it once it answered true, or leave the
  /// dialog open on what was typed.
  Future<void> saveAndClose<T>({
    required T draft,
    required Future<bool> Function(T draft)? onSave,
  }) async {
    if (_isSaving) {
      return;
    }

    _isSaving = true;
    final isSaved = await ocptBudgetDialogSave(context: context, draft: draft, onSave: onSave);
    _isSaving = false;
    if (mounted && isSaved) {
      globalGetIt().get<OcptRouterManager>().pop<T>(draft);
    }
  }
}
