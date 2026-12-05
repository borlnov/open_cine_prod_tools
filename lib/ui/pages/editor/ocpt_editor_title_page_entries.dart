// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:fountain_kit/fountain_kit.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_title_page_standard_keys.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/events/editor_document_event.dart';

/// A placeholder source range for the title-page entries built from a title-page change event's
/// fields: [FountainTitlePageWriter] only reads an entry's key and values, never its source range,
/// so this stands in without needing a real one.
const _placeholderTitlePageEntryRange = FountainSourceRange(
  startLine: 0,
  endLine: 0,
  startOffset: 0,
  endOffset: 0,
);

/// Build the title-page entries [event] describes, skipping every field left blank.
List<FountainTitlePageEntry> ocptTitlePageEntriesOf(OcptEditorTitlePageChangedEvent event) {
  final values = [
    event.title,
    event.credit,
    event.author,
    event.draftDate,
    event.contact,
    event.source,
  ];
  final fields = {
    for (var index = 0; index < ocptTitlePageStandardKeys.length; index++)
      ocptTitlePageStandardKeys[index]: values[index],
  };

  return [
    for (final field in fields.entries)
      if (field.value.trim().isNotEmpty)
        FountainTitlePageEntry(
          key: field.key,
          values: [field.value.trim()],
          sourceRange: _placeholderTitlePageEntryRange,
        ),
  ];
}
