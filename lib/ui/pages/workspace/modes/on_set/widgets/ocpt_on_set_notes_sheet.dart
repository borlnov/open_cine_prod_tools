// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_resources_search.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_suggestions.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_tag_question.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_take_tag_labels.dart';

/// A tag already on the take, as the sheet lists it: its id and its words.
typedef OcptOnSetNotesPlacedTag = ({String id, String text});

/// A tag the sheet offers: what it says, its words, and whether the take already carries it.
typedef OcptOnSetNotesOffer = ({OcptTakeTagChoice choice, String text, bool isNoted});

/// A line of the proposals of a typed text: a tag, its words and the family it belongs to.
typedef OcptOnSetNotesProposal = ({OcptTakeTagChoice choice, String text, String familyLabel});

/// One answer to the question of the sheet: its words and what it names, all null for "not
/// specified".
typedef OcptOnSetNotesAnswer = ({String label, String? roleId, String? deviceId, String? inputId});

/// The full-height notes sheet of a take, one sheet in two states.
///
/// **Without typing**, the tags already on the take, the field, the most used tags (greyed once the
/// take carries them) and the families, the family of the role first and in the accent colour; a
/// family opens its phrases as lines, where touching a noted line takes it off. **Typing**, the
/// proposals of what is typed (up to four lines, the most probable at the bottom, the line creating
/// the text as typed above them), then the input row: the button back to the lists, the field and
/// "OK". Posting a tag empties the field and keeps the keyboard. The one question a tag may ask
/// (who, which camera, which microphone) replaces the lists, as large buttons.
class OcptOnSetNotesSheet extends StatefulWidget {
  /// The title of the sheet (`Notes · take 4`).
  final String title;

  /// Whether [title] stays the title of the sheet while a family's lines are shown, instead of
  /// the family's name.
  final bool isTitleKept;

  /// The tags on the take, in order.
  final List<OcptOnSetNotesPlacedTag> placedTags;

  /// The tags offered before anything is typed, six at most.
  final List<OcptOnSetNotesOffer> mostUsed;

  /// The family of the role, listed first among the families.
  final OcptTakeTagFamily roleFamily;

  /// The family whose phrases the sheet lists, or null for the list of the families.
  final OcptTakeTagFamily? openedFamily;

  /// The phrases of [openedFamily] (or, for the last family, the tags typed in the project).
  final List<OcptOnSetNotesOffer> familyLines;

  /// Whether the person is typing.
  final bool isTyping;

  /// Get the proposals of the text typed, the most probable first.
  final List<OcptOnSetNotesProposal> Function(String query) proposalsFor;

  /// The question asked about a tag waiting for its answer, or none.
  final OcptOnSetTagQuestion question;

  /// The answers to [question].
  final List<OcptOnSetNotesAnswer> answers;

  /// Called to close the sheet.
  final VoidCallback onClosed;

  /// Called to show the phrases of a family, or the list of the families when it is null.
  final ValueChanged<OcptTakeTagFamily?> onFamilyOpened;

  /// Called to swap the lists for the proposals, or the other way round.
  final ValueChanged<bool> onTypingChanged;

  /// Called with the tag to put on the take.
  final ValueChanged<OcptTakeTagChoice> onChoicePicked;

  /// Called with the key of the tag to take off the take, from a noted line.
  final ValueChanged<String> onChoiceRemoved;

  /// Called with the text to put on the take as typed.
  final ValueChanged<String> onTyped;

  /// Called with the id of the tag whose cross was pressed.
  final ValueChanged<String> onTagRemoved;

  /// Called with the answer picked.
  final ValueChanged<OcptOnSetNotesAnswer> onAnswered;

  /// Called to drop the question.
  final VoidCallback onQuestionDismissed;

  /// Class constructor
  const OcptOnSetNotesSheet({
    super.key,
    required this.title,
    this.isTitleKept = false,
    required this.placedTags,
    required this.mostUsed,
    required this.roleFamily,
    required this.openedFamily,
    required this.familyLines,
    required this.isTyping,
    required this.proposalsFor,
    required this.question,
    required this.answers,
    required this.onClosed,
    required this.onFamilyOpened,
    required this.onTypingChanged,
    required this.onChoicePicked,
    required this.onChoiceRemoved,
    required this.onTyped,
    required this.onTagRemoved,
    required this.onAnswered,
    required this.onQuestionDismissed,
  });

  /// Create the state holding the field's controller and focus.
  @override
  State<OcptOnSetNotesSheet> createState() => _OcptOnSetNotesSheetState();
}

