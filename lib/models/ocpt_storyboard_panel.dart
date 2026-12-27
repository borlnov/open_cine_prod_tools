// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_image_files.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_annotation.dart';

/// One imported frame of a shot's storyboard, as `OcptStoryboardService.loadStoryboard` builds it:
/// its stored fields, the files of its image (through the `assets` table) and its live
/// annotations.
///
/// A shot holds **0..N** of these, ordered by [sortKey] — see `OcptStoryboardPanelsTable`'s own
/// doc comment. [imageFiles] is null exactly when [imageAssetId] is null (no image imported yet, or
/// one removed without a replacement), and when a non-null [imageAssetId] has no live `assets` row.
/// An image whose files are not on this device still has its [imageFiles]: a normal state, not an
/// error.
class OcptStoryboardPanel extends Equatable {
  /// The stable, unique id of this panel (a UUID).
  final String id;

  /// The shot this panel belongs to.
  final String shotId;

  /// The order within the shot's other panels.
  final String sortKey;

  /// The panel's frame `assets` row id, or null while no image has been imported yet.
  final String? imageAssetId;

  /// The files of the frame's image on this device, or null while there is none. See the class doc
  /// comment.
  final OcptAssetImageFiles? imageFiles;

  /// The free comment shown under the frame.
  final String comment;

  /// This panel's marks, in draw order.
  final List<OcptStoryboardAnnotation> annotations;

  /// Get the path of the frame's image on this device, whether or not its file is there, or null
  /// while the panel holds no image.
  String? get imagePath => imageFiles?.imagePath;

  /// Class constructor
  const OcptStoryboardPanel({
    required this.id,
    required this.shotId,
    required this.sortKey,
    required this.imageAssetId,
    required this.imageFiles,
    required this.comment,
    required this.annotations,
  });

  /// Build an [OcptStoryboardPanel] from its stored [row], the [imageFiles] of its image asset
  /// (or null), and its live [annotations] (already in draw order).
  factory OcptStoryboardPanel.fromRow({
    required OcptStoryboardPanelRow row,
    required OcptAssetImageFiles? imageFiles,
    required List<OcptStoryboardAnnotation> annotations,
  }) => OcptStoryboardPanel(
    id: row.id,
    shotId: row.shotId,
    sortKey: row.sortKey,
    imageAssetId: row.imageAssetId,
    imageFiles: imageFiles,
    comment: row.comment,
    annotations: annotations,
  );

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() =>
      "OcptStoryboardPanel(id: $id, shotId: $shotId, hasImage: ${imagePath != null}, "
      "annotations: ${annotations.length})";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [id, shotId, sortKey, imageAssetId, imageFiles, comment, annotations];
}
