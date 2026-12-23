// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_script_word_block.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_fountain_line_display.dart';

/// Get the printed text of [block]: its words with the Fountain markers resolved away, in capitals
/// where the element prints so, and without the dual-dialogue `^`.
String ocptOnSetScriptPrintedOf(OcptScriptWordBlock block) {
  final text = ocptFountainWordDisplayRuns(block)
      .expand((runs) => runs)
      .map((run) => run.text)
      .join()
      .trim();

  return ocptFountainBlockPrintsUppercase(block) ? text.toUpperCase() : text;
}
