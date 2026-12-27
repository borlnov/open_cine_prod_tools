// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_fetch_queue.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_wanted_asset_file.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_fetch_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_fetch_rank.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';

/// Make the file called [name], fetched with [rank].
OcptWantedAssetFile _file(String name, {OcptAssetFetchRank rank = OcptAssetFetchRank.ahead}) =>
    OcptWantedAssetFile(
      path: name,
      digest: 'digest of $name',
      kind: OcptAssetKind.storyboardPanelImage,
      rank: rank,
    );

/// A relay and a disk as the queue sees them.
class _Files {
  /// The files wanted and missing, in the order read.
  final List<OcptWantedAssetFile> missing = [];

  /// What a fetch of each file answers, [otherwise] for the others.
  final Map<String, OcptAssetFetchOutcome> outcomes = {};

  /// What a fetch answers by default.
  OcptAssetFetchOutcome otherwise = OcptAssetFetchOutcome.arrived;

  /// The files asked for, in order.
  final List<String> asked = [];

  /// How many times the missing files were read.
  int reads = 0;

  /// The files whose fetch throws.
  final Set<String> throwing = {};

  /// How many of the next readings throw.
  int failingReads = 0;

  /// Read the missing files.
  Future<List<OcptWantedAssetFile>> load() async {
    reads++;
    if (failingReads > 0) {
      failingReads--;
      throw StateError('the project could not be read');
    }

    return List.of(missing);
  }

  /// Answer a fetch of [file].
  Future<OcptAssetFetchOutcome> fetch(OcptWantedAssetFile file) async {
    asked.add(file.path);
    if (throwing.contains(file.path)) {
      throw StateError('the fetch broke');
    }
    final outcome = outcomes[file.path] ?? otherwise;
    if (outcome == OcptAssetFetchOutcome.arrived) {
      missing.removeWhere((wanted) => wanted.path == file.path);
    }

    return outcome;
  }
}

