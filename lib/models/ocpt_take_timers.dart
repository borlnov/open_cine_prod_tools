// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The takes being timed on this device and the instant each one started, held in memory.
///
/// A start time is neither synchronised nor stored in the project: it only has to outlive the
/// screen that shows it, so a take keeps being timed while the person goes to the shot list or the
/// schedule and comes back, and shows the time really elapsed. It does not survive closing the
/// project, which clears it, nor the application.
class OcptTakeTimers {
  /// The instant each timed take started at, by the take's id.
  final Map<String, DateTime> _startedAtByTakeId = {};

  /// Class constructor
  OcptTakeTimers();

  /// Get a copy of the instant each take being timed started at, by the take's id.
  Map<String, DateTime> get snapshot => Map.of(_startedAtByTakeId);

  /// Get the instant the take [takeId] started at, or null when it is not being timed.
  DateTime? startedAtOf(String takeId) => _startedAtByTakeId[takeId];

  /// Start timing the take [takeId] from [startedAt], unless it is already being timed.
  void start(String takeId, DateTime startedAt) =>
      _startedAtByTakeId.putIfAbsent(takeId, () => startedAt);

  /// Stop timing the take [takeId] and get the instant it had started at, or null when it was not
  /// being timed.
  DateTime? stop(String takeId) => _startedAtByTakeId.remove(takeId);

  /// Forget every take being timed.
  void clear() => _startedAtByTakeId.clear();
}
