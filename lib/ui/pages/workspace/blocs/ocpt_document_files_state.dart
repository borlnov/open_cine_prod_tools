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

  /// Copy this state with where each file stands read as [files], while files are being
  /// transferred when [isTransferring] is true. What failed while nothing was transferring says
  /// nothing of the transfers that just started, and is dropped.
  OcptDocumentFilesState copyWithRead({
    required Map<String, OcptDocumentFileState> files,
    required bool isTransferring,
  }) => copyWith(
    files: files,
    isTransferring: isTransferring,
    failedDownloadIds: isTransferring && !this.isTransferring ? const {} : null,
  );

  /// Copy this state with the download of [assetId] asked for, and what had failed of it dropped.
  OcptDocumentFilesState copyWithDownloadRequested({required String assetId}) => copyWith(
    requestedIds: {...requestedIds, assetId},
    failedDownloadIds: {...failedDownloadIds}..remove(assetId),
    failedOpenIds: {...failedOpenIds}..remove(assetId),
  );

  /// Copy this state with the download of [assetId] answered, without the file when [hasFailed] is
  /// true.
  OcptDocumentFilesState copyWithDownloadAnswered({
    required String assetId,
    required bool hasFailed,
  }) => copyWith(
    requestedIds: {...requestedIds}..remove(assetId),
    failedDownloadIds: hasFailed ? {...failedDownloadIds, assetId} : null,
  );

  /// Copy this state with the file of [assetId] that could not be opened.
  OcptDocumentFilesState copyWithOpenFailure({required String assetId}) =>
      copyWith(failedOpenIds: {...failedOpenIds, assetId});

  /// Copy this state with nothing said of a failure to open the file of [assetId].
  OcptDocumentFilesState copyWithoutOpenFailure({required String assetId}) =>
      copyWith(failedOpenIds: {...failedOpenIds}..remove(assetId));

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
