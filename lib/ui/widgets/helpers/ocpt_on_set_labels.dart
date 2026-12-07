// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// Get the word of the verdict [verdict] of a take: `Good`, `No good`, or `No verdict`.
String ocptTakeVerdictLabel(Tr tr, OcptTakeVerdict verdict) => switch (verdict) {
  OcptTakeVerdict.good => tr.onSetVerdictGood,
  OcptTakeVerdict.noGood => tr.onSetVerdictNoGood,
  OcptTakeVerdict.undecided => tr.onSetVerdictUndecided,
};
