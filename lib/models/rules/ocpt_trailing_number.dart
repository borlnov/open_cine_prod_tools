// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The last run of digits of a text: what a camera counts in its file names.
final _ocptTrailingNumber = RegExp(r'^(.*?)(\d+)$', dotAll: true);

/// Get the number [text] ends with ("C012" gives 12), or null when it does not end with a digit.
int? ocptTrailingNumberOf(String text) {
  final match = _ocptTrailingNumber.firstMatch(text);

  return match == null ? null : int.tryParse(match.group(2)!);
}

/// Get [text] with the number it ends with moved by [offset], keeping the zeros in front of it
/// ("C012" and 1 give "C013", "C009" and 1 give "C010") and never going below zero.
///
/// A text that does not end with a number is given back as it is: nothing is guessed.
String ocptShiftTrailingNumber(String text, int offset) {
  final match = _ocptTrailingNumber.firstMatch(text);
  final value = match == null ? null : int.tryParse(match.group(2)!);
  if (match == null || value == null) {
    return text;
  }

  final shifted = value + offset < 0 ? 0 : value + offset;

  return '${match.group(1)}${shifted.toString().padLeft(match.group(2)!.length, '0')}';
}

/// Get [text] with the number it ends with raised by one, keeping the zeros ("C012" gives "C013").
String ocptIncrementTrailingNumber(String text) => ocptShiftTrailingNumber(text, 1);

/// Get how far [to] is from [from] in the number each ends with, or null when either does not end
/// with one.
int? ocptTrailingNumberOffset({required String from, required String to}) {
  final before = ocptTrailingNumberOf(from);
  final after = ocptTrailingNumberOf(to);

  return before == null || after == null ? null : after - before;
}
