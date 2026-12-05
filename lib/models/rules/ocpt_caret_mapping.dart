// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Get where the character offset [offset] of the text [from] lands in the text [to], which
/// replaced it: what keeps a caret where it was when a text arrives from another replica while
/// someone is writing.
///
/// The two texts are compared by their common beginning and their common ending. A caret in the
/// beginning or in the ending follows it (the ending moves with the change of length), and one in
/// the part that changed goes to its start. The answer is always a valid offset of [to].
int ocptMapCaretOffset({required String from, required String to, required int offset}) {
  final clamped = offset.clamp(0, from.length);

  var prefix = 0;
  while (prefix < from.length && prefix < to.length && from[prefix] == to[prefix]) {
    prefix++;
  }

  var suffix = 0;
  while (suffix < from.length - prefix &&
      suffix < to.length - prefix &&
      from[from.length - 1 - suffix] == to[to.length - 1 - suffix]) {
    suffix++;
  }

  if (clamped <= prefix) {
    return clamped;
  }

  if (clamped >= from.length - suffix) {
    return (clamped + to.length - from.length).clamp(0, to.length);
  }

  return prefix;
}
