// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

/// What asking the relay for the files awaited came to.
enum OcptAssetRelayAnswer {
  /// Nothing is awaited, so the relay was not asked.
  nothingAwaited,

  /// The relay may not be asked now, so that the ping is still to be answered.
  held,

  /// The relay holds none of the files it lacked.
  nothing,

  /// The relay holds a file it lacked.
  brought,

  /// The relay could not tell.
  failed,
}

/// Decide when the relay is asked what it holds, one question at a time, as pings of new work ask.
///
/// The interval between two questions doubles, up to [maximumInterval], while the answers bring
/// nothing, and goes back to [interval] when one does or when [reset] is called. A question that
/// failed is asked again after [failureDelays], the last one repeating. The last ping of a burst is
/// always answered.
class OcptAssetRelayPoll {
  /// Ask the relay.
  final Future<OcptAssetRelayAnswer> Function() ask;

  /// How long at least between two questions.
  final Duration interval;

  /// The longest interval between two questions.
  final Duration maximumInterval;

  /// How long to wait after each failed question in a row.
  final List<Duration> failureDelays;

  /// The interval after the next question, should it bring nothing.
  Duration _interval;

  /// How many questions failed in a row.
  int _failureCount = 0;

  /// The timer holding back the next question, or null.
  Timer? _timer;

  /// Whether a question is being asked.
  bool _isAsking = false;

  /// Whether a ping is still to be answered.
  bool _isPending = false;

  /// Whether [stop] was called.
  bool _isStopped = false;

  /// Class constructor
  OcptAssetRelayPoll({
    required this.ask,
    required this.interval,
    required this.failureDelays,
    this.maximumInterval = const Duration(minutes: 5),
  }) : _interval = interval;

  /// Answer a ping of new work, now or once the interval has passed.
  void ping() {
    _isPending = true;
    if (!_isAsking && _timer == null) {
      unawaited(_askOnce());
    }
  }

  /// Go back to the shortest interval, something new being awaited.
  void reset() {
    final wasLonger = _interval > interval;
    _interval = interval;
    if (wasLonger && _timer != null && !_isAsking) {
      _wait(interval);
    }
  }

  /// Ask nothing more.
  void stop() {
    _isStopped = true;
    _timer?.cancel();
    _timer = null;
  }

  /// Ask the relay, then hold the next question back.
  Future<void> _askOnce() async {
    _isPending = false;
    _isAsking = true;
    final answer = await ask();
    _isAsking = false;
    if (_isStopped) {
      return;
    }

    switch (answer) {
      case OcptAssetRelayAnswer.nothingAwaited:
        _failureCount = 0;
        _wait(interval);
      case OcptAssetRelayAnswer.brought:
        _failureCount = 0;
        _interval = interval;
        _wait(interval);
      case OcptAssetRelayAnswer.nothing:
        _failureCount = 0;
        _wait(_interval);
        final doubled = _interval * 2;
        _interval = doubled < maximumInterval ? doubled : maximumInterval;
      case OcptAssetRelayAnswer.held:
        _isPending = true;
        _wait(_interval);
      case OcptAssetRelayAnswer.failed:
        _isPending = true;
        final last = failureDelays.length - 1;
        _wait(failureDelays[_failureCount < last ? _failureCount : last]);
        _failureCount++;
    }
  }

  /// Hold the next question back for [delay], then ask it when a ping is still to be answered.
  void _wait(Duration delay) {
    _timer?.cancel();
    _timer = Timer(delay, () {
      _timer = null;
      if (_isPending) {
        unawaited(_askOnce());
      }
    });
  }
}
