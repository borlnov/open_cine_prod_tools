// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_asset_file_types.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_document_reader.dart';
import 'package:open_cine_prod_tools/models/ocpt_owned_document.dart';
import 'package:open_cine_prod_tools/types/ocpt_owned_file_import_error.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_picked_owned_file.dart';

/// The voucher a budget dialog holds until it is saved: picked and read here, so that a file that
/// cannot be taken is told at once, and copied into the project by the bloc with the entry.
/// Closing the dialog leaves nothing on disk.
mixin MixinOcptBudgetReceiptPick<T extends StatefulWidget> on State<T> {
  /// The voucher picked during this dialog session, or null.
  OcptOwnedDocument? pickedReceipt;

  /// Whether the voucher the entry had was detached.
  bool isReceiptDetached = false;

  /// Whether a picked file is being read.
  bool isReadingReceipt = false;

  /// Why the last picked file was not taken, or null.
  OcptOwnedFileImportError? receiptError;

  /// Ask for a voucher through the native picker and read the file picked. A cancelled dialog, or
  /// a file that cannot be taken, leaves the voucher as it was.
  Future<void> pickReceipt() async {
    final file = await ocptPickFile(
      fileSelectorManager: null,
      allowedExtensions: ocptDocumentFileExtensions,
      label: Tr.of(context).budgetEntryDialogReceiptFieldLabel,
      isExtensionChecked: false,
    );
    if (file == null || !mounted || isReadingReceipt) {
      return;
    }

    setState(() {
      isReadingReceipt = true;
      receiptError = null;
    });
    final read = await ocptReadPickedDocument(file, reader: const OcptOwnedDocumentReader());
    if (!mounted) {
      return;
    }

    setState(() {
      isReadingReceipt = false;
      receiptError = read.error;
      final document = read.document;
      if (document != null) {
        pickedReceipt = document;
        isReceiptDetached = false;
      }
    });
  }

  /// Drop the voucher shown: the one just picked, which brings back the one the entry had, or the
  /// one the entry had.
  void removeReceipt() => setState(() {
    if (pickedReceipt == null) {
      isReceiptDetached = true;
    } else {
      pickedReceipt = null;
    }
    receiptError = null;
  });
}
