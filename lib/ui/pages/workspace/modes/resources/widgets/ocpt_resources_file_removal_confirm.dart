// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

/// Ask [OcptConfirmDialog] whether a photo, or with [isDocument] a document, is really to leave its
/// sheet, and run [onConfirmed] if it is. [isProjectShared] says whether to warn that it leaves for
/// every member.
///
/// A sheet's view asks this, since removing a file cannot be undone: in a shared project it takes
/// the copy away from everyone.
Future<void> ocptConfirmFileRemoval(
  BuildContext context, {
  required bool isDocument,
  required Future<bool> Function() isProjectShared,
  required VoidCallback onConfirmed,
}) async {
  final tr = Tr.of(context);
  final isShared = await isProjectShared();
  if (!context.mounted) {
    return;
  }

  final confirmed = await OcptConfirmDialog.show(
    context,
    title: isDocument
        ? tr.resourcesRemoveDocumentConfirmTitle
        : tr.resourcesRemovePhotoConfirmTitle,
    message: switch ((isDocument, isShared)) {
      (true, true) => tr.resourcesRemoveDocumentSharedConfirmMessage,
      (true, false) => tr.resourcesRemoveDocumentConfirmMessage,
      (false, true) => tr.resourcesRemovePhotoSharedConfirmMessage,
      (false, false) => tr.resourcesRemovePhotoConfirmMessage,
    },
    cancelLabel: tr.resourcesDeleteConfirmCancelAction,
    confirmLabel: tr.resourcesRemoveConfirmAction,
  );
  if (confirmed == true && context.mounted) {
    onConfirmed();
  }
}
