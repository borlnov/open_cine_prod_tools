// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_show_notice.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

/// Ask whether [shot] really is to be deleted, and answer whether the user confirmed it.
///
/// A shot that has takes ([takeCount]) is never deleted: a notice says why instead, and nothing is
/// asked.
Future<bool> ocptConfirmShotDeletion(
  BuildContext context,
  OcptShot shot, {
  required int takeCount,
}) async {
  final tr = Tr.of(context);
  if (takeCount > 0) {
    ocptShowNotice(
      context,
      tr.shotListDeleteRefusedNotice(takeCount, ocptShotCodeLabelOf(tr, shot)),
      isError: true,
    );

    return false;
  }

  final confirmed = await OcptConfirmDialog.show(
    context,
    title: ocptShotDeleteConfirmTitleOf(tr, shot),
    message: ocptShotDeleteConfirmMessageOf(tr, shot),
    cancelLabel: tr.shotListDeleteConfirmCancelAction,
    confirmLabel: tr.shotListDeleteConfirmDeleteAction,
  );

  return confirmed ?? false;
}
