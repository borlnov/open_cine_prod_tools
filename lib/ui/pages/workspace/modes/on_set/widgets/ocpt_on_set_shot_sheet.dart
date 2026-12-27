// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_panel.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_new_shot.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_editable_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_list_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_footer.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_missing_image.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_picture.dart';

/// The sheet of a shot of the day: its fields, editable from the set, whether the shot was planned
/// or added during the shoot.
///
/// The text fields are seeded once from the shot, which is why the sheet is keyed by the shot's id
/// where it is built: what the person types is theirs until the shot changes. Every callback that
/// writes is null under a read-only preview, and the control is then withheld.
class OcptOnSetShotSheet extends StatefulWidget {
  /// The shot the sheet is about.
  final OcptShot shot;

  /// The title of the sheet, the code of the shot.
  final String title;

  /// The characters the shot can be given.
  final List<OcptOnSetCharacter> characters;

  /// The first storyboard panel of the shot that has an image, or null.
  final OcptStoryboardPanel? storyboardPanel;

  /// The aspect ratio (width / height) of the frame of the shot.
  final double storyboardAspectRatio;

  /// Called with the field and the text typed, or null to withhold the text fields.
  final void Function(OcptShotListEditableField field, String value)? onFieldChanged;

  /// Called to switch the shot to without sound or back, or null to withhold the switch.
  final VoidCallback? onMosToggled;

  /// Called with a role to give to the shot or take off it, or null to withhold the chips.
  final ValueChanged<String>? onCharacterToggled;

  /// Called with the nature chosen for a planned sound-only shot, or null to withhold the choice.
  final ValueChanged<OcptSoundOnlyKind>? onKindChanged;

  /// Called to mark a shot added on set as complete, or null to withhold the button.
  final VoidCallback? onCompleted;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetShotSheet({
    super.key,
    required this.shot,
    required this.title,
    required this.characters,
    required this.storyboardPanel,
    required this.storyboardAspectRatio,
    required this.onFieldChanged,
    required this.onMosToggled,
    required this.onCharacterToggled,
    required this.onKindChanged,
    required this.onCompleted,
    required this.onClosed,
  });

  /// Create the [_OcptOnSetShotSheetState] holding the text controllers.
  @override
  State<OcptOnSetShotSheet> createState() => _OcptOnSetShotSheetState();
}

/// The state of [OcptOnSetShotSheet]: a controller per text field, seeded once.
class _OcptOnSetShotSheetState extends State<OcptOnSetShotSheet> {
  /// The shot size field.
  late final TextEditingController _shotSize = TextEditingController(text: widget.shot.shotSize);

  /// The framing field, which is the title of a sound-only shot.
  late final TextEditingController _framing = TextEditingController(text: widget.shot.framing);

  /// The camera move field.
  late final TextEditingController _cameraMove = TextEditingController(
    text: widget.shot.cameraMove,
  );

  /// The sound note field.
  late final TextEditingController _sound = TextEditingController(text: widget.shot.sound);

  /// The note field.
  late final TextEditingController _notes = TextEditingController(text: widget.shot.notes);

  /// Build the sheet as a [Column]: the header then the fields, then the button completing a shot
  /// added on set.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final shot = widget.shot;
    final style = ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context));

    return Column(
      children: [
        OcptOnSetSheetHeader(title: widget.title, onClosed: widget.onClosed),
        Expanded(
          child: ListView(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: metrics.gap),
            children: [
              if (shot.isSoundOnly) ...[
                SegmentedButton<OcptSoundOnlyKind>(
                  showSelectedIcon: false,
                  segments: [
                    for (final kind in OcptSoundOnlyKind.values)
                      ButtonSegment(value: kind, label: Text(ocptSoundOnlyKindLabel(tr, kind))),
                  ],
                  selected: {shot.soundOnlyKind!},
                  onSelectionChanged: widget.onKindChanged == null
                      ? null
                      : (selection) => widget.onKindChanged!(selection.first),
                ),
                _OcptOnSetShotSheetField(
                  controller: _framing,
                  label: tr.shotListInspectorSoundOnlyTitleLabel,
                  field: OcptShotListEditableField.framing,
                  onChanged: widget.onFieldChanged,
                ),
              ] else ...[
                _OcptOnSetShotSheetField(
                  controller: _shotSize,
                  label: tr.shotListColumnShotSize,
                  field: OcptShotListEditableField.shotSize,
                  onChanged: widget.onFieldChanged,
                ),
                _OcptOnSetShotSheetField(
                  controller: _framing,
                  label: tr.shotListColumnFraming,
                  field: OcptShotListEditableField.framing,
                  onChanged: widget.onFieldChanged,
                ),
                _OcptOnSetShotSheetField(
                  controller: _cameraMove,
                  label: tr.shotListColumnCameraMove,
                  field: OcptShotListEditableField.cameraMove,
                  onChanged: widget.onFieldChanged,
                ),
              ],
              _OcptOnSetShotSheetCharacters(
                shot: shot,
                characters: widget.characters,
                onToggled: widget.onCharacterToggled,
              ),
              if (shot.isSoundOnly)
                _OcptOnSetShotSheetField(
                  controller: _sound,
                  label: tr.shotListColumnSound,
                  field: OcptShotListEditableField.sound,
                  onChanged: widget.onFieldChanged,
                )
              else ...[
                OcptOnSetListRow(
                  sideMargin: 0,
                  title: Text(tr.shotListInspectorWithSoundLabel),
                  trailing: Switch(
                    // The switch says what most shots have; the stored flag is its opposite.
                    value: !shot.isMos,
                    onChanged: widget.onMosToggled == null ? null : (_) => widget.onMosToggled!(),
                  ),
                  onTap: widget.onMosToggled,
                ),
                _OcptOnSetShotSheetField(
                  controller: _notes,
                  label: tr.onSetShotSheetNote,
                  field: OcptShotListEditableField.notes,
                  onChanged: widget.onFieldChanged,
                  maxLines: 4,
                ),
                if (widget.storyboardPanel case final panel?)
                  _OcptOnSetShotSheetStoryboard(
                    panel: panel,
                    aspectRatio: widget.storyboardAspectRatio,
                  ),
              ],
            ],
          ),
        ),
        if (widget.onCompleted != null && shot.needsCheck)
          OcptOnSetSheetFooter(
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: style,
                onPressed: widget.onCompleted,
                child: Text(tr.shotListNeedsCheckMarkAsCompleteAction),
              ),
            ),
          ),
      ],
    );
  }

  /// Release the controllers.
  @override
  void dispose() {
    _shotSize.dispose();
    _framing.dispose();
    _cameraMove.dispose();
    _sound.dispose();
    _notes.dispose();
    super.dispose();
  }
}

