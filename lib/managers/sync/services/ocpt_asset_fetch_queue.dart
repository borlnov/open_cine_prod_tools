// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_foundation/act_foundation.dart';
import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';

/// What the fetch of a file came to.
enum OcptAssetFetchOutcome {
  /// The file is now on this device.
  arrived,

  /// The relay does not hold it.
  absent,

  /// What the relay holds is not to be kept: it does not hash to its digest.
  refused,

  /// The relay could not be reached, or answered an error.
  unreachable,

  /// The file could not be written, as on a full disk.
  writeFailed,

  /// Nothing was settled: the transfers stopped, or there was nothing to do.
  dropped,
}

/// Which files are fetched first, the first value first.
enum OcptAssetFetchRank {
  /// A thumbnail.
  thumbnail,

  /// An image somebody named or asked for.
  asked,

  /// An image fetched ahead of anybody looking at it.
  ahead,
}

/// A file this device wants and lacks.
class OcptWantedAssetFile extends Equatable {
  /// The path of the file, relative to the project file.
  final String path;

  /// The digest the file hashes to, which names it on the relay.
  final String digest;

  /// The kind of the asset the file belongs to.
  final OcptAssetKind kind;

  /// Which files it goes before.
  final OcptAssetFetchRank rank;

  /// The paths of the other files of the project holding the same bytes.
  final List<String> copyPaths;

