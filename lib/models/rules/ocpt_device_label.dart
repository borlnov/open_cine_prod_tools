// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Get the short, stable slice of [deviceId] that tells devices apart: its last three characters,
/// or the whole id when it is shorter.
String ocptDeviceIdFragment(String deviceId) =>
    deviceId.length <= 3 ? deviceId : deviceId.substring(deviceId.length - 3);

/// Get the neutral label of a device nobody named: its platform, capitalised, then the
/// [ocptDeviceIdFragment] of its [deviceId], such as `Windows · a3f`; when the [platform] is not
/// known, [unnamedLabel] (the translated word for an unnamed device) stands in its place, such as
/// `Unnamed device · a3f`.
///
/// Never a name: identity here is automatic (`docs/adr/0009`), which a person's chosen name
/// replaces where one exists ([ocptDeviceLabel]).
String ocptDeviceFallbackLabel({
  required String platform,
  required String deviceId,
  required String unnamedLabel,
}) {
  final fragment = ocptDeviceIdFragment(deviceId);
  if (platform.isEmpty) {
    return '$unnamedLabel · $fragment';
  }

  return '${String.fromCharCode(platform.runes.first).toUpperCase()}'
      '${String.fromCharCodes(platform.runes.skip(1))} · $fragment';
}

/// Get how a device is shown: the name its person gave it ([names], by device id), alone when no
/// other device of [names] goes by the same name (trimmed, case-insensitively) and followed by the
/// [ocptDeviceIdFragment] otherwise, so that two of them can be told apart; or, when it has no
/// name, its [ocptDeviceFallbackLabel] carrying [unnamedLabel].
String ocptDeviceLabel({
  required String deviceId,
  required Map<String, String> names,
  required String unnamedLabel,
  String platform = '',
}) {
  final name = names[deviceId];
  if (name == null) {
    return ocptDeviceFallbackLabel(
      platform: platform,
      deviceId: deviceId,
      unnamedLabel: unnamedLabel,
    );
  }

  final key = name.trim().toLowerCase();
  final isShared = names.entries.any(
    (entry) => entry.key != deviceId && entry.value.trim().toLowerCase() == key,
  );

  return isShared ? '$name · ${ocptDeviceIdFragment(deviceId)}' : name;
}

/// Get the initial an avatar shows for [label]: its first letter, upper-cased, or `?` when empty.
String ocptDeviceInitial(String label) =>
    label.isEmpty ? '?' : String.fromCharCode(label.runes.first).toUpperCase();
