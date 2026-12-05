// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:typed_data';

/// The JSON key a blob's base64 text is nested under.
const _blobKey = 'blobBase64';

/// Get [value], a raw SQL cell value (an `int`, a `double`, a `String`, a [Uint8List] or null), as
/// the JSON text that stores it without loss: a date, an enum name, a number and a reference come
/// back as what they were, which a bare string could not promise.
String ocptEncodeFieldValue(Object? value) =>
    jsonEncode(value is Uint8List ? {_blobKey: base64Encode(value)} : value);

/// Get the raw SQL cell value the JSON text [encoded] stands for: the inverse of
/// [ocptEncodeFieldValue]. A text that is not JSON is read as the string it is.
Object? ocptDecodeFieldValue(String encoded) {
  Object? value;
  try {
    final json = jsonDecode(encoded);
    value = json is Map<String, dynamic> && json.length == 1 && json.containsKey(_blobKey)
        ? base64Decode(json[_blobKey] as String)
        : json;
  } on FormatException {
    value = encoded;
  }

  return value;
}

/// Tell whether the raw SQL cell values [a] and [b] are the same value: a blob by its bytes, and a
/// boolean and the integer SQLite stores it as alike.
bool ocptSameFieldValue(Object? a, Object? b) {
  if (a is Uint8List && b is Uint8List) {
    return a.length == b.length && Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);
  }

  return (a is bool ? (a ? 1 : 0) : a) == (b is bool ? (b ? 1 : 0) : b);
}

/// Get [values] (raw SQL cell values by column name) as one JSON text, each value tagged like
/// [ocptEncodeFieldValue] does, in column order.
String ocptEncodeFieldValues(Map<String, Object?> values) => jsonEncode({
  for (final name in (values.keys.toList()..sort()))
    name: jsonDecode(ocptEncodeFieldValue(values[name])),
});

/// Get the raw SQL cell values by column name the JSON text [encoded] stands for: the inverse of
/// [ocptEncodeFieldValues]. A text that is not such an object is read as no value.
Map<String, Object?> ocptDecodeFieldValues(String encoded) {
  Object? json;
  try {
    json = jsonDecode(encoded);
  } on FormatException {
    json = null;
  }

  return json is Map<String, dynamic>
      ? {for (final entry in json.entries) entry.key: ocptDecodeFieldValue(jsonEncode(entry.value))}
      : const {};
}
