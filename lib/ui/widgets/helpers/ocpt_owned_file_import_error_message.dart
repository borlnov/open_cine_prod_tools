// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_owned_file_import_error.dart';

/// Get the message telling the user why a file was not added, in the words of [tr].
String ocptOwnedFileImportErrorMessage(Tr tr, OcptOwnedFileImportError error) => switch (error) {
  OcptOwnedFileImportError.imageUnreadable => tr.ownedFileImageUnreadable,
  OcptOwnedFileImportError.documentUnreadable => tr.ownedFileDocumentUnreadable,
  OcptOwnedFileImportError.documentTooLarge => tr.ownedFileDocumentTooLarge,
  OcptOwnedFileImportError.documentRefused => tr.ownedFileDocumentRefused,
  OcptOwnedFileImportError.projectNotOpen => tr.ownedFileProjectNotOpen,
};
