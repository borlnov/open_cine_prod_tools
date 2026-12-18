// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_editable_field.dart';

/// A text typed in a field of a shot's sheet: the shot and the field it is typed in.
typedef OcptOnSetShotSheetFieldKey = (String shotId, OcptShotListEditableField field);

/// The state of `OcptOnSetShotSheetBloc`: the shot whose sheet is open and the text typed in it
/// that is not written yet.
class OcptOnSetShotSheetState extends BlocStateForMixin<OcptOnSetShotSheetState> {
  /// The id of the shot whose sheet is open, or null.
  final String? openedShotId;

  /// The id of the shot whose sheet opens once it is the current shot, or null.
  final String? awaitedLiveShotId;

  /// The text typed and not yet written, by shot and field.
  final Map<OcptOnSetShotSheetFieldKey, String> pendingFields;

  /// Whether a write failed and the view has not told the person yet.
  final bool hasWriteError;

  /// Class constructor
  const OcptOnSetShotSheetState({
    required this.openedShotId,
    required this.awaitedLiveShotId,
    required this.pendingFields,
    required this.hasWriteError,
  });

  /// Build the state of a view with no sheet open.
  const OcptOnSetShotSheetState.init()
    : openedShotId = null,
      awaitedLiveShotId = null,
      pendingFields = const {},
      hasWriteError = false;

  /// Copy this state, replacing the given fields; the shot opened is cleared by
  /// [forceOpenedShotIdValue].
  @override
  OcptOnSetShotSheetState copyWith({
    String? openedShotId,
    bool forceOpenedShotIdValue = false,
    String? awaitedLiveShotId,
    bool forceAwaitedLiveShotIdValue = false,
    Map<OcptOnSetShotSheetFieldKey, String>? pendingFields,
    bool? hasWriteError,
  }) => OcptOnSetShotSheetState(
    openedShotId: forceOpenedShotIdValue ? openedShotId : (openedShotId ?? this.openedShotId),
    awaitedLiveShotId: forceAwaitedLiveShotIdValue
        ? awaitedLiveShotId
        : (awaitedLiveShotId ?? this.awaitedLiveShotId),
    pendingFields: pendingFields ?? this.pendingFields,
    hasWriteError: hasWriteError ?? this.hasWriteError,
  );

  /// Copy this state with the sheet of the shot [shotId] open.
  OcptOnSetShotSheetState copyWithOpened({required String shotId}) =>
      copyWith(openedShotId: shotId, forceAwaitedLiveShotIdValue: true);

  /// Copy this state waiting for the shot [shotId], or for none when null, to be the current one
  /// before its sheet opens.
  OcptOnSetShotSheetState copyWithAwaitedLive({required String? shotId}) =>
      copyWith(awaitedLiveShotId: shotId, forceAwaitedLiveShotIdValue: true);

  /// Copy this state with no sheet open.
  OcptOnSetShotSheetState copyWithClosed() => copyWith(forceOpenedShotIdValue: true);

  /// Copy this state with the text typed and not yet written.
  OcptOnSetShotSheetState copyWithPending({
    required Map<OcptOnSetShotSheetFieldKey, String> pendingFields,
  }) => copyWith(pendingFields: pendingFields);

  /// Copy this state as one whose write failed.
  OcptOnSetShotSheetState copyToWriteFailed() => copyWith(hasWriteError: true);

  /// Copy this state with the write error told.
  OcptOnSetShotSheetState copyWithWriteErrorDismissed() => copyWith(hasWriteError: false);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    openedShotId,
    awaitedLiveShotId,
    pendingFields,
    hasWriteError,
  ];
}
