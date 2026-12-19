// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';

/// The take the current shot would get if its first gesture were made now: shown complete and
/// ready, written by nothing.
///
/// It holds the take the way the creation would write it, and the recording devices as that same
/// creation would leave them (their lines, their reels, the camera and the recorder it would
/// declare). Both come from the rule the creation itself follows, so that what is shown is what the
/// first gesture writes. The take is **not** one of the shot's takes: it is kept apart, so that no
/// count, no log and no report ever reads it.
class OcptPendingTake extends Equatable {
  /// The take, with the deterministic id its creation will give it.
  final OcptTake take;

  /// The recording devices as they stand once the take is created.
  final OcptOnSetMedia media;

  /// The code of the take's shot (`2/3`), which a device naming its files after the slate composes
  /// with the take number.
  final String slateCode;

  /// Class constructor
  const OcptPendingTake({required this.take, required this.media, required this.slateCode});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [take, media, slateCode];
}
