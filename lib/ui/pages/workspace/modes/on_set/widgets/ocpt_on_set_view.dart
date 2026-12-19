// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_layout.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_barred_day.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_no_day_screen.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_wide_day.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_event.dart';

/// The centre of the on-set mode, laid out by the width of the area the mode is drawn in: a
/// phone-shaped column (under [OcptOnSetLayout.portraitFrom]), the shot over a bottom bar with the
/// sheets opening as drawers (up to [OcptOnSetLayout.landscapeFrom]), or three columns with no
/// bottom bar (from it). See [OcptOnSetLayout].
///
/// It is public so that its widget tests pump it with a stubbed bloc.
class OcptOnSetView extends StatelessWidget {
  /// The widest the column of a phone grows, in logical pixels; beyond it the column stays
  /// centred.
  static const double maxWidth = 480;

  /// The control heights of the mode, chosen by the pointer of the platform.
  final OcptOnSetMetrics metrics;

  /// Class constructor
  const OcptOnSetView({super.key, required this.metrics});

  /// Build the view as a [BlocBuilder] choosing the layout by the width it is given.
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
          // The heights follow the text size, so a control holds the words it carries; the
          // typography stays the one of the pointer, since the scale reaches the text itself.
          data: ocptOnSetThemeOf(
            Theme.of(context),
            metrics.scaledBy(state.textSize.scale),
            typography: OcptOnSetTypography.matching(metrics),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final layout = OcptOnSetLayout.ofWidth(constraints.maxWidth);

              return switch (layout) {
                _ when state.selectedDayId == null => Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: maxWidth),
                    child: OcptOnSetNoDayScreen(
                      onOpenScheduleRequested: () => context.read<OcptWorkspaceBloc>().add(
                        const OcptWorkspaceModeSelectedEvent(mode: OcptWorkspaceMode.schedule),
                      ),
                    ),
                  ),
                ),
                OcptOnSetLayout.phone => Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: maxWidth),
                    child: _OcptOnSetDay(state: state, layout: layout),
                  ),
                ),
                OcptOnSetLayout.portrait ||
                OcptOnSetLayout.landscape => _OcptOnSetDay(state: state, layout: layout),
              };
            },
          ),
        ),
      );
    },
  );
}

/// A followed day in [layout], following the takes bloc for the take looked at and its timer.
class _OcptOnSetDay extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// The layout the area calls for.
  final OcptOnSetLayout layout;

  /// Class constructor
  const _OcptOnSetDay({required this.state, required this.layout});

  /// Build the day of the layout.
  @override
  Widget build(BuildContext context) => BlocBuilder<OcptOnSetTakesBloc, OcptOnSetTakesState>(
    builder: (context, takesState) => layout == OcptOnSetLayout.landscape
        ? OcptOnSetWideDay(state: state, takesState: takesState)
        : OcptOnSetBarredDay(
            state: state,
            takesState: takesState,
            isPortrait: layout == OcptOnSetLayout.portrait,
          ),
  );
}
