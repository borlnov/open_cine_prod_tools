// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';

/// One column of the board: the tasks standing at one status, under their count.
///
/// Its cards are built as they come into view, and it brings the card of a task just created
/// there.
class OcptProductionBoardColumn extends StatefulWidget {
  /// The status of the column.
  final OcptTaskStatus status;

  /// The tasks of the column, in their order.
  final List<OcptTask> tasks;

  /// Builds the card of a task.
  final Widget Function(OcptTask task, Key? key) cardBuilder;

  /// Whether a card held is over the column.
  final bool isHovered;

  /// The id of the task to bring into view, or null.
  final String? revealedTaskId;

  /// Called once that task is in view.
  final VoidCallback onRevealed;

  /// Class constructor
  const OcptProductionBoardColumn({
    super.key,
    required this.status,
    required this.tasks,
    required this.cardBuilder,
    required this.isHovered,
    required this.revealedTaskId,
    required this.onRevealed,
  });

  /// Create the [_OcptProductionBoardColumnState] holding the scroll.
  @override
  State<OcptProductionBoardColumn> createState() => _OcptProductionBoardColumnState();
}

/// The state of [OcptProductionBoardColumn]: the scroll of its cards.
class _OcptProductionBoardColumnState extends State<OcptProductionBoardColumn> {
  /// The scroll of the cards.
  final ScrollController _scroll = ScrollController();

  /// The key of the card being looked for.
  final GlobalKey _revealKey = GlobalKey();

  /// The task being looked for, or null.
  String? _lookedFor;

  /// Look for the task asked for from the start.
  @override
  void initState() {
    super.initState();
    _startLooking();
  }

  /// Look for a task asked for since.
  @override
  void didUpdateWidget(OcptProductionBoardColumn oldWidget) {
    super.didUpdateWidget(oldWidget);
    _startLooking();
  }

  /// Build the column as a [DecoratedBox].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tr = Tr.of(context);
    final tasks = widget.tasks;
    final indexes = {for (var index = 0; index < tasks.length; index++) tasks[index].id: index};

    return DecoratedBox(
      decoration: BoxDecoration(
        color: widget.isHovered
            ? Color.alphaBlend(scheme.primary.withValues(alpha: 0.14), scheme.surfaceContainerLow)
            : scheme.surfaceContainerLow,
        border: Border.all(color: widget.isHovered ? scheme.primary : scheme.outlineVariant),
        borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusLarge),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    ocptTaskStatusLabel(tr, widget.status),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  "${tasks.length}",
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          Expanded(
            child: tasks.isEmpty
                ? Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        tr.productionBoardEmptyColumn,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  )
                : ListView.builder(
                    key: Key("production-board-column-${widget.status.name}"),
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 80),
                    itemCount: tasks.length,
                    findChildIndexCallback: (key) => indexes[(key as ValueKey<String>).value],
                    itemBuilder: (context, index) {
                      final task = tasks[index];
                      return Padding(
                        key: ValueKey(task.id),
                        padding: const EdgeInsets.only(bottom: 8),
                        child: widget.cardBuilder(task, task.id == _lookedFor ? _revealKey : null),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  /// Start looking for the task asked for, when it is one of the column's.
  void _startLooking() {
    final taskId = widget.revealedTaskId;
    if (taskId == null || taskId == _lookedFor) {
      return;
    }

    if (widget.tasks.any((task) => task.id == taskId)) {
      _lookedFor = taskId;
      WidgetsBinding.instance.addPostFrameCallback((_) => _look(fromStart: true));
    }
  }

  /// Bring the card looked for into view, going down the column a screenful at a time until it is
  /// built.
  void _look({required bool fromStart}) {
    if (!mounted || !_scroll.hasClients) {
      return;
    }

    final position = _scroll.position;
    final card = _revealKey.currentContext?.findRenderObject();
    if (card != null) {
      unawaited(position.ensureVisible(card, alignment: 0.5));
    } else if (fromStart && position.pixels > 0) {
      position.jumpTo(0);
    } else if (position.pixels < position.maxScrollExtent) {
      position.jumpTo(
        math.min(position.pixels + position.viewportDimension, position.maxScrollExtent),
      );
    } else {
      return;
    }

    if (card == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _look(fromStart: false));
      WidgetsBinding.instance.scheduleFrame();
      return;
    }

    _lookedFor = null;
    widget.onRevealed();
  }

  /// Release the scroll.
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }
}