/// The state of [OcptOnSetNotesSheet]: the controller and the focus of the field typing a note.
class _OcptOnSetNotesSheetState extends State<OcptOnSetNotesSheet> {
  /// The controller of the field.
  final TextEditingController _controller = TextEditingController();

  /// The focus of the field of the input row.
  final FocusNode _focus = FocusNode();

  /// Build the sheet: the header, then the question, the proposals or the lists.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final widget = this.widget;
    final family = widget.openedFamily;
    final hasQuestion = widget.question != OcptOnSetTagQuestion.none;

    final String title;
    final VoidCallback? onBack;
    if (hasQuestion) {
      title = switch (widget.question) {
        OcptOnSetTagQuestion.who => tr.onSetNotesWho,
        OcptOnSetTagQuestion.camera => tr.onSetNotesWhichCamera,
        OcptOnSetTagQuestion.microphone => tr.onSetNotesWhichMicrophone,
        OcptOnSetTagQuestion.none => widget.title,
      };
      onBack = widget.onQuestionDismissed;
    } else if (family != null) {
      title = widget.isTitleKept
          ? widget.title
          : family == OcptTakeTagFamily.other
          ? tr.onSetNotesTyped
          : ocptTakeTagFamilyLabel(tr, family);
      onBack = () => widget.onFamilyOpened(null);
    } else {
      title = widget.title;
      onBack = null;
    }

    return Column(
      children: [
        _OcptOnSetNotesHeader(title: title, onBack: onBack, onClosed: widget.onClosed),
        Expanded(
          child: hasQuestion
              ? _OcptOnSetNotesAnswers(sheet: widget)
              : widget.isTyping
              ? _OcptOnSetNotesTyping(
                  sheet: widget,
                  controller: _controller,
                  focus: _focus,
                  onPost: _post,
                  onPick: _pick,
                )
              : family != null
              ? _OcptOnSetNotesFamilyLines(sheet: widget)
              : _OcptOnSetNotesLists(sheet: widget),
        ),
      ],
    );
  }

  /// Put [choice] on the take, empty the field and keep the keyboard.
  void _pick(OcptTakeTagChoice choice) {
    widget.onChoicePicked(choice);
    _controller.clear();
    _focus.requestFocus();
  }

  /// Put [text] on the take as typed, empty the field and keep the keyboard.
  void _post(String text) {
    if (text.trim().isNotEmpty) {
      widget.onTyped(text);
    }
    _controller.clear();
    _focus.requestFocus();
  }

  /// Release the controller and the focus.
  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }
}

/// Tags already on the take, in a row that scrolls sideways.
class _OcptOnSetNotesPlaced extends StatelessWidget {
  /// The sheet whose state is drawn.
  final OcptOnSetNotesSheet sheet;

  /// Class constructor
  const _OcptOnSetNotesPlaced({required this.sheet});

  /// Build the widget.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final theme = Theme.of(context);

    return Padding(
      padding: EdgeInsets.only(bottom: metrics.gap),
      child: SizedBox(
        height: metrics.small,
        child: sheet.placedTags.isEmpty
            ? Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    tr.onSetNotesNone,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            : ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: sheet.placedTags.length,
                separatorBuilder: (context, index) => SizedBox(width: metrics.gap),
                itemBuilder: (context, index) {
                  final tag = sheet.placedTags[index];

                  return InputChip(
                    visualDensity: ocptOnSetSmallDensity(metrics),
                    label: Text(tag.text),
                    onDeleted: () => sheet.onTagRemoved(tag.id),
                  );
                },
              ),
      ),
    );
  }
}

/// The sheet without typing: the tags on the take, the field, the most used tags and the families.
class _OcptOnSetNotesLists extends StatelessWidget {
  /// The sheet whose state is drawn.
  final OcptOnSetNotesSheet sheet;

  /// Class constructor
  const _OcptOnSetNotesLists({required this.sheet});

  /// Build the widget.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final heading = theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final families =
        [
          sheet.roleFamily,
          for (final family in OcptTakeTagFamily.values)
            if (family != sheet.roleFamily) family,
        ]..sort(
          (a, b) => (a == OcptTakeTagFamily.other ? 1 : 0).compareTo(
            b == OcptTakeTagFamily.other ? 1 : 0,
          ),
        );

