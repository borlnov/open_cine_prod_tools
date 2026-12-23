// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_suggestions.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_tag_question.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_notes_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sound_only_panel.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_take_tag_labels.dart';

/// How many phrases of the dialogue family the sheet noting a change of the text lists: the four
/// that say what happened to the text (changed, forgotten, added, improvised), the last phrase of
/// the family (a mistake in the text itself) staying in the family's own list.
const ocptOnSetTextChangePhraseCount = 4;

/// The family of notes the script supervisor reaches first: the continuity of the shots.
const ocptOnSetScriptSupervisorTagFamily = OcptTakeTagFamily.continuity;

/// Get the title of the notes sheet of [take]: `Notes · take 4`, or `Notes · Sound only 3`.
String ocptOnSetNotesTitle(Tr tr, OcptOnSetState state, OcptTake take) => tr.onSetNotesTitle(
  take.isImprovisedSoundOnly
      ? ocptOnSetSoundOnlyListTitle(tr, state, take)
      : tr.onSetTakeTitle(take.takeNumber),
);

/// The notes sheet of a take, wired to the notes bloc: it reads the tags the mode holds, builds
/// what the sheet offers (the most used tags, the lines of a family, the proposals of a typed text,
/// the answers of the question) and hands each gesture to the bloc.
class OcptOnSetNotesPanel extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetNotesPanel({super.key, required this.state});

  /// Build the sheet of the take the notes bloc has open.
  @override
  Widget build(BuildContext context) => BlocBuilder<OcptOnSetTagsBloc, OcptOnSetTagsState>(
    builder: (context, tagsState) {
      final takeId = tagsState.openedTakeId;
      final take = takeId == null ? null : state.takeById(takeId);
      if (take == null) {
        return const SizedBox.shrink();
      }

      final tr = Tr.of(context);
      final bloc = context.read<OcptOnSetTagsBloc>();
      final placed = state.tagsOf(take.id);
      final notedKeys = {for (final tag in placed) tag.key};
      OcptOnSetNotesOffer offerOf(OcptTakeTagChoice choice) => (
        choice: choice,
        text: ocptTakeTagChoiceLabel(tr, choice),
        isNoted: notedKeys.contains(choice.key),
      );
      final family = tagsState.openedFamily;

      return OcptOnSetNotesSheet(
        title: tagsState.isTextChange
            ? tr.onSetTextChangeTitle(tr.onSetTakeTitle(take.takeNumber).toLowerCase())
            : ocptOnSetNotesTitle(tr, state, take),
        isTitleKept: tagsState.isTextChange,
        placedTags: [
          for (final tag in placed) (id: tag.id, text: ocptTakeTagText(tr, tag, state.media)),
        ],
        mostUsed: [for (final choice in ocptMostUsedTakeTags(state.tags)) offerOf(choice)],
        roleFamily: ocptOnSetScriptSupervisorTagFamily,
        openedFamily: family,
        familyLines: family == null ? const [] : _linesOf(family, offerOf, tagsState.isTextChange),
        isTyping: tagsState.isTyping,
        proposalsFor: (query) => [
          for (final choice in ocptSearchTakeTags(
            query: query,
            phraseLabel: (key) => ocptTakeTagPhraseLabel(tr, key),
            liveTags: state.tags,
          ))
            (
              choice: choice,
              text: ocptTakeTagChoiceLabel(tr, choice),
              familyLabel: ocptTakeTagFamilyLabel(tr, choice.family),
            ),
        ],
        question: tagsState.question,
        answers: _answersOf(tr, take, tagsState.question),
        onClosed: () => bloc.add(const OcptOnSetTagsClosedEvent()),
        onFamilyOpened: (opened) => bloc.add(OcptOnSetTagsFamilyOpenedEvent(family: opened)),
        onTypingChanged: (isTyping) =>
            bloc.add(OcptOnSetTagsTypingChangedEvent(isTyping: isTyping)),
        onChoicePicked: (choice) => bloc.add(OcptOnSetTagsChoiceSelectedEvent(choice: choice)),
        onChoiceRemoved: (key) => bloc.add(OcptOnSetTagsKeyRemovedEvent(key: key)),
        onTyped: (text) => bloc.add(OcptOnSetTagsTypedEvent(text: text)),
        onTagRemoved: (tagId) => bloc.add(OcptOnSetTagsRemovedEvent(tagId: tagId)),
        onAnswered: (answer) => bloc.add(
          OcptOnSetTagsAnsweredEvent(
            roleId: answer.roleId,
            deviceId: answer.deviceId,
            inputId: answer.inputId,
          ),
        ),
        onQuestionDismissed: () => bloc.add(const OcptOnSetTagsQuestionDismissedEvent()),
      );
    },
  );

  /// Get the lines of [family]: its seeded phrases, or, for the last family, the tags typed in the
  /// project, each once.
  List<OcptOnSetNotesOffer> _linesOf(
    OcptTakeTagFamily family,
    OcptOnSetNotesOffer Function(OcptTakeTagChoice choice) offerOf,
    bool isTextChange,
  ) {
    if (family != OcptTakeTagFamily.other) {
      final phrases = ocptTakeTagPhrasesOf(family);

      return [
        for (final phrase in isTextChange ? phrases.take(ocptOnSetTextChangePhraseCount) : phrases)
          offerOf(OcptTakeTagChoice.phrase(phrase)),
      ];
    }

    final seen = <String>{};

    return [
      for (final tag in state.tags)
        if (!tag.choice.isPhrase && seen.add(tag.key)) offerOf(tag.choice),
    ];
  }

  /// Get the answers to [question] about a tag on [take].
  List<OcptOnSetNotesAnswer> _answersOf(Tr tr, OcptTake take, OcptOnSetTagQuestion question) {
    switch (question) {
      case OcptOnSetTagQuestion.none:
        return const [];
      case OcptOnSetTagQuestion.who:
        final shot = take.shotId == null ? null : state.plan?.shotsById[take.shotId];

        return [
          if (shot != null)
            for (var index = 0; index < shot.characterRoleIds.length; index++)
              (
                label: shot.characters[index],
                roleId: shot.characterRoleIds[index],
                deviceId: null,
                inputId: null,
              ),
          (label: tr.onSetNotesUnspecified, roleId: null, deviceId: null, inputId: null),
        ];
      case OcptOnSetTagQuestion.camera:
        return [
          for (final camera in state.mediaForTake(take.id).camerasOf(take.id))
            (label: camera.label, roleId: null, deviceId: camera.id, inputId: null),
          (label: tr.onSetNotesAllCameras, roleId: null, deviceId: null, inputId: null),
        ];
      case OcptOnSetTagQuestion.microphone:
        return [
          for (final input in state.mediaForTake(take.id).microphonesOf(take.id))
            (label: input.label, roleId: null, deviceId: null, inputId: input.id),
          (label: tr.onSetNotesUnspecified, roleId: null, deviceId: null, inputId: null),
        ];
    }
  }
}
