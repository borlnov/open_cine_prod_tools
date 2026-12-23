// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';

/// The events of `OcptOnSetTagsBloc`: what is done to the notes of a take.
sealed class OcptOnSetTagsEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptOnSetTagsEvent();
}

/// Open the notes sheet of the take [takeId], on the list of the families or, when [family] is
/// given, on its phrases.
class OcptOnSetTagsOpenedEvent extends OcptOnSetTagsEvent {
  /// The id of the take.
  final String takeId;

  /// The family to open the sheet on, or null for the list of the families.
  final OcptTakeTagFamily? family;

  /// Whether the sheet is the one noting a change of the text, from the text view: titled for it,
  /// and listing only the four phrases a change of the text takes.
  final bool isTextChange;

  /// The camera every note of the sheet is about, which then never asks which camera, or null.
  final String? cameraId;

  /// Class constructor
  const OcptOnSetTagsOpenedEvent({
    required this.takeId,
    this.family,
    this.isTextChange = false,
    this.cameraId,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId, family, isTextChange, cameraId];
}

/// Close the notes sheet and go back to the sheet it was opened from.
class OcptOnSetTagsClosedEvent extends OcptOnSetTagsEvent {
  /// Class constructor
  const OcptOnSetTagsClosedEvent();
}

/// Show the phrases of [family], or go back to the list of the families when it is null.
class OcptOnSetTagsFamilyOpenedEvent extends OcptOnSetTagsEvent {
  /// The family to show, or null.
  final OcptTakeTagFamily? family;

  /// Class constructor
  const OcptOnSetTagsFamilyOpenedEvent({required this.family});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, family];
}

/// Say whether the person is typing a note, which swaps the lists for the proposals.
class OcptOnSetTagsTypingChangedEvent extends OcptOnSetTagsEvent {
  /// Whether the person is typing.
  final bool isTyping;

  /// Class constructor
  const OcptOnSetTagsTypingChangedEvent({required this.isTyping});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, isTyping];
}

/// Put [choice] on the take, asking the one question it needs first when there is something to
/// hesitate about.
class OcptOnSetTagsChoiceSelectedEvent extends OcptOnSetTagsEvent {
  /// The tag to put on the take.
  final OcptTakeTagChoice choice;

  /// Class constructor
  const OcptOnSetTagsChoiceSelectedEvent({required this.choice});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, choice];
}

/// Put the text [text], as typed, on the take: a tag of no family but the last.
class OcptOnSetTagsTypedEvent extends OcptOnSetTagsEvent {
  /// The text typed.
  final String text;

  /// Class constructor
  const OcptOnSetTagsTypedEvent({required this.text});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, text];
}

/// Answer the question asked about the tag waiting to be put on the take; every field null is
/// "not specified".
class OcptOnSetTagsAnsweredEvent extends OcptOnSetTagsEvent {
  /// The character the tag is about, or null.
  final String? roleId;

  /// The camera the tag is about, or null.
  final String? deviceId;

  /// The microphone the tag is about, or null.
  final String? inputId;

  /// Class constructor
  const OcptOnSetTagsAnsweredEvent({this.roleId, this.deviceId, this.inputId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, roleId, deviceId, inputId];
}

/// Drop the question and the tag waiting for its answer.
class OcptOnSetTagsQuestionDismissedEvent extends OcptOnSetTagsEvent {
  /// Class constructor
  const OcptOnSetTagsQuestionDismissedEvent();
}

/// Take the tag [tagId] off its take.
class OcptOnSetTagsRemovedEvent extends OcptOnSetTagsEvent {
  /// The id of the tag.
  final String tagId;

  /// Class constructor
  const OcptOnSetTagsRemovedEvent({required this.tagId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, tagId];
}

/// Take every tag of the key [key] ([ocptTakeTagKey]) off the take whose sheet is open.
class OcptOnSetTagsKeyRemovedEvent extends OcptOnSetTagsEvent {
  /// The key of the tags to take off.
  final String key;

  /// Class constructor
  const OcptOnSetTagsKeyRemovedEvent({required this.key});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, key];
}

/// Dismiss the write error the view showed.
class OcptOnSetTagsWriteErrorDismissedEvent extends OcptOnSetTagsEvent {
  /// Class constructor
  const OcptOnSetTagsWriteErrorDismissedEvent();
}
