// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_font_families.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_role.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_word_layout.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_coverage_range.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_field_suggestions.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_check_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_difficulty_axis.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_editable_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_character_chips.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_coverage_summary.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_difficulty_rating.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_inspector_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_inspector_read_only_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_status_pill.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_inspector_group.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_delete_action.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_section_title.dart';

/// The width of the abbreviation field's own box, sitting right under the shot size it abbreviates:
/// enough for the three or four characters an abbreviation ever holds (`PM`, `GP`, `TGP`), so the
/// field says how much is expected of it rather than offering a full-width box for two letters.
const double _abbreviationFieldWidth = 96;

/// The shot list's right dock inspector tab: every field of the selected shot, editable in place.
///
/// Purely presentational, like the screenplay editor's own `OcptEditorInspectorPanel`: the shot
/// list mode is the only caller, wiring every callback to `OcptShotListBloc` events and computing
/// [fieldValueOf] from the bloc's own pending-edit map so a field shows what was just typed while
/// its 2 s autosave debounce is still running.
///
/// Everything a shot's *scheduling* decides is deliberately absent, because the shooting schedule
/// mode is what will own it: the header's status pill is a read-out rather than a control, and the
/// Production section has no shooting day and no planned takes. The metadata tab still reads those
/// two out, once they exist.
///
/// A shot needing checking shows a `Needs checking` callout right under the header, before the
/// character chips: the localised [OcptShotCheckReason], and a `Mark as checked` button
/// ([onMarkAsChecked]). Scenario coverage is its own section, [OcptShotCoverageSummary], between
/// the character chips and the Image section: a read-only list of the extracts the shot covers,
/// the selecting itself happening in the dialog [onSelectCoverageRequested] opens.
///
/// [isReadOnly] turns the whole panel into a read-out: the fields still show their values (and stay
/// selectable, so they can be copied), and every control that would write — the chips, the
/// difficulty dots, the coverage actions, `Mark as checked`, `Delete shot` — is withheld. It is the
/// panel rather than its caller that hands each part its null callback, so a control added later
/// cannot be forgotten in one place and gated in the other.
class OcptShotInspectorPanel extends StatelessWidget {
  /// The selected shot, or null while none is (the empty state).
  final OcptShot? shot;

  /// [shot]'s sequence heading (a real scene's own heading, or an orphaned shot's
  /// `OcptShot.orphanedHeading`), shown under the header and in the Production section. Ignored
  /// while [shot] is null.
  final String sequenceHeading;

  /// A group drawn under the header and before the character chips, naming what the active centre
  /// view adds to the découpage every view shares — `OcptStoryboardPanelsGroup` on the board, null
  /// on the table. The panel's own [isReadOnly] keeps gating
  /// everything under this slot; the group takes its own `isReadOnly` for what it draws itself.
  final Widget? leadingGroup;

  /// [shot]'s sequence display number (a real scene's `displaySceneNumber`, or the orphan
  /// placeholder), shown in the Production section. Ignored while [shot] is null.
  final String sequenceDisplayNumber;

  /// Every role of the whole production's cast, for the character chips.
  final List<OcptRole> roles;

  /// The project-wide suggestion lists for the fields that have one.
  final OcptShotFieldSuggestions suggestions;

  /// [shot]'s scene, laid out into the scenario coverage editor's blocks and words, or null for
  /// an orphaned shot (its scene's text is gone). Ignored while [shot] is null.
  final OcptScriptWordLayout? coverageLayout;

  /// Every other shot's coverage ranges of [coverageLayout]'s scene, keyed by that shot's code.
  /// Ignored while [shot] is null.
  final Map<String, List<OcptShotCoverageRange>> otherShotsCoverageRanges;

  /// The ids of [shot]'s own coverage ranges currently disagreeing with the scene's text. Ignored
  /// while [shot] is null.
  final Set<String> staleCoverageRangeIds;

