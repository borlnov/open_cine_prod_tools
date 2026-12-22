// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';

/// The most lenses [ocptKnownLenses] proposes.
const ocptKnownLensesLimit = 8;

/// Get [lens] with its spaces and its case dropped, so that `35 mm` and `35MM` are one lens.
String _ocptLensKey(String lens) => lens.replaceAll(RegExp(r'\s+'), '').toLowerCase();

/// Tell whether the lens mounted differs from the one the shot list planned: false when either is
/// empty, since there is then nothing to compare, and case and spaces do not count.
bool ocptLensDiffers(String planned, String mounted) {
  final plannedKey = _ocptLensKey(planned);
  final mountedKey = _ocptLensKey(mounted);

  return plannedKey.isNotEmpty && mountedKey.isNotEmpty && plannedKey != mountedKey;
}

/// Get the lenses the project already knows, to propose them again: the distinct non-empty lenses
/// mounted on [lines], the most used first, then the ones planned on [shots] that are not yet
/// among them, at most [ocptKnownLensesLimit].
///
/// Two lenses that differ by case or spaces only are one: the first spelling met is kept.
List<String> ocptKnownLenses({
  required Iterable<OcptTakeMedia> lines,
  required Iterable<OcptShot> shots,
}) {
  final counts = <String, int>{};
  final spelling = <String, String>{};
  for (final line in lines) {
    final lens = line.lens.trim();
    final key = _ocptLensKey(lens);
    if (key.isEmpty) {
      continue;
    }
    spelling.putIfAbsent(key, () => lens);
    counts[key] = (counts[key] ?? 0) + 1;
  }

  final mounted = counts.keys.toList()
    ..sort((a, b) {
      final byCount = counts[b]!.compareTo(counts[a]!);

      return byCount != 0 ? byCount : spelling[a]!.compareTo(spelling[b]!);
    });
  final known = [for (final key in mounted) spelling[key]!];
  final keys = {...mounted};
  for (final shot in shots) {
    final lens = shot.lens.trim();
    final key = _ocptLensKey(lens);
    if (key.isNotEmpty && keys.add(key)) {
      known.add(lens);
    }
  }

  return known.take(ocptKnownLensesLimit).toList();
}
