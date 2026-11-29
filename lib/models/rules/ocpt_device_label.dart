// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Get the neutral label of a device nobody named: its platform, capitalised, then a short, stable
/// slice of its [deviceId] (the last three characters, or the whole id when it is shorter), such as
/// `Windows · a3f`; the slice alone when the [platform] is not known.
///
/// Never a name: identity here is automatic (`docs/adr/0009`), which a person's chosen name
/// replaces where one exists ([ocptDeviceLabel]).
String ocptDeviceFallbackLabel({required String platform, required String deviceId}) {
  final fragment = deviceId.length <= 3 ? deviceId : deviceId.substring(deviceId.length - 3);
  if (platform.isEmpty) {
    return fragment;
  }

  return '${platform[0].toUpperCase()}${platform.substring(1)} · $fragment';
}

/// Get how a device is shown: the name its person gave it ([names], by device id) or, when it has
/// none, its [ocptDeviceFallbackLabel].
String ocptDeviceLabel({
  required String deviceId,
  required Map<String, String> names,
  String platform = '',
}) => names[deviceId] ?? ocptDeviceFallbackLabel(platform: platform, deviceId: deviceId);

/// Get the initial an avatar shows for [label]: its first letter, upper-cased, or `?` when empty.
String ocptDeviceInitial(String label) => label.isEmpty ? '?' : label.substring(0, 1).toUpperCase();
