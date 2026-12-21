// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_dart_utility/act_dart_utility.dart';

/// Tell whether the file named [fileName] ends with one of [allowedExtensions], without caring
/// about the case: a camera names its photos `P1050262.JPG`, which is the very file a `jpg` filter
/// is there to let through.
///
/// [allowedExtensions] hold no leading dot, as the file selector's own filter does. A name with no
/// extension is never allowed, and only the last dot of a dotted name counts (`a.b.JPG` is a
/// `jpg`).
bool ocptHasAllowedFileExtension(String fileName, List<String> allowedExtensions) {
  final extension = PathUtility.extensionWithoutDot(fileName).toLowerCase();
  if (extension.isEmpty) {
    return false;
  }

  return allowedExtensions.any((allowed) => allowed.toLowerCase() == extension);
}
