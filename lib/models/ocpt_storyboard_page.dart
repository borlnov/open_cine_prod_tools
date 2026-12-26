// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_panel.dart';

/// One storyboard panel as a page of the storyboard read in full: the panel, with what says which
/// shot it is and the shape of its frame.
class OcptStoryboardPage extends Equatable {
  /// The id of the shot of the panel.
  final String shotId;

  /// The display code of the shot.
  final String shotCode;

  /// The 1-based rank of the panel among those of its shot.
  final int rank;

  /// The count of panels of the shot.
  final int total;

  /// The aspect ratio (width / height) of the frame of the shot, which the marks are drawn
  /// against.
  final double aspectRatio;

  /// The panel.
  final OcptStoryboardPanel panel;

  /// Class constructor
  const OcptStoryboardPage({
    required this.shotId,
    required this.shotCode,
    required this.rank,
    required this.total,
    required this.aspectRatio,
    required this.panel,
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptStoryboardPage(shotCode: $shotCode, $rank/$total)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [shotId, shotCode, rank, total, aspectRatio, panel];
}
