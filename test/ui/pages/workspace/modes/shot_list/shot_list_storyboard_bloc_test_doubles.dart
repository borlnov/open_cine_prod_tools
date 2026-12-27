// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:typed_data';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';

import '../../../../../on_set_photo_test_doubles.dart';

/// The app language every projects manager built here is given, so a created project's own
/// screenplay language never depends on the machine the tests run on.
String testAppLanguageCode() => "en";

/// A sync manager that only records the assets it is asked to send.
class RecordingSyncManager extends Fake implements OcptSyncManager {
  /// The ids announced so far.
  final announcedIds = <String>[];

  /// Record [assetId] instead of sending its files.
  @override
  Future<void> announceAssetAdded(String assetId) async => announcedIds.add(assetId);

  /// The changes this replica announced so far.
  final localChanges = <OcptAppliedChanges>[];

  /// Record [changes] instead of publishing them.
  @override
  void announceLocalChanges(OcptAppliedChanges changes) => localChanges.add(changes);
}

/// A router manager whose [pop] only records that it was called: these bloc tests don't build a
/// real GoRouter for it to operate on.
class RecordingRouterManager extends OcptRouterManager {
  /// Completes when [pop] is called, so a test can wait for it.
  final _popCompleter = Completer<void>();

  /// Completes the moment [pop] is called.
  Future<void> get onPop => _popCompleter.future;

  /// Records the call instead of delegating to the (never initialized) GoRouter.
  @override
  void pop<Y extends Object?>([Y? result]) {
    if (!_popCompleter.isCompleted) {
      _popCompleter.complete();
    }
  }
}

/// A file selector manager answering the picker with a file of its own, so a test never opens a
/// native dialog: [pickedPath] is what the user is pretending to pick, and null is a
/// cancellation. Mirrors `OcptResourcesBloc`'s own test double,
/// `resources_bloc_test.dart`'s `StubFileSelectorManager`.
class StubFileSelectorManager extends FileSelectorManager {
  /// The path the next pick answers with, or null to answer as a cancelled dialog does.
  final String? pickedPath;

  /// The bytes the next pick holds, or null for a small picture.
  Uint8List? pickedBytes;

  /// Class constructor
  StubFileSelectorManager({required this.pickedPath, this.pickedBytes});

  /// Answers with [pickedPath] instead of opening the platform's own dialog.
  @override
  Future<ResultWithBoolStatus<XFile>> openSelector({
    required List<String> allowedExtensions,
    required String label,
    bool strictOnExtensions = true,
  }) async {
    final pickedPath = this.pickedPath;
    if (pickedPath == null) {
      return const ResultWithBoolStatus(status: BoolResultStatus.error);
    }

    return ResultWithBoolStatus(
      status: BoolResultStatus.success,
      value: XFile.fromData(pickedBytes ?? testPngBytes(), path: pickedPath),
    );
  }
}
