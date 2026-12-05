// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';

/// Tell whether [encoded], a value a conflict kept (JSON, as `ocptEncodeFieldValue` writes it), is
/// the id of one of the people of [erasedPersonIds]: a reference to them, which is all a value of a
/// column that merely links a person ever says.
bool ocptValueIsErasedPerson(String encoded, Set<String> erasedPersonIds) {
  final value = ocptDecodeFieldValue(encoded);

  return value is String && erasedPersonIds.contains(value);
}

/// Get [encoded], the edited values of an edit-versus-delete conflict (`ocptEncodeFieldValues`),
/// without the entries that are the id of a person of [erasedPersonIds], or null when no entry is.
///
/// The conflict is about another row (a location, an element, a role) whose other columns say
/// nothing of the person: only the entry that names them is taken out.
String? ocptWithoutErasedEntries(String encoded, Set<String> erasedPersonIds) {
  final values = ocptDecodeFieldValues(encoded);
  final kept = {
    for (final entry in values.entries)
      if (!(entry.value is String && erasedPersonIds.contains(entry.value))) entry.key: entry.value,
  };

  return kept.length == values.length ? null : ocptEncodeFieldValues(kept);
}
