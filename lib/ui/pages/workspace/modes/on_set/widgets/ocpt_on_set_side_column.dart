// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_side_segment.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_continuity_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_prep_parts.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_takes_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_text_panel.dart';

/// The right column of the wide layout: three segments, the text, the continuity notes and the log
/// of the takes, and the one chosen under them.
///
/// The segment is a choice of this view, held here and neither stored nor shared: it opens on the
/// continuity for the roles that prepare what follows (their body holds what to prepare) and on
/// the text for the others; the mode keys it by role, so it starts over when the role changes. The
/// continuity keeps the topics the role reads.
class OcptOnSetSideColumn extends StatefulWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetSideColumn({super.key, required this.state});

  /// Create the state holding the segment chosen.
  @override
  State<OcptOnSetSideColumn> createState() => _OcptOnSetSideColumnState();
}

/// The state of [OcptOnSetSideColumn]: the segment chosen.
class _OcptOnSetSideColumnState extends State<OcptOnSetSideColumn> {
  /// The segment shown.
  late OcptOnSetSideSegment _segment = _segmentOpenedFor(widget.state.role);

  /// Build the segments over the segment chosen.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final state = widget.state;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
          child: SizedBox(
            height: OcptOnSetMetrics.of(context).small,
            width: double.infinity,
            child: SegmentedButton<OcptOnSetSideSegment>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: OcptOnSetSideSegment.text,
                  label: Text(tr.onSetTextAccess, maxLines: 1),
                ),
                ButtonSegment(
                  value: OcptOnSetSideSegment.continuity,
                  label: Text(tr.onSetContinuityAccess, maxLines: 1),
                ),
                ButtonSegment(
                  value: OcptOnSetSideSegment.takes,
                  label: Text(tr.onSetTakesAccess, maxLines: 1),
                ),
              ],
              selected: {_segment},
              onSelectionChanged: (selection) => setState(() => _segment = selection.first),
            ),
          ),
        ),
        Expanded(
          child: switch (_segment) {
            OcptOnSetSideSegment.text => OcptOnSetTextPanel(
              state: state,
              isDocked: true,
              isClosable: false,
            ),
            OcptOnSetSideSegment.continuity => OcptOnSetContinuityPanel(
              state: state,
              topics: ocptOnSetTopicsOf(state.role),
              isClosable: false,
            ),
            OcptOnSetSideSegment.takes => OcptOnSetTakesPanel(state: state, isDocked: true),
          },
        ),
      ],
    );
  }

  /// Get the segment the column opens on for [role].
  static OcptOnSetSideSegment _segmentOpenedFor(OcptOnSetRole role) => switch (role) {
    OcptOnSetRole.production ||
    OcptOnSetRole.hairMakeUpCostume ||
    OcptOnSetRole.setAndProps => OcptOnSetSideSegment.continuity,
    OcptOnSetRole.scriptSupervisor ||
    OcptOnSetRole.cinematographer ||
    OcptOnSetRole.director ||
    OcptOnSetRole.sound => OcptOnSetSideSegment.text,
  };
}
