// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';

/// The events of `OcptOnSetAllShotsBloc`: what is done in the sheet listing every shot.
sealed class OcptOnSetAllShotsEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptOnSetAllShotsEvent();
}

/// Open the sheet over the one that is open now, which closing it or choosing a shot goes back to.
class OcptOnSetAllShotsOpenedEvent extends OcptOnSetAllShotsEvent {
  /// Class constructor
  const OcptOnSetAllShotsOpenedEvent();
}

/// Close the sheet and show the one it was opened from again.
class OcptOnSetAllShotsClosedEvent extends OcptOnSetAllShotsEvent {
  /// Class constructor
  const OcptOnSetAllShotsClosedEvent();
}

/// Search the shots for [query].
class OcptOnSetAllShotsQueryChangedEvent extends OcptOnSetAllShotsEvent {
  /// The text typed.
  final String query;

  /// Class constructor
  const OcptOnSetAllShotsQueryChangedEvent({required this.query});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, query];
}

/// Switch the "Shot only" chip: only the shots already shot, or every shot.
class OcptOnSetAllShotsShotOnlyToggledEvent extends OcptOnSetAllShotsEvent {
  /// Class constructor
  const OcptOnSetAllShotsShotOnlyToggledEvent();
}

/// Narrow the list to the sequence [sceneId], or widen it to all of them when it is null.
class OcptOnSetAllShotsSequenceChosenEvent extends OcptOnSetAllShotsEvent {
  /// The id of the sequence, or null for all.
  final String? sceneId;

  /// Class constructor
  const OcptOnSetAllShotsSequenceChosenEvent({required this.sceneId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, sceneId];
}

/// Look at the shot [shotId], and show the sheet the list was opened from again, now on it.
class OcptOnSetAllShotsShotSelectedEvent extends OcptOnSetAllShotsEvent {
  /// The id of the shot to look at.
  final String shotId;

  /// Class constructor
  const OcptOnSetAllShotsShotSelectedEvent({required this.shotId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, shotId];
}
