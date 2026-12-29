// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:crypto/crypto.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_package_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_package_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_status.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

/// Turn an open project into snapshot bytes and back, the one piece
/// `OcptRemoteStorage.uploadSnapshot`/`fetchLatestSnapshot` need before either can actually be
/// called: the join flow, the first append to an empty relay and a restore's publish all need a
/// project turned into bytes and back.
///
/// **The snapshot payload is the portable project package**, less the files of the owned assets
/// whose row carries a digest (the continuity photos, the storyboard images, the floor plan
/// underlays): a device that joins gets their rows and downloads the files by digest through its
/// own `OcptAssetTransferService`, so a snapshot stays the size of the data.
/// [OcptProjectPackageService]
/// already zips a project's `.ocpt` and every file it references into one archive somebody can
/// send — that archive *is* the opaque snapshot `OcptRemoteStorage` carries, so this service is
/// nothing but byte↔file plumbing around it over a scratch temporary directory: [buildSnapshot]
/// writes a package and reads it back as bytes, [applySnapshot] writes bytes to a package file and
/// unpacks it. Neither ever holds the project open through drift — [OcptProjectPackageService]
/// itself never does, for the reasons its own doc comment gives, and a snapshot is exactly as free
/// to be built from, or applied onto, a project at any schema version this build would otherwise
/// migrate.
class OcptSnapshotService extends AbsOcptService {
  /// The service reading and writing the portable package a snapshot's bytes actually are.
  final OcptProjectPackageService packageService;

  /// Get the directory the working directories of a build or an apply are created in.
  final Directory Function() _temporaryDirectory;

  /// Create a service using [packageService] to read and write the portable package a snapshot's
  /// bytes actually are.
  ///
  /// [temporaryDirectory] is injectable so a test can point the scratch files this service writes
  /// at a directory of its own choosing rather than the system's; it defaults to
  /// [Directory.systemTemp], which is what every caller outside a test wants.
  OcptSnapshotService({
    required super.logger,
    OcptProjectPackageService? packageService,
    Directory Function()? temporaryDirectory,
  }) : packageService =
           packageService ??
           OcptProjectPackageService(
             logger: logger.createAbsSubLogger(subCategory: 'project_package'),
           ),
       _temporaryDirectory = temporaryDirectory ?? _systemTempDirectory;

  /// Package the project at [projectFilePath] and return it as snapshot bytes, paired with the
  /// descriptor an `OcptRemoteStorage.uploadSnapshot` call carries alongside them.
  ///
  /// [projectName] and [appVersion] are handed in by the caller, exactly as
  /// [OcptProjectPackageService.writePackage] itself requires — this service reads the project
  /// file for its rows, never for facts a manager already holds. [sequenceUpTo] is the caller's own
  /// concern too: the relay-assigned position this snapshot already reflects, normally the pushing
  /// replica's own delivery cursor at the moment it decides to publish.
  ///
  /// A snapshot is read by every device, so of the files named by an address only those [deviceId],
  /// this device's, may follow are in it, whether or not the project is paired yet.
  ///
  /// The descriptor's [OcptSnapshotDescriptor.snapshotId] is a fresh UUID (this is a new, distinct
  /// snapshot even when its content happens to match a previous one byte for byte), its
  /// [OcptSnapshotDescriptor.byteLength] is the returned bytes' own length, and its
  /// [OcptSnapshotDescriptor.contentDigest] is their SHA-256 hex digest — the same digest
  /// [applySnapshot] verifies a downloaded snapshot against when handed a descriptor to check.
  ///
  /// Answers [OcptSnapshotStatus.packageFailed] when the underlying package write fails (see
  /// [OcptProjectPackageService.writePackage]'s own possible statuses) — there is no partial
  /// snapshot to hand back in that case, so the result then carries no value. Every scratch file
  /// this writes along the way is deleted before returning, success or failure alike.
  Future<ResultWithStatus<OcptSnapshotStatus, (OcptSnapshotDescriptor, Uint8List)>> buildSnapshot({
    required String projectFilePath,
    required String projectName,
    required String appVersion,
    required OcptSequenceNumber sequenceUpTo,
    required String deviceId,
    required OcptJoinedProjects joinedProjects,
    DateTime? exportedAt,
  }) async {
    final workingDirectory = await _temporaryDirectory().createTemp('ocpt_snapshot_build_');
    try {
      final packageFilePath = p.join(workingDirectory.path, 'snapshot.ocptz');

      final written = await packageService.writePackage(
        projectFilePath: projectFilePath,
        packageFilePath: packageFilePath,
        projectName: projectName,
        appVersion: appVersion,
        exportedAt: exportedAt ?? DateTime.now(),
        deviceId: deviceId,
        joinedProjects: joinedProjects,
        leavesOutDigestedFiles: true,
        restrictsAddresses: true,
      );
      if (written.status != OcptProjectPackageStatus.ok) {
        logger.e("A project could not be packaged into a snapshot: ${written.status.name}");
        return const ResultWithStatus(status: OcptSnapshotStatus.packageFailed);
      }

      final bytes = await File(packageFilePath).readAsBytes();
      final descriptor = OcptSnapshotDescriptor(
        snapshotId: const Uuid().v4(),
        sequenceUpTo: sequenceUpTo,
        byteLength: bytes.length,
        contentDigest: await _digestOf(bytes),
      );

      return ResultWithStatus(status: OcptSnapshotStatus.ok, value: (descriptor, bytes));
    } finally {
      await _deleteQuietly(workingDirectory);
    }
  }

