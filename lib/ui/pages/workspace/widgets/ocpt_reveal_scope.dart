// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_reveal_ticket.dart';

/// Hand the ticket of the object being revealed to the lists below, which scroll it into view.
///
/// It holds the ticket for a short while only: a list that mounts later, once the user went on
/// elsewhere, finds none and stays where it opens.
class OcptRevealScope extends InheritedNotifier<ValueNotifier<OcptRevealTicket?>> {
  /// Class constructor
  const OcptRevealScope({
    super.key,
    required ValueNotifier<OcptRevealTicket?> ticket,
    required super.child,
  }) : super(notifier: ticket);

  /// Get the ticket being handed over around [context], or null, subscribing to its changes.
  static OcptRevealTicket? ticketOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<OcptRevealScope>()?.notifier?.value;
}
