// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_media_sub_sheet.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// The events of `OcptOnSetMediaBloc`: what is done to the devices of a take.
sealed class OcptOnSetMediaEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptOnSetMediaEvent();
}

/// Open the sheet of the devices of the take [takeId].
class OcptOnSetMediaSheetOpenedEvent extends OcptOnSetMediaEvent {
  /// The id of the take the sheet is about.
  final String takeId;

  /// Class constructor
  const OcptOnSetMediaSheetOpenedEvent({required this.takeId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId];
}

/// Close the sheet of the devices, or ask what its corrections owe the lines that follow first.
class OcptOnSetMediaSheetCloseRequestedEvent extends OcptOnSetMediaEvent {
  /// Class constructor
  const OcptOnSetMediaSheetCloseRequestedEvent();
}

/// Forget the sheet of the devices the mode stopped showing by another route than its close
/// button, or bring it back on the questions its corrections still owe.
class OcptOnSetMediaSheetLeftEvent extends OcptOnSetMediaEvent {
  /// Class constructor
  const OcptOnSetMediaSheetLeftEvent();
}

/// Show the short sheet [subSheet] over the cards, about the device [deviceId] when there is one.
class OcptOnSetMediaSubSheetOpenedEvent extends OcptOnSetMediaEvent {
  /// The short sheet to show.
  final OcptOnSetMediaSubSheet subSheet;

  /// The id of the device the short sheet is about, or null.
  final String? deviceId;

  /// Class constructor
  const OcptOnSetMediaSubSheetOpenedEvent({required this.subSheet, this.deviceId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, subSheet, deviceId];
}

/// Go back from a short sheet to the cards.
class OcptOnSetMediaSubSheetClosedEvent extends OcptOnSetMediaEvent {
  /// Class constructor
  const OcptOnSetMediaSubSheetClosedEvent();
}

/// Move the number of the line of [deviceId] on [takeId] by [step]: "−" is -1, "+" is 1.
class OcptOnSetMediaNumberSteppedEvent extends OcptOnSetMediaEvent {
  /// The id of the take.
  final String takeId;

  /// The id of the device.
  final String deviceId;

  /// How far to move the number.
  final int step;

  /// Class constructor
  const OcptOnSetMediaNumberSteppedEvent({
    required this.takeId,
    required this.deviceId,
    required this.step,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId, deviceId, step];
}

/// Write the number the person typed on the line of [deviceId] on [takeId].
class OcptOnSetMediaNumberTypedEvent extends OcptOnSetMediaEvent {
  /// The id of the take.
  final String takeId;

  /// The id of the device.
  final String deviceId;

  /// The number typed.
  final String fileNumber;

  /// Class constructor
  const OcptOnSetMediaNumberTypedEvent({
    required this.takeId,
    required this.deviceId,
    required this.fileNumber,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId, deviceId, fileNumber];
}

/// Verify the number of the line of [deviceId] on [takeId], or open its lock when it is verified.
class OcptOnSetMediaVerificationToggledEvent extends OcptOnSetMediaEvent {
  /// The id of the take.
  final String takeId;

  /// The id of the device.
  final String deviceId;

  /// Class constructor
  const OcptOnSetMediaVerificationToggledEvent({required this.takeId, required this.deviceId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId, deviceId];
}

/// Take the last verification back, the lines it carried along included.
class OcptOnSetMediaVerificationUndoneEvent extends OcptOnSetMediaEvent {
  /// Class constructor
  const OcptOnSetMediaVerificationUndoneEvent();
}

/// Give the opinion [verdict] on the file of [deviceId] on [takeId], or take it back when it is
/// already the one the line carries.
class OcptOnSetMediaVerdictSelectedEvent extends OcptOnSetMediaEvent {
  /// The id of the take.
  final String takeId;

  /// The id of the device.
  final String deviceId;

  /// The opinion pressed.
  final OcptTakeVerdict verdict;

  /// Class constructor
  const OcptOnSetMediaVerdictSelectedEvent({
    required this.takeId,
    required this.deviceId,
    required this.verdict,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId, deviceId, verdict];
}

/// Write the lens mounted on [deviceId] for [takeId].
class OcptOnSetMediaLensSetEvent extends OcptOnSetMediaEvent {
  /// The id of the take.
  final String takeId;

  /// The id of the device.
  final String deviceId;

  /// The lens typed.
  final String lens;

  /// Class constructor
  const OcptOnSetMediaLensSetEvent({
    required this.takeId,
    required this.deviceId,
    required this.lens,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId, deviceId, lens];
}

/// Give the sheet's take a line for the known camera [deviceId], and show the cards again.
class OcptOnSetMediaCameraAddedEvent extends OcptOnSetMediaEvent {
  /// The id of the take.
  final String takeId;

  /// The id of the camera.
  final String deviceId;

  /// Class constructor
  const OcptOnSetMediaCameraAddedEvent({required this.takeId, required this.deviceId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId, deviceId];
}

/// Declare a new camera called [label], give the sheet's take a line for it, and show the cards.
class OcptOnSetMediaCameraCreatedEvent extends OcptOnSetMediaEvent {
  /// The id of the take.
  final String takeId;

  /// The short name of the camera.
  final String label;

  /// Class constructor
  const OcptOnSetMediaCameraCreatedEvent({required this.takeId, required this.label});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId, label];
}

/// Rename the camera [deviceId] for the whole project, and show the cards again.
class OcptOnSetMediaDeviceRenamedEvent extends OcptOnSetMediaEvent {
  /// The id of the device.
  final String deviceId;

  /// The new short name.
  final String label;

  /// Class constructor
  const OcptOnSetMediaDeviceRenamedEvent({required this.deviceId, required this.label});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, deviceId, label];
}

/// Take the device [deviceId] off the take [takeId], once the person has confirmed it.
class OcptOnSetMediaRemovedFromTakeEvent extends OcptOnSetMediaEvent {
  /// The id of the take.
  final String takeId;

  /// The id of the device.
  final String deviceId;

  /// Class constructor
  const OcptOnSetMediaRemovedFromTakeEvent({required this.takeId, required this.deviceId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId, deviceId];
}

/// Open the reel [reelLabel] for the device [deviceId] on the take [takeId], and show the cards.
class OcptOnSetMediaNewReelStartedEvent extends OcptOnSetMediaEvent {
  /// The id of the take.
  final String takeId;

  /// The id of the device.
  final String deviceId;

  /// The label of the new reel.
  final String reelLabel;

  /// Class constructor
  const OcptOnSetMediaNewReelStartedEvent({
    required this.takeId,
    required this.deviceId,
    required this.reelLabel,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId, deviceId, reelLabel];
}

/// Answer the question about the lines that follow a corrected number: shift them, or leave them.
class OcptOnSetMediaShiftAnsweredEvent extends OcptOnSetMediaEvent {
  /// Whether the lines that follow are shifted by the same offset.
  final bool isShifted;

  /// Class constructor
  const OcptOnSetMediaShiftAnsweredEvent({required this.isShifted});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, isShifted];
}

/// Dismiss the write error the view showed.
class OcptOnSetMediaWriteErrorDismissedEvent extends OcptOnSetMediaEvent {
  /// Class constructor
  const OcptOnSetMediaWriteErrorDismissedEvent();
}
