// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_input.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';

/// The sheet listing the microphones a sound recorder declares, one row each, with its name and,
/// under it in grey, its kind and the role wearing it.
class OcptOnSetMicrophonesSheet extends StatelessWidget {
  /// The short name of the recorder.
  final String recorderLabel;

  /// The microphones of the recorder, in the order of its tracks.
  final List<OcptRecordingInput> inputs;

  /// Gives the name of the role with the id it is handed, or null when it is none.
  final String? Function(String? roleId) wearerNameOf;

  /// Called with the microphone pressed, or null when the rows are withheld.
  final ValueChanged<OcptRecordingInput>? onInputPressed;

  /// Called to declare a new microphone, or null to withhold the button.
  final VoidCallback? onAddRequested;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetMicrophonesSheet({
    super.key,
    required this.recorderLabel,
    required this.inputs,
    required this.wearerNameOf,
    required this.onInputPressed,
    required this.onAddRequested,
    required this.onClosed,
  });

  /// Build the sheet as a [Column]: the header, the rows or the empty sentence, then the button.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final press = onInputPressed;

    return Column(
      children: [
        OcptOnSetSheetHeader(title: tr.onSetMicrophonesTitle(recorderLabel), onClosed: onClosed),
        Expanded(
          child: inputs.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      tr.onSetMicrophonesEmpty,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final input in inputs)
                      ListTile(
                        minTileHeight: metrics.medium,
                        title: Text(input.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          _subtitleOf(tr, input),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: press == null ? null : const Icon(Icons.chevron_right),
                        onTap: press == null ? null : () => press(input),
                      ),
                  ],
                ),
        ),
        if (onAddRequested != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onAddRequested,
                icon: const Icon(Icons.add),
                label: Text(tr.onSetMicrophonesAdd),
              ),
            ),
          ),
      ],
    );
  }

  /// Get the grey line of [input]: its kind, then the name of the role wearing it.
  String _subtitleOf(Tr tr, OcptRecordingInput input) {
    final wearer = wearerNameOf(input.roleId);
    final kind = ocptMicKindLabel(tr, input.kind);

    return wearer == null ? kind : '$kind · $wearer';
  }
}
