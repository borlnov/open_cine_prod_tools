// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';

/// The VAT rate and the receipt of a movement: side by side, or the receipt under the VAT rate on
/// a phone, where half a dialog leaves the lines of a receipt no room.
class OcptBudgetVatReceiptFields extends StatelessWidget {
  /// The VAT rate field.
  final Widget vat;

  /// The receipt field.
  final Widget receipt;

  /// Class constructor
  const OcptBudgetVatReceiptFields({super.key, required this.vat, required this.receipt});

  /// Build the two fields as a [Column] on a phone, else a [Row].
  @override
  Widget build(BuildContext context) => ocptIsPhoneWidth(MediaQuery.sizeOf(context).width)
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [vat, receipt],
        )
      : Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Expanded(child: vat),
            Expanded(child: receipt),
          ],
        );
}
