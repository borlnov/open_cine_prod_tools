// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_photo_source.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';

/// The short sheet a phone opens when "Photo" is pressed: take a photo with the camera, or choose
/// one in the gallery. A desktop has no such choice and opens its file chooser at once.
class OcptOnSetPhotoSourceSheet extends StatelessWidget {
  /// Called with where the picture comes from.
  final ValueChanged<OcptOnSetPhotoSource> onSourceSelected;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetPhotoSourceSheet({
    super.key,
    required this.onSourceSelected,
    required this.onClosed,
  });

  /// Build the sheet as a [Column]: the header, then the two buttons.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final style = ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OcptOnSetSheetHeader(title: tr.onSetPhotoSourceTitle, onClosed: onClosed),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
          child: Column(
            spacing: metrics.gap,
            children: [
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: style,
                  onPressed: () => onSourceSelected(OcptOnSetPhotoSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(tr.onSetPhotoSourceCamera, style: ocptOnSetBoldLabel),
                ),
              ),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: style,
                  onPressed: () => onSourceSelected(OcptOnSetPhotoSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(tr.onSetPhotoSourceGallery, style: ocptOnSetBoldLabel),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
