// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_io_notice_kind.dart';

/// The outcome of the last export of the on-set mode, which the mode tells the user about.
class OcptOnSetIoNotice extends Equatable {
  /// The outcome this notice reports.
  final OcptOnSetIoNoticeKind kind;

  /// The path the export was written to, only set when it succeeded and [wasShared] is false.
  final String? path;

  /// {@macro open_cine_prod_tools.ioNoticeSharedFlag}
  final bool wasShared;

  /// Whether the export was saved on the device, where there is no path to name.
  final bool wasSavedOnDevice;

  /// Class constructor
  const OcptOnSetIoNotice({
    required this.kind,
    this.path,
    this.wasShared = false,
    this.wasSavedOnDevice = false,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [kind, path, wasShared, wasSavedOnDevice];
}
