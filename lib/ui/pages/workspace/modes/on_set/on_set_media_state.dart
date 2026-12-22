// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_media_sub_sheet.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';

/// A number the person corrected on a line, remembered until the sheet closes: what it was before
/// the first correction, so the question about the lines that follow can say how far it moved.
class OcptOnSetMediaCorrection extends Equatable {
  /// The id of the take the corrected line belongs to.
  final String takeId;

  /// The id of the device the corrected line belongs to.
  final String deviceId;

  /// The number the line had before it was corrected.
  final String originalNumber;

  /// Class constructor
  const OcptOnSetMediaCorrection({
    required this.takeId,
    required this.deviceId,
    required this.originalNumber,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [takeId, deviceId, originalNumber];
}

/// The question asked when the sheet closes after a number was corrected: whether to move the
/// lines that follow by the same offset.
class OcptOnSetShiftQuestion extends Equatable {
  /// The id of the take of the corrected line.
  final String takeId;

  /// The id of the device of the corrected line.
  final String deviceId;

  /// How far the correction moved the number.
  final int offset;

  /// How many later lines of the device, on the same reel, the shift would move.
  final int laterCount;

  /// Class constructor
  const OcptOnSetShiftQuestion({
    required this.takeId,
    required this.deviceId,
    required this.offset,
    required this.laterCount,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [takeId, deviceId, offset, laterCount];
}

/// What a verification did, kept so that the transient line can undo it: the ids of every line
/// verified, the one touched first, and how many came with it.
class OcptOnSetVerificationReport extends Equatable {
  /// The ids of every line the gesture verified, the touched one first.
  final List<String> lineIds;

  /// How many earlier lines were verified along with the touched one.
  final int carriedCount;

  /// Class constructor
  const OcptOnSetVerificationReport({required this.lineIds, required this.carriedCount});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [lineIds, carriedCount];
}

/// The state of `OcptOnSetMediaBloc`: which take the sheet of the devices is about and which
/// devices it shows, the short sheet open over it, the numbers corrected since it opened, and the
/// transient report of the last verification.
class OcptOnSetMediaState extends BlocStateForMixin<OcptOnSetMediaState> {
  /// The id of the take the sheet is about, or null while the sheet is closed.
  final String? sheetTakeId;

  /// The kind of device the sheet is narrowed to, or null while it shows every device.
  final OcptRecordingDeviceKind? sheetScope;

  /// The short sheet shown instead of the cards.
  final OcptOnSetMediaSubSheet subSheet;

  /// The id of the device the short sheet is about, or null.
  final String? subSheetDeviceId;

  /// The id of the microphone the short sheet edits, or null for a new one.
  final String? subSheetInputId;

  /// The numbers corrected since the sheet opened, by the id of the corrected line.
  final Map<String, OcptOnSetMediaCorrection> corrections;

  /// The questions still to be answered once the sheet was asked to close, the first one shown.
  final List<OcptOnSetShiftQuestion> shiftQuestions;

  /// What the last verification did, or null once another gesture was made.
  final OcptOnSetVerificationReport? verification;

  /// Whether a write failed and the view has not told the person yet.
  final bool hasWriteError;

  /// Class constructor
  const OcptOnSetMediaState({
    required this.sheetTakeId,
    required this.sheetScope,
    required this.subSheet,
    required this.subSheetDeviceId,
    required this.subSheetInputId,
    required this.corrections,
    required this.shiftQuestions,
    required this.verification,
    required this.hasWriteError,
  });

  /// Build the state of a bloc whose sheet is closed.
  const OcptOnSetMediaState.init()
    : sheetTakeId = null,
      sheetScope = null,
      subSheet = OcptOnSetMediaSubSheet.none,
      subSheetDeviceId = null,
      subSheetInputId = null,
      corrections = const {},
      shiftQuestions = const [],
      verification = null,
      hasWriteError = false;

  /// Copy this state, replacing the given fields. A nullable field is cleared by its `force…Value`
  /// flag, since null alone means "keep".
  @override
  OcptOnSetMediaState copyWith({
    String? sheetTakeId,
    bool forceSheetTakeIdValue = false,
    OcptRecordingDeviceKind? sheetScope,
    bool forceSheetScopeValue = false,
    OcptOnSetMediaSubSheet? subSheet,
    String? subSheetDeviceId,
    bool forceSubSheetDeviceIdValue = false,
    String? subSheetInputId,
    bool forceSubSheetInputIdValue = false,
    Map<String, OcptOnSetMediaCorrection>? corrections,
    List<OcptOnSetShiftQuestion>? shiftQuestions,
    OcptOnSetVerificationReport? verification,
    bool forceVerificationValue = false,
    bool? hasWriteError,
  }) => OcptOnSetMediaState(
    sheetTakeId: forceSheetTakeIdValue ? sheetTakeId : (sheetTakeId ?? this.sheetTakeId),
    sheetScope: forceSheetScopeValue ? sheetScope : (sheetScope ?? this.sheetScope),
    subSheet: subSheet ?? this.subSheet,
    subSheetDeviceId: forceSubSheetDeviceIdValue
        ? subSheetDeviceId
        : (subSheetDeviceId ?? this.subSheetDeviceId),
    subSheetInputId: forceSubSheetInputIdValue
        ? subSheetInputId
        : (subSheetInputId ?? this.subSheetInputId),
    corrections: corrections ?? this.corrections,
    shiftQuestions: shiftQuestions ?? this.shiftQuestions,
    verification: forceVerificationValue ? verification : (verification ?? this.verification),
    hasWriteError: hasWriteError ?? this.hasWriteError,
  );

  /// Copy this state with the sheet open on the take [takeId], narrowed to the devices of [scope]
  /// (every device when null), nothing corrected yet.
  OcptOnSetMediaState copyWithSheetOpened({
    required String takeId,
    OcptRecordingDeviceKind? scope,
  }) => copyWith(
    sheetTakeId: takeId,
    sheetScope: scope,
    forceSheetScopeValue: true,
    subSheet: OcptOnSetMediaSubSheet.none,
    forceSubSheetDeviceIdValue: true,
    forceSubSheetInputIdValue: true,
    corrections: const {},
    shiftQuestions: const [],
    forceVerificationValue: true,
  );

  /// Copy this state with the sheet closed and everything it held forgotten.
  OcptOnSetMediaState copyWithSheetClosed() => copyWith(
    forceSheetTakeIdValue: true,
    forceSheetScopeValue: true,
    subSheet: OcptOnSetMediaSubSheet.none,
    forceSubSheetDeviceIdValue: true,
    forceSubSheetInputIdValue: true,
    corrections: const {},
    shiftQuestions: const [],
    forceVerificationValue: true,
  );

  /// Copy this state with the sheet narrowed to [scope], or widened when it is null, and every
  /// correction it holds kept.
  OcptOnSetMediaState copyWithSheetScope({required OcptRecordingDeviceKind? scope}) =>
      copyWith(sheetScope: scope, forceSheetScopeValue: true);

  /// Copy this state with the sheet widened to every device.
  OcptOnSetMediaState copyWithSheetWidened() => copyWith(forceSheetScopeValue: true);

  /// Copy this state with the short sheet [subSheet] open over the cards, about [deviceId] and, for
  /// a microphone, about [inputId].
  OcptOnSetMediaState copyWithSubSheet({
    required OcptOnSetMediaSubSheet subSheet,
    required String? deviceId,
    String? inputId,
  }) => copyWith(
    subSheet: subSheet,
    subSheetDeviceId: deviceId,
    forceSubSheetDeviceIdValue: true,
    subSheetInputId: inputId,
    forceSubSheetInputIdValue: true,
    forceVerificationValue: true,
  );

  /// Copy this state with the cards shown again.
  OcptOnSetMediaState copyWithSubSheetClosed() => copyWith(
    subSheet: OcptOnSetMediaSubSheet.none,
    forceSubSheetDeviceIdValue: true,
    forceSubSheetInputIdValue: true,
  );

  /// Copy this state with the correction of the line [lineId] remembered, unless an earlier
  /// correction of it already is: the number it started from is the one that counts.
  OcptOnSetMediaState copyWithCorrection({
    required String lineId,
    required OcptOnSetMediaCorrection correction,
  }) => copyWith(
    corrections: {lineId: corrections[lineId] ?? correction, ...corrections},
    forceVerificationValue: true,
  );

  /// Copy this state with the questions to ask now the sheet is closing.
  OcptOnSetMediaState copyWithQuestions({required List<OcptOnSetShiftQuestion> questions}) =>
      copyWith(
        shiftQuestions: questions,
        subSheet: OcptOnSetMediaSubSheet.shift,
        forceVerificationValue: true,
      );

  /// Copy this state with the first question answered.
  OcptOnSetMediaState copyWithQuestionAnswered() =>
      copyWith(shiftQuestions: shiftQuestions.skip(1).toList());

  /// Copy this state with the report of a verification.
  OcptOnSetMediaState copyWithVerification({required OcptOnSetVerificationReport? report}) =>
      copyWith(verification: report, forceVerificationValue: true);

  /// Copy this state as one whose write failed.
  OcptOnSetMediaState copyToWriteFailed() => copyWith(hasWriteError: true);

  /// Copy this state with the write error told.
  OcptOnSetMediaState copyWithWriteErrorDismissed() => copyWith(hasWriteError: false);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    sheetTakeId,
    sheetScope,
    subSheet,
    subSheetDeviceId,
    subSheetInputId,
    corrections,
    shiftQuestions,
    verification,
    hasWriteError,
  ];
}