  /// [shot]'s current value for the given `field`: a pending edit still in the bloc's debounce,
  /// or the shot's own stored value, formatted for an editable field (an empty string for a
  /// missing value, never [ocptShotListEmptyValue]).
  final String Function(OcptShotListEditableField field) fieldValueOf;

  /// Called when a difficulty dot is clicked.
  final void Function(OcptShotDifficultyAxis axis, int value) onDifficultyChanged;

  /// Called with the new value when the `With sound` / `No sound` segments are switched.
  final ValueChanged<bool> onMosChanged;

  /// Called with the new nature when one of the nature segments of a planned sound-only take is
  /// picked.
  final ValueChanged<OcptSoundOnlyKind> onSoundOnlyKindChanged;

  /// Called with a role's id when its chip is toggled.
  final ValueChanged<String> onCharacterToggled;

  /// Called with a typed name when the character chips' `＋ Add` field is submitted.
  final ValueChanged<String> onCharacterAdded;

  /// Called with a field's raw text on every keystroke.
  final void Function(OcptShotListEditableField field, String rawValue) onFieldChanged;

  /// Called when the coverage section's `Select…` button is clicked, to open the dialog a shot's
  /// coverage is selected in.
  final VoidCallback onSelectCoverageRequested;

  /// Called when the coverage editor's `Clear all` action is clicked.
  final VoidCallback onCoverageClearAll;

  /// Called when the `Needs checking` callout's `Mark as checked` button is clicked.
  final VoidCallback onMarkAsChecked;

  /// Called when the "Delete shot" action is clicked, or null while there is no shot to delete,
  /// which withholds the action.
  final VoidCallback? onDeleteRequested;

  /// Whether what the mode shows is a project version being previewed read-only, which no callback
  /// of this panel may write through.
  final bool isReadOnly;

  /// Class constructor
  const OcptShotInspectorPanel({
    super.key,
    required this.shot,
    required this.sequenceHeading,
    this.leadingGroup,
    required this.sequenceDisplayNumber,
    required this.roles,
    required this.suggestions,
    required this.coverageLayout,
    required this.otherShotsCoverageRanges,
    required this.staleCoverageRangeIds,
    required this.fieldValueOf,
    required this.onDifficultyChanged,
    required this.onMosChanged,
    required this.onSoundOnlyKindChanged,
    required this.onCharacterToggled,
    required this.onCharacterAdded,
    required this.onFieldChanged,
    required this.onSelectCoverageRequested,
    required this.onCoverageClearAll,
    required this.onMarkAsChecked,
    required this.onDeleteRequested,
    this.isReadOnly = false,
  });

  /// Build the shot inspector panel as a [ListView].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final shot = this.shot;

