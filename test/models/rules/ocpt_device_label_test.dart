// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_device_label.dart';

/// Run the tests of how a device is shown.
void main() {
  test('a device with a name goes by it', () {
    expect(ocptDeviceLabel(deviceId: 'device-a3f', names: const {'device-a3f': 'Julie'}), 'Julie');
  });

  test('a device without a name keeps the presence label: its platform and a slice of its id', () {
    expect(
      ocptDeviceLabel(deviceId: 'device-a3f', names: const {}, platform: 'windows'),
      'Windows · a3f',
    );
    expect(ocptDeviceFallbackLabel(platform: '', deviceId: 'ab'), 'ab');
  });

  test('an avatar shows the first letter of the label', () {
    expect(ocptDeviceInitial('julie'), 'J');
    expect(ocptDeviceInitial(''), '?');
    expect(ocptDeviceInitial('🎬 Régie'), '🎬');
  });
}
