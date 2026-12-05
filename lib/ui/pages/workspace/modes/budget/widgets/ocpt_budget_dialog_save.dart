// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_show_notice.dart';

/// Hand [draft], what a budget dialog collected, to [onSave] and tell whether the dialog may close.
///
/// A dialog that was given no [onSave] has nothing to wait for and closes at once. Otherwise it
/// closes only once the write answered ok: when it did not, the person is told through a notice
/// and the dialog stays open on what was typed, so that a failed save never loses it.
Future<bool> ocptBudgetDialogSave<T>({
  required BuildContext context,
  required T draft,
  required Future<bool> Function(T draft)? onSave,
}) async {
  if (onSave == null) {
    return true;
  }

  final isSaved = await onSave(draft);
  if (!isSaved && context.mounted) {
    ocptShowNotice(context, Tr.of(context).budgetDialogSaveFailed, isError: true);
  }

  return isSaved;
}
