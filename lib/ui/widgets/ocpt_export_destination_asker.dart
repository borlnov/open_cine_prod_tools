// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter/widgets.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/types/ocpt_export_destination.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_export_destination_sheet.dart';

/// The widget answering the export manager when it asks where an export goes.
class OcptExportDestinationAsker extends StatefulWidget {
  /// The application's routed content.
  final Widget child;

  /// Class constructor
  const OcptExportDestinationAsker({super.key, required this.child});

  /// Create the state registering the question.
  @override
  State<OcptExportDestinationAsker> createState() => _OcptExportDestinationAskerState();
}

/// State of [OcptExportDestinationAsker], holding the registration of the question.
class _OcptExportDestinationAskerState extends State<OcptExportDestinationAsker> {
  /// Register the question of where an export goes.
  @override
  void initState() {
    super.initState();
    globalGetIt().get<OcptExportManager>().deviceSaveService.destinationAsker = _askDestination;
  }

  /// Build the child, which the question is shown over.
  @override
  Widget build(BuildContext context) => widget.child;

  /// Show the sheet asking where an export goes, over whichever route is on top. Without a
  /// navigator there is nobody to ask, so the export is shared.
  Future<OcptExportDestination?> _askDestination() async {
    final context = globalGetIt()
        .get<OcptRouterManager>()
        .router
        .routerDelegate
        .navigatorKey
        .currentContext;
    if (context == null) {
      return OcptExportDestination.share;
    }

    return OcptExportDestinationSheet.show(context);
  }
}
