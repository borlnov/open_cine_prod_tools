// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_popup.dart';

/// The drawing of the help page on adding a shot: the add button and the two entries of the menu
/// it opens, one under the other when the room is short.
class OcptShotListHelpAddDrawing extends StatelessWidget {
  /// Class constructor
  const OcptShotListHelpAddDrawing({super.key});

  /// Build the button and its menu as a [Wrap].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        FilledButton(onPressed: () {}, child: Text(tr.shotListAddAction)),
        OcptModeHelpPopup(
          children: [
            _Entry(icon: Icons.videocam_outlined, label: tr.shotListAddShotMenuItem),
            _Entry(icon: Icons.mic_none_outlined, label: tr.shotListAddSoundOnlyMenuItem),
          ],
        ),
      ],
    );
  }
}

/// One entry of the menu of [OcptShotListHelpAddDrawing].
class _Entry extends StatelessWidget {
  /// The icon before the label.
  final IconData icon;

  /// The label of the entry.
  final String label;

  /// Class constructor
  const _Entry({required this.icon, required this.label});

  /// Build the entry as a padded [Row].
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    child: Row(
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: 10),
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
      ],
    ),
  );
}
