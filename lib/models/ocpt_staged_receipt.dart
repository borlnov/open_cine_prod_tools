// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_owned_document.dart';

/// A receipt whose file is written beside the project and whose row is not written yet: what a
/// write holds between the two, so that no file is written while the database is held.
class OcptStagedReceipt extends Equatable {
  /// The id of the `assets` row to write, which the path of the file already holds.
  final String assetId;

  /// The document written.
  final OcptOwnedDocument document;

  /// Class constructor
  const OcptStagedReceipt({required this.assetId, required this.document});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [assetId, document];
}
