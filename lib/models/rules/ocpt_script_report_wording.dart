// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';

/// The words the script supervisor's report is built with, resolved by the caller from its `Tr`:
/// the model is pure and holds no string of the interface.
class OcptScriptReportWording extends Equatable {
  /// The letter that opens a day's tag (`D` or `J`), followed by the day's number.
  final String dayTagPrefix;

  /// The words naming a sound-only take (`Sound only`), which a title and a code are made with.
  final String soundOnlyWord;

  /// The words of every note put on a take, as the screen words them, by the tag's id.
  final Map<String, String> tagTextById;

  /// Class constructor
  const OcptScriptReportWording({
    required this.dayTagPrefix,
    required this.soundOnlyWord,
    this.tagTextById = const {},
  });

  /// Get the tag of the day numbered [dayNumber]: `J2`.
  String dayTagOf(int dayNumber) => "$dayTagPrefix$dayNumber";

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptScriptReportWording(dayTagPrefix: $dayTagPrefix)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [dayTagPrefix, soundOnlyWord, tagTextById];
}