    if (shot == null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          tr.shotListNoShotSelectedHint,
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      );
    }

    if (shot.isSoundOnly) {
      return _OcptSoundOnlyInspector(panel: this, shot: shot);
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        OcptConflictInspectorGroup(
          tableName: 'shots',
          rowId: shot.id,
          mode: OcptWorkspaceMode.shotList,
        ),
        Row(
          children: [
            Text(
              tr.shotListInspectorHeaderTitle(ocptShotCodeLabelOf(tr, shot)),
              style: theme.textTheme.titleSmall?.copyWith(
                fontFamily: ocptMonospaceFontFamily,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            OcptShotStatusPill(status: shot.status),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          sequenceHeading,
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),

        if (shot.needsCheck && shot.checkReason != null) ...[
          _OcptShotNeedsCheckCallout(
            reason: shot.checkReason!,
            onMarkAsChecked: isReadOnly ? null : onMarkAsChecked,
          ),
          const SizedBox(height: 16),
        ],

        if (leadingGroup != null) ...[leadingGroup!, const SizedBox(height: 16)],

        OcptSectionTitle(title: tr.shotListInspectorCharactersSectionTitle),
        const SizedBox(height: 8),
        OcptShotCharacterChips(
          roles: roles,
          attachedRoleIds: shot.characterRoleIds,
          onToggled: isReadOnly ? null : onCharacterToggled,
          onCharacterAdded: isReadOnly ? null : onCharacterAdded,
        ),
        const SizedBox(height: 16),

        OcptSectionTitle(title: tr.shotListInspectorCoverageSectionTitle),
        const SizedBox(height: 8),
        OcptShotCoverageSummary(
          layout: coverageLayout,
          ownRanges: shot.coverageRanges,
          otherShotsRanges: otherShotsCoverageRanges,
          staleRangeIds: staleCoverageRangeIds,
          onSelectRequested: isReadOnly ? null : onSelectCoverageRequested,
          onClearAll: isReadOnly ? null : onCoverageClearAll,
        ),
        const SizedBox(height: 16),

        OcptSectionTitle(title: tr.shotListInspectorImageSectionTitle),
        const SizedBox(height: 8),
        OcptShotInspectorField(
          shotId: shot.id,
          label: tr.shotListColumnShotSize,
          value: fieldValueOf(OcptShotListEditableField.shotSize),
          suggestions: suggestions.shotSizes,
          onChanged: _onFieldChangedOrNull(OcptShotListEditableField.shotSize),
        ),
        OcptShotInspectorField(
          shotId: shot.id,
          label: tr.shotListColumnAbbreviation,
          value: fieldValueOf(OcptShotListEditableField.abbreviation),
          fieldWidth: _abbreviationFieldWidth,
          onChanged: _onFieldChangedOrNull(OcptShotListEditableField.abbreviation),
        ),
        OcptShotInspectorField(
          shotId: shot.id,
          label: tr.shotListColumnFraming,
          value: fieldValueOf(OcptShotListEditableField.framing),
          suggestions: suggestions.framings,
          multiline: true,
          onChanged: _onFieldChangedOrNull(OcptShotListEditableField.framing),
          conflictTableName: 'shots',
          conflictColumnName: 'framing',
        ),
        OcptShotInspectorField(
          shotId: shot.id,
          label: tr.shotListColumnCameraMove,
          value: fieldValueOf(OcptShotListEditableField.cameraMove),
          suggestions: suggestions.cameraMoves,
          multiline: true,
          onChanged: _onFieldChangedOrNull(OcptShotListEditableField.cameraMove),
          conflictTableName: 'shots',
          conflictColumnName: 'cameraMove',
        ),
        OcptShotInspectorField(
          shotId: shot.id,
          label: tr.shotListColumnLens,
          value: fieldValueOf(OcptShotListEditableField.lens),
          suggestions: suggestions.lenses,
          onChanged: _onFieldChangedOrNull(OcptShotListEditableField.lens),
        ),
        OcptShotInspectorField(
          shotId: shot.id,
          label: tr.shotListColumnFormat,
          value: fieldValueOf(OcptShotListEditableField.recordingFormat),
          suggestions: suggestions.recordingFormats,
          onChanged: _onFieldChangedOrNull(OcptShotListEditableField.recordingFormat),
        ),
        const SizedBox(height: 8),

        OcptSectionTitle(
          title: tr.shotListInspectorDifficultySectionTitle(
            ocptFormatShotDifficulty(context, shot.averageDifficulty),
          ),
        ),
        const SizedBox(height: 4),
        OcptShotDifficultyRating(
          label: tr.shotListColumnSet,
          value: shot.difficultySet,
          onChanged: _onDifficultyChangedOrNull(OcptShotDifficultyAxis.set),
        ),
        OcptShotDifficultyRating(
          label: tr.shotListColumnCameraMove,
          value: shot.difficultyCamera,
          onChanged: _onDifficultyChangedOrNull(OcptShotDifficultyAxis.camera),
        ),
        OcptShotDifficultyRating(
          label: tr.shotListDifficultyAxisActing,
          value: shot.difficultyActing,
          onChanged: _onDifficultyChangedOrNull(OcptShotDifficultyAxis.acting),
        ),
        OcptShotDifficultyRating(
          label: tr.shotListColumnSound,
          value: shot.isMos ? 0 : shot.difficultySound,
          onChanged: shot.isMos ? null : _onDifficultyChangedOrNull(OcptShotDifficultyAxis.sound),
          isDisabled: shot.isMos,
        ),
        const SizedBox(height: 16),

        OcptSectionTitle(title: tr.shotListInspectorProductionSectionTitle),
        const SizedBox(height: 8),
        _EstimatedDurationField(
          shot: shot,
          value: fieldValueOf(OcptShotListEditableField.estimatedDuration),
          onChanged: _onFieldChangedOrNull(OcptShotListEditableField.estimatedDuration),
        ),
        OcptShotInspectorReadOnlyField(
          label: tr.shotListInspectorSequenceLabel,
          value: "$sequenceDisplayNumber — $sequenceHeading",
        ),
        const SizedBox(height: 8),

        OcptSectionTitle(title: tr.shotListInspectorSoundSectionTitle),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          key: const ValueKey("shot-inspector-mos-segments"),
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: false,
              icon: const Icon(Icons.mic_none_outlined, size: 16),
              label: Text(tr.shotListInspectorWithSoundLabel),
            ),
            ButtonSegment(
              value: true,
              icon: const Icon(Icons.mic_off_outlined, size: 16),
              label: Tooltip(
                message: tr.shotListMosTooltip,
                child: Text(tr.shotListInspectorMosLabel),
              ),
            ),
          ],
          selected: {shot.isMos},
          onSelectionChanged: isReadOnly ? null : (selection) => onMosChanged(selection.first),
        ),
        const SizedBox(height: 8),
        OcptShotInspectorField(
          shotId: shot.id,
          label: tr.shotListColumnSound,
          value: fieldValueOf(OcptShotListEditableField.sound),
          suggestions: suggestions.sounds,
          multiline: true,
          onChanged: _onFieldChangedOrNull(OcptShotListEditableField.sound),
          conflictTableName: 'shots',
          conflictColumnName: 'sound',
        ),
        const SizedBox(height: 8),

        OcptSectionTitle(title: tr.shotListInspectorNotesSectionTitle),
        const SizedBox(height: 8),
        OcptShotInspectorField(
          shotId: shot.id,
          label: "",
          value: fieldValueOf(OcptShotListEditableField.notes),
          multiline: true,
          onChanged: _onFieldChangedOrNull(OcptShotListEditableField.notes),
          conflictTableName: 'shots',
          conflictColumnName: 'notes',
        ),
        const SizedBox(height: 8),

        OcptSectionTitle(title: tr.shotListInspectorLocationSectionTitle),
        const SizedBox(height: 8),
        OcptShotInspectorField(
          shotId: shot.id,
          label: "",
          value: fieldValueOf(OcptShotListEditableField.locationNotes),
          multiline: true,
          onChanged: _onFieldChangedOrNull(OcptShotListEditableField.locationNotes),
          conflictTableName: 'shots',
          conflictColumnName: 'locationNotes',
        ),
        const SizedBox(height: 20),

        if (!isReadOnly && onDeleteRequested != null)
          OcptDeleteAction(
            label: tr.shotListDeleteShotAction,
            onDeleteRequested: onDeleteRequested!,
          ),
      ],
    );
  }

  /// Get the `onChanged` an editable field of [field] is given: the one reporting to
  /// [onFieldChanged],
  /// or null while [isReadOnly], which is what makes the field read out its value instead of
  /// accepting a new one.
  ValueChanged<String>? _onFieldChangedOrNull(OcptShotListEditableField field) =>
      isReadOnly ? null : (value) => onFieldChanged(field, value);

  /// Get the `onChanged` a difficulty row of [axis] is given, null under the same condition as
  /// [_onFieldChangedOrNull] and with the same effect: the dots then only read the axis out.
  ValueChanged<int>? _onDifficultyChangedOrNull(OcptShotDifficultyAxis axis) =>
      isReadOnly ? null : (value) => onDifficultyChanged(axis, value);
}

