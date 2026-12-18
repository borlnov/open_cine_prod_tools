// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Get how long a take ran as the clock of a slate shows it: `0:42`, or `1:02:03` once it passes
/// the hour. A negative [duration] reads as zero.
String ocptFormatTakeDuration(Duration duration) {
  final total = duration.isNegative ? 0 : duration.inSeconds;
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  final secondsText = seconds.toString().padLeft(2, '0');

  return hours > 0
      ? '$hours:${minutes.toString().padLeft(2, '0')}:$secondsText'
      : '$minutes:$secondsText';
}
