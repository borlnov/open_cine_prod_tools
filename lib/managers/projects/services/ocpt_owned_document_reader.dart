// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_file_digest.dart';
import 'package:open_cine_prod_tools/models/ocpt_owned_document.dart';
import 'package:open_cine_prod_tools/models/ocpt_owned_document_reading.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_document_spec.dart';

/// Reads a document the user picked, to copy it into the project as it is.
///
/// A file of a type the project takes none of, or heavier than [ocptOwnedDocumentMaxBytes], is not
/// loaded.
class OcptOwnedDocumentReader {
  /// Class constructor
  const OcptOwnedDocumentReader();

  /// Read [file], and tell what came of it.
  Future<OcptOwnedDocumentReading> read(XFile file) async {
    final originalName = file.name;
    final extension = ocptOwnedDocumentExtensionOf(originalName);
    if (extension == null) {
      return const OcptOwnedDocumentRefused();
    }

    OcptOwnedDocumentReading reading;
    try {
      // Asked before the file is loaded, and asked again of what was: it may have grown.
      if (await file.length() > ocptOwnedDocumentMaxBytes) {
        reading = const OcptOwnedDocumentTooLarge();
      } else {
        reading = await _readingOf(
          await file.readAsBytes(),
          extension: extension,
          originalName: originalName,
        );
      }
    } catch (_) {
      reading = const OcptOwnedDocumentUnreadable();
    }

    return reading;
  }

  /// Get the reading of the [bytes] loaded from a file.
  Future<OcptOwnedDocumentReading> _readingOf(
    Uint8List bytes, {
    required String extension,
    required String originalName,
  }) async => bytes.length > ocptOwnedDocumentMaxBytes
      ? const OcptOwnedDocumentTooLarge()
      : OcptOwnedDocumentRead(
          OcptOwnedDocument(
            bytes: bytes,
            contentDigest: await ocptFileDigestOf(bytes),
            extension: extension,
            originalName: originalName,
          ),
        );
}
