// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:ui';

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';

/// An event of `OcptDocumentFilesBloc`.
sealed class OcptDocumentFilesEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptDocumentFilesEvent();
}

/// Request to read again where the files of the documents stand.
class OcptDocumentFilesRefreshedEvent extends OcptDocumentFilesEvent {
  /// Class constructor
  const OcptDocumentFilesRefreshedEvent();
}

/// Request to download the file of one document or receipt.
class OcptDocumentFileDownloadRequestedEvent extends OcptDocumentFilesEvent {
  /// The id of the asset.
  final String assetId;

  /// Class constructor
  const OcptDocumentFileDownloadRequestedEvent({required this.assetId});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [...super.props, assetId];
}

/// Request to hand the file of one document or receipt to the system.
class OcptDocumentFileOpenRequestedEvent extends OcptDocumentFilesEvent {
  /// The asset whose file is opened.
  final OcptAssetRef asset;

  /// Where the share sheet of a tablet is anchored, or null.
  final Rect? sharePositionOrigin;

  /// Class constructor
  const OcptDocumentFileOpenRequestedEvent({required this.asset, this.sharePositionOrigin});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [...super.props, asset, sharePositionOrigin];
}
