// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_budget_conflict_reveal.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_tools_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/budget_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/budget_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/events/budget_selection_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/events/budget_workspace_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_flusher_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_object_reveal_host.dart';

/// What ties the budget to the conflicts of its objects: a decision waits for what the mode holds
/// unsaved, and an object a conflict is about is brought into view (its view opened, the object
/// selected) once the mode is loaded.
class OcptBudgetConflictHost extends StatelessWidget {
  /// The object a conflict is about, to bring into view, or null.
  final OcptObjectRevealRequest? request;

  /// The mode below.
  final Widget child;

  /// Class constructor
  const OcptBudgetConflictHost({super.key, required this.request, required this.child});

  /// Build the host as an [OcptConflictFlusherScope] around an [OcptObjectRevealHost].
  @override
  Widget build(BuildContext context) => OcptConflictFlusherScope(
    flush: context.read<OcptBudgetBloc>().flushAllPendingWrites,
    child: BlocSelector<OcptBudgetBloc, OcptBudgetState, bool>(
      selector: (state) => !state.isLoading,
      builder: (context, isReady) => OcptObjectRevealHost(
        request: request,
        isReady: isReady,
        onReveal: (target) {
          final resolved = ocptBudgetObjectTargetOf(target);
          if (resolved != null) {
            _reveal(context.read<OcptBudgetBloc>(), resolved);
          }
        },
        child: child,
      ),
    ),
  );

  /// Open the view that shows [target] and select it.
  void _reveal(OcptBudgetBloc bloc, OcptBudgetObjectTarget target) {
    final id = target.id;
    final (view, toolsView, select) = switch (target.kind) {
      OcptBudgetObjectKind.account => (
        OcptBudgetView.expenses,
        null,
        OcptBudgetAccountSelectedEvent(accountId: id),
      ),
      OcptBudgetObjectKind.line => (
        OcptBudgetView.expenses,
        null,
        OcptBudgetLineSelectedEvent(lineId: id),
      ),
      OcptBudgetObjectKind.commitment => (
        OcptBudgetView.expenses,
        null,
        OcptBudgetCommitmentSelectedEvent(commitmentId: id),
      ),
      OcptBudgetObjectKind.entry => (
        OcptBudgetView.expenses,
        null,
        OcptBudgetEntrySelectedEvent(entryId: id),
      ),
      OcptBudgetObjectKind.resource => (
        OcptBudgetView.resources,
        null,
        OcptBudgetResourceSelectedEvent(resourceId: id),
      ),
      OcptBudgetObjectKind.revenue => (
        OcptBudgetView.resources,
        null,
        OcptBudgetRevenueSelectedEvent(revenueId: id),
      ),
      OcptBudgetObjectKind.share => (
        OcptBudgetView.tools,
        OcptBudgetToolsView.sharing,
        OcptBudgetShareSelectedEvent(shareId: id),
      ),
      OcptBudgetObjectKind.logistics => (OcptBudgetView.tools, OcptBudgetToolsView.logistics, null),
    };
    bloc.add(OcptBudgetViewSelectedEvent(view: view));
    if (toolsView != null) {
      bloc.add(OcptBudgetToolsViewSelectedEvent(toolsView: toolsView));
    }
    if (select != null) {
      bloc.add(select);
    }
  }
}
