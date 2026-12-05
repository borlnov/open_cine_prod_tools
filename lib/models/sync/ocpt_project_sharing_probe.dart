// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_sharing.dart';

/// What a read-only look at a project file found about how it is shared.
class OcptProjectSharingProbe extends Equatable {
  /// The answer for a file that is not shared, missing or unreadable.
  static const notShared = OcptProjectSharingProbe(sharing: OcptProjectSharing.none);

  /// How the project is shared.
  final OcptProjectSharing sharing;

  /// The project's id on its relay (the one `OcptRelayHostManager.hostedProjectId` reports while
  /// the project is hosted), or null when the project is not shared.
  final String? relayProjectId;

  /// Class constructor
  const OcptProjectSharingProbe({required this.sharing, this.relayProjectId});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [sharing, relayProjectId];
}
