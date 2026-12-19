// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_prep_segment.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';

/// The events of the on-set mode's own bloc: the shared selection, the chrome and the way back.
sealed class OcptOnSetEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptOnSetEvent();
}

/// Leave the workspace: close the current project and go back to the home page.
class OcptOnSetBackRequestedEvent extends OcptOnSetEvent {
  /// Class constructor
  const OcptOnSetBackRequestedEvent();
}

/// Open [panel], or close it when it is the one already open.
class OcptOnSetPanelToggledEvent extends OcptOnSetEvent {
  /// The sheet to toggle.
  final OcptOnSetPanel panel;

  /// Class constructor
  const OcptOnSetPanelToggledEvent({required this.panel});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, panel];
}

/// Close the sheet that is open, if any.
class OcptOnSetPanelClosedEvent extends OcptOnSetEvent {
  /// Class constructor
  const OcptOnSetPanelClosedEvent();
}

/// Select the shooting day [dayId]. The shot looked at is dropped: it belonged to the other day.
class OcptOnSetDaySelectedEvent extends OcptOnSetEvent {
  /// The id of the day to select.
  final String dayId;

  /// Class constructor
  const OcptOnSetDaySelectedEvent({required this.dayId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, dayId];
}

/// Look at the shot [shotId] without making it the current one. Looking at the current shot goes
/// back to it.
class OcptOnSetShotConsultedEvent extends OcptOnSetEvent {
  /// The id of the shot to look at.
  final String shotId;

  /// Class constructor
  const OcptOnSetShotConsultedEvent({required this.shotId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, shotId];
}

/// Stop looking at another shot and go back to the current one. A view that designates a shot
/// waits for it.
class OcptOnSetLiveRestoredEvent extends OcptOnSetEvent {
  /// Class constructor
  const OcptOnSetLiveRestoredEvent();
}

/// Choose the size the mode draws its text at, on this device.
class OcptOnSetTextSizeSelectedEvent extends OcptOnSetEvent {
  /// The size chosen.
  final OcptOnSetTextSize textSize;

  /// Class constructor
  const OcptOnSetTextSizeSelectedEvent({required this.textSize});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, textSize];
}

/// Choose the role the mode is shown for, on this device.
class OcptOnSetRoleSelectedEvent extends OcptOnSetEvent {
  /// The role chosen.
  final OcptOnSetRole role;

  /// Class constructor
  const OcptOnSetRoleSelectedEvent({required this.role});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, role];
}

/// Choose the segment of the preparation body of the role, for as long as the mode is open.
class OcptOnSetPrepSegmentSelectedEvent extends OcptOnSetEvent {
  /// The segment chosen.
  final OcptOnSetPrepSegment segment;

  /// Class constructor
  const OcptOnSetPrepSegmentSelectedEvent({required this.segment});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, segment];
}

/// Open the takes sheet on its sound-only segment, the sound-only takes of the day.
class OcptOnSetSoundOnlyListOpenedEvent extends OcptOnSetEvent {
  /// Class constructor
  const OcptOnSetSoundOnlyListOpenedEvent();
}

/// Open the storyboard panel [index] of the shot shown, full screen.
class OcptOnSetStoryboardViewedEvent extends OcptOnSetEvent {
  /// The index of the panel, in the order of the shot's panels.
  final int index;

  /// Class constructor
  const OcptOnSetStoryboardViewedEvent({required this.index});
}

/// Tell the mode which number the next take was asked to start at, or that none was: the pending
/// take of the shot being shot carries it.
class OcptOnSetAskedTakeNumberChangedEvent extends OcptOnSetEvent {
  /// The number asked for, or null for none.
  final int? takeNumber;

  /// Class constructor
  const OcptOnSetAskedTakeNumberChangedEvent({required this.takeNumber});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeNumber];
}