/// Run the tests of [OcptAssetFetchQueue], on the test's own clock.
void main() {
  late _Files files;
  late OcptAssetFetchQueue queue;

  /// How far the queue's clock runs ahead of its timers, as a busy device's does.
  var lag = Duration.zero;

  /// Create the queue, run it on the clock of [tester] and read the missing files once.
  Future<void> start(WidgetTester tester) async {
    queue = OcptAssetFetchQueue(
      logger: const SilentLogger(),
      loadWanted: files.load,
      fetch: files.fetch,
      retryDelays: const [Duration(seconds: 2), Duration(seconds: 5), Duration(seconds: 15)],
      now: () => tester.binding.clock.now().add(lag),
    );
    unawaited(queue.scan());
    await tester.pump();
  }

  /// Let [time] pass, a second at a time.
  Future<void> wait(WidgetTester tester, Duration time) async {
    for (var second = 0; second < time.inSeconds; second++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  setUp(() {
    files = _Files();
    lag = Duration.zero;
  });

  testWidgets('a try that falls due while another file settles is not lost', (tester) async {
    files
      ..missing.add(_file('a'))
      ..otherwise = OcptAssetFetchOutcome.absent;
    await start(tester);

    // The clock passes the time of the try before its timer runs, and another file settles.
    lag = const Duration(seconds: 3);
    await queue.fetchNow(_file('b'));
    await wait(tester, const Duration(seconds: 1));

    expect(files.asked.where((path) => path == 'a'), hasLength(2));
    queue.stop();
  });

  testWidgets('a full disk is tried one file at a time, less and less often', (tester) async {
    files
      ..missing.addAll([for (var i = 0; i < 20; i++) _file('f$i')])
      ..otherwise = OcptAssetFetchOutcome.writeFailed;
    await start(tester);

    expect(files.asked, hasLength(4));
    await wait(tester, const Duration(hours: 1));
    // Four at first, then after 30 s, 1, 2, 5 minutes and every 10: nine tries in an hour.
    expect(files.asked, hasLength(4 + 9));

    files.otherwise = OcptAssetFetchOutcome.arrived;
    await wait(tester, const Duration(minutes: 10));
    expect(files.missing, isEmpty);
    queue.stop();
  });

  testWidgets('new files read during a pause are not fetched', (tester) async {
    files
      ..missing.add(_file('a'))
      ..otherwise = OcptAssetFetchOutcome.writeFailed;
    await start(tester);

    for (var i = 0; i < 10; i++) {
      files.missing.add(_file('n$i'));
      queue.scheduleScan();
      await wait(tester, const Duration(seconds: 2));
    }

    expect(files.asked, ['a']);
    queue.stop();
  });

  testWidgets('a relay out of reach is tried again alone, and a listing ends the wait', (
    tester,
  ) async {
    files
      ..missing.addAll([for (var i = 0; i < 20; i++) _file('f$i')])
      ..otherwise = OcptAssetFetchOutcome.unreachable;
    await start(tester);

    await wait(tester, const Duration(seconds: 10));
    // Four at first, then after 2 s and 5 s more.
    expect(files.asked, hasLength(6));

    files.otherwise = OcptAssetFetchOutcome.arrived;
    queue.onListing({for (final file in files.missing) file.digest});
    await wait(tester, const Duration(seconds: 1));
    expect(files.missing, isEmpty);
    queue.stop();
  });

  testWidgets('the files the relay lacks share one timer, then wait to be listed', (tester) async {
    files
      ..missing.addAll([for (var i = 0; i < 300; i++) _file('f$i')])
      ..otherwise = OcptAssetFetchOutcome.absent;
    await start(tester);

    await wait(tester, const Duration(minutes: 10));

    expect(files.asked, hasLength(4 * 300));
    // The first reading, then one for each of the three delays.
    expect(files.reads, 4);

    files.otherwise = OcptAssetFetchOutcome.arrived;
    queue.onListing({'digest of f7'});
    await wait(tester, const Duration(seconds: 1));
    expect(files.asked, hasLength(4 * 300 + 1));
    expect(files.asked.last, 'f7');
    queue.stop();
  });

  testWidgets('a file that can never be written does not hold the others back', (tester) async {
    files
      ..missing.addAll([for (var i = 0; i < 6; i++) _file('f$i')])
      ..outcomes['f0'] = OcptAssetFetchOutcome.writeFailed;
    files.otherwise = OcptAssetFetchOutcome.writeFailed;
    await start(tester);

    // The disk takes every file but the first one again.
    files.otherwise = OcptAssetFetchOutcome.arrived;
    await wait(tester, const Duration(minutes: 2));

    expect(files.missing.map((file) => file.path), ['f0']);
    queue.stop();
  });

  testWidgets('a fetch that throws is planned again', (tester) async {
    files
      ..missing.add(_file('a'))
      ..throwing.add('a');
    await start(tester);

    files.throwing.clear();
    await wait(tester, const Duration(seconds: 5));

    expect(files.missing, isEmpty);
    queue.stop();
  });

  testWidgets('a request failing once a pause is over is planned again', (tester) async {
    files
      ..missing.add(_file('a'))
      ..otherwise = OcptAssetFetchOutcome.unreachable;
    await start(tester);
    // The pause is over, its one try finds nothing left to read.
    files.missing.clear();
    await wait(tester, const Duration(seconds: 3));

    files.missing.add(_file('b'));
    await queue.fetchNow(_file('b'));
    files.otherwise = OcptAssetFetchOutcome.arrived;
    await wait(tester, const Duration(minutes: 2));

    expect(files.missing, isEmpty);
    queue.stop();
  });

  testWidgets('a reading that fails is made again', (tester) async {
    files
      ..missing.add(_file('a'))
      ..failingReads = 1;
    await start(tester);

    await wait(tester, const Duration(seconds: 10));

    expect(files.missing, isEmpty);
    queue.stop();
  });

  testWidgets('thumbnails go first, then the images asked for, then the others', (tester) async {
    files.missing.addAll([
      for (var i = 0; i < 6; i++) _file('ahead$i'),
      _file('asked', rank: OcptAssetFetchRank.asked),
      _file('thumbnail', rank: OcptAssetFetchRank.thumbnail),
    ]);
    await start(tester);
    await wait(tester, const Duration(seconds: 1));

    expect(files.asked.take(2), ['thumbnail', 'asked']);
    queue.stop();
  });

  testWidgets('calls made one after another do not push the reading back', (tester) async {
    await start(tester);
    files.missing.add(_file('a'));

    for (var i = 0; i < 10; i++) {
      queue.scheduleScan();
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(files.asked, ['a']);
    await wait(tester, const Duration(seconds: 1));
    queue.stop();
  });
}
