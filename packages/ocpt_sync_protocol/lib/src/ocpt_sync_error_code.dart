// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Every reason a relay's routes refuse a request.
///
/// Domain-blind by construction: none of these names a table, a column or a project's own data —
/// only the shape of the failure at the protocol boundary.
enum OcptSyncErrorCode {
  /// The bearer token presented does not match the one held for this project.
  badToken,

  /// The request names a project the relay has never heard of, and carried no enrolment secret
  /// to create one.
  unknownProject,

  /// The request assumed a sequence position the relay's log has since moved past.
  sequenceConflict,

  /// The request body could not be parsed as this protocol's wire format.
  malformed,

  /// The request declares a protocol or snapshot format newer than this relay knows how to read.
  unsupportedFormat,

  /// A blob upload is larger than the relay's per-blob cap.
  payloadTooLarge,

  /// The request names a blob the project does not hold.
  unknownBlob,

  /// Storing the blob would take the project past the relay's per-project blob quota.
  quotaExceeded,

  /// A delete of the blob was asked after the point the upload was made conditional on.
  deletedMeanwhile,

  /// The request names a position of the changeset log the project holds nothing under.
  unknownChangeset,

  /// The changeset held at the position named is not the one the request says it replaces.
  changesetMismatch,

  /// The changeset held at the position named no longer holds the content the request says it was
  /// made from: somebody else replaced it since it was read.
  changesetContentMismatch,
}
