// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_tag_question.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';

/// The state of `OcptOnSetTagsBloc`: the take whose notes sheet is open, what the sheet shows (the
/// families, one family, the proposals of what is typed) and the tag waiting for the answer to its
/// question.
class OcptOnSetTagsState extends BlocStateForMixin<OcptOnSetTagsState> {
  /// The id of the take whose notes sheet is open, or null.
  final String? openedTakeId;

  /// The sheet the notes sheet was opened from, which closing it goes back to.
  final OcptOnSetPanel returnPanel;

  /// The family whose phrases the sheet lists, or null for the list of the families.
  final OcptTakeTagFamily? openedFamily;

  /// Whether the sheet is the one noting a change of the text, opened from the text view.
  final bool isTextChange;

  /// Whether the person is typing a note.
  final bool isTyping;

  /// The camera every note of the sheet is about, or null when the sheet asks which camera.
  final String? knownCameraId;

  /// The tag waiting for the answer to [question], or null.
  final OcptTakeTagChoice? pendingChoice;

  /// The question asked about [pendingChoice].
  final OcptOnSetTagQuestion question;

  /// Whether a write failed and the view has not told the person yet.
  final bool hasWriteError;

  /// Class constructor
  const OcptOnSetTagsState({
    required this.openedTakeId,
    required this.returnPanel,
    required this.openedFamily,
    required this.isTextChange,
    required this.isTyping,
    this.knownCameraId,
    required this.pendingChoice,
    required this.question,
    required this.hasWriteError,
  });

  /// Build the state of a bloc with no sheet open.
  const OcptOnSetTagsState.init()
    : openedTakeId = null,
      returnPanel = OcptOnSetPanel.none,
      openedFamily = null,
      isTextChange = false,
      isTyping = false,
      knownCameraId = null,
      pendingChoice = null,
      question = OcptOnSetTagQuestion.none,
      hasWriteError = false;

  /// Copy this state, replacing the given fields. A nullable field is cleared by its `force…Value`
  /// flag, since null alone means "keep".
  @override
  OcptOnSetTagsState copyWith({
    String? openedTakeId,
    bool forceOpenedTakeIdValue = false,
    OcptOnSetPanel? returnPanel,
    OcptTakeTagFamily? openedFamily,
    bool forceOpenedFamilyValue = false,
    bool? isTextChange,
    bool? isTyping,
    String? knownCameraId,
    bool forceKnownCameraIdValue = false,
    OcptTakeTagChoice? pendingChoice,
    bool forcePendingChoiceValue = false,
    OcptOnSetTagQuestion? question,
    bool? hasWriteError,
  }) => OcptOnSetTagsState(
    openedTakeId: forceOpenedTakeIdValue ? openedTakeId : (openedTakeId ?? this.openedTakeId),
    returnPanel: returnPanel ?? this.returnPanel,
    openedFamily: forceOpenedFamilyValue ? openedFamily : (openedFamily ?? this.openedFamily),
    isTextChange: isTextChange ?? this.isTextChange,
    isTyping: isTyping ?? this.isTyping,
    knownCameraId: forceKnownCameraIdValue ? knownCameraId : (knownCameraId ?? this.knownCameraId),
    pendingChoice: forcePendingChoiceValue ? pendingChoice : (pendingChoice ?? this.pendingChoice),
    question: question ?? this.question,
    hasWriteError: hasWriteError ?? this.hasWriteError,
  );

  /// Copy this state with the notes sheet of [takeId] open, opened from [returnPanel], on
  /// [family] or on the list of the families, about [cameraId] when it is known.
  OcptOnSetTagsState copyWithOpened({
    required String takeId,
    required OcptOnSetPanel returnPanel,
    required OcptTakeTagFamily? family,
    bool isTextChange = false,
    String? cameraId,
  }) => copyWith(
    openedTakeId: takeId,
    knownCameraId: cameraId,
    forceKnownCameraIdValue: true,
    returnPanel: returnPanel,
    openedFamily: family,
    forceOpenedFamilyValue: true,
    isTextChange: isTextChange,
    isTyping: false,
    forcePendingChoiceValue: true,
    question: OcptOnSetTagQuestion.none,
  );

  /// Copy this state with no notes sheet open.
  OcptOnSetTagsState copyWithClosed() => copyWith(
    forceOpenedTakeIdValue: true,
    forceKnownCameraIdValue: true,
    returnPanel: OcptOnSetPanel.none,
    forceOpenedFamilyValue: true,
    isTextChange: false,
    isTyping: false,
    forcePendingChoiceValue: true,
    question: OcptOnSetTagQuestion.none,
  );

  /// Copy this state showing [family], or the list of the families when it is null.
  OcptOnSetTagsState copyWithFamily({required OcptTakeTagFamily? family}) => copyWith(
    openedFamily: family,
    forceOpenedFamilyValue: true,
    isTyping: false,
    forcePendingChoiceValue: true,
    question: OcptOnSetTagQuestion.none,
  );

  /// Copy this state with [isTyping] told.
  OcptOnSetTagsState copyWithTyping({required bool isTyping}) =>
      copyWith(isTyping: isTyping, forceOpenedFamilyValue: true);

  /// Copy this state waiting for the answer to [question] about [choice].
  OcptOnSetTagsState copyWithQuestion({
    required OcptTakeTagChoice choice,
    required OcptOnSetTagQuestion question,
  }) => copyWith(pendingChoice: choice, question: question);

  /// Copy this state with the question dropped.
  OcptOnSetTagsState copyWithQuestionDismissed() =>
      copyWith(forcePendingChoiceValue: true, question: OcptOnSetTagQuestion.none);

  /// Copy this state as one whose write failed.
  OcptOnSetTagsState copyToWriteFailed() => copyWith(hasWriteError: true);

  /// Copy this state with the write error told.
  OcptOnSetTagsState copyWithWriteErrorDismissed() => copyWith(hasWriteError: false);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    openedTakeId,
    returnPanel,
    openedFamily,
    isTextChange,
    isTyping,
    knownCameraId,
    pendingChoice,
    question,
    hasWriteError,
  ];
}
