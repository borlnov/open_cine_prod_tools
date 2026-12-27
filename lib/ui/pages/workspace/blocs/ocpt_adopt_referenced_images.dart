// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';

/// How long the open modes go at least between two reads during a run of copies.
const ocptAdoptedImagesReloadInterval = Duration(seconds: 5);

/// What the open modes are told once rows of pictures were written.
const _ocptAdoptedImagesChanges = OcptAppliedChanges(tableNames: {'assets'}, screenplayIds: {});

/// Copy the pictures the open project still references into files the app owns (see
/// [OcptProjectsManager.adoptReferencedImages]), send them to the other devices, and have the
/// open modes read again: at the end of the run, and at most once per [reloadInterval] along it.
/// The pictures copied since the previous time are sent then too, together, so that a run over many
/// of them does not make the other devices read once per picture.
///
/// What a project's opening and the restore of a version both ask for, without waiting for it: a
/// picture takes seconds to reduce. Answers what the run came to, once the copies are sent: a
/// failure is logged by the service, and what was copied before it is still sent and shown.
///
/// The sync manager is [syncManager], else the one the global manager registered, else none, which
/// is the case of a test that registers no manager: the copies are then made and nothing is told.
@useResult
Future<OcptDatabaseResult<List<String>>> ocptAdoptReferencedImages({
  required OcptProjectsManager projectsManager,
  OcptSyncManager? syncManager,
  Duration reloadInterval = ocptAdoptedImagesReloadInterval,
}) async {
  var manager = syncManager;
  final managers = AbsGlobalManager.instance?.managers;
  if (manager == null && managers != null && managers.isRegistered<OcptSyncManager>()) {
    manager = managers.get<OcptSyncManager>();
  }

  final sinceReload = Stopwatch()..start();
  // The assets copied since the last time they were told of.
  final unsent = <String>[];
  // The files go one group after the other, without holding the copies back.
  var sending = Future<void>.value();

  void tell() {
    manager?.announceLocalChanges(_ocptAdoptedImagesChanges);
    final sender = manager;
    if (sender != null) {
      final group = List.of(unsent);
      sending = sending.then((_) => sender.announceAssetsAdded(group));
    }
    unsent.clear();
    sinceReload.reset();
  }

  final adopted = await projectsManager.adoptReferencedImages(
    onAdopted: (assetId) {
      unsent.add(assetId);
      if (sinceReload.elapsed >= reloadInterval) {
        tell();
      }
    },
  );
  if (unsent.isNotEmpty) {
    tell();
  }

  await sending;

  return adopted;
}
