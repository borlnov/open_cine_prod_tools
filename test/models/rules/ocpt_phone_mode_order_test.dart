// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_phone_mode_order.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// Run the tests of the phone mode order.
void main() {
  const classic = [
    OcptWorkspaceMode.screenplay,
    OcptWorkspaceMode.schedule,
    OcptWorkspaceMode.onSet,
    OcptWorkspaceMode.production,
    OcptWorkspaceMode.breakdown,
    OcptWorkspaceMode.shotList,
    OcptWorkspaceMode.resources,
    OcptWorkspaceMode.budget,
  ];

  test('nothing stored gives the classic order', () {
    expect(ocptPhoneModeOrderOf(null), classic);
  });

  test('the modes the stored order does not name follow it, in the classic order', () {
    expect(ocptPhoneModeOrderOf([OcptWorkspaceMode.budget, OcptWorkspaceMode.screenplay]), [
      OcptWorkspaceMode.budget,
      OcptWorkspaceMode.screenplay,
      OcptWorkspaceMode.schedule,
      OcptWorkspaceMode.onSet,
      OcptWorkspaceMode.production,
      OcptWorkspaceMode.breakdown,
      OcptWorkspaceMode.shotList,
      OcptWorkspaceMode.resources,
    ]);
  });

  test('an order stored before a mode existed puts that mode with the ones it does not name', () {
    final before = [
      for (final mode in OcptWorkspaceMode.values)
        if (mode != OcptWorkspaceMode.production) mode,
    ];

    expect(ocptPhoneModeOrderOf(before).last, OcptWorkspaceMode.production);
  });

  test('a duplicate counts once, and an empty order is the classic one', () {
    final order = ocptPhoneModeOrderOf([OcptWorkspaceMode.budget, OcptWorkspaceMode.budget]);

    expect(order.first, OcptWorkspaceMode.budget);
    expect(order, hasLength(OcptWorkspaceMode.values.length));
    expect(order.toSet(), OcptWorkspaceMode.values.toSet());
    expect(ocptPhoneModeOrderOf([]), classic);
  });
}
