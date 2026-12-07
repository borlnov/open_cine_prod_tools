// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_day.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_bottom_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_day_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_live_band.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_next_up_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_no_day_screen.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_banner.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_event.dart';

/// The centre of the on-set mode: a phone-shaped column, at most [maxWidth] wide and centred on a
/// wider screen, holding either the shot being shot over its body, or a sheet (the day, what is
/// next up), and the bottom bar under it.
///
/// It is public so that its widget tests pump it with a stubbed bloc.
class OcptOnSetView extends StatelessWidget {
  /// The widest the column grows, in logical pixels; beyond it the column stays centred.
  static const double maxWidth = 480;

  /// The control heights of the mode, chosen by the pointer of the platform.
  final OcptOnSetMetrics metrics;

  /// Class constructor
  const OcptOnSetView({super.key, required this.metrics});

  /// Build the view as a centred, width-limited [BlocBuilder].
  @override
  Widget build(BuildContext context) => BlocBuilder<OcptOnSetBloc, OcptOnSetState>(
    builder: (context, state) {
      if (state.isLoading) {
        return const Center(child: CircularProgressIndicator());
      }

      final mediaQuery = MediaQuery.of(context);

      return MediaQuery(
        data: mediaQuery.copyWith(textScaler: TextScaler.linear(state.textSize.scale)),
        child: Theme(
          data: ocptOnSetThemeOf(Theme.of(context), metrics),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: maxWidth),
              child: state.selectedDayId == null
                  ? OcptOnSetNoDayScreen(
                      onOpenScheduleRequested: () => context.read<OcptWorkspaceBloc>().add(
                        const OcptWorkspaceModeSelectedEvent(mode: OcptWorkspaceMode.schedule),
                      ),
                    )
                  : _OcptOnSetDayColumn(state: state),
            ),
          ),
        ),
      );
    },
  );
}

/// The column of a followed day: the area above the bottom bar, then the bar.
class _OcptOnSetDayColumn extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const _OcptOnSetDayColumn({required this.state});

  /// Build the column.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final modeBloc = context.read<OcptOnSetBloc>();
    final shotBloc = context.read<OcptOnSetShotBloc>();
    final isReadOnly = state.isReadOnly;
    final liveShot = state.liveShot;
    final next = liveShot == null ? null : ocptOnSetShotAfter(state.lines, liveShot.id);
    final isProgressOffered =
        !state.isConsulting && liveShot?.status == OcptShotStatus.shot && next != null;

    final String? gestureLabel;
    final VoidCallback? onGesture;
    if (state.isConsulting) {
      gestureLabel = tr.onSetBackToLive;
      onGesture = () => modeBloc.add(const OcptOnSetLiveRestoredEvent());
    } else if (isProgressOffered && !isReadOnly) {
      gestureLabel = tr.onSetProgressGesture(state.validatedShotCount, state.dayShots.length);
      onGesture = () => shotBloc.add(OcptOnSetShotDesignatedEvent(shotId: next.id));
    } else {
      gestureLabel = null;
      onGesture = null;
    }

    return Column(
      children: [
        Expanded(
          child: switch (state.panel) {
            OcptOnSetPanel.day => OcptOnSetDaySheet(
              days: state.days,
              selectedDayId: state.selectedDayId,
              textSize: state.textSize,
              onDaySelected: (dayId) => modeBloc.add(OcptOnSetDaySelectedEvent(dayId: dayId)),
              onTextSizeSelected: (size) =>
                  modeBloc.add(OcptOnSetTextSizeSelectedEvent(textSize: size)),
              onClosed: () => modeBloc.add(const OcptOnSetPanelClosedEvent()),
            ),
            OcptOnSetPanel.nextUp => OcptOnSetNextUpSheet(
              lines: state.lines,
              liveShotId: liveShot?.id,
              onShotSelected: (shotId) => modeBloc.add(OcptOnSetShotConsultedEvent(shotId: shotId)),
              onClosed: () => modeBloc.add(const OcptOnSetPanelClosedEvent()),
            ),
            OcptOnSetPanel.none => _OcptOnSetShotArea(
              state: state,
              shot: state.shownShot,
              liveShot: liveShot,
              isReadOnly: isReadOnly,
            ),
          },
        ),
        OcptOnSetBottomBar(
          gestureLabel: gestureLabel,
          onGestureRequested: onGesture,
          isNextUpOpen: state.panel == OcptOnSetPanel.nextUp,
          onNextUpRequested: () =>
              modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.nextUp)),
        ),
      ],
    );
  }
}

/// The shot area: the live band while another shot is viewed, the banner and the body.
class _OcptOnSetShotArea extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// The shot shown, or null while there is none.
  final OcptShot? shot;

  /// The shot being shot, or null while there is none.
  final OcptShot? liveShot;

  /// Whether what writes is withheld.
  final bool isReadOnly;

  /// Class constructor
  const _OcptOnSetShotArea({
    required this.state,
    required this.shot,
    required this.liveShot,
    required this.isReadOnly,
  });

  /// Build the area.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final modeBloc = context.read<OcptOnSetBloc>();
    final shotBloc = context.read<OcptOnSetShotBloc>();
    final current = shot;

    if (current == null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              Text(
                tr.onSetNoCurrentShot,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge,
              ),
              Text(
                tr.onSetNoCurrentShotHint,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        if (state.isConsulting)
          OcptOnSetLiveBand(
            liveShot: liveShot,
            onRestored: () => modeBloc.add(const OcptOnSetLiveRestoredEvent()),
          ),
        OcptOnSetShotBanner(shot: current, isConsulted: state.isConsulting),
        Expanded(
          child: OcptOnSetBody(
            shot: current,
            isConsulted: state.isConsulting,
            onValidateRequested: isReadOnly
                ? null
                : () => shotBloc.add(OcptOnSetShotValidatedEvent(shotId: current.id)),
            onUndoRequested: isReadOnly
                ? null
                : () => shotBloc.add(OcptOnSetShotValidationUndoneEvent(shotId: current.id)),
            onRedoRequested: isReadOnly
                ? null
                : () => shotBloc.add(OcptOnSetShotRedoRequestedEvent(shotId: current.id)),
            onMakeCurrentRequested: isReadOnly
                ? null
                : () => shotBloc.add(OcptOnSetShotDesignatedEvent(shotId: current.id)),
          ),
        ),
      ],
    );
  }
}
