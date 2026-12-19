// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_list_snapshot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_script.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_text_sheet.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_script_text.dart';

/// The text sheet of the on-set mode, wired to the mode: it recomposes the episode of the shot
/// shown and marks its passage, and hands the note of a text change to the notes of the take.
///
/// The text is recomposed only when the shot shown, its shot list or the text of its episode
/// change, not at every move of the mode's state, since laying a whole episode out is not free.
///
/// A [isDocked] panel is a column or a drawer of the mode rather than a sheet over the shot area:
/// it fills the height it is given, and has no close button unless it [isClosable].
class OcptOnSetTextPanel extends StatefulWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Whether the panel fills the height it is given, rather than opening short over the shot area.
  final bool isDocked;

  /// Whether the panel shows a close button, which a column of the mode never does.
  final bool isClosable;

  /// Class constructor
  const OcptOnSetTextPanel({
    super.key,
    required this.state,
    this.isDocked = false,
    this.isClosable = true,
  });

  /// Create the state holding the text last recomposed.
  @override
  State<OcptOnSetTextPanel> createState() => _OcptOnSetTextPanelState();
}

/// The state of [OcptOnSetTextPanel]: the recomposed text and what it was recomposed from.
class _OcptOnSetTextPanelState extends State<OcptOnSetTextPanel> {
  /// The shot list the text was composed from.
  OcptShotListSnapshot? _shotList;

  /// The text of the episode it was composed from.
  String? _fountainText;

  /// The shot whose passage it marks.
  OcptShot? _shot;

  /// The text recomposed.
  OcptOnSetScript _script = OcptOnSetScript.empty;

  /// Build the sheet: short, for the frame of a bottom sheet to place, or filling a column or a
  /// drawer.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final state = widget.state;
    final shot = state.shownShot;
    final shotList = shot == null
        ? (state.shotLists.isEmpty ? null : state.shotLists.first)
        : state.shotListOfShot(shot.id);
    final fountainText = shotList == null ? null : state.scriptTexts[shotList.screenplayId];
    _recomposeIfChanged(shotList, fountainText, shot);

    final script = _script;
    final take = _takeToNote(context, state, shot);
    final stateLine = switch (script.state) {
      OcptOnSetScriptState.noCoverage => shot == null ? null : tr.onSetScriptNoPassage,
      OcptOnSetScriptState.sequenceDeleted => tr.onSetScriptSequenceDeleted,
      OcptOnSetScriptState.passage || OcptOnSetScriptState.emptyEpisode => null,
    };
    final rank = script.shotRank;

    final sheet = OcptOnSetTextSheet(
      script: script,
      shotId: shot?.id,
      shotLabel: rank == null ? null : tr.onSetScriptShotOf(rank, script.shotCount),
      stateLine: stateLine,
      emptyLine: tr.onSetScriptEmpty,
      onTextChangeRequested: state.isReadOnly || take == null
          ? null
          : () => context.read<OcptOnSetTagsBloc>().add(
              OcptOnSetTagsOpenedEvent(
                takeId: take,
                family: OcptTakeTagFamily.dialogue,
                isTextChange: true,
              ),
            ),
      onClosed: widget.isClosable
          ? () => context.read<OcptOnSetBloc>().add(const OcptOnSetPanelClosedEvent())
          : null,
      isFilling: widget.isDocked,
    );

    return sheet;
  }

  /// Recompose the text when what it is composed from changed.
  void _recomposeIfChanged(OcptShotListSnapshot? shotList, String? fountainText, OcptShot? shot) {
    if (identical(shotList, _shotList) && fountainText == _fountainText && shot == _shot) {
      return;
    }

    _shotList = shotList;
    _fountainText = fountainText;
    _shot = shot;
    _script = shotList == null || fountainText == null
        ? OcptOnSetScript.empty
        : ocptOnSetScriptOf(
            shotList: shotList,
            fountainText: fountainText,
            shot: shot,
            printedOf: ocptOnSetScriptPrintedOf,
          );
  }

  /// Get the id of the take a change of the text is noted on: the take reviewed, else the last
  /// one of the shot shown, else its first take when it is shown ready, which the note then saves;
  /// null when the shot has none, where the button is withheld.
  String? _takeToNote(BuildContext context, OcptOnSetState state, OcptShot? shot) {
    if (shot == null) {
      return null;
    }

    final takes = state.takesOf(shot.id);
    if (takes.isEmpty) {
      final pending = state.shownPendingTake?.take;

      return pending?.shotId == shot.id ? pending?.id : null;
    }

    final reviewed = context.select<OcptOnSetTakesBloc, int?>(
      (bloc) => bloc.state.reviewedTakeNumber,
    );
    for (final take in takes) {
      if (take.takeNumber == reviewed) {
        return take.id;
      }
    }

    return takes.last.id;
  }
}
