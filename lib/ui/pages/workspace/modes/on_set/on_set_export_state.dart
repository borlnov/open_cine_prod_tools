// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_io_notice.dart';

export 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_io_notice.dart';
export 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_io_notice_kind.dart';

/// The state of `OcptOnSetExportBloc`: the outcome of the last export.
class OcptOnSetExportState extends BlocStateForMixin<OcptOnSetExportState> {
  /// {@macro open_cine_prod_tools.exportIoNoticeField}
  final OcptOnSetIoNotice? ioNotice;

  /// Class constructor
  const OcptOnSetExportState({required this.ioNotice});

  /// Build the state of a bloc that has exported nothing yet.
  const OcptOnSetExportState.init() : ioNotice = null;

  /// {@macro open_cine_prod_tools.exportStateCopyWith}
  @override
  OcptOnSetExportState copyWith({OcptOnSetIoNotice? ioNotice, bool forceIoNoticeValue = false}) =>
      OcptOnSetExportState(ioNotice: ioNotice ?? (forceIoNoticeValue ? null : this.ioNotice));

  /// Copy this state with [ioNotice] as the outcome of the last export.
  OcptOnSetExportState copyWithIoNotice({required OcptOnSetIoNotice ioNotice}) =>
      copyWith(ioNotice: ioNotice);

  /// Copy this state with the export notice dismissed.
  OcptOnSetExportState copyWithIoNoticeDismissed() => copyWith(forceIoNoticeValue: true);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [...super.props, ioNotice];
}
