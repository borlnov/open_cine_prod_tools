// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/types/ocpt_export_destination.dart';

/// The bottom sheet asking whether an export is saved on the device or shared.
class OcptExportDestinationSheet extends StatelessWidget {
  /// The width the sheet does not grow past on a tablet.
  static const _maxWidth = 560.0;

  /// Class constructor
  const OcptExportDestinationSheet({super.key});

  /// Build the two choices.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.save_alt),
            title: Text(tr.exportDestinationSaveTitle),
            subtitle: Text(tr.exportDestinationSaveDescription),
            onTap: () => globalGetIt().get<OcptRouterManager>().pop(OcptExportDestination.save),
          ),
          ListTile(
            leading: const Icon(Icons.share),
            title: Text(tr.exportDestinationShareTitle),
            subtitle: Text(tr.exportDestinationShareDescription),
            onTap: () => globalGetIt().get<OcptRouterManager>().pop(OcptExportDestination.share),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  /// Show the sheet and answer the choice made, or null when it is closed without one.
  static Future<OcptExportDestination?> show(BuildContext context) =>
      showModalBottomSheet<OcptExportDestination>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        constraints: const BoxConstraints(maxWidth: _maxWidth),
        builder: (context) => const OcptExportDestinationSheet(),
      );
}