/// The inspector of a planned sound-only take: only what a recording without a camera has — its
/// nature, its title, its characters, its planned duration and its sound note. The camera fields,
/// the difficulty, the storyboard group, the floor plan and the scenario coverage of an image shot
/// are withheld, not disabled.
class _OcptSoundOnlyInspector extends StatelessWidget {
  /// The panel whose callbacks and lists this inspector reads.
  final OcptShotInspectorPanel panel;

  /// The planned sound-only take shown.
  final OcptShot shot;

  /// Class constructor
  const _OcptSoundOnlyInspector({required this.panel, required this.shot});

  /// Build the inspector as a [ListView].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final kind = shot.soundOnlyKind!;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        OcptConflictInspectorGroup(
          tableName: 'shots',
          rowId: shot.id,
          mode: OcptWorkspaceMode.shotList,
        ),
        Row(
          children: [
            const Icon(Icons.mic_none_outlined, size: 16),
            const SizedBox(width: 6),
            Text(
              ocptShotCodeLabelOf(tr, shot),
              style: theme.textTheme.titleSmall?.copyWith(
                fontFamily: ocptMonospaceFontFamily,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          panel.sequenceHeading,
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),

        if (shot.needsCheck && shot.checkReason != null) ...[
          _OcptShotNeedsCheckCallout(
            reason: shot.checkReason!,
            onMarkAsChecked: panel.isReadOnly ? null : panel.onMarkAsChecked,
          ),
          const SizedBox(height: 16),
        ],

        OcptSectionTitle(title: tr.shotListInspectorSoundOnlyKindLabel),
        const SizedBox(height: 8),
        SegmentedButton<OcptSoundOnlyKind>(
          key: const ValueKey("shot-inspector-sound-only-kind"),
          showSelectedIcon: false,
          segments: [
            for (final value in OcptSoundOnlyKind.values)
              ButtonSegment(value: value, label: Text(ocptSoundOnlyKindLabel(tr, value))),
          ],
          selected: {kind},
          onSelectionChanged: panel.isReadOnly
              ? null
              : (selection) => panel.onSoundOnlyKindChanged(selection.first),
        ),
        const SizedBox(height: 16),

        OcptShotInspectorField(
          shotId: shot.id,
          label: tr.shotListInspectorSoundOnlyTitleLabel,
          value: panel.fieldValueOf(OcptShotListEditableField.framing),
          onChanged: panel._onFieldChangedOrNull(OcptShotListEditableField.framing),
        ),
        const SizedBox(height: 8),

        OcptSectionTitle(title: tr.shotListInspectorCharactersSectionTitle),
        const SizedBox(height: 8),
        OcptShotCharacterChips(
          roles: panel.roles,
          attachedRoleIds: shot.characterRoleIds,
          onToggled: panel.isReadOnly ? null : panel.onCharacterToggled,
          onCharacterAdded: panel.isReadOnly ? null : panel.onCharacterAdded,
        ),
        const SizedBox(height: 16),

        _EstimatedDurationField(
          shot: shot,
          value: panel.fieldValueOf(OcptShotListEditableField.estimatedDuration),
          onChanged: panel._onFieldChangedOrNull(OcptShotListEditableField.estimatedDuration),
        ),
        OcptShotInspectorField(
          shotId: shot.id,
          label: tr.shotListColumnSound,
          value: panel.fieldValueOf(OcptShotListEditableField.sound),
          suggestions: panel.suggestions.sounds,
          multiline: true,
          onChanged: panel._onFieldChangedOrNull(OcptShotListEditableField.sound),
          conflictTableName: 'shots',
          conflictColumnName: 'sound',
        ),
        const SizedBox(height: 20),

        if (!panel.isReadOnly && panel.onDeleteRequested != null)
          OcptDeleteAction(
            label: tr.shotListDeleteShotAction,
            onDeleteRequested: panel.onDeleteRequested!,
          ),
      ],
    );
  }
}

