// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_tab.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_tab_bar.dart';

/// The narrowest width the tab bar is laid out at, in logical pixels.
const double _tabBarMinWidth = 360;

/// The drawing of the help page on the four lists: the tabs of the left panel and the add button at
/// the foot of a list, and on a compact layout the toolbar button that opens the panel first.
class OcptResourcesHelpListsDrawing extends StatelessWidget {
  /// Whether the layout is compact, where the lists sit in a panel closed at first.
  final bool isCompact;

  /// Class constructor
  const OcptResourcesHelpListsDrawing({super.key, required this.isCompact});

  /// Build the panel as a [Column].
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isCompact)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Padding(
                  padding: EdgeInsets.all(6),
                  child: Icon(Icons.view_sidebar_outlined, size: 24),
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.arrow_forward, size: 18, color: scheme.onSurfaceVariant),
            ],
          ),
        // The bar is laid out at the width it needs for its four labels and scaled down to the room
        // there is, so that no label is cut on a phone.
        LayoutBuilder(
          builder: (context, constraints) => FittedBox(
            child: SizedBox(
              width: max(constraints.maxWidth, _tabBarMinWidth),
              child: OcptResourcesTabBar(activeTab: OcptResourcesTab.people, onTabSelected: (_) {}),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: FilledButton(
            onPressed: () {},
            child: Text(Tr.of(context).resourcesAddPersonAction),
          ),
        ),
      ],
    );
  }
}
