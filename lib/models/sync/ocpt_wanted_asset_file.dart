// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_fetch_rank.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';

/// A file this device wants and lacks.
class OcptWantedAssetFile extends Equatable {
  /// The path of the file, relative to the project file.
  final String path;

  /// The digest the file hashes to, which names it on the relay.
  final String digest;

  /// The kind of the asset the file belongs to.
  final OcptAssetKind kind;

  /// Which files it goes before.
  final OcptAssetFetchRank rank;

  /// The paths of the other files of the project holding the same bytes.
  final List<String> copyPaths;

  /// Class constructor
  const OcptWantedAssetFile({
    required this.path,
    required this.digest,
    required this.kind,
    required this.rank,
    this.copyPaths = const [],
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptWantedAssetFile(digest: $digest, rank: ${rank.name})";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [path, digest, kind, rank, copyPaths];
}
