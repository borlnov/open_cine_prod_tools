// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_popup_sheet.dart';

/// A dialog with content of its own or a list to pick from: an [AlertDialog], or on a phone an
/// [OcptPopupSheet] with the same title, content and actions.
///
/// Show it with [ocptShowPopupDialog], so that the sheet reaches the bottom of the screen.
/// Closing the sheet by a gesture answers null, as dismissing the dialog does.
class OcptPopupDialog extends StatelessWidget {
  /// The title of the dialog.
  final Widget title;

  /// The content, the same in both forms.
  final Widget content;

  /// The buttons under the content.
  final List<Widget> actions;

  /// Whether the content scrolls as a whole, rather than holding a scrolling part of its own.
  final bool isScrollable;

  /// Class constructor
  const OcptPopupDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
    this.isScrollable = false,
  });

  /// Build the dialog or the sheet.
  @override
  Widget build(BuildContext context) {
    if (!ocptIsPhoneWidth(MediaQuery.sizeOf(context).width)) {
      return SafeArea(
        child: AlertDialog(
          scrollable: isScrollable,
          title: title,
          content: content,
          actions: actions,
        ),
      );
    }

    const padding = EdgeInsets.symmetric(horizontal: 16);

    return OcptPopupSheet(
      onClose: () => globalGetIt().get<OcptRouterManager>().pop(),
      header: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: DefaultTextStyle.merge(style: Theme.of(context).textTheme.titleMedium, child: title),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: isScrollable
                ? SingleChildScrollView(padding: padding, child: content)
                : Padding(padding: padding, child: content),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: OverflowBar(
              alignment: MainAxisAlignment.end,
              overflowAlignment: OverflowBarAlignment.end,
              spacing: 8,
              children: actions,
            ),
          ),
        ],
      ),
    );
  }
}

/// Show the dialog [builder] makes, an [OcptPopupDialog], and answer what it popped.
Future<T?> ocptShowPopupDialog<T>(BuildContext context, {required WidgetBuilder builder}) =>
    showDialog<T>(context: context, useSafeArea: false, builder: builder);
