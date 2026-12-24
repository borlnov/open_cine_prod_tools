// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';

/// The room the floating add button takes above the band the budget centre already keeps under its
/// views, in logical pixels.
const double _ocptBudgetAddButtonClearance = 56;

/// Get the room a budget view leaves under its last row for the floating add button: none, except
/// on a phone, where the button otherwise covers the figures at the bottom.
///
/// A view scrolling as a whole adds it to the end of its scroll; one with a pinned foot is shortened
/// by it from the centre.
double ocptBudgetAddButtonClearanceOf(BuildContext context) =>
    ocptIsPhoneWidth(MediaQuery.sizeOf(context).width) ? _ocptBudgetAddButtonClearance : 0;
