// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_texts.dart';

/// Run the tests of the words naming a step of a conflict's place.
void main() {
  /// Get the label of a shot step carrying [code] in the language [locale].
  Future<String> shotStep(Locale locale, String code) async => ocptConflictPlaceStepLabel(
    await Tr.load(locale),
    OcptPlaceStep(tableName: 'shots', rowId: 'shot-1', text: code),
  );

  test('an image shot keeps its Shot prefix', () async {
    expect(await shotStep(const Locale('en', 'GB'), '2/3'), 'Shot 2/3');
  });

  test('a sound-only take reads its sequence and its own rank, with no prefix', () async {
    expect(await shotStep(const Locale('en', 'GB'), '2/S1'), '2 · Sound only 1');
    expect(await shotStep(const Locale('fr'), '2/S1'), '2 · Son seul 1');
  });
}