  /// Class constructor
  const OcptWantedAssetFile({
    required this.path,
    required this.digest,
    required this.kind,
    required this.rank,
    this.copyPaths = const [],
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptWantedAssetFile(digest: $digest, rank: ${rank.name})";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [path, digest, kind, rank, copyPaths];
}

/// When a file the relay did not hand out is asked for again.
class _Absence {
  /// The digest of the file.
  final String digest;

  /// How many times it was asked for in vain.
  final int attempts;

  /// When a timed try is due, or null when only the relay listing it brings it back.
  final DateTime? dueAt;

  /// Whether what the relay holds was refused, which only a new connection tries again.
  final bool isRefused;

  /// Class constructor
  const _Absence({
    required this.digest,
    required this.attempts,
    required this.dueAt,
    required this.isRefused,
  });
}

/// Why nothing is fetched for a while: the relay cannot be reached, or nothing can be written.
class _Pause {
  /// Whether it is the writing that failed.
  final bool isWriteFailure;

  /// How many tries in a row failed, past the first failure.
  final int step;

  /// When one file may be tried again.
  final DateTime until;

  /// Whether the files were read since [until] passed, so that the timer has nothing left to wake
  /// the queue for.
  bool isWoken = false;

  /// Class constructor
  _Pause({required this.isWriteFailure, required this.step, required this.until});
}

/// Decide when each file a device wants and lacks is fetched.
///
/// The files wanted are read again ([scan]) one reading at a time, one more being queued behind the
/// one running. At most [parallelism] are fetched at once, those that failed last, then in the
/// order of their [OcptAssetFetchRank]; a file the user asked for ([fetchNow]) does not wait behind
/// them. One timer wakes the queue for every wait below.
///
/// | A wanted file is | because | and is woken by |
/// | --- | --- | --- |
/// | queued | it waits its turn | a fetch ending, a reading |
/// | being fetched | | its own answer |
/// | absent, with tries left | the relay does not hold it | the timer, after [retryDelays] |
/// | absent, with none left | the same | a listing naming it, which a ping asks for |
/// | refused | its bytes are wrong | a new connection ([onListing]) |
/// | failed | its fetch threw | the timer |
/// | held by an unreachable pause | the relay failed | the timer, a listing naming an absent file |
/// | held by a write pause | a file could not be written | the timer |
/// | unread | the files wanted could not be read | the timer, after [readRetryDelay] |
///
/// A request wakes a file from any of these. A pause lasts longer at each failure; once it is over
/// one file is tried, and the rest follows if it arrives.
class OcptAssetFetchQueue {
  /// What this logs through.
  final MixinActLogger logger;

  /// Read the files wanted and missing right now.
  final Future<List<OcptWantedAssetFile>> Function() loadWanted;

  /// Fetch one file and tell how it came out.
  final Future<OcptAssetFetchOutcome> Function(OcptWantedAssetFile file) fetch;

  /// How long to wait before each new try of a file the relay does not hold.
  final List<Duration> retryDelays;

  /// How long nothing is fetched after each failure to reach the relay, the last one repeating.
  final List<Duration> unreachableDelays;

  /// How long nothing is fetched after each failure to write, the last one repeating.
  final List<Duration> writeDelays;

  /// How many files are fetched at once.
  final int parallelism;

  /// How long to wait before reading again the files wanted when they could not be read.
  final Duration readRetryDelay;

  /// Called when a reading finds a file that was not wanted before.
  void Function()? onNewWanted;

  /// How long a burst of calls to [scheduleScan] is gathered into one reading.
  final Duration scanDelay;

  /// Get the current time.
  final DateTime Function() _now;

  /// The files the relay did not hand out, by path.
  final Map<String, _Absence> _absences = {};

  /// How many times each file failed for the relay or the disk, by path.
  final Map<String, int> _failures = {};

  /// The paths of the files of the last reading.
  Set<String> _wantedPaths = const {};

  /// When the files are due to be read again, the last reading having failed, or null.
  DateTime? _readRetryAt;

  /// The files waiting to be fetched, the first one first.
  final List<OcptWantedAssetFile> _queue = [];

  /// The fetches running, by path.
  final Map<String, Future<OcptAssetFetchOutcome>> _running = {};

  /// The fetches running, by digest, so that two files with the same bytes go one after the other.
  final Map<String, Future<OcptAssetFetchOutcome>> _runningDigests = {};

  /// Who waits for the queue to have nothing left to do.
  final List<Completer<void>> _idleWaiters = [];

  /// How many fetches the queue itself is running.
  int _active = 0;

  /// Why nothing is fetched for now, or null.
  _Pause? _pause;

  /// How many times the relay listed what it holds.
  int _listingCount = 0;

  /// What the relay listed last.
  Set<String> _listed = const {};

  /// The timer gathering the calls to [scheduleScan].
  Timer? _scanTimer;

  /// The timer that wakes the queue when a try is due.
  Timer? _retryTimer;

  /// The reading running, or null when none is.
  Future<void>? _scanRun;

  /// Whether another reading is due after the one running.
  bool _isScanQueued = false;

  /// Whether [stop] was called.
  bool _isStopped = false;

  /// Get the digests a listing of the relay could bring: those of the files it did not hold, and
  /// of the files being fetched.
  Set<String> get awaitedDigests => {
    for (final absence in _absences.values)
      if (!absence.isRefused) absence.digest,
    ..._runningDigests.keys,
  };

  /// Tell whether nothing is fetched because a file could not be written.
  bool get isWritePaused {
    final pause = _pause;

    return pause != null && pause.isWriteFailure && pause.until.isAfter(_now());
  }

  /// Tell whether nothing is running and nothing queued may start now.
  bool get _isIdle =>
      _active == 0 && (_queue.isEmpty || (_pause != null && _pause!.until.isAfter(_now())));

  /// Class constructor
  OcptAssetFetchQueue({
    required this.logger,
    required this.loadWanted,
    required this.fetch,
    required this.retryDelays,
    this.unreachableDelays = const [
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 15),
      Duration(seconds: 30),
      Duration(minutes: 1),
    ],
    this.writeDelays = const [
      Duration(seconds: 30),
      Duration(minutes: 1),
      Duration(minutes: 2),
      Duration(minutes: 5),
      Duration(minutes: 10),
    ],
    this.parallelism = 4,
    this.scanDelay = const Duration(milliseconds: 200),
    this.readRetryDelay = const Duration(seconds: 5),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// Read the files wanted shortly, once for all the calls made until then. A call never pushes a
  /// reading already due further back.
  void scheduleScan() {
    if (_isStopped) {
      return;
    }

    _scanTimer ??= Timer(scanDelay, () {
      _scanTimer = null;
      unawaited(scan());
    });
  }

  /// Read the files wanted and fetch those that may be. Asked for while a reading runs, one more
  /// runs after it.
  Future<void> scan() {
    final running = _scanRun;
    if (running != null) {
      _isScanQueued = true;

      return running;
    }

    return _scanRun = _readWanted();
  }

  /// [scan], then wait until nothing more can be fetched for now.
  Future<void> drain() async {
    await scan();
    if (_isStopped || _isIdle) {
      return;
    }

    final waiter = Completer<void>();
    _idleWaiters.add(waiter);
    await waiter.future;
  }

  /// Fetch [file] at once, whatever keeps the queue from it, joining a fetch of it that is running.
  Future<OcptAssetFetchOutcome> fetchNow(OcptWantedAssetFile file) async {
    final running = _running[file.path];
    if (running != null) {
      return running;
    }

    await _runningDigests[file.digest];
    _queue.removeWhere((queued) => queued.path == file.path);

    return _running[file.path] ?? _run(file, isProbe: false);
  }

  /// Take note that the relay holds [digests]: the files among them may be tried again at once, and
  /// the relay is reachable. A new connection ([isReconnection]) also tries again what was refused.
  /// Tell whether a file the relay did not hold is among them.
  bool onListing(Set<String> digests, {bool isReconnection = false}) {
    var hasBrought = false;
    _listingCount++;
    _listed = digests;
    if (_pause != null && !_pause!.isWriteFailure) {
      _pause = null;
    }
    for (final entry in _absences.entries.toList()) {
      final absence = entry.value;
      if (absence.isRefused) {
        if (isReconnection) {
          _absences.remove(entry.key);
        }
      } else if (digests.contains(absence.digest)) {
        hasBrought = true;
        _absences[entry.key] = _Absence(
          digest: absence.digest,
          attempts: absence.attempts,
          dueAt: _now(),
          isRefused: false,
        );
      }
    }
    scheduleScan();

    return hasBrought;
  }

  /// Fetch nothing more, and release the timers and whoever waits.
  void stop() {
    _isStopped = true;
    _scanTimer?.cancel();
    _scanTimer = null;
    _retryTimer?.cancel();
    _retryTimer = null;
    _queue.clear();
    _settleIdle();
  }

  /// Fill the queue from [loadWanted] until no other reading is asked for.
  Future<void> _readWanted() async {
    try {
      do {
        _isScanQueued = false;
        _readRetryAt = null;
        final wanted = await loadWanted();
        if (_isStopped) {
          break;
        }

        final paths = {for (final file in wanted) file.path};
        _absences.removeWhere((path, _) => !paths.contains(path));
        _failures.removeWhere((path, _) => !paths.contains(path));
        final hasNew = !_wantedPaths.containsAll(paths);
        _wantedPaths = paths;
        if (hasNew) {
          onNewWanted?.call();
        }
        final eligible = [
          for (final file in wanted)
            if (!_running.containsKey(file.path) && _isDue(file.path)) file,
        ];
        final pause = _pause;
        if (pause != null && !pause.until.isAfter(_now())) {
          pause.isWoken = true;
        }
        // Those that failed go last, so that one that always does holds none of the others back.
        final ranked = [
          for (final rank in OcptAssetFetchRank.values)
            ...eligible.where((file) => file.rank == rank),
        ];
        final counts = {for (final file in ranked) _failures[file.path] ?? 0}.toList()..sort();
        _queue
          ..clear()
          ..addAll([
            for (final count in counts)
              ...ranked.where((file) => (_failures[file.path] ?? 0) == count),
          ]);
        _pump();
      } while (_isScanQueued && !_isStopped);
      _armRetry();
    } catch (error, stackTrace) {
      logger.w('The files to fetch could not be read: ${error.runtimeType}', null, stackTrace);
      _readRetryAt = _now().add(readRetryDelay);
      _armRetry();
    } finally {
      _scanRun = null;
      _settleIdle();
    }
  }

  /// Tell whether the file at [path] may be asked for now.
  bool _isDue(String path) {
    final absence = _absences[path];
    if (absence == null) {
      return true;
    }

    final dueAt = absence.dueAt;

    return dueAt != null && !dueAt.isAfter(_now());
  }

  /// Start the queued files that may start: [parallelism] of them, or one once a pause is over.
  void _pump() {
    while (!_isStopped && _queue.isNotEmpty) {
      final pause = _pause;
      if (_active >= (pause == null ? parallelism : 1) ||
          (pause != null && pause.until.isAfter(_now()))) {
        break;
      }

      final index = _queue.indexWhere((file) => !_runningDigests.containsKey(file.digest));
      if (index < 0) {
        break;
      }

      final file = _queue.removeAt(index);
      _active++;
      unawaited(
        _run(file, isProbe: pause != null).whenComplete(() {
          _active--;
          _pump();
          _settleIdle();
        }),
      );
    }
  }

  /// Fetch [file] and settle what comes of it.
  Future<OcptAssetFetchOutcome> _run(OcptWantedAssetFile file, {required bool isProbe}) {
    final run = _fetchAndSettle(file, isProbe: isProbe);
    _running[file.path] = run;
    _runningDigests[file.digest] = run;

    return run.whenComplete(() {
      unawaited(_running.remove(file.path));
      unawaited(_runningDigests.remove(file.digest));
      _armRetry();
      // A file waiting for this one's bytes may start.
      scheduleMicrotask(_pump);
    });
  }

  /// Fetch [file] and note why it is not to be asked for again at once, when it is not.
  Future<OcptAssetFetchOutcome> _fetchAndSettle(
    OcptWantedAssetFile file, {
    required bool isProbe,
  }) async {
    final listingsBefore = _listingCount;
    OcptAssetFetchOutcome? outcome;
    try {
      outcome = await fetch(file);
    } catch (error, stackTrace) {
      logger.w('A file could not be fetched: ${error.runtimeType}', null, stackTrace);
    }

    switch (outcome) {
      case null:
        // The fetch threw: the file is planned again, so that it is not forgotten.
        final attempts = (_absences[file.path]?.attempts ?? 0) + 1;
        _absences[file.path] = _Absence(
          digest: file.digest,
          attempts: attempts,
          dueAt: _now().add(_delayOf(unreachableDelays, attempts - 1)),
          isRefused: false,
        );
      case OcptAssetFetchOutcome.arrived:
        _absences.remove(file.path);
        _failures.remove(file.path);
        _resume();
      case OcptAssetFetchOutcome.absent:
        // The relay answered, so it is reachable.
        if (_pause != null && !_pause!.isWriteFailure) {
          _resume();
        }
        _noteAbsence(
          file,
          isListedSince: _listingCount > listingsBefore && _listed.contains(file.digest),
        );
      case OcptAssetFetchOutcome.refused:
        _absences[file.path] = _Absence(
          digest: file.digest,
          attempts: (_absences[file.path]?.attempts ?? 0) + 1,
          dueAt: null,
          isRefused: true,
        );
      case OcptAssetFetchOutcome.unreachable:
        _failures[file.path] = (_failures[file.path] ?? 0) + 1;
        _raisePause(isWriteFailure: false, isProbe: isProbe);
      case OcptAssetFetchOutcome.writeFailed:
        _failures[file.path] = (_failures[file.path] ?? 0) + 1;
        _raisePause(isWriteFailure: true, isProbe: isProbe);
      case OcptAssetFetchOutcome.dropped:
        break;
    }

    return outcome ?? OcptAssetFetchOutcome.dropped;
  }

  /// Get the delay of [delays] for the failure number [step], the last one repeating.
  Duration _delayOf(List<Duration> delays, int step) =>
      delays[step < delays.length ? step : delays.length - 1];

  /// Plan the next try of [file], which the relay does not hold; at once when it listed it while
  /// it was being asked for ([isListedSince]).
  void _noteAbsence(OcptWantedAssetFile file, {required bool isListedSince}) {
    final attempts = (_absences[file.path]?.attempts ?? 0) + 1;
    final DateTime? dueAt;
    if (isListedSince) {
      dueAt = _now();
      scheduleScan();
    } else if (attempts <= retryDelays.length) {
      dueAt = _now().add(retryDelays[attempts - 1]);
    } else {
      dueAt = null;
    }

    _absences[file.path] = _Absence(
      digest: file.digest,
      attempts: attempts,
      dueAt: dueAt,
      isRefused: false,
    );
  }

  /// Stop fetching for a while. Fetches that were running together and fail together count as one
  /// failure: only the try made after a pause ([isProbe]), or a failure once the pause is over,
  /// makes the next one longer.
  void _raisePause({required bool isWriteFailure, required bool isProbe}) {
    final current = _pause;
    if (current != null &&
        !isProbe &&
        current.until.isAfter(_now()) &&
        (current.isWriteFailure || !isWriteFailure)) {
      return;
    }

    final delays = isWriteFailure ? writeDelays : unreachableDelays;
    final step = current == null || current.isWriteFailure != isWriteFailure ? 0 : current.step + 1;
    _pause = _Pause(
      isWriteFailure: isWriteFailure,
      step: step,
      until: _now().add(_delayOf(delays, step)),
    );
  }

  /// End the pause, if any, and read the files again, those that failed included.
  void _resume() {
    if (_pause == null) {
      return;
    }

    _pause = null;
    scheduleScan();
  }

  /// Set the timer to the next time a try is due. A time already past, whose file is neither
  /// queued nor being fetched, is due at once: a try must not be lost to a timer set again just
  /// after it fell due.
  void _armRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
    if (_isStopped) {
      return;
    }

    final held = {..._running.keys, for (final file in _queue) file.path};
    final pause = _pause;
    DateTime? next;
    for (final time in [
      if (pause != null && !pause.isWoken) pause.until,
      _readRetryAt,
      for (final MapEntry(key: path, value: absence) in _absences.entries)
        if (!held.contains(path)) absence.dueAt,
    ]) {
      if (time != null && (next == null || time.isBefore(next))) {
        next = time;
      }
    }
    if (next != null) {
      final delay = next.difference(_now());
      _retryTimer = Timer(delay.isNegative ? Duration.zero : delay, () {
        _retryTimer = null;
        unawaited(scan());
      });
    }
  }

  /// Release whoever waits in [drain] once nothing more can be fetched.
  void _settleIdle() {
    if (_idleWaiters.isEmpty || (!_isStopped && !_isIdle)) {
      return;
    }

    for (final waiter in _idleWaiters) {
      waiter.complete();
    }
    _idleWaiters.clear();
  }
}
