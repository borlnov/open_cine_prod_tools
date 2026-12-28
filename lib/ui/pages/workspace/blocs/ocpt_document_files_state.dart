// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_file_state.dart';

/// The state of `OcptDocumentFilesBloc`: where the file of each document and receipt stands, and
/// what was asked of it.
class OcptDocumentFilesState extends BlocStateForMixin<OcptDocumentFilesState> {
  /// Where each file the project owns stands, by asset id.
  final Map<String, OcptDocumentFileState> files;

  /// The ids of the assets whose download was asked for and has not answered.
  final Set<String> requestedIds;

  /// The ids of the assets whose last download did not bring the file.
  final Set<String> failedDownloadIds;

  /// Whether files were being transferred at the last read.
  final bool isTransferring;

  /// The ids of the assets whose file could not be opened last time.
  final Set<String> failedOpenIds;

  /// Class constructor
  const OcptDocumentFilesState({
    required this.files,
    required this.requestedIds,
    required this.failedDownloadIds,
    this.isTransferring = false,
    required this.failedOpenIds,
  });

  /// Build the state of a bloc that has read nothing.
  const OcptDocumentFilesState.init()
    : files = const {},
      requestedIds = const {},
      failedDownloadIds = const {},
      isTransferring = false,
      failedOpenIds = const {};

  /// Get what is shown of the file of the asset [assetId], or null when nothing is known of it.
  OcptDocumentFileState? fileStateOf(String assetId) {
    if (requestedIds.contains(assetId)) {
      return OcptDocumentFileState.downloading;
    }

    final state = files[assetId];
    final hasFailed =
        state == OcptDocumentFileState.elsewhere && failedDownloadIds.contains(assetId);

    return hasFailed ? OcptDocumentFileState.unreachable : state;
  }

  /// Copy this state, replacing the given fields.
  @override
  OcptDocumentFilesState copyWith({
    Map<String, OcptDocumentFileState>? files,
    Set<String>? requestedIds,
    Set<String>? failedDownloadIds,
    bool? isTransferring,
    Set<String>? failedOpenIds,
  }) => OcptDocumentFilesState(
    files: files ?? this.files,
    requestedIds: requestedIds ?? this.requestedIds,
    failedDownloadIds: failedDownloadIds ?? this.failedDownloadIds,
    isTransferring: isTransferring ?? this.isTransferring,
    failedOpenIds: failedOpenIds ?? this.failedOpenIds,
  );

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    files,
    requestedIds,
    failedDownloadIds,
    isTransferring,
    failedOpenIds,
  ];
}
