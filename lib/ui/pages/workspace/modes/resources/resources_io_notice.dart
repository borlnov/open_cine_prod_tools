// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_io_notice_kind.dart';

/// A transient notice, produced by `OcptResourcesExportBloc`, reporting the outcome of an export,
/// shown as a SnackBar then dismissed. Modelled on `OcptShotListIoNotice`.
class OcptResourcesIoNotice extends Equatable {
  /// The outcome this notice reports.
  final OcptResourcesIoNoticeKind kind;

  /// The path the export was written to, only set when [kind] is the succeeded kind and
  /// [wasShared] is false — a mobile export hands the file to the OS share sheet instead of
  /// writing it to a path the user picked, so there is none to show.
  final String? path;

  /// {@macro open_cine_prod_tools.ioNoticeSharedFlag}
  final bool wasShared;

  /// Whether the export was saved on the device, where there is no path to name.
  final bool wasSavedOnDevice;

  /// Class constructor
  const OcptResourcesIoNotice({
    required this.kind,
    this.path,
    this.wasShared = false,
    this.wasSavedOnDevice = false,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [kind, path, wasShared, wasSavedOnDevice];
}
