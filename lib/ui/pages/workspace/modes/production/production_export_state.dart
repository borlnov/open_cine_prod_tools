// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_io_notice.dart';

export 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_io_notice.dart';
export 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_io_notice_kind.dart';

/// The state of `OcptProductionExportBloc`: the transient notice an export leaves behind.
class OcptProductionExportState extends BlocStateForMixin<OcptProductionExportState> {
  /// {@macro open_cine_prod_tools.exportIoNoticeField}
  final OcptProductionIoNotice? ioNotice;

  /// Class constructor
  const OcptProductionExportState({required this.ioNotice});

  /// Build the state of a bloc that has exported nothing yet.
  const OcptProductionExportState.init() : ioNotice = null;

  /// {@macro open_cine_prod_tools.exportStateCopyWith}
  @override
  OcptProductionExportState copyWith({
    OcptProductionIoNotice? ioNotice,
    bool forceIoNoticeValue = false,
  }) =>
      OcptProductionExportState(ioNotice: ioNotice ?? (forceIoNoticeValue ? null : this.ioNotice));

  /// Copy the state with [ioNotice] as its notice.
  OcptProductionExportState copyWithIoNotice({required OcptProductionIoNotice ioNotice}) =>
      copyWith(ioNotice: ioNotice);

  /// Copy the state without its notice.
  OcptProductionExportState copyWithIoNoticeDismissed() => copyWith(forceIoNoticeValue: true);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [...super.props, ioNotice];
}
