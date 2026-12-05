// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// The settings section holding the name this person goes by when they share a project: the
/// people they share with see it beside their changes, in place of a short identifier.
///
/// The field is seeded once from [deviceName] and then holds what the person types, which a later
/// state must not overwrite; the name is sent when the field is submitted or loses the focus.
class OcptSettingsSyncSection extends StatefulWidget {
  /// The name stored for this device when the section was built, or the empty string.
  final String deviceName;

  /// Called with the name the person entered, when they are done with the field.
  final ValueChanged<String> onDeviceNameChanged;

  /// Class constructor
  const OcptSettingsSyncSection({
    super.key,
    required this.deviceName,
    required this.onDeviceNameChanged,
  });

  /// Create the [_OcptSettingsSyncSectionState] holding the field being typed in.
  @override
  State<OcptSettingsSyncSection> createState() => _OcptSettingsSyncSectionState();
}

/// The state of [OcptSettingsSyncSection].
class _OcptSettingsSyncSectionState extends State<OcptSettingsSyncSection> {
  /// The controller of the name field.
  late final TextEditingController _controller;

  /// The name last handed over, so that submitting and then leaving the field says it once.
  late String _sent;

  /// Seed the field with the stored name.
  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.deviceName);
    _sent = widget.deviceName;
  }

  /// Take the stored name once it is read, as long as the person has not typed in the field.
  @override
  void didUpdateWidget(OcptSettingsSyncSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deviceName != widget.deviceName && _controller.text == _sent) {
      _controller.text = widget.deviceName;
      _sent = widget.deviceName;
    }
  }

  /// Build the settings sync section as a [Card].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr.settingsSyncSectionTitle, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Focus(
              onFocusChange: (hasFocus) {
                if (!hasFocus) {
                  _send(_controller.text);
                }
              },
              child: TextField(
                controller: _controller,
                decoration: InputDecoration(
                  labelText: tr.settingsDeviceNameLabel,
                  helperText: tr.settingsDeviceNameHint,
                ),
                onSubmitted: _send,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Hand [name] over unless it is the one last handed over.
  void _send(String name) {
    if (name == _sent) {
      return;
    }

    _sent = name;
    widget.onDeviceNameChanged(name);
  }

  /// Dispose the name controller.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
