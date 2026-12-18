// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';

/// The state of `OcptOnSetAllShotsBloc`: the sheet the list was opened from and what the list is
/// narrowed to.
class OcptOnSetAllShotsState extends BlocStateForMixin<OcptOnSetAllShotsState> {
  /// The sheet the list was opened from, which closing it goes back to.
  final OcptOnSetPanel returnPanel;

  /// The text typed in the search field.
  final String query;

  /// Whether only the shots already shot are listed.
  final bool isShotOnly;

  /// The id of the sequence the list is narrowed to, or null for all of them.
  final String? sceneId;

  /// Class constructor
  const OcptOnSetAllShotsState({
    required this.returnPanel,
    required this.query,
    required this.isShotOnly,
    required this.sceneId,
  });

  /// Build the state of a bloc with the sheet never opened: "Shot only" is on by default.
  const OcptOnSetAllShotsState.init()
    : returnPanel = OcptOnSetPanel.none,
      query = "",
      isShotOnly = true,
      sceneId = null;

  /// Copy this state, replacing the given fields. The sequence is cleared by
  /// [forceSceneIdValue], since null alone means "keep".
  @override
  OcptOnSetAllShotsState copyWith({
    OcptOnSetPanel? returnPanel,
    String? query,
    bool? isShotOnly,
    String? sceneId,
    bool forceSceneIdValue = false,
  }) => OcptOnSetAllShotsState(
    returnPanel: returnPanel ?? this.returnPanel,
    query: query ?? this.query,
    isShotOnly: isShotOnly ?? this.isShotOnly,
    sceneId: forceSceneIdValue ? sceneId : (sceneId ?? this.sceneId),
  );

  /// Copy this state opened from [returnPanel], with the defaults of the list.
  OcptOnSetAllShotsState copyWithOpened({required OcptOnSetPanel returnPanel}) =>
      copyWith(returnPanel: returnPanel, query: "", isShotOnly: true, forceSceneIdValue: true);

  /// Copy this state searching [query].
  OcptOnSetAllShotsState copyWithQuery({required String query}) => copyWith(query: query);

  /// Copy this state with the "Shot only" chip switched.
  OcptOnSetAllShotsState copyWithShotOnlyToggled() => copyWith(isShotOnly: !isShotOnly);

  /// Copy this state narrowed to the sequence [sceneId], or to all of them when it is null.
  OcptOnSetAllShotsState copyWithSequence({required String? sceneId}) =>
      copyWith(sceneId: sceneId, forceSceneIdValue: true);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [...super.props, returnPanel, query, isShotOnly, sceneId];
}
