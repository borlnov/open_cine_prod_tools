// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_wired_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_show_notice.dart';

/// Tell, without blocking, that a merge changed the passage under the caret, and who wrote what
/// changed it when that is known; [seenDecisionEpoch] is how many of this replica's own decisions
/// the editor has reloaded for, and answers the new count. A reload that follows this person's own
/// decision tells nothing: nobody else just changed the passage.
int ocptTellPassageChanged(BuildContext context, int seenDecisionEpoch) {
  final conflicts = ocptMaybeConflictsBloc(context)?.state;
  if (conflicts != null && conflicts.localDecisionEpoch != seenDecisionEpoch) {
    return conflicts.localDecisionEpoch;
  }

  final episodeId = context.read<OcptWorkspaceBloc>().state.selectedEpisodeId;
  final authors = conflicts?.latestForeignAuthorIds ?? const <String, String>{};
  final authorId = episodeId != null
      ? authors[episodeId] ?? ''
      : (authors.length == 1 ? authors.values.single : '');
  final tr = Tr.of(context);
  final message = conflicts == null || authorId.isEmpty
      ? tr.conflictPassageChangedNoticeAnonymous
      : tr.conflictPassageChangedNotice(ocptConflictDeviceLabel(tr, conflicts, authorId));
  ocptShowNotice(context, message, isError: false);

  return seenDecisionEpoch;
}
