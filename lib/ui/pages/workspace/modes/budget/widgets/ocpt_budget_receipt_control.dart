// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/models/ocpt_owned_document.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_owned_file_import_error.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_asset_file_line.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_document_file_line.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_owned_file_import_error_message.dart';

/// The voucher of a budget dialog: its file line or an empty hint, why the last file picked was
/// not taken, and the attach or replace button.
class OcptBudgetReceiptControl extends StatelessWidget {
  /// The voucher the entry already has and keeps, or null.
  final OcptAssetRef? existingReceipt;

  /// The voucher picked and not yet saved, or null. It is shown in place of [existingReceipt].
  final OcptOwnedDocument? pickedReceipt;

  /// Whether a picked file is being read.
  final bool isReading;

  /// Why the last picked file was not taken, or null.
  final OcptOwnedFileImportError? error;

  /// Called when the voucher's own remove action is used.
  final VoidCallback onRemoved;

  /// Called when the attach or replace button is pressed.
  final VoidCallback onPickRequested;

  /// Class constructor
  const OcptBudgetReceiptControl({
    super.key,
    required this.existingReceipt,
    required this.pickedReceipt,
    required this.isReading,
    required this.error,
    required this.onRemoved,
    required this.onPickRequested,
  });

  /// Build the budget receipt control as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final pickedReceipt = this.pickedReceipt;
    final existingReceipt = this.existingReceipt;
    final error = this.error;
    final hasReceipt = pickedReceipt != null || existingReceipt != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isReading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else if (pickedReceipt != null)
          OcptAssetFileLine(
            // A voucher just picked is not on disk yet: it is told by its name.
            asset: OcptAssetRef(
              id: "",
              kind: OcptAssetKind.receipt,
              path: pickedReceipt.originalName,
              localPath: "",
              label: pickedReceipt.originalName,
              addedAt: DateTime.now(),
              personId: null,
              locationId: null,
              elementId: null,
              validFrom: null,
              validUntil: null,
            ),
            isHeldInMemory: true,
            onRemoved: onRemoved,
          )
        else if (existingReceipt != null)
          OcptDocumentFileLine(asset: existingReceipt, onRemoved: onRemoved)
        else
          Text(
            tr.budgetEntryDialogReceiptEmptyHint,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        if (error != null)
          Text(
            ocptOwnedFileImportErrorMessage(tr, error),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
          ),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: isReading ? null : onPickRequested,
            child: Text(
              hasReceipt
                  ? tr.budgetEntryDialogReceiptReplaceAction
                  : tr.budgetEntryDialogReceiptAttachAction,
            ),
          ),
        ),
      ],
    );
  }
}
