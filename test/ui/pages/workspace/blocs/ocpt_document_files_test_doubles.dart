// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:ui';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_document_opening_service.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_file_state.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_open_status.dart';

/// An open project whose database is never read by these tests.
// ignore: avoid_implementing_value_types, a double nothing compares
class DocumentFilesProject extends Fake implements OcptOpenProjectModel {
  /// The path of the project.
  @override
  String get path => '/tmp/movie.ocpt';

  /// The database of the project.
  @override
  OcptProjectDatabase get fileDatabase => DocumentFilesDatabase();
}

/// A database nothing reads.
class DocumentFilesDatabase extends Fake implements OcptProjectDatabase {}

/// A projects manager with one project open.
class DocumentFilesProjectsManager extends Fake implements OcptProjectsManager {
  /// The project open.
  @override
  final OcptOpenProjectModel currentProject = DocumentFilesProject();
}

/// A sync manager whose files stand as the test says.
class DocumentFilesSyncManager extends Fake implements OcptSyncManager {
  /// Where the files stand.
  Map<String, OcptDocumentFileState> files = {'d1': OcptDocumentFileState.elsewhere};

  /// What reading the states throws, or null.
  Error? readError;

  /// What the next request answers.
  Completer<OcptBlobStatus> request = Completer();

  /// Whether files are being transferred.
  @override
  bool isTransferringAssets = false;

  /// The ids asked for.
  final asked = <String>[];

  /// What announces that a transfer moved.
  // ignore: close_sinks, a test double that lives as long as its test
  final transfers = StreamController<void>.broadcast();

  /// What announces the files arriving.
  // ignore: close_sinks, a test double that lives as long as its test
  final arrivals = StreamController<Set<OcptAssetKind>>.broadcast();

  /// What announces the changes applied.
  // ignore: close_sinks, a test double that lives as long as its test
  final applied = StreamController<OcptAppliedChanges>.broadcast();

  /// Answer as the test says.
  @override
  Stream<void> get assetTransferChanges => transfers.stream;

  /// Answer as the test says.
  @override
  Stream<Set<OcptAssetKind>> get assetArrivals => arrivals.stream;

  /// Answer as the test says.
  @override
  Stream<OcptAppliedChanges> get appliedChanges => applied.stream;

  /// Answer as the test says.
  @override
  Future<Map<String, OcptDocumentFileState>> describeDocumentFiles({
    required OcptProjectDatabase database,
    required String projectFilePath,
  }) async {
    if (readError case final error?) {
      throw error;
    }

    return files;
  }

  /// Answer as the test says.
  @override
  Future<OcptBlobStatus> requestAssetImage(String assetId) {
    asked.add(assetId);

    return request.future;
  }
}

/// An opening service answering as the test says.
class DocumentFilesOpeningService extends OcptDocumentOpeningService {
  /// What the next opening answers.
  OcptDocumentOpenStatus answer = OcptDocumentOpenStatus.opened;

  /// The paths opened, with whether they are the project's own.
  final opened = <(String, bool)>[];

  /// Class constructor
  DocumentFilesOpeningService() : super(logger: const SilentLogger());

  /// Answer as the test says.
  @override
  Future<OcptDocumentOpenStatus> open({
    required String localPath,
    required String label,
    required bool isOwned,
    required bool isMobile,
    Rect? sharePositionOrigin,
  }) async {
    opened.add((localPath, isOwned));

    return answer;
  }
}
