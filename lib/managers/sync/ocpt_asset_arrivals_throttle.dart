// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';

/// How long at least between two announcements of files that arrived.
const ocptAssetArrivalsInterval = Duration(seconds: 1);

/// What turns the files arriving one by one into announcements no closer than [interval], so that
/// the modes read their data again once for a burst of files and not once per file.
///
/// A file arriving after a quiet [interval] is told at once; the ones arriving meanwhile are told
/// together once it is over, so the last of a burst is always told.
class OcptAssetArrivalsThrottle {
  /// How long at least between two announcements.
  final Duration interval;

  /// What [stream] emits.
  final StreamController<Set<OcptAssetKind>> _arrivals = StreamController.broadcast();

  /// The kinds of the files arrived and not told yet.
  final Set<OcptAssetKind> _pending = {};

  /// The timer that runs while nothing may be told, or null.
  Timer? _timer;

  /// Emit the kinds of the files arrived since the previous emission.
  Stream<Set<OcptAssetKind>> get stream => _arrivals.stream;

  /// Class constructor
  OcptAssetArrivalsThrottle({this.interval = ocptAssetArrivalsInterval});

  /// Note that a file of [kind] arrived.
  void add(OcptAssetKind kind) {
    _pending.add(kind);
    if (_timer == null) {
      _tell();
    }
  }

  /// Tell what waits at once.
  void flush() {
    _timer?.cancel();
    _timer = null;
    _tell();
  }

  /// Tell what waits, when anything does, and hold the next announcement back for [interval].
  void _tell() {
    if (_pending.isEmpty || _arrivals.isClosed) {
      return;
    }

    _arrivals.add(Set.of(_pending));
    _pending.clear();
    _timer = Timer(interval, () {
      _timer = null;
      _tell();
    });
  }

  /// Drop what waits and close [stream].
  Future<void> dispose() async {
    _timer?.cancel();
    _timer = null;
    await _arrivals.close();
  }
}
