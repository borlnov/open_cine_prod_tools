// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

import 'package:open_cine_prod_tools/constants/ocpt_asset_file_types.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_document_spec.dart';

/// The most a readable file name weighs, its extension included: file systems stop at 255 bytes,
/// and a folder path comes before it.
const ocptReadableFileNameMaxBytes = 180;

/// What a name may not hold: the separators, what Windows refuses, the control characters and the
/// marks that reorder how a name reads.
final _forbidden = RegExp(
  r'[<>:"/\\|?*\x00-\x1F\x7F-\x9F\u00AD\u061C\u200B-\u200F\u2028-\u202E\u2060-\u2064\u2066-\u2069'
  r'\uFEFF\u{E0000}-\u{E007F}]',
  unicode: true,
);

/// The names Windows opens as a device rather than as a file, whatever follows their first dot.
final _device = RegExp(r'^(con|prn|aux|nul|com[0-9]|lpt[0-9]) *(\.|$)', caseSensitive: false);

/// What a name may not start or end with: a leading dot hides a file, and Windows drops a trailing
/// dot or space.
final _edges = RegExp(r'^[. ]+|[. ]+$');

/// An admitted extension ending a label, the trailing dots and spaces after it included.
final _ownExtension = RegExp(
  '\\.(${ocptDocumentFileExtensions.join('|')})[. ]*\$',
  caseSensitive: false,
);

/// Get the name under which the file at [localPath] is handed to the system, made from [label],
/// or null when no safe name can be: the file is then handed over under its own.
///
/// [label] is free text another device may have written, so nothing of it is used but the
/// characters a file name may hold. The extension is **always the one of [localPath]**, which has
/// to be one a project file may have (`ocptDocumentFileExtensions`): a label never decides what
/// opens the file.
String? ocptReadableFileName({required String label, required String localPath}) {
  final extension = ocptOwnedDocumentExtensionOf(localPath);
  if (extension == null) {
    return null;
  }

  // A label that is a file name brings its own extension, which the file's replaces: taken out
  // before the edges are trimmed, so that a name that is only an extension leaves nothing.
  // Cut before anything is matched against it: some of the patterns are quadratic on a long run.
  final stem = _cut(
    label,
    ocptReadableFileNameMaxBytes,
  ).replaceAll(_forbidden, '_').replaceFirst(_ownExtension, '');
  var name = stem.replaceAll(_edges, '');
  name = _cut(name, ocptReadableFileNameMaxBytes - extension.length - 1).replaceAll(_edges, '');
  if (name.isEmpty) {
    return null;
  }
  if (_device.hasMatch(name)) {
    name = '_$name';
  }

  return '$name.$extension';
}

/// Get [text] cut, between two characters, so that it weighs [maxBytes] at most.
String _cut(String text, int maxBytes) {
  final kept = StringBuffer();
  var bytes = 0;
  for (final rune in text.runes) {
    final character = String.fromCharCode(rune);
    bytes += utf8.encode(character).length;
    if (bytes > maxBytes) {
      break;
    }
    kept.write(character);
  }

  return kept.toString();
}
