// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_texts.dart';

/// Keep the [OcptConflictFieldTexts] of the last state of the conflicts a widget was built with,
/// so that a rebuild with the same state and the same language reads nothing again.
class OcptConflictTextsCache {
  /// The state the cached texts were read from.
  OcptConflictsState? _state;

  /// The words the cached texts were read with.
  Tr? _tr;

  /// The cached texts.
  OcptConflictFieldTexts? _texts;

  /// Get the texts of [state] in the language [tr] speaks, reading them only when [state] or the
  /// language changed since the last call.
  OcptConflictFieldTexts of(Tr tr, OcptConflictsState state, String localeName) {
    final known = _texts;
    if (known != null && identical(_state, state) && identical(_tr, tr)) {
      return known;
    }

    _state = state;
    _tr = tr;

    return _texts = OcptConflictFieldTexts(tr: tr, state: state, localeName: localeName);
  }
}
