// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';

/// A continuity photo taken or imported on set: a live `assets` row of kind
/// `OcptAssetKind.onSetPhoto`, a file the app wrote beside the project.
///
/// The photo is about exactly one of a sequence ([sceneId]), a shot ([shotId]) and a take
/// ([takeId]), listed under a [topic] and naming the character [roleId] when it does.
class OcptOnSetPhoto extends Equatable {
  /// The id of the photo, which is the id of its `assets` row.
  final String id;

  /// The id of the sequence the photo is about, or null.
  final String? sceneId;

  /// The id of the shot the photo is about, or null.
  final String? shotId;

  /// The id of the take the photo is about, or null.
  final String? takeId;

  /// The id of the character the photo shows, or null.
  final String? roleId;

  /// What the photo is listed under.
  final OcptOnSetTopic topic;

  /// The caption the person typed, possibly empty.
  final String label;

  /// The path of the image relative to the project file, written with `/`.
  final String path;

  /// The SHA-256 of the image file, as lowercase hex, or null on a row that never held one.
  final String? contentDigest;

  /// The SHA-256 of the thumbnail file, as lowercase hex, or null.
  final String? thumbnailDigest;

  /// The size of the image file in bytes, or null.
  final int? byteLength;

  /// When the photo was added.
  final DateTime addedAt;

  /// The fractional key ordering the photo among the others.
  final String sortKey;

  /// Get the path of the thumbnail relative to the project file.
  String get thumbnailPath => ocptOwnedImageThumbnailPathOf(path);

  /// Tell whether the photo is about a shot rather than a whole sequence.
  bool get isOfShot => shotId != null;

  /// Class constructor
  const OcptOnSetPhoto({
    required this.id,
    required this.sceneId,
    required this.shotId,
    required this.takeId,
    required this.roleId,
    required this.topic,
    required this.label,
    required this.path,
    required this.contentDigest,
    required this.thumbnailDigest,
    required this.byteLength,
    required this.addedAt,
    required this.sortKey,
  });

  /// Build an [OcptOnSetPhoto] from its stored [row]; an unset topic reads as the first one.
  factory OcptOnSetPhoto.fromRow(OcptAssetRow row) => OcptOnSetPhoto(
    id: row.id,
    sceneId: row.sceneId,
    shotId: row.shotId,
    takeId: row.takeId,
    roleId: row.roleId,
    topic: row.topic ?? OcptOnSetTopic.continuity,
    label: row.label,
    // A photo is always a file the app owns: a row naming anything else names a missing file.
    path: ocptIsOwnedAssetPath(row.path) ? row.path : '',
    contentDigest: row.contentDigest,
    thumbnailDigest: row.thumbnailDigest,
    byteLength: row.byteLength,
    addedAt: row.addedAt,
    sortKey: row.sortKey,
  );

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() =>
      "OcptOnSetPhoto(id: $id, sceneId: $sceneId, shotId: $shotId, topic: ${topic.name})";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    id,
    sceneId,
    shotId,
    takeId,
    roleId,
    topic,
    label,
    path,
    contentDigest,
    thumbnailDigest,
    byteLength,
    addedAt,
    sortKey,
  ];
}