/// The estimated duration field of a shot: the one field of the panel whose value is not free text
/// but a `mm:ss` duration, so it is the one with a widget of its own.
///
/// Nothing but digits and the `:` separator can be typed into it
/// ([ocptShotDurationInputFormatters]), its label and its placeholder both state the format, and a
/// badly shaped duration (`1:75`, `1:2:3`) is marked in error under the field — matching what the
/// bloc does with it, which is to leave the shot's stored duration alone until what was typed
/// parses.
class _EstimatedDurationField extends StatelessWidget {
  /// The shot whose duration is edited.
  final OcptShot shot;

  /// The field's current value: what is still pending in the debounce, or the shot's own.
  final String value;

  /// Called with the field's raw text on every keystroke, or null while withheld.
  final ValueChanged<String>? onChanged;

  /// Class constructor
  const _EstimatedDurationField({required this.shot, required this.value, required this.onChanged});

  /// Build the estimated duration field as an [OcptShotInspectorField].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return OcptShotInspectorField(
      shotId: shot.id,
      label: tr.shotListInspectorEstimatedDurationLabel,
      value: value,
      hintText: tr.shotListInspectorEstimatedDurationHint,
      errorText: ocptIsShotDurationValid(value) ? null : tr.shotListInspectorEstimatedDurationError,
      inputFormatters: ocptShotDurationInputFormatters,
      onChanged: onChanged,
    );
  }
}

