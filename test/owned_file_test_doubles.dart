// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/models/ocpt_owned_document.dart';

/// Build a reduced picture whose bytes are made of [name], so that two names give two pictures: the
/// services write the bytes as they are and never decode them.
OcptEncodedImage testOwnedImage(String name) {
  final image = Uint8List.fromList(utf8.encode("image of $name"));
  final thumbnail = Uint8List.fromList(utf8.encode("thumbnail of $name"));

  return OcptEncodedImage(
    imageBytes: image,
    thumbnailBytes: thumbnail,
    contentDigest: sha256.convert(image).toString(),
    thumbnailDigest: sha256.convert(thumbnail).toString(),
  );
}

/// Build a PDF document called [name], whose bytes are made of it.
OcptOwnedDocument testOwnedDocument(String name) {
  final bytes = Uint8List.fromList(utf8.encode("document $name"));

  return OcptOwnedDocument(
    bytes: bytes,
    contentDigest: sha256.convert(bytes).toString(),
    extension: "pdf",
    originalName: name,
  );
}
