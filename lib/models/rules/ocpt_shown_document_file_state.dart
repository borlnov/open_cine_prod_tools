// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_file_state.dart';

/// Decide what is shown of the file of [asset], which [exists] on this device or not, when the
/// transfers say [fileState] of it.
///
/// A referenced file is there or missing: nothing brings it. For a file the project owns, the
/// transfers are believed, so that a file that just arrived shows; while they say nothing of it,
/// or still hold it missing while it is there, the disk decides.
OcptDocumentFileState ocptShownDocumentFileState({
  required OcptAssetRef asset,
  required OcptDocumentFileState? fileState,
  required bool exists,
}) {
  final onDisk = exists ? OcptDocumentFileState.onDevice : OcptDocumentFileState.missing;
  if (!ocptIsOwnedAssetPath(asset.path) || fileState == null) {
    return onDisk;
  }

  return fileState == OcptDocumentFileState.missing ? onDisk : fileState;
}
