// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_device_label.dart';

/// Run the tests of how a device is shown.
void main() {
  const unnamed = 'Unnamed device';

  test('a device with a unique name goes by it alone', () {
    expect(
      ocptDeviceLabel(
        deviceId: 'device-a3f',
        names: const {'device-a3f': 'Julie', 'device-b4e': 'Marc'},
        unnamedLabel: unnamed,
      ),
      'Julie',
    );
  });

  test('a device without a name or a platform is an unnamed device with a slice of its id', () {
    expect(
      ocptDeviceLabel(deviceId: 'device-a3f', names: const {}, unnamedLabel: unnamed),
      'Unnamed device · a3f',
    );
    expect(
      ocptDeviceFallbackLabel(platform: '', deviceId: 'ab', unnamedLabel: unnamed),
      'Unnamed device · ab',
    );
  });

  test('a device without a name keeps the presence label when its platform is known', () {
    expect(
      ocptDeviceLabel(
        deviceId: 'device-a3f',
        names: const {},
        platform: 'windows',
        unnamedLabel: unnamed,
      ),
      'Windows · a3f',
    );
  });

  test('devices sharing a name, trimmed and whatever the case, show a slice of their id', () {
    const names = {'device-a3f': 'Julie', 'device-b4e': ' julie ', 'device-c5d': 'Marc'};

    expect(
      ocptDeviceLabel(deviceId: 'device-a3f', names: names, unnamedLabel: unnamed),
      'Julie · a3f',
    );
    expect(
      ocptDeviceLabel(deviceId: 'device-b4e', names: names, unnamedLabel: unnamed),
      ' julie  · b4e',
    );
    expect(ocptDeviceLabel(deviceId: 'device-c5d', names: names, unnamedLabel: unnamed), 'Marc');
  });

  test('an avatar shows the first letter of the label', () {
    expect(ocptDeviceInitial('julie'), 'J');
    expect(ocptDeviceInitial(''), '?');
    expect(ocptDeviceInitial('🎬 Régie'), '🎬');
  });
}
