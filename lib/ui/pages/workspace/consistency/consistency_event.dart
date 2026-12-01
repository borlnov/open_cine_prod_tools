// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alert.dart';

/// The events of the consistency bloc.
sealed class OcptConsistencyEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptConsistencyEvent();
}

/// Request to read the alerts again, [skipIfUnchanged] telling whether the read is skipped when
/// the rows the rules read are the ones the last read saw.
class OcptConsistencyReloadRequestedEvent extends OcptConsistencyEvent {
  /// Whether the read is skipped when the fingerprint of the rows did not move.
  final bool skipIfUnchanged;

  /// Class constructor
  const OcptConsistencyReloadRequestedEvent({this.skipIfUnchanged = false});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [...super.props, skipIfUnchanged];
}

/// Request to say that [alert] is no problem: it is dismissed for everyone.
class OcptConsistencyDismissRequestedEvent extends OcptConsistencyEvent {
  /// The alert that is no problem.
  final OcptConsistencyAlert alert;

  /// Class constructor
  const OcptConsistencyDismissRequestedEvent({required this.alert});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [...super.props, alert];
}

/// Request to merge the roles of the duplicate [alert] into one: the bloc asks the page to confirm
/// first.
class OcptConsistencyMergeRequestedEvent extends OcptConsistencyEvent {
  /// The alert about roles added twice.
  final OcptConsistencyAlert alert;

  /// Class constructor
  const OcptConsistencyMergeRequestedEvent({required this.alert});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [...super.props, alert];
}

/// Notification that the person agreed to merge the roles the pending confirmation names.
class OcptConsistencyMergeConfirmedEvent extends OcptConsistencyEvent {
  /// The role that stays.
  final String keptRoleId;

  /// The roles folded into it.
  final List<String> mergedRoleIds;

  /// Class constructor
  const OcptConsistencyMergeConfirmedEvent({required this.keptRoleId, required this.mergedRoleIds});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [...super.props, keptRoleId, mergedRoleIds];
}

/// Notification that the page has taken the pending confirmation in hand.
class OcptConsistencyConfirmationConsumedEvent extends OcptConsistencyEvent {
  /// Class constructor
  const OcptConsistencyConfirmationConsumedEvent();
}

/// Notification that the person has been told of the pending notice.
class OcptConsistencyNoticeConsumedEvent extends OcptConsistencyEvent {
  /// Class constructor
  const OcptConsistencyNoticeConsumedEvent();
}
