// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:ocpt_sync_protocol/src/ocpt_blob_id.dart';
import 'package:ocpt_sync_protocol/src/ocpt_sync_malformed_data_error.dart';
import 'package:ocpt_sync_protocol/src/ocpt_sync_wire_json.dart';

/// The record a relay keeps of one blob it deleted, which it hands to another relay so that the
/// other one deletes it too.
///
/// It is identified by [deletionId] and not by [blobId], since the same bytes may be stored again
/// after a deletion: a relay that already knows a deletion never applies it a second time.
class OcptBlobDeletion extends Equatable {
  /// The JSON key of `deletionId`.
  static const _deletionIdKey = 'deletionId';

  /// The JSON key of `blobId`.
  static const _blobIdKey = 'blobId';

  /// The UUID identifying this deletion, minted by the relay that was asked to delete.
  final String deletionId;

  /// The id of the deleted blob.
  final String blobId;

  /// Create the record of the deletion [deletionId] of the blob [blobId].
  const OcptBlobDeletion({required this.deletionId, required this.blobId});

  /// Parse a deletion from the JSON object a relay transmits it as.
  ///
  /// Throws [OcptSyncMalformedDataError] when a field is missing, of the wrong type, or when
  /// `blobId` is not a blob id.
  factory OcptBlobDeletion.fromJson(Map<String, dynamic> json) {
    final blobId = OcptSyncWireJson.string(json, _blobIdKey);
    if (!OcptBlobId.isValid(blobId)) {
      throw const OcptSyncMalformedDataError("'$_blobIdKey' is not a blob id");
    }

    return OcptBlobDeletion(
      deletionId: OcptSyncWireJson.string(json, _deletionIdKey),
      blobId: blobId,
    );
  }

  /// Serialise this deletion to the JSON object a relay transmits it as.
  Map<String, dynamic> toJson() => {_deletionIdKey: deletionId, _blobIdKey: blobId};

  /// Describe this [OcptBlobDeletion] for debugging and logging.
  @override
  String toString() => 'OcptBlobDeletion(deletionId: $deletionId, blobId: $blobId)';

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [deletionId, blobId];
}
