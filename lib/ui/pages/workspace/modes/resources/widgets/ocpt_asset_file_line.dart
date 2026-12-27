// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';

/// One document of a record, read as a line rather than as a thumbnail: its name, the whole path of
/// a referenced file as a tooltip, whether the file is on this device, and the control dropping the
/// reference.
///
/// A document is a PDF as often as an image, and a production reads it by its name — so unlike a
/// scouting photo (`OcptLocationSheetPhotosCard`), which *is* its thumbnail, this one asks the
/// file system whether the file is still there rather than trying to draw it.
///
/// A [StatefulWidget] (the documented exception) because that answer belongs to nobody else
/// and is worth asking once: the bloc has no business holding a flag about a file it never reads,
/// and a missing file is a normal state (see
/// `docs/adr/0013-binary-assets-referenced-by-path.md`) rather than an error to report. The check
/// is a single `stat` of one file, run when the line is built or given another path — never from
/// `build`, which would run it on every frame the sheet is rebuilt for an unrelated reason.
class OcptAssetFileLine extends StatefulWidget {
  /// The referenced document.
  final OcptAssetRef asset;

  /// Called when the remove control is clicked, or null while the sheet may not be written to —
  /// no control is rendered at all then.
  final VoidCallback? onRemoved;

  /// Whether the document is held in memory, not written yet: no file is then looked for.
  final bool isHeldInMemory;

  /// Class constructor
  const OcptAssetFileLine({
    super.key,
    required this.asset,
    required this.onRemoved,
    this.isHeldInMemory = false,
  });

  /// Create the [_OcptAssetFileLineState] holding the state of the asset file line.
  @override
  State<OcptAssetFileLine> createState() => _OcptAssetFileLineState();
}

/// The state of [OcptAssetFileLine]: whether the referenced file was found, once asked.
class _OcptAssetFileLineState extends State<OcptAssetFileLine> {
  /// Whether the referenced file was there when it was last asked about.
  late bool _exists = File(widget.asset.localPath).existsSync();

  /// Check again that the file exists when its path changes.
  @override
  void didUpdateWidget(covariant OcptAssetFileLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.asset.localPath != oldWidget.asset.localPath) {
      _exists = File(widget.asset.localPath).existsSync();
    }
  }

  /// Build the asset file line as a [Row].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final isMissing = !widget.isHeldInMemory && !_exists;
    final asset = widget.asset;
    final name = asset.displayName.isEmpty ? tr.resourcesAssetUnnamedDocument : asset.displayName;

    return Row(
      children: [
        Icon(
          isMissing ? Icons.error_outline : Icons.description_outlined,
          size: 14,
          color: isMissing ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Tooltip(
            // A file of the project is told by its name alone: where it sits says nothing.
            message: ocptIsOwnedAssetPath(asset.path) ? name : asset.path,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
                if (isMissing)
                  Text(
                    tr.resourcesAssetFileMissing,
                    style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.error),
                  ),
              ],
            ),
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
