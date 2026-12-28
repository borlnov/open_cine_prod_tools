// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_dart_result/act_dart_result.dart';

/// The outcome of one blob call of an `OcptRemoteStorage` transport (`putBlob`, `getBlob`,
/// `hasBlob`, `listBlobs`, `deleteBlob`).
///
/// Like `OcptRemoteStorageStatus` it is an answer, never an exception, and the detail rides in the
/// result's `extraInfo`; unlike it, it names the four answers a blob call has that a changeset call
/// has not, which a caller treats each its own way.
enum OcptBlobStatus with MixinResultStatus {
  /// The call went through.
  ok(isSuccess: true, canBeRetried: false),

  /// The transport understood the call and does not hold the blob: another replica may yet upload
  /// it, so a caller tries again later.
  unknownBlob(isSuccess: false, canBeRetried: true),

  /// The transport does not know the call: an older relay. Nothing will change until it is
  /// updated, so a caller stops asking. From `deleteBlob` it says only that the transport cannot
  /// delete; from the other calls, that it carries no blobs.
  unsupported(isSuccess: false, canBeRetried: false),

  /// The transport refused the upload as over its cap for one blob.
  payloadTooLarge(isSuccess: false, canBeRetried: false),

  /// The transport refused the upload as past the project's room for blobs.
  quotaExceeded(isSuccess: false, canBeRetried: false),

  /// The relay answered with a sync error (a bad token, an unknown project, a malformed id…); the
  /// `extraInfo` is that `OcptSyncError`.
  rejected(isSuccess: false, canBeRetried: false),

  /// The transport itself failed (no network, a file that cannot be read, an answer that cannot be
  /// decoded); the `extraInfo` is an `OcptSyncTransportFailure`.
  unreachable(isSuccess: false, canBeRetried: true),

  /// The transport gave the blob and this device could not write it, as on a full disk.
  notWritten(isSuccess: false, canBeRetried: true);

  /// {@macro act_dart_result.MixinResultStatus.isSuccess}
  @override
  final bool isSuccess;

  /// {@macro act_dart_result.MixinResultStatus.canBeRetried}
  @override
  final bool canBeRetried;

  /// Class constructor
  const OcptBlobStatus({required this.isSuccess, required this.canBeRetried});
}
