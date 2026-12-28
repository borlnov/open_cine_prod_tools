// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';

/// The state of `OcptPhotoFilesBloc`: what moved of the files of the photos, and what was asked of
/// them.
class OcptPhotoFilesState extends BlocStateForMixin<OcptPhotoFilesState> {
  /// A number that moves each time files of photos may have arrived: whoever draws one looks
  /// again.
  final int revision;

  /// The ids of the assets whose image was asked for and has not answered.
  final Set<String> requestedIds;

  /// What the last request for the image of an asset met, by asset id, when it did not bring it.
  final Map<String, OcptBlobStatus> failures;

  /// Class constructor
  const OcptPhotoFilesState({
    required this.revision,
    required this.requestedIds,
    required this.failures,
  });

  /// Build the state of a bloc that has seen nothing.
  const OcptPhotoFilesState.init() : revision = 0, requestedIds = const {}, failures = const {};

  /// Copy this state, replacing the given fields.
  @override
  OcptPhotoFilesState copyWith({
    int? revision,
    Set<String>? requestedIds,
    Map<String, OcptBlobStatus>? failures,
  }) => OcptPhotoFilesState(
    revision: revision ?? this.revision,
    requestedIds: requestedIds ?? this.requestedIds,
    failures: failures ?? this.failures,
  );

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [...super.props, revision, requestedIds, failures];
}
