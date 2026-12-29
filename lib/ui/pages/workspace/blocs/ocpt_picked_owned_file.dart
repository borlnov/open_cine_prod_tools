// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_file_selector_extension.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_document_reader.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/models/ocpt_owned_document.dart';
import 'package:open_cine_prod_tools/models/ocpt_owned_document_reading.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_image_spec.dart';
import 'package:open_cine_prod_tools/types/ocpt_owned_file_import_error.dart';

/// Show the native "open" dialog filtered to [allowedExtensions], under the filter name [label],
/// and return the file picked, or null when the user cancelled it, when it failed or when the file
/// was refused for its extension.
///
/// The selector is [fileSelectorManager], else the registered one, resolved only here since a view
/// that never picks a file needs none. With [isExtensionChecked] false, a file of another type is
/// returned too: a caller that reads it then tells the user why it is not taken.
Future<XFile?> ocptPickFile({
  required FileSelectorManager? fileSelectorManager,
  required List<String> allowedExtensions,
  required String label,
  bool isExtensionChecked = true,
}) async {
  final manager = fileSelectorManager ?? globalGetIt().get<FileSelectorManager>();

  final selection = await manager.openSelectorIgnoringCase(
    allowedExtensions: allowedExtensions,
    label: label,
    isExtensionReliable: isExtensionChecked,
  );

  return selection.status.isSuccess ? selection.value : null;
}

/// Reduce the picture [file] to the photo of a person, a location or an element, or answer why it
/// cannot be.
Future<({OcptEncodedImage? image, OcptOwnedFileImportError? error})> ocptReadPickedPhoto(
  XFile file, {
  required OcptOwnedImageEncoder encoder,
}) async {
  final image = await encoder.encodePickedPhoto(file, spec: OcptOwnedImageSpec.resourcePhoto);

  return (image: image, error: image == null ? OcptOwnedFileImportError.imageUnreadable : null);
}

/// Read the document [file] to be copied as it is, or answer why it cannot be.
Future<({OcptOwnedDocument? document, OcptOwnedFileImportError? error})> ocptReadPickedDocument(
  XFile file, {
  required OcptOwnedDocumentReader reader,
}) async => switch (await reader.read(file)) {
  OcptOwnedDocumentRead(:final document) => (document: document, error: null),
  OcptOwnedDocumentTooLarge() => (document: null, error: OcptOwnedFileImportError.documentTooLarge),
  OcptOwnedDocumentRefused() => (document: null, error: OcptOwnedFileImportError.documentRefused),
  OcptOwnedDocumentUnreadable() => (
    document: null,
    error: OcptOwnedFileImportError.documentUnreadable,
  ),
};
