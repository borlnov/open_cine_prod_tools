// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';

/// Get the elements of [elements] that can be chosen as a camera body: the camera elements not yet
/// returned, and the one [mountedElementId] names whatever it has become. Those already the body of
/// one of [lines] come first, then each group goes by name.
List<OcptElement> ocptCameraBodyChoicesOf({
  required Iterable<OcptElement> elements,
  required Iterable<OcptTakeMedia> lines,
  required String? mountedElementId,
}) {
  final used = {for (final line in lines) ?line.elementId};
  int rankOf(OcptElement element) => used.contains(element.id) ? 0 : 1;

  return [
    for (final element in elements)
      if (element.id == mountedElementId ||
          (element.category == OcptElementCategory.camera && !element.isReturned))
        element,
  ]..sort((a, b) {
    final byRank = rankOf(a).compareTo(rankOf(b));
    if (byRank != 0) {
      return byRank;
    }
    final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    if (byName != 0) {
      return byName;
    }
    final byCode = a.code.compareTo(b.code);

    return byCode != 0 ? byCode : a.id.compareTo(b.id);
  });
}

/// Get the camera element of [elements] already called [name], case and surrounding spaces aside,
/// or null when none is. One that was not returned wins over one that was.
OcptElement? ocptCameraBodyCalled(Iterable<OcptElement> elements, String name) {
  String keyOf(String text) => text.trim().toLowerCase();
  final key = keyOf(name);
  final matches = [
    for (final element in elements)
      if (element.category == OcptElementCategory.camera && keyOf(element.name) == key) element,
  ];

  return matches.where((element) => !element.isReturned).firstOrNull ?? matches.firstOrNull;
}