    return ListView(
      children: [
        _OcptOnSetNotesPlaced(sheet: sheet),
        Padding(
          padding: EdgeInsets.fromLTRB(12, 0, 12, metrics.gap),
          child: SizedBox(
            height: metrics.medium,
            child: TextField(
              readOnly: true,
              decoration: InputDecoration(
                hintText: tr.onSetNotesFieldHint,
                prefixIcon: const Icon(Icons.keyboard_outlined),
              ),
              onTap: () => sheet.onTypingChanged(true),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: Text(tr.onSetNotesMostUsed, style: heading),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(12, 0, 12, metrics.gap),
          child: Wrap(
            spacing: metrics.gap,
            runSpacing: metrics.gap,
            children: [
              for (final offer in sheet.mostUsed)
                SizedBox(
                  height: metrics.small,
                  child: ActionChip(
                    visualDensity: ocptOnSetSmallDensity(metrics),
                    label: Text(offer.text),
                    onPressed: offer.isNoted ? null : () => sheet.onChoicePicked(offer.choice),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: Text(tr.onSetNotesFamilies, style: heading),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            mainAxisSpacing: metrics.gap,
            crossAxisSpacing: metrics.gap,
            mainAxisExtent: metrics.large,
            children: [
              for (final family in families)
                _OcptOnSetFamilyButton(
                  label: family == OcptTakeTagFamily.other
                      ? tr.onSetNotesTyped
                      : ocptTakeTagFamilyLabel(tr, family),
                  icon: _iconOf(family),
                  isRoleFamily: family == sheet.roleFamily,
                  onPressed: () => sheet.onFamilyOpened(family),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The phrases of the family opened as lines, where a noted one is taken off by a touch.
class _OcptOnSetNotesFamilyLines extends StatelessWidget {
  /// The sheet whose state is drawn.
  final OcptOnSetNotesSheet sheet;

  /// Class constructor
  const _OcptOnSetNotesFamilyLines({required this.sheet});

  /// Build the widget.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final theme = Theme.of(context);
    if (sheet.familyLines.isEmpty) {
      return Center(child: Text(tr.onSetNotesTypedEmpty));
    }

    return ListView.builder(
      itemCount: sheet.familyLines.length,
      itemBuilder: (context, index) {
        final line = sheet.familyLines[index];

        return SizedBox(
          height: metrics.medium,
          child: ListTile(
            selected: line.isNoted,
            selectedTileColor: theme.colorScheme.primary.withValues(alpha: 0.12),
            title: Text(line.text, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: line.isNoted ? const Icon(Icons.close) : null,
            onTap: () => line.isNoted
                ? sheet.onChoiceRemoved(line.choice.key)
                : sheet.onChoicePicked(line.choice),
          ),
        );
      },
    );
  }
}

/// The answers to the question as large buttons.
class _OcptOnSetNotesAnswers extends StatelessWidget {
  /// The sheet whose state is drawn.
  final OcptOnSetNotesSheet sheet;

  /// Class constructor
  const _OcptOnSetNotesAnswers({required this.sheet});

  /// Build the widget.
  @override
  Widget build(BuildContext context) {
    final metrics = OcptOnSetMetrics.of(context);

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final answer in sheet.answers)
          Padding(
            padding: EdgeInsets.only(bottom: metrics.gap),
            child: SizedBox(
              height: metrics.large,
              child: OutlinedButton(
                style: ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context)),
                onPressed: () => sheet.onAnswered(answer),
                child: Text(answer.label, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ),
      ],
    );
  }
}

/// The typing state: the tags on the take, the proposals and the input row.
class _OcptOnSetNotesTyping extends StatelessWidget {
  /// The sheet whose state is drawn.
  final OcptOnSetNotesSheet sheet;

  /// The controller of the field.
  final TextEditingController controller;

  /// The focus of the field.
  final FocusNode focus;

  /// Called with the typed text to put on the take as typed.
  final ValueChanged<String> onPost;

  /// Called with the proposal picked.
  final ValueChanged<OcptTakeTagChoice> onPick;

  /// Class constructor
  const _OcptOnSetNotesTyping({
    required this.sheet,
    required this.controller,
    required this.focus,
    required this.onPost,
    required this.onPick,
  });

  /// Build the widget.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);

    return Column(
      children: [
        _OcptOnSetNotesPlaced(sheet: sheet),
        Expanded(
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, child) {
              final typed = value.text.trim();
              final matches = sheet.proposalsFor(typed);
              final normalisedTyped = ocptResourcesSearchNormalized(typed);
              final isExact = matches.any(
                (match) => ocptResourcesSearchNormalized(match.text) == normalisedTyped,
              );
              final hasCreate = typed.isNotEmpty && !isExact;
              final shown = matches
                  .take(hasCreate ? ocptTakeTagProposalCount - 1 : ocptTakeTagProposalCount)
                  .toList();
              // The most probable line sits at the bottom, next to the keyboard.
              final lines = [
                if (hasCreate)
                  _OcptOnSetProposalLine(
                    text: tr.onSetNotesCreate(typed),
                    familyLabel: null,
                    onTap: () => onPost(typed),
                  ),
                for (final match in shown.reversed)
                  _OcptOnSetProposalLine(
                    text: match.text,
                    familyLabel: match.familyLabel,
                    onTap: () => onPick(match.choice),
                  ),
              ];

              return Align(
                alignment: Alignment.bottomCenter,
                child: Column(mainAxisSize: MainAxisSize.min, children: lines),
              );
            },
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(12, metrics.gap, 12, 12),
          child: SizedBox(
            height: metrics.medium,
            child: Row(
              spacing: metrics.gap,
              children: [
                OutlinedButton(
                  style: ocptOnSetSmallLabelStyle(typography),
                  onPressed: () {
                    controller.clear();
                    sheet.onTypingChanged(false);
                  },
                  child: Text(tr.onSetNotesList),
                ),
                Expanded(
                  child: TextField(
                    controller: controller,
                    focusNode: focus,
                    autofocus: true,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(hintText: tr.onSetNotesFieldHint),
                    onSubmitted: onPost,
                  ),
                ),
                FilledButton(
                  style: ocptOnSetSmallLabelStyle(typography),
                  onPressed: () => onPost(controller.text),
                  child: Text(tr.onSetNotesOk),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Get the icon of the family [family].
IconData _iconOf(OcptTakeTagFamily family) => switch (family) {
  OcptTakeTagFamily.image => Icons.photo_camera_outlined,
  OcptTakeTagFamily.sound => Icons.mic_none,
  OcptTakeTagFamily.acting => Icons.theater_comedy_outlined,
  OcptTakeTagFamily.dialogue => Icons.subject,
  OcptTakeTagFamily.continuity => Icons.link,
  OcptTakeTagFamily.form => Icons.flag_outlined,
  OcptTakeTagFamily.directing => Icons.movie_creation_outlined,
  OcptTakeTagFamily.other => Icons.keyboard_outlined,
};

/// The header of the notes sheet: an optional back button, the title and the close button, one
/// [OcptOnSetMetrics.medium] high.
class _OcptOnSetNotesHeader extends StatelessWidget {
  /// The title.
  final String title;

  /// Called to go back, or null on the first level of the sheet.
  final VoidCallback? onBack;

  /// Called to close the sheet.
  final VoidCallback onClosed;

  /// Class constructor
  const _OcptOnSetNotesHeader({required this.title, required this.onBack, required this.onClosed});

  /// Build the header.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return SizedBox(
      height: OcptOnSetMetrics.of(context).medium,
      child: Padding(
        padding: EdgeInsets.only(left: onBack == null ? 16 : 4, right: 4),
        child: Row(
          children: [
            if (onBack != null)
              IconButton(
                tooltip: tr.onSetNotesBack,
                onPressed: onBack,
                icon: const Icon(Icons.chevron_left),
              ),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              tooltip: tr.onSetSheetCloseTooltip,
              onPressed: onClosed,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }
}

/// A button of the grid of the families, [OcptOnSetMetrics.large] high; the role's family is filled
/// with the accent colour.
class _OcptOnSetFamilyButton extends StatelessWidget {
  /// The name of the family.
  final String label;

  /// The icon of the family.
  final IconData icon;

  /// Whether this is the family of the role.
  final bool isRoleFamily;

  /// Called when the button is pressed.
  final VoidCallback onPressed;

  /// Class constructor
  const _OcptOnSetFamilyButton({
    required this.label,
    required this.icon,
    required this.isRoleFamily,
    required this.onPressed,
  });

  /// Build the button.
  @override
  Widget build(BuildContext context) {
    final style = ocptOnSetLargeButtonStyle(
      OcptOnSetMetrics.of(context),
      OcptOnSetTypography.of(context),
    );
    final text = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);

    return isRoleFamily
        ? FilledButton.icon(style: style, onPressed: onPressed, icon: Icon(icon), label: text)
        : OutlinedButton.icon(style: style, onPressed: onPressed, icon: Icon(icon), label: text);
  }
}

/// A line of the proposals of a typed text, [OcptOnSetMetrics.medium] high, with its family in
/// small.
class _OcptOnSetProposalLine extends StatelessWidget {
  /// The words of the proposal.
  final String text;

  /// The family the proposal belongs to, or null for the line creating the typed text.
  final String? familyLabel;

  /// Called when the line is touched.
  final VoidCallback onTap;

  /// Class constructor
  const _OcptOnSetProposalLine({
    required this.text,
    required this.familyLabel,
    required this.onTap,
  });

  /// Build the line.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SizedBox(
      height: OcptOnSetMetrics.of(context).medium,
      child: ListTile(
        title: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: familyLabel == null
            ? null
            : Text(
                familyLabel!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
        onTap: onTap,
      ),
    );
  }
}
