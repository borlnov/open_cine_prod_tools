// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';

/// The events of `OcptModeHelpBloc`: when the help of a mode opens.
sealed class OcptModeHelpEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptModeHelpEvent();
}

/// Decide, once the mode is loaded, whether its help opens by itself. Only the first of them is
/// heard: the opening of a mode is decided once.
class OcptModeHelpOpeningEvaluatedEvent extends OcptModeHelpEvent {
  /// Whether nothing stands in the way of the help opening by itself: no read-only preview, no
  /// sheet open, nothing on screen the help would talk about missing.
  final bool canOpenAutomatically;

  /// Class constructor
  const OcptModeHelpOpeningEvaluatedEvent({required this.canOpenAutomatically});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, canOpenAutomatically];
}

/// Ask for the help to open, whatever the preferences say.
class OcptModeHelpRequestedEvent extends OcptModeHelpEvent {
  /// Class constructor
  const OcptModeHelpRequestedEvent();
}

/// Tell that the request was taken up, so that it is not taken up again.
class OcptModeHelpRequestHandledEvent extends OcptModeHelpEvent {
  /// Class constructor
  const OcptModeHelpRequestHandledEvent();
}
