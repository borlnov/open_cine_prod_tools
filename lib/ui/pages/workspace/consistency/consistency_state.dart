// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alert.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_modes.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_consistency_report.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// The merge of duplicate roles the page has to confirm before it is written.
class OcptConsistencyMergeConfirmation extends Equatable {
  /// The role that stays.
  final String keptRoleId;

  /// The roles folded into it.
  final List<String> mergedRoleIds;

  /// The name the roles go by, as the first of them holds it.
  final String roleName;

  /// Class constructor
  const OcptConsistencyMergeConfirmation({
    required this.keptRoleId,
    required this.mergedRoleIds,
    required this.roleName,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [keptRoleId, mergedRoleIds, roleName];
}

/// What the person is told after an action on an alert ended otherwise than by working.
class OcptConsistencyNotice extends Equatable {
  /// Whether writing failed, rather than there being nothing left to do.
  final bool isFailure;

  /// Class constructor
  const OcptConsistencyNotice({required this.isFailure});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [isFailure];
}

/// The state of the consistency bloc: the alerts of the open project, the names of the devices that
/// created the rows they name, and what the page has to confirm or tell.
class OcptConsistencyState extends BlocStateForMixin<OcptConsistencyState> {
  /// What the last read found, or null before any, or when the project could not be read.
  final OcptConsistencyReport? report;

  /// The names the devices go by, by device id.
  final Map<String, String> deviceNames;

  /// This replica's own device id, or the empty string until it is known.
  final String ownDeviceId;

  /// Whether the project is a read-only version preview: no action can be written.
  final bool isReadOnly;

  /// The merge waiting for the person's confirmation, or null.
  final OcptConsistencyMergeConfirmation? confirmation;

  /// How many confirmations were asked for so far, so two equal ones are still told apart.
  final int confirmationEpoch;

  /// The notice waiting to be shown, or null.
  final OcptConsistencyNotice? notice;

  /// How many notices were raised so far, so two equal ones are still told apart.
  final int noticeEpoch;

  /// Get whether the project is shared right now: the only time an alert can exist, and the only
  /// time a tab of alerts is offered.
  bool get isShared => report?.isPaired ?? false;

  /// Class constructor
  const OcptConsistencyState({
    required this.report,
    required this.deviceNames,
    required this.ownDeviceId,
    required this.isReadOnly,
    this.confirmation,
    this.confirmationEpoch = 0,
    this.notice,
    this.noticeEpoch = 0,
  });

  /// Create the state of a project with nothing read yet.
  const OcptConsistencyState.init()
    : report = null,
      deviceNames = const {},
      ownDeviceId = '',
      isReadOnly = false,
      confirmation = null,
      confirmationEpoch = 0,
      notice = null,
      noticeEpoch = 0;

  /// Get whether [mode] offers an `Alerts` tab: the project is shared and some rule can raise an
  /// alert in that mode.
  bool hasTabIn(OcptWorkspaceMode mode) => isShared && ocptModeHasConsistencyAlerts(mode);

  /// Get the alerts shown in [mode], none while the project is not shared.
  List<OcptConsistencyAlert> alertsOf(OcptWorkspaceMode mode) =>
      isShared ? report!.alertsOf(mode) : const [];

  /// Get how many alerts [mode] shows.
  int countOf(OcptWorkspaceMode mode) => alertsOf(mode).length;

  /// {@macro act_flutter_utility.BlocStateForMixin.copyWith}
  @override
  OcptConsistencyState copyWith({
    OcptConsistencyReport? report,
    bool forceReportValue = false,
    Map<String, String>? deviceNames,
    String? ownDeviceId,
    bool? isReadOnly,
    OcptConsistencyMergeConfirmation? confirmation,
    bool forceConfirmationValue = false,
    int? confirmationEpoch,
    OcptConsistencyNotice? notice,
    bool forceNoticeValue = false,
    int? noticeEpoch,
  }) => OcptConsistencyState(
    report: report ?? (forceReportValue ? null : this.report),
    deviceNames: deviceNames ?? this.deviceNames,
    ownDeviceId: ownDeviceId ?? this.ownDeviceId,
    isReadOnly: isReadOnly ?? this.isReadOnly,
    confirmation: confirmation ?? (forceConfirmationValue ? null : this.confirmation),
    confirmationEpoch: confirmationEpoch ?? this.confirmationEpoch,
    notice: notice ?? (forceNoticeValue ? null : this.notice),
    noticeEpoch: noticeEpoch ?? this.noticeEpoch,
  );

  /// Get this state with what was just read of the project.
  OcptConsistencyState copyWithRead({
    required OcptConsistencyReport report,
    required Map<String, String> deviceNames,
    required String ownDeviceId,
    required bool isReadOnly,
  }) => copyWith(
    report: report,
    deviceNames: deviceNames,
    ownDeviceId: ownDeviceId,
    isReadOnly: isReadOnly,
  );

  /// Get this state with the read-only flag set to [isReadOnly].
  OcptConsistencyState copyWithReadOnly({required bool isReadOnly}) =>
      copyWith(isReadOnly: isReadOnly);

  /// Get this state asking the page to confirm [confirmation].
  OcptConsistencyState copyWithConfirmation(OcptConsistencyMergeConfirmation confirmation) =>
      copyWith(confirmation: confirmation, confirmationEpoch: confirmationEpoch + 1);

  /// Get this state with the confirmation taken in hand.
  OcptConsistencyState copyWithConfirmationConsumed() => copyWith(forceConfirmationValue: true);

  /// Get this state with [notice], a new one.
  OcptConsistencyState copyWithNotice(OcptConsistencyNotice notice) =>
      copyWith(notice: notice, noticeEpoch: noticeEpoch + 1);

  /// Get this state with its notice told.
  OcptConsistencyState copyWithNoticeConsumed() => copyWith(forceNoticeValue: true);

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    ...super.props,
    report,
    deviceNames,
    ownDeviceId,
    isReadOnly,
    confirmation,
    confirmationEpoch,
    notice,
    noticeEpoch,
  ];
}
