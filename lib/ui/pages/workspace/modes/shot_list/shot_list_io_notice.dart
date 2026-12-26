// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_io_notice_kind.dart';

/// A transient notice, produced by `OcptShotListExportBloc`, reporting the outcome of an export,
/// shown as a SnackBar then dismissed.
///
/// Modelled on the screenplay editor's own `OcptEditorIoNotice`, and deliberately kept apart from
/// `OcptShotListState.hasWriteError`: a failed export leaves the project untouched and says
/// nothing about the shot list itself, while a write error reports that an edit the user made
/// never reached the database.
class OcptShotListIoNotice extends Equatable {
  /// The outcome this notice reports.
  final OcptShotListIoNoticeKind kind;

  /// The path the export was written to, only set when [kind] is one of the two succeeded kinds
  /// and [wasShared] is false — a mobile export hands the file to the OS share sheet instead of
  /// writing it to a path the user picked, so there is none to show.
  final String? path;

  /// {@macro open_cine_prod_tools.ioNoticeSharedFlag}
  final bool wasShared;

  /// Whether the export was saved on the device, where there is no path to name.
  final bool wasSavedOnDevice;

  /// Class constructor
  const OcptShotListIoNotice({
    required this.kind,
    this.path,
    this.wasShared = false,
    this.wasSavedOnDevice = false,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [kind, path, wasShared, wasSavedOnDevice];
}
