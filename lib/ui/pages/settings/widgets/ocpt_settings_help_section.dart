// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// The settings page's "Help" section card: whether the help of a mode opens by itself the first
/// time the mode is opened on this device.
///
/// The sentence under the switch says what turning it on does, since it is the one way back to the
/// help of the modes whose help was already shown.
class OcptSettingsHelpSection extends StatelessWidget {
  /// Whether the help of a mode opens by itself.
  final bool isAutomatic;

  /// Called with the new value when the switch is turned.
  final ValueChanged<bool> onAutomaticChanged;

  /// Class constructor
  const OcptSettingsHelpSection({
    required this.isAutomatic,
    required this.onAutomaticChanged,
    super.key,
  });

  /// Build the settings help section as a [Card].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr.settingsModeHelpSectionTitle, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr.settingsModeHelpLabel),
              subtitle: Text(tr.settingsModeHelpDescription),
              value: isAutomatic,
              onChanged: onAutomaticChanged,
            ),
          ],
        ),
      ),
    );
  }
}
