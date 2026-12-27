// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// The filled frame standing for a storyboard image whose file is not on this device, so that its
/// marks keep a ground.
class OcptStoryboardMissingImage extends StatelessWidget {
  /// Whether the frame says in words that the image is not here, under its icon: a thumbnail is too
  /// small for it.
  final bool isDescribed;

  /// Class constructor
  const OcptStoryboardMissingImage({super.key, this.isDescribed = false});

  /// Build the frame as a filled [Container] around an icon, and its words when [isDescribed].
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      color: colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.image_not_supported_outlined, color: colorScheme.onSurfaceVariant),
          if (isDescribed)
            Flexible(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                child: Text(
                  Tr.of(context).storyboardImageMissing,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colorScheme.onSurfaceVariant),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
