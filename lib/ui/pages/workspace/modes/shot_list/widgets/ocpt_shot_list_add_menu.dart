// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// The menu the shot list's `+ Add` button opens: one entry creating an image shot and one
/// creating a planned sound-only take, at the end of the selected sequence.
///
/// Only *asks*: each entry reports through its callback and the mode's bloc does the creating. A
/// null callback withholds its entry, and when both are null [builder] gets a null `onPressed`
/// (the same "nothing can be added right now" a bare button would carry).
class OcptShotListAddMenu extends StatelessWidget {
  /// Called when the `Shot` entry is picked, or null while no shot can be created.
  final VoidCallback? onShotCreated;

  /// Called when the `Sound only` entry is picked, or null while no sound-only take can be
  /// created.
  final VoidCallback? onSoundOnlyCreated;

  /// Builds the button that opens the menu, given the callback that toggles it (null while there
  /// is nothing to add).
  final Widget Function(BuildContext context, VoidCallback? onPressed) builder;

  /// Class constructor
  const OcptShotListAddMenu({
    super.key,
    required this.onShotCreated,
    required this.onSoundOnlyCreated,
    required this.builder,
  });

  /// Build the add menu as a [MenuAnchor] around the button [builder] draws.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final onShotCreated = this.onShotCreated;
    final onSoundOnlyCreated = this.onSoundOnlyCreated;
    final hasEntry = onShotCreated != null || onSoundOnlyCreated != null;

    return MenuAnchor(
      menuChildren: [
        if (onShotCreated != null)
          MenuItemButton(
            key: const ValueKey("shot-list-add-shot-entry"),
            leadingIcon: const Icon(Icons.videocam_outlined),
            onPressed: onShotCreated,
            child: Text(tr.shotListAddShotMenuItem),
          ),
        if (onSoundOnlyCreated != null)
          MenuItemButton(
            key: const ValueKey("shot-list-add-sound-only-entry"),
            leadingIcon: const Icon(Icons.mic_none_outlined),
            onPressed: onSoundOnlyCreated,
            child: Text(tr.shotListAddSoundOnlyMenuItem),
          ),
      ],
      builder: (context, controller, child) => builder(
        context,
        hasEntry ? () => controller.isOpen ? controller.close() : controller.open() : null,
      ),
    );
  }
}
