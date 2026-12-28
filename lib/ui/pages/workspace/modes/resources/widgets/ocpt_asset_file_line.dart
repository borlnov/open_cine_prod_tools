// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_document_spec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_shown_document_file_state.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_file_state.dart';

/// One document of a record, read as a line rather than as a thumbnail: its name, the whole path of
/// a referenced file as a tooltip, where its file stands, and the controls downloading it, opening
/// it and dropping the reference.
///
/// A document is a PDF as often as an image, and a production reads it by its name — so unlike a
/// scouting photo (`OcptLocationSheetPhotosCard`), which *is* its thumbnail, this one says where
/// the file is rather than trying to draw it. Where it stands is [fileState], for a file the
/// project owns; without one, the line asks the file system whether the file is there.
///
/// A [StatefulWidget] (the documented exception) because that answer belongs to nobody else
/// and is worth asking once: a missing file is a normal state (see
/// `docs/adr/0013-binary-assets-referenced-by-path.md`) rather than an error to report. The check
/// is a single `stat` of one file, run when the line is built or given another path — never from
/// `build`, which would run it on every frame the sheet is rebuilt for an unrelated reason.
///
/// Neither downloading nor opening writes in the project, so both stay under a read-only preview.
class OcptAssetFileLine extends StatefulWidget {
  /// The referenced document.
  final OcptAssetRef asset;

  /// Called when the remove control is clicked, or null while the sheet may not be written to —
  /// no control is rendered at all then.
  final VoidCallback? onRemoved;

  /// Whether the document is held in memory, not written yet: no file is then looked for.
  final bool isHeldInMemory;

  /// Where the file of a document the project owns stands, or null when nothing is known of it.
  final OcptDocumentFileState? fileState;

  /// Whether the file could not be opened last time it was asked.
  final bool hasOpenFailed;

  /// Called when the download control is clicked, or null to offer none.
  final VoidCallback? onDownload;

  /// Called when the open control is clicked, with where the share sheet of a tablet is anchored,
  /// or null to offer none.
  final void Function(Rect? sharePositionOrigin)? onOpen;

  /// Class constructor
  const OcptAssetFileLine({
    super.key,
    required this.asset,
    required this.onRemoved,
    this.isHeldInMemory = false,
    this.fileState,
    this.hasOpenFailed = false,
    this.onDownload,
    this.onOpen,
  });

  /// Create the [_OcptAssetFileLineState] holding the state of the asset file line.
  @override
  State<OcptAssetFileLine> createState() => _OcptAssetFileLineState();
}

/// The state of [OcptAssetFileLine]: whether the referenced file was found, once asked.
class _OcptAssetFileLineState extends State<OcptAssetFileLine> {
  /// Whether the referenced file was there when it was last asked about.
  late bool _exists = File(widget.asset.localPath).existsSync();

  /// Check again that the file exists when its path, its state or its last opening changes: a
  /// file deleted by hand is announced by nothing else.
  @override
  void didUpdateWidget(covariant OcptAssetFileLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.asset.localPath != oldWidget.asset.localPath ||
        widget.fileState != oldWidget.fileState ||
        widget.hasOpenFailed != oldWidget.hasOpenFailed) {
      _exists = File(widget.asset.localPath).existsSync();
    }
  }

  /// Build the asset file line as a [Row].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final asset = widget.asset;
    final name = asset.displayName.isEmpty ? tr.resourcesAssetUnnamedDocument : asset.displayName;
    final state = widget.isHeldInMemory
        ? null
        : ocptShownDocumentFileState(asset: asset, fileState: widget.fileState, exists: _exists);
    final isMissing = state == OcptDocumentFileState.missing;
    final message = switch (state) {
      OcptDocumentFileState.missing => tr.resourcesAssetFileMissing,
      OcptDocumentFileState.downloading => tr.documentFileDownloading,
      OcptDocumentFileState.notOnRelay => tr.documentFileNotOnRelay,
      OcptDocumentFileState.unreachable => tr.documentFileUnreachable,
      OcptDocumentFileState.relayWithoutFiles => tr.documentFileRelayWithoutFiles,
      OcptDocumentFileState.tooLargeForRelay => tr.documentFileTooLargeForRelay,
      OcptDocumentFileState.notWritten => tr.fileNotWrittenOnDevice,
      OcptDocumentFileState.onDevice || OcptDocumentFileState.elsewhere || null => null,
    };
    final canDownload = switch (state) {
      OcptDocumentFileState.elsewhere ||
      OcptDocumentFileState.notOnRelay ||
      OcptDocumentFileState.unreachable ||
      OcptDocumentFileState.relayWithoutFiles ||
      OcptDocumentFileState.notWritten => true,
      _ => false,
    };
    // A file of another type is never handed to the system, whatever the row says.
    final canOpen =
        (state == OcptDocumentFileState.onDevice ||
            state == OcptDocumentFileState.tooLargeForRelay) &&
        ocptOwnedDocumentExtensionOf(asset.localPath) != null;
    final onDownload = widget.onDownload;
    final onOpen = widget.onOpen;
    final messageStyle = theme.textTheme.labelSmall?.copyWith(
      color: isMissing ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
    );

    return Row(
      children: [
        Icon(
          isMissing ? Icons.error_outline : Icons.description_outlined,
          size: 14,
          color: isMissing ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Tooltip(
                // A file of the project is told by its name alone: where it sits says nothing.
                message: ocptIsOwnedAssetPath(asset.path) ? name : asset.path,
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ),
              if (message != null) Text(message, style: messageStyle),
              if (widget.hasOpenFailed)
                Text(
                  tr.documentFileOpenFailed,
                  style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.error),
                ),
              if (state == OcptDocumentFileState.downloading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: LinearProgressIndicator(),
                ),
              if (canDownload && onDownload != null)
                TextButton.icon(
                  onPressed: onDownload,
                  icon: const Icon(Icons.file_download_outlined, size: 14),
                  label: Text(tr.documentFileDownloadAction),
                ),
              if (canOpen && onOpen != null)
                Builder(
                  builder: (context) => TextButton.icon(
                    onPressed: () {
                      final box = context.findRenderObject() as RenderBox?;
                      onOpen(box == null ? null : box.localToGlobal(Offset.zero) & box.size);
                    },
                    icon: const Icon(Icons.open_in_new, size: 14),
                    label: Text(tr.documentFileOpenAction),
                  ),
                ),
            ],
          ),
        ),
        if (widget.onRemoved != null)
          IconButton(
            icon: const Icon(Icons.close, size: 14),
            tooltip: tr.resourcesRemoveDocumentTooltip,
            onPressed: widget.onRemoved,
          ),
      ],
    );
  }
}
