// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';

/// What a single-file export produced through `OcptExportManager`'s write funnel
/// (`OcptExportWriteService.writeToPickedLocation`).
///
/// Every export method used to return the written path directly, null meaning a cancelled dialog
/// or a failed write. On mobile there is no "save as" dialog to pick a path from at all —
/// `file_selector`'s `getSaveLocation` has no Android or iOS implementation — so the bytes are
/// instead handed to the OS share sheet, which is [OcptExportShared] rather than
/// [OcptExportSaved]. A null return means the user cancelled; a file that could not be
/// written or shared, or a workbook that could not even be built, comes back as
/// [OcptExportFailed], which the caller words as a failed export rather than a cancellation.
sealed class OcptExportOutcome {
  /// Get the path the file was written to, only non-null for [OcptExportSaved].
  String? get savedPath => switch (this) {
    OcptExportSaved(:final path) => path,
    OcptExportShared() => null,
    OcptExportSavedOnDevice() => null,
    OcptExportFailed() => null,
  };

  /// Tell whether the bytes were handed to the OS share sheet rather than a picked save location.
  bool get wasShared => this is OcptExportShared;

  /// Tell whether the file was saved on the device, where no path means anything to the person.
  bool get wasSavedOnDevice => this is OcptExportSavedOnDevice;

  /// Class constructor
  const OcptExportOutcome();
}

/// The bytes were written to [path], picked through the native "save as" dialog.
final class OcptExportSaved extends OcptExportOutcome with Equatable {
  /// The path the file was written to.
  final String path;

  /// Class constructor
  const OcptExportSaved(this.path);

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [path];
}

/// The bytes were handed to the OS share sheet instead of a picked save location.
final class OcptExportShared extends OcptExportOutcome with Equatable {
  /// Class constructor
  const OcptExportShared();

  /// List the fields that decide equality.
  @override
  List<Object?> get props => const [];
}

/// The file was saved on the device, where the person chose.
final class OcptExportSavedOnDevice extends OcptExportOutcome with Equatable {
  /// Class constructor
  const OcptExportSavedOnDevice();

  /// List the fields that decide equality.
  @override
  List<Object?> get props => const [];
}

/// The export produced nothing for the user: the workbook could not be encoded, or the file could
/// not be written or shared (typically because it is open in another application).
final class OcptExportFailed extends OcptExportOutcome with Equatable {
  /// Class constructor
  const OcptExportFailed();

  /// List the fields that decide equality.
  @override
  List<Object?> get props => const [];
}
