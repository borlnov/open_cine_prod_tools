// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/schedule_io_notice_kind.dart';

/// A transient notice, produced by `OcptScheduleExportBloc`, reporting the outcome of an export,
/// shown as a SnackBar then dismissed. Modelled on `OcptBreakdownIoNotice`.
///
/// Only the fields [kind] actually needs are ever set: [path] for [OcptScheduleIoNoticeKind
/// .fileExportSucceeded], [folderPath]/[writtenCount] for [OcptScheduleIoNoticeKind
/// .folderExportSucceeded], and all four but [path] for [OcptScheduleIoNoticeKind
/// .folderExportPartiallySucceeded]. [wasShared] can be set alongside any succeeded kind.
class OcptScheduleIoNotice extends Equatable {
  /// The outcome this notice reports.
  final OcptScheduleIoNoticeKind kind;

  /// The path a single-file export was written to, only set when [kind] is
  /// [OcptScheduleIoNoticeKind .fileExportSucceeded] and [wasShared] is false.
  final String? path;

  /// The folder a folder export wrote into, only set for the two folder-export kinds — a temporary
  /// one rather than one the user picked when [wasShared] is true.
  final String? folderPath;

  /// How many files a folder export wrote successfully, only set for the two folder-export kinds.
  final int? writtenCount;

  /// How many files a folder export failed to write, only set for [OcptScheduleIoNoticeKind
  /// .folderExportPartiallySucceeded].
  final int? failedCount;

  /// Whether the export was handed to the OS share sheet rather than written to [path]/[folderPath]
  /// for the user to find — mobile's own outcome, `file_selector`'s `getSaveLocation`/
  /// `getDirectoryPath` having no Android or iOS implementation.
  final bool wasShared;

  /// Whether the export was saved on the device, where there is no path to name.
  final bool wasSavedOnDevice;

  /// Class constructor
  const OcptScheduleIoNotice({
    required this.kind,
    this.path,
    this.folderPath,
    this.writtenCount,
    this.failedCount,
    this.wasShared = false,
    this.wasSavedOnDevice = false,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    kind,
    path,
    folderPath,
    writtenCount,
    failedCount,
    wasShared,
    wasSavedOnDevice,
  ];
}