/// A text field of [OcptOnSetShotSheet], left read only when its writes are withheld.
class _OcptOnSetShotSheetField extends StatelessWidget {
  /// The controller holding the text, seeded once.
  final TextEditingController controller;

  /// The label of the field.
  final String label;

  /// The field of the shot the text is written to.
  final OcptShotListEditableField field;

  /// Called with the field and the text typed, or null to withhold the field.
  final void Function(OcptShotListEditableField field, String value)? onChanged;

  /// The most lines the field grows to.
  final int maxLines;

  /// Class constructor
  const _OcptOnSetShotSheetField({
    required this.controller,
    required this.label,
    required this.field,
    required this.onChanged,
    this.maxLines = 1,
  });

  /// Build the field as a [TextField].
  @override
  Widget build(BuildContext context) {
    final write = onChanged;

    return Padding(
      padding: EdgeInsets.only(top: OcptOnSetMetrics.of(context).gap),
      child: TextField(
        controller: controller,
        enabled: write != null,
        minLines: 1,
        maxLines: maxLines,
        decoration: InputDecoration(labelText: label),
        onChanged: write == null ? null : (value) => write(field, value),
      ),
    );
  }
}

/// The characters of a shot as chips, each ticked when the shot has the character.
class _OcptOnSetShotSheetCharacters extends StatelessWidget {
  /// The shot the chips are about.
  final OcptShot shot;

  /// The characters the shot can be given.
  final List<OcptOnSetCharacter> characters;

  /// Called with a role to give or take off, or null to withhold the chips.
  final ValueChanged<String>? onToggled;

  /// Class constructor
  const _OcptOnSetShotSheetCharacters({
    required this.shot,
    required this.characters,
    required this.onToggled,
  });

  /// Build the chips under their title.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final toggle = onToggled;

    return Padding(
      padding: EdgeInsets.only(top: metrics.gap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: metrics.gap,
        children: [
          Text(tr.onSetShotSheetCharacters, style: Theme.of(context).textTheme.labelLarge),
          Wrap(
            spacing: metrics.gap,
            runSpacing: metrics.gap,
            children: [
              for (final character in characters)
                FilterChip(
                  visualDensity: ocptOnSetSmallDensity(metrics),
                  label: Text(character.name),
                  selected: shot.characterRoleIds.contains(character.roleId),
                  onSelected: toggle == null ? null : (_) => toggle(character.roleId),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The first storyboard image of a shot, with its marks, read only.
class _OcptOnSetShotSheetStoryboard extends StatelessWidget {
  /// The panel shown.
  final OcptStoryboardPanel panel;

  /// The aspect ratio (width / height) of the frame of the shot.
  final double aspectRatio;

  /// Class constructor
  const _OcptOnSetShotSheetStoryboard({required this.panel, required this.aspectRatio});

  /// Build the image under its title.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);

    return Padding(
      padding: EdgeInsets.only(top: metrics.gap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: metrics.gap,
        children: [
          Text(tr.onSetShotSheetStoryboard, style: Theme.of(context).textTheme.labelLarge),
          SizedBox(
            height: 96,
            child: AspectRatio(
              aspectRatio: aspectRatio,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(ocptRadiusSmall),
                child: OcptStoryboardPicture(
                  isSmall: true,
                  panel: panel,
                  aspectRatio: aspectRatio,
                  fallbackBuilder: (context) => const OcptStoryboardMissingImage(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
