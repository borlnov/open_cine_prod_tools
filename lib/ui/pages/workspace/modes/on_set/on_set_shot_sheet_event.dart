// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_editable_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';

/// The events of `OcptOnSetShotSheetBloc`: what is done to a shot of the day from its sheet.
sealed class OcptOnSetShotSheetEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptOnSetShotSheetEvent();
}

/// Open the sheet of the shot [shotId].
class OcptOnSetShotSheetOpenedEvent extends OcptOnSetShotSheetEvent {
  /// The id of the shot.
  final String shotId;

  /// Whether the sheet waits for the shot to be the current one before it opens, since making a
  /// shot the current one closes whatever is open.
  final bool isOnceLive;

  /// Class constructor
  const OcptOnSetShotSheetOpenedEvent({required this.shotId, this.isOnceLive = false});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, shotId, isOnceLive];
}

/// Close the sheet, writing what was typed first.
class OcptOnSetShotSheetClosedEvent extends OcptOnSetShotSheetEvent {
  /// Class constructor
  const OcptOnSetShotSheetClosedEvent();
}

/// Type in a text field of the shot [shotId]: written once the typing pauses.
class OcptOnSetShotSheetFieldChangedEvent extends OcptOnSetShotSheetEvent {
  /// The id of the shot.
  final String shotId;

  /// The field typed in.
  final OcptShotListEditableField field;

  /// The text now in the field.
  final String value;

  /// Class constructor
  const OcptOnSetShotSheetFieldChangedEvent({
    required this.shotId,
    required this.field,
    required this.value,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, shotId, field, value];
}

/// Write the text typed and not yet written, once the typing paused.
class OcptOnSetShotSheetFlushRequestedEvent extends OcptOnSetShotSheetEvent {
  /// Class constructor
  const OcptOnSetShotSheetFlushRequestedEvent();
}

/// Switch the shot [shotId] to be shot without sound, or back to with sound.
class OcptOnSetShotSheetMosToggledEvent extends OcptOnSetShotSheetEvent {
  /// The id of the shot.
  final String shotId;

  /// Class constructor
  const OcptOnSetShotSheetMosToggledEvent({required this.shotId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, shotId];
}

/// Give the character [roleId] to the shot [shotId], or take it off.
class OcptOnSetShotSheetCharacterToggledEvent extends OcptOnSetShotSheetEvent {
  /// The id of the shot.
  final String shotId;

  /// The id of the role of the character.
  final String roleId;

  /// Class constructor
  const OcptOnSetShotSheetCharacterToggledEvent({required this.shotId, required this.roleId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, shotId, roleId];
}

/// Change the nature of the planned sound-only shot [shotId].
class OcptOnSetShotSheetKindChangedEvent extends OcptOnSetShotSheetEvent {
  /// The id of the shot.
  final String shotId;

  /// The nature chosen.
  final OcptSoundOnlyKind kind;

  /// Class constructor
  const OcptOnSetShotSheetKindChangedEvent({required this.shotId, required this.kind});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, shotId, kind];
}

/// Mark the shot [shotId], added during the shoot, as complete.
class OcptOnSetShotSheetCompletedEvent extends OcptOnSetShotSheetEvent {
  /// The id of the shot.
  final String shotId;

  /// Class constructor
  const OcptOnSetShotSheetCompletedEvent({required this.shotId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, shotId];
}

/// Dismiss the write error the view showed.
class OcptOnSetShotSheetWriteErrorDismissedEvent extends OcptOnSetShotSheetEvent {
  /// Class constructor
  const OcptOnSetShotSheetWriteErrorDismissedEvent();
}
