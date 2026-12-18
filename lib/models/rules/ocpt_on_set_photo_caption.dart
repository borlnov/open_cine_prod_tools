// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What separates the parts of the caption of a photo.
const ocptOnSetPhotoCaptionSeparator = ' · ';

/// Get the one line written under the thumbnail of an on-set photo: the [characterName] it shows
/// when it names one, then what it is about ([subject]: the code of its shot, or its sequence),
/// then the caption the person typed ([label]) when there is one. A part that is empty or null is
/// left out, and the line is empty when nothing is left.
String ocptOnSetPhotoCaption({String? characterName, String? subject, String label = ''}) {
  final parts = [
    for (final part in [characterName, subject, label.trim()])
      if (part != null && part.trim().isNotEmpty) part.trim(),
  ];

  return parts.join(ocptOnSetPhotoCaptionSeparator);
}
