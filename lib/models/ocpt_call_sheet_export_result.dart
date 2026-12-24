// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';

/// What a call sheet export actually wrote — the one export of this app that writes more than one
/// file, so a plain written-path string (every other `OcptExportManager` method's own return type)
/// cannot say what happened.
///
/// [writtenFileNames] and [failedFileNames] are both file names alone (`FDS-J2.pdf`), not full
/// paths — every one of them sits directly under [folderPath]. A caller reporting the run back to
/// the user reads both: a run where every file failed still holds a non-empty [folderPath] (the
/// directory itself was created/chosen before the first write was attempted), which is what tells
/// that case apart from a cancelled dialog, reported instead as a null result by
/// `OcptExportManager.exportGeneralCallSheets`/`exportNamedCallSheets` themselves.
///
/// **A partial failure is never hidden as a success**: a write failure is logged (this app's usual
/// soft-failure convention) and the file's own name is recorded in [failedFileNames] rather than
/// silently dropped, so [isComplete] is the one place a caller asks "did every file make it"
/// without having to compare the two lists' lengths by hand.
///
/// [folderPath] is a temporary directory rather than one the user picked when [wasShared] or
/// [wasSavedOnDevice] is true: on mobile there is no "choose a folder" dialog to write into
/// (`file_selector`'s `getDirectoryPath` has no Android or iOS implementation), so every written
/// file is instead handed to the OS share sheet together, or saved into a folder picked on an
/// Android device, once the run is done.
class OcptCallSheetExportResult extends Equatable {
  /// The folder every written file sits directly under.
  final String folderPath;

  /// The file names that were written successfully, in the order they were attempted.
  final List<String> writtenFileNames;

  /// The file names whose write failed, in the order they were attempted. Empty on a run that wrote
  /// everything it set out to.
  final List<String> failedFileNames;

  /// Whether [writtenFileNames] were handed to the OS share sheet rather than left in [folderPath]
  /// for the user to find — mobile's own outcome, `false` everywhere else.
  final bool wasShared;

  /// Whether the files could not be handed to the share sheet, which leaves the person with
  /// nothing.
  final bool hasShareFailed;

  /// Whether [writtenFileNames] were saved into a folder picked on the device, `false` everywhere
  /// else.
  final bool wasSavedOnDevice;

  /// Tell whether every file this run attempted was written successfully.
  bool get isComplete => failedFileNames.isEmpty;

  /// Class constructor
  const OcptCallSheetExportResult({
    required this.folderPath,
    required this.writtenFileNames,
    required this.failedFileNames,
    this.wasShared = false,
    this.hasShareFailed = false,
    this.wasSavedOnDevice = false,
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() =>
      "OcptCallSheetExportResult(folderPath: $folderPath, "
      "writtenCount: ${writtenFileNames.length}, failedCount: ${failedFileNames.length}, "
      "wasShared: $wasShared, hasShareFailed: $hasShareFailed, "
      "wasSavedOnDevice: $wasSavedOnDevice)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    folderPath,
    writtenFileNames,
    failedFileNames,
    wasShared,
    hasShareFailed,
    wasSavedOnDevice,
  ];
}
