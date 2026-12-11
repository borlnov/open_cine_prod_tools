// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_new_shot.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_editable_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_referenced_image.dart';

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

  /// The path of the first storyboard image of the shot, or null.
  final String? storyboardPath;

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
    required this.storyboardPath,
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
                _field(
                  _framing,
                  tr.shotListInspectorSoundOnlyTitleLabel,
                  OcptShotListEditableField.framing,
                ),
              ] else ...[
                _field(_shotSize, tr.shotListColumnShotSize, OcptShotListEditableField.shotSize),
                _field(_framing, tr.shotListColumnFraming, OcptShotListEditableField.framing),
                _field(
                  _cameraMove,
                  tr.shotListColumnCameraMove,
                  OcptShotListEditableField.cameraMove,
                ),
              ],
              _characters(tr, metrics),
              if (shot.isSoundOnly)
                _field(_sound, tr.shotListColumnSound, OcptShotListEditableField.sound)
              else ...[
                SizedBox(
                  height: metrics.medium,
                  child: SwitchListTile(
                    title: Text(tr.onSetShotSheetWithoutSound),
                    value: shot.isMos,
                    onChanged: widget.onMosToggled == null ? null : (_) => widget.onMosToggled!(),
                  ),
                ),
                _field(_notes, tr.onSetShotSheetNote, OcptShotListEditableField.notes, maxLines: 4),
                if (widget.storyboardPath != null) _storyboard(tr, metrics),
              ],
            ],
          ),
        ),
        if (widget.onCompleted != null && shot.needsCheck)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: metrics.gap),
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

  /// Build a text field of the sheet at least [OcptOnSetMetrics.medium] high, left read only when
  /// writes are withheld.
  Widget _field(
    TextEditingController controller,
    String label,
    OcptShotListEditableField field, {
    int maxLines = 1,
  }) {
    final onChanged = widget.onFieldChanged;

    return Padding(
      padding: EdgeInsets.only(top: OcptOnSetMetrics.of(context).gap),
      child: TextField(
        controller: controller,
        enabled: onChanged != null,
        minLines: 1,
        maxLines: maxLines,
        decoration: InputDecoration(labelText: label),
        onChanged: onChanged == null ? null : (value) => onChanged(field, value),
      ),
    );
  }

  /// Build the characters of the shot as chips, each ticked when the shot has the character.
  Widget _characters(Tr tr, OcptOnSetMetrics metrics) {
    final shot = widget.shot;
    final toggle = widget.onCharacterToggled;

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
              for (final character in widget.characters)
                FilterChip(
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

  /// Build the first storyboard image of the shot, read only.
  Widget _storyboard(Tr tr, OcptOnSetMetrics metrics) => Padding(
    padding: EdgeInsets.only(top: metrics.gap),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: metrics.gap,
      children: [
        Text(tr.onSetShotSheetStoryboard, style: Theme.of(context).textTheme.labelLarge),
        SizedBox(
          height: 96,
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(ocptRadiusSmall),
              child: OcptReferencedImage(
                path: widget.storyboardPath,
                fallbackBuilder: (context) => const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      ],
    ),
  );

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