  /// Materialise [bytes] as a new project under [parentDirectoryPath], and return the `.ocpt`
  /// path it landed at.
  ///
  /// [bytes] is written to a scratch package file and unpacked exactly as a colleague's `.ocptz`
  /// import would be ([OcptProjectPackageService.readPackage]), which is what states the new
  /// project's own folder name from the package's own manifest and refuses to overwrite an
  /// existing one.
  ///
  /// When [descriptor] is given, [bytes] is verified against its [OcptSnapshotDescriptor.
  /// contentDigest] before anything is unpacked — a mismatch answers
  /// [OcptSnapshotStatus.digestMismatch] rather than materialising a project nobody can trust was
  /// actually what the relay described. Passing no
  /// descriptor skips that check, for a caller that never had one to compare against.
  ///
  /// Answers [OcptSnapshotStatus.packageFailed] when the underlying package read fails (see
  /// [OcptProjectPackageService.readPackage]'s own possible statuses). Every scratch file this
  /// writes along the way is deleted before returning, success or failure alike.
  ///
  /// With [numberIfTaken], a folder already holding the project's name no longer fails the call:
  /// the snapshot lands in a numbered folder beside it, and the result's `extraInfo` is then the
  /// project file path the taken folder would have held (see
  /// [OcptProjectPackageService.readPackage]).
  ///
  /// [onDestination] is handed the project file path before anything is written there, and can
  /// give the call up, and [writtenPaths] is filled with every path written (see
  /// [OcptProjectPackageService.readPackage]).
  Future<ResultWithStatus<OcptSnapshotStatus, String>> applySnapshot({
    required Uint8List bytes,
    required String parentDirectoryPath,
    OcptSnapshotDescriptor? descriptor,
    bool numberIfTaken = false,
    Future<bool> Function(String projectFilePath)? onDestination,
    List<String>? writtenPaths,
  }) async {
    if (descriptor != null) {
      final actualDigest = sha256.convert(bytes).toString();
      if (actualDigest != descriptor.contentDigest) {
        logger.e("A snapshot does not match its own content digest");
        return const ResultWithStatus(status: OcptSnapshotStatus.digestMismatch);
      }
    }

    final workingDirectory = await _temporaryDirectory().createTemp('ocpt_snapshot_apply_');
    try {
      final packageFilePath = p.join(workingDirectory.path, 'snapshot.ocptz');
      await File(packageFilePath).writeAsBytes(bytes);

      final read = await packageService.readPackage(
        packageFilePath: packageFilePath,
        parentDirectoryPath: parentDirectoryPath,
        numberIfTaken: numberIfTaken,
        onDestination: onDestination,
        writtenPaths: writtenPaths,
      );
      if (read.status != OcptProjectPackageStatus.ok) {
        logger.e("A snapshot could not be materialised: ${read.status.name}");
        return const ResultWithStatus(status: OcptSnapshotStatus.packageFailed);
      }

      return ResultWithStatus(
        status: OcptSnapshotStatus.ok,
        value: read.value!.projectFilePath,
        extraInfo: read.value!.takenProjectFilePath,
      );
    } finally {
      await _deleteQuietly(workingDirectory);
    }
  }

  /// Delete [directory] and everything under it, reporting a failure without raising it.
  ///
  /// This runs in a `finally`, where throwing would replace whatever actually went wrong with a
  /// complaint about a temporary folder — [OcptProjectPackageService]'s own equivalent does the
  /// same, for the same reason.
  Future<void> _deleteQuietly(Directory directory) async {
    if (!directory.existsSync()) {
      return;
    }

    try {
      await directory.delete(recursive: true);
    } catch (error, stackTrace) {
      logger.w(
        "A temporary snapshot folder can't be deleted: "
        "${error.runtimeType}",
        null,
        stackTrace,
      );
    }
  }

  /// Get the system temporary directory, used when no other is given.
  static Directory _systemTempDirectory() => Directory.systemTemp;

  /// Get the SHA-256 of [bytes], computed in an isolate: a copy of some tens of megabytes would
  /// hold the interface. A static method, so that the closure sent there holds [bytes] alone.
  static Future<String> _digestOf(Uint8List bytes) =>
      Isolate.run(() => sha256.convert(bytes).toString());
}
