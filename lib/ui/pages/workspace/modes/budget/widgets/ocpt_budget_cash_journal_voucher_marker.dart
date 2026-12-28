// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_shown_document_file_state.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_file_state.dart';

/// The small marker a row carries next to its own label when its entry carries a voucher — never a
/// second column of text, just an icon whose tooltip says whether the referenced file still
/// resolves, mirroring `OcptAssetFileLine`'s own "file not found" reading (ADR 0013).
///
/// A [StatefulWidget] (the documented exception) for the very reason `OcptAssetFileLine` is
/// one: the answer belongs to nobody else and is worth asking once, not from `build`, which would
/// run it on every frame the journal is rebuilt for an unrelated reason.
class OcptBudgetCashJournalVoucherMarker extends StatefulWidget {
  /// The voucher.
  final OcptAssetRef asset;

  /// Where its file stands, when the project owns it, or null when nothing is known of it.
  final OcptDocumentFileState? fileState;

  /// Class constructor
  const OcptBudgetCashJournalVoucherMarker({super.key, required this.asset, this.fileState});

  /// Create the [_OcptBudgetCashJournalVoucherMarkerState] holding the state of the budget cash
  /// journal voucher marker.
  @override
  State<OcptBudgetCashJournalVoucherMarker> createState() =>
      _OcptBudgetCashJournalVoucherMarkerState();
}

/// The state of [OcptBudgetCashJournalVoucherMarker]: whether the referenced file was found, once
/// asked.
class _OcptBudgetCashJournalVoucherMarkerState extends State<OcptBudgetCashJournalVoucherMarker> {
  /// Whether the referenced file was there when it was last asked about.
  late bool _exists = File(widget.asset.localPath).existsSync();

  /// Check again that the file exists when its path or its state changes.
  @override
  void didUpdateWidget(covariant OcptBudgetCashJournalVoucherMarker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.asset.localPath != oldWidget.asset.localPath ||
        widget.fileState != oldWidget.fileState) {
      _exists = File(widget.asset.localPath).existsSync();
    }
  }

  /// Build the budget cash journal voucher marker as a [Tooltip].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final state = ocptShownDocumentFileState(
      asset: widget.asset,
      fileState: widget.fileState,
      exists: _exists,
    );
    final (icon, message, color) = switch (state) {
      OcptDocumentFileState.onDevice || OcptDocumentFileState.tooLargeForRelay => (
        Icons.attach_file,
        tr.budgetCashJournalVoucherAttachedTooltip,
        theme.colorScheme.onSurfaceVariant,
      ),
      OcptDocumentFileState.missing => (
        Icons.error_outline,
        tr.budgetCashJournalVoucherFileMissingTooltip,
        theme.colorScheme.error,
      ),
      _ => (
        Icons.cloud_download_outlined,
        tr.budgetCashJournalVoucherElsewhereTooltip,
        theme.colorScheme.onSurfaceVariant,
      ),
    };

    return Tooltip(
      message: message,
      child: Icon(icon, size: 14, color: color),
    );
  }
}