/// The `Needs checking` callout shown at the top of [OcptShotInspectorPanel] whenever the selected
/// shot's `OcptShot.needsCheck` is set: [reason], localised, and a `Mark as checked` button (`Mark
/// as complete` for a shot added during the shoot).
/// Tinted with [ocptWarningColor], the colour this mode marks everything needing
/// attention with.
class _OcptShotNeedsCheckCallout extends StatelessWidget {
  /// Why the shot needs checking.
  final OcptShotCheckReason reason;

  /// Called when the `Mark as checked` button is clicked, or null while the shot may not be marked
  /// (a project version being previewed read-only) — the warning is then stated with no answer to
  /// it, which is exactly what a read-only view can offer.
  final VoidCallback? onMarkAsChecked;

  /// Class constructor
  const _OcptShotNeedsCheckCallout({required this.reason, required this.onMarkAsChecked});

  /// Build the shot needs check callout as a [Container].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final color = ocptWarningColor(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: ocpt_theme.ocptSelectedStateAlpha),
        borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusMedium),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_reasonLabel(tr), style: theme.textTheme.bodySmall?.copyWith(color: color)),
                if (onMarkAsChecked != null) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton(
                      onPressed: onMarkAsChecked,
                      // Filled with the callout's own warning colour rather than the accent, so it
                      // reads as the answer to the warning it sits in; the label takes the theme's
                      // `surface` because the two warning colours are built to carry against it —
                      // near-black under the light amber of the dark theme, near-white under the
                      // darkened amber of the light one.
                      style: FilledButton.styleFrom(
                        backgroundColor: color,
                        foregroundColor: theme.colorScheme.surface,
                      ),
                      child: Text(
                        reason == OcptShotCheckReason.addedOnSet
                            ? tr.shotListNeedsCheckMarkAsCompleteAction
                            : tr.shotListNeedsCheckMarkAsCheckedAction,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Get the localised label of [reason].
  String _reasonLabel(Tr tr) => switch (reason) {
    OcptShotCheckReason.coveredTextChanged => tr.shotListNeedsCheckReasonCoveredTextChanged,
    OcptShotCheckReason.coverageOutOfBounds => tr.shotListNeedsCheckReasonCoverageOutOfBounds,
    OcptShotCheckReason.sceneDeleted => tr.shotListNeedsCheckReasonSceneDeleted,
    OcptShotCheckReason.addedOnSet => tr.shotListNeedsCheckReasonAddedOnSet,
  };
}
