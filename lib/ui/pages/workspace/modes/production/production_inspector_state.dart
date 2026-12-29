// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_text_field.dart';

/// The state of `OcptProductionInspectorBloc`: what was typed into the sheet and is not written
/// yet, and which creation's name field has taken the focus already.
class OcptProductionInspectorState extends BlocStateForMixin<OcptProductionInspectorState> {
  /// The texts typed and not written yet, by row id and field.
  final Map<(String, OcptProductionTextField), String> pendingFieldEdits;

  /// The selection epoch of the last creation whose name field took the focus, or null.
  final int? focusedSelectionEpoch;

  /// Class constructor
  const OcptProductionInspectorState({
    required this.pendingFieldEdits,
    required this.focusedSelectionEpoch,
  });

  /// Build the state of a bloc that holds nothing.
  const OcptProductionInspectorState.init()
    : pendingFieldEdits = const {},
      focusedSelectionEpoch = null;

  /// Get the text the field [field] of the row [rowId] shows: what was typed and is not written
  /// yet, otherwise [stored].
  String textOf(String rowId, OcptProductionTextField field, String stored) =>
      pendingFieldEdits[(rowId, field)] ?? stored;

  /// {@macro act_flutter_utility.BlocStateForMixin.copyWith}
  @override
  OcptProductionInspectorState copyWith({
    Map<(String, OcptProductionTextField), String>? pendingFieldEdits,
    int? focusedSelectionEpoch,
  }) => OcptProductionInspectorState(
    pendingFieldEdits: pendingFieldEdits ?? this.pendingFieldEdits,
    focusedSelectionEpoch: focusedSelectionEpoch ?? this.focusedSelectionEpoch,
  );

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [...super.props, pendingFieldEdits, focusedSelectionEpoch];
}
