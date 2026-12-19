// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_continuity_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_segment_label.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_topic_button.dart';

/// The sheet saying what a photo just taken or imported shows.
///
/// A preview of the photo (a progress while its picture is still being reduced), two segments say
/// what it is about (the shot shown, the whole sequence, the very ones of the note sheet), eight
/// buttons choose its topic, chips name the character it shows, a field types its caption and
/// "Save" keeps it, once its picture is ready. The sheet only asks: it writes nothing, and every
/// callback is the bloc's.
class OcptOnSetPhotoSheet extends StatefulWidget {
  /// The bytes of the thumbnail to preview, or null while the picture is being reduced.
  final Uint8List? previewBytes;

  /// The words of the segment naming the shot shown (`This shot (2/3)`), or null when the photo
  /// cannot be about a shot, which leaves the sequence as the only choice.
  final String? shotSegmentLabel;

  /// Whether the photo is about the whole sequence.
  final bool isWholeSequence;

  /// The topic of the photo.
  final OcptOnSetTopic topic;

  /// The characters of the sequence the photo can show.
  final List<OcptOnSetContinuityChip> characters;

  /// The id of the character the photo shows, or null.
  final String? roleId;

  /// The caption the field starts with.
  final String initialCaption;

  /// Called with whether the photo is about the whole sequence.
  final ValueChanged<bool> onScopeChanged;

  /// Called with the topic chosen.
  final ValueChanged<OcptOnSetTopic> onTopicChanged;

  /// Called with the id of the character chosen, or null for none.
  final ValueChanged<String?> onRoleChanged;

  /// Called with the caption as it is typed.
  final ValueChanged<String> onCaptionChanged;

  /// Called to write the photo.
  final VoidCallback onSaved;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetPhotoSheet({
    super.key,
    required this.previewBytes,
    required this.shotSegmentLabel,
    required this.isWholeSequence,
    required this.topic,
    required this.characters,
    required this.roleId,
    required this.initialCaption,
    required this.onScopeChanged,
    required this.onTopicChanged,
    required this.onRoleChanged,
    required this.onCaptionChanged,
    required this.onSaved,
    required this.onClosed,
  });

  /// Create the state holding the field's controller.
  @override
  State<OcptOnSetPhotoSheet> createState() => _OcptOnSetPhotoSheetState();
}

/// The state of [OcptOnSetPhotoSheet]: the controller of the caption field, seeded once.
class _OcptOnSetPhotoSheetState extends State<OcptOnSetPhotoSheet> {
  /// The controller of the field.
  late final TextEditingController _controller = TextEditingController(text: widget.initialCaption);

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final theme = Theme.of(context);
    final widget = this.widget;
    final preview = widget.previewBytes;

    return Column(
      children: [
        OcptOnSetSheetHeader(title: tr.onSetPhotoSheetTitle, onClosed: widget.onClosed),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              SizedBox(
                height: metrics.large * 2,
                child: Center(
                  child: preview == null
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(height: 8),
                            Text(tr.onSetPhotoProcessing, style: theme.textTheme.bodyMedium),
                          ],
                        )
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.memory(preview, fit: BoxFit.contain),
                        ),
                ),
              ),
              SizedBox(height: metrics.gap),
              if (widget.shotSegmentLabel != null)
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: OcptOnSetSegmentLabel(widget.shotSegmentLabel!),
                      ),
                      ButtonSegment(
                        value: true,
                        label: OcptOnSetSegmentLabel(tr.onSetNoteScopeSequence),
                      ),
                    ],
                    selected: {widget.isWholeSequence},
                    onSelectionChanged: (selection) => widget.onScopeChanged(selection.first),
                  ),
                ),
              SizedBox(height: metrics.gap),
              Wrap(
                spacing: metrics.gap,
                runSpacing: metrics.gap,
                children: [
                  for (final topic in OcptOnSetTopic.values)
                    OcptOnSetTopicButton(
                      topic: topic,
                      isSelected: topic == widget.topic,
                      onPressed: () => widget.onTopicChanged(topic),
                    ),
                ],
              ),
              if (widget.characters.isNotEmpty) ...[
                SizedBox(height: metrics.gap),
                Wrap(
                  spacing: metrics.gap,
                  runSpacing: metrics.gap,
                  children: [
                    for (final character in widget.characters)
                      SizedBox(
                        height: metrics.small,
                        child: ChoiceChip(
                          visualDensity: ocptOnSetSmallDensity(metrics),
                          label: Text(character.name, maxLines: 1),
                          selected: widget.roleId == character.roleId,
                          showCheckmark: false,
                          onSelected: (isSelected) =>
                              widget.onRoleChanged(isSelected ? character.roleId : null),
                        ),
                      ),
                  ],
                ),
              ],
              SizedBox(height: metrics.gap),
              TextField(
                controller: _controller,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(hintText: tr.onSetPhotoCaptionHint),
                onChanged: widget.onCaptionChanged,
              ),
              SizedBox(height: metrics.gap),
            ],
          ),
        ),
        SizedBox(
          height: metrics.large + 2 * metrics.gap,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: metrics.gap),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context)),
                onPressed: preview == null ? null : widget.onSaved,
                child: Text(tr.onSetPhotoSave, style: ocptOnSetBoldLabel),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Release the controller.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
