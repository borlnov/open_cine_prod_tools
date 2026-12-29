// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:ocpt_sync_protocol/src/ocpt_sync_malformed_data_error.dart';

/// The one string a relay keeps for a project on behalf of its replicas, saying something about the
/// log it holds that only they understand: the body of both the *read* and the *keep the history
/// mark* routes.
///
/// A mark belongs to the relay holding it, and is never carried to another one.
class OcptHistoryMark extends Equatable {
  /// The most characters a mark may have.
  static const maxLength = 128;

  /// The JSON key of `mark`.
  static const _markKey = 'mark';

  /// The mark, or null when the project holds none.
  final String? mark;

  /// Create the mark [mark].
  const OcptHistoryMark(this.mark);

  /// Parse a mark from the JSON object a relay and a replica exchange.
  ///
  /// Throws [OcptSyncMalformedDataError] when `mark` is missing, is neither a string nor null, or
  /// has more than [maxLength] characters.
  factory OcptHistoryMark.fromJson(Map<String, dynamic> json) {
    final value = json[_markKey];
    if (!json.containsKey(_markKey) || value is! String?) {
      throw const OcptSyncMalformedDataError("'$_markKey' is missing or isn't a string or null");
    }
    if (value != null && value.length > maxLength) {
      throw const OcptSyncMalformedDataError("'$_markKey' is longer than $maxLength characters");
    }
    return OcptHistoryMark(value);
  }

  /// Serialise this mark to the JSON object a relay and a replica exchange.
  Map<String, dynamic> toJson() => {_markKey: mark};

  /// Describe this [OcptHistoryMark] for debugging and logging.
  @override
  String toString() => 'OcptHistoryMark(mark: $mark)';

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [mark];
}
