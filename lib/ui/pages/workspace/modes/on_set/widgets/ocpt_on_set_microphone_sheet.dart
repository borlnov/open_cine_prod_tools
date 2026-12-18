// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_mic_wearer.dart';
import 'package:open_cine_prod_tools/types/ocpt_mic_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';

/// The short sheet that declares or edits one microphone of a sound recorder: its name, its kind
/// as four segments and, for a lavalier, the role wearing it among the project's.
///
/// Choosing the wearer proposes the name `HF <role>` while the name is empty or is still the one
/// proposed before.
class OcptOnSetMicrophoneSheet extends StatefulWidget {
  /// The name the microphone has, or an empty text for a new one.
  final String initialLabel;

  /// The kind the microphone has, `other` for a new one.
  final OcptMicKind initialKind;

  /// The id of the role wearing the microphone, or null.
  final String? initialRoleId;

  /// The roles of the project, which a lavalier may be worn by.
  final List<OcptMicWearer> wearers;

  /// Whether the microphone is a new one.
  final bool isNew;

  /// Called with the name, the kind and the wearer to write.
  final void Function(String label, OcptMicKind kind, String? roleId) onSaved;

  /// Called to remove the microphone, or null to withhold the button (a new microphone has none).
  final VoidCallback? onRemoveRequested;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetMicrophoneSheet({
    super.key,
    required this.initialLabel,
    required this.initialKind,
    required this.initialRoleId,
    required this.wearers,
    required this.isNew,
    required this.onSaved,
    required this.onRemoveRequested,
    required this.onClosed,
  });

  /// Create the state holding the typed name, the kind and the wearer.
  @override
  State<OcptOnSetMicrophoneSheet> createState() => _OcptOnSetMicrophoneSheetState();
}

/// The state of [OcptOnSetMicrophoneSheet]: the name field, the kind and the wearer chosen.
class _OcptOnSetMicrophoneSheetState extends State<OcptOnSetMicrophoneSheet> {
  /// The controller of the name field.
  late final TextEditingController _controller = TextEditingController(text: widget.initialLabel);

  /// The kind chosen.
  late OcptMicKind _kind = widget.initialKind;

  /// The id of the role chosen, or null.
  late String? _roleId = widget.initialRoleId;

  /// The name last proposed from a role, which the next choice may replace.
  String? _suggestion;

  /// Build the sheet as a [Column]: the scrolling fields and the buttons in the foot.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);
    final segmentStyle = ocptOnSetSmallButtonStyle(
      metrics,
      typography,
    ).copyWith(padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 4)));

    return Column(
      children: [
        OcptOnSetSheetHeader(
          title: widget.isNew ? tr.onSetMicrophoneNewTitle : tr.onSetMicrophoneEditTitle,
          onClosed: widget.onClosed,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            children: [
              TextField(
                controller: _controller,
                decoration: InputDecoration(labelText: tr.onSetMicrophoneNameLabel),
                onChanged: (_) => setState(() {}),
              ),
              SizedBox(height: metrics.gap),
              Text(tr.onSetMicrophoneKindLabel, style: theme.textTheme.labelLarge),
              SizedBox(height: metrics.gap),
              Row(
                spacing: metrics.gap,
                children: [
                  for (final kind in OcptMicKind.values)
                    Expanded(
                      child: _kind == kind
                          ? FilledButton(
                              style: segmentStyle,
                              onPressed: () => setState(() => _kind = kind),
                              child: _OcptOnSetMicSegmentLabel(kind: kind),
                            )
                          : OutlinedButton(
                              style: segmentStyle,
                              onPressed: () => setState(() => _kind = kind),
                              child: _OcptOnSetMicSegmentLabel(kind: kind),
                            ),
                    ),
                ],
              ),
              if (_kind == OcptMicKind.lavalier) ...[
                SizedBox(height: metrics.gap),
                Text(tr.onSetMicrophoneWearerLabel, style: theme.textTheme.labelLarge),
                SizedBox(height: metrics.gap),
                if (widget.wearers.isEmpty)
                  Text(
                    tr.onSetMicrophoneNoWearers,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  Wrap(
                    spacing: metrics.gap,
                    runSpacing: metrics.gap,
                    children: [
                      for (final wearer in widget.wearers)
                        if (_roleId == wearer.roleId)
                          FilledButton(
                            style: ocptOnSetSmallButtonStyle(metrics, typography),
                            onPressed: () => _chooseWearer(tr, wearer),
                            child: Text(wearer.name),
                          )
                        else
                          OutlinedButton(
                            style: ocptOnSetSmallButtonStyle(metrics, typography),
                            onPressed: () => _chooseWearer(tr, wearer),
                            child: Text(wearer.name),
                          ),
                    ],
                  ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: metrics.gap,
            children: [
              FilledButton(
                style: ocptOnSetLargeButtonStyle(metrics, typography),
                onPressed: _controller.text.trim().isEmpty ? null : _submit,
                child: Text(tr.onSetSaveAction),
              ),
              if (widget.onRemoveRequested != null)
                OutlinedButton(
                  onPressed: widget.onRemoveRequested,
                  child: Text(tr.onSetMicrophoneRemoveAction),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// Choose the role [wearer], proposing the name of the microphone from it while the name is
  /// still empty or the one proposed before.
  void _chooseWearer(Tr tr, OcptMicWearer wearer) {
    final current = _controller.text.trim();
    setState(() {
      _roleId = wearer.roleId;
      if (current.isEmpty || current == _suggestion) {
        _suggestion = tr.onSetMicrophoneSuggestedName(wearer.name);
        _controller.text = _suggestion!;
      }
    });
  }

  /// Hand the microphone over, keeping the wearer only for a lavalier.
  void _submit() {
    final label = _controller.text.trim();
    if (label.isEmpty) {
      return;
    }

    widget.onSaved(label, _kind, _kind == OcptMicKind.lavalier ? _roleId : null);
  }

  /// Release the controller.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

/// The label of a kind segment, shrunk to fit its width.
class _OcptOnSetMicSegmentLabel extends StatelessWidget {
  /// The kind the segment stands for.
  final OcptMicKind kind;

  /// Class constructor
  const _OcptOnSetMicSegmentLabel({required this.kind});

  /// Build the label as a [FittedBox] over one line of text.
  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(ocptMicKindLabel(Tr.of(context), kind), maxLines: 1),
  );
}
