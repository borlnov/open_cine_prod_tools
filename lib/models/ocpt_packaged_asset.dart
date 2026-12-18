// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';

/// One file that travelled inside the package, and the `assets` row it belongs to.
class OcptPackagedAsset extends Equatable {
  /// The id of the `assets` row this file is referenced by.
  final String assetId;

  /// Where this file sits inside the archive, relative to its root.
  final String entry;

  /// The absolute path this file was referenced by on the machine that exported it.
  ///
  /// Kept for the record alone: the import rewrites the row onto what it just unpacked, and never
  /// tries this path. It is what lets a report say *which* file a row used to name.
  final String originalPath;

  /// Whether this is a file the app owns beside the project (an on-set photo or its thumbnail),
  /// whose row keeps the path **relative to the project file** and so is not rewired on import:
  /// its entry lands at that very path next to the unpacked `.ocpt`.
  final bool isOwned;

  /// Class constructor
  const OcptPackagedAsset({
    required this.assetId,
    required this.entry,
    required this.originalPath,
    this.isOwned = false,
  });

  /// Parse one packaged asset out of the JSON the manifest stores it as.
  factory OcptPackagedAsset.fromJson(Map<String, dynamic> json) => OcptPackagedAsset(
    assetId: json["assetId"] as String? ?? "",
    entry: json["entry"] as String? ?? "",
    originalPath: json["originalPath"] as String? ?? "",
    isOwned: json["owned"] as bool? ?? false,
  );

  /// Serialize this asset, as the manifest stores it.
  Map<String, dynamic> toJson() => {
    "assetId": assetId,
    "entry": entry,
    "originalPath": originalPath,
    if (isOwned) "owned": true,
  };

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() =>
      "OcptPackagedAsset(assetId: $assetId, entry: $entry, originalPath: $originalPath, "
      "isOwned: $isOwned)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [assetId, entry, originalPath, isOwned];
}
