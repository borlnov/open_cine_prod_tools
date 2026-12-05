// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/ocpt_episode.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/ocpt_removed_role_alert.dart';
import 'package:open_cine_prod_tools/models/ocpt_role.dart';
import 'package:open_cine_prod_tools/models/ocpt_role_candidate.dart';
import 'package:open_cine_prod_tools/models/ocpt_role_collision_alert.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_role_origin.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_candidate_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_editable_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_delete_action.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_person_picker.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_sheet_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_sheet_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_role_sheet_candidates_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_role_sheet_elements_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_role_sheet_episodes_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_role_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_inspector_group.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_role_alert_banner.dart';

/// The separator joining the names of the other roles a cast member holds.
const String _otherRolesSeparator = ", ";

/// The resources mode's centre, once a role is selected: the whole role sheet, a single scrolling
/// column edited in place — the header (avatar, name, cast member, kind, rank), the removed-role
/// alert when this very role is the orphaned one, the casting card, the candidates card naming who
/// was seen for the part, the episodes card naming where the role speaks, the things card naming
/// what the role wears, carries and is made up with, the casting notes card, and `Delete this role`
/// at the very bottom.
///
/// It is `OcptPersonSheet`'s sibling and follows the same grammar deliberately: the two tabs of the
/// resources mode answer the same gesture — pick a record on the left, edit it in the centre — so
/// they share the header-then-cards shape and the same card and field chrome
/// (`OcptResourcesSheetCard`, `OcptResourcesSheetField`).
///
/// The candidates card ([OcptRoleSheetCandidatesCard]) sits right under the casting card and the
/// episodes card ([OcptRoleSheetEpisodesCard]) right under that, because that is the order the
/// questions are asked in: who plays them, who was seen, where they appear, then what they wear —
/// and the episodes card is drawn at all only while the project holds more than one episode (a
/// single-episode project names no episode anywhere,
/// `docs/adr/0019-one-project-several-episodes.md` §8).
///
/// The removed-role alert is shown **inside the sheet of the role it names**, not stacked above
/// whichever sheet happens to be open: the cast list of the left dock is what points at it, so the
/// alert sits where the answers to it apply. It follows that a project with three orphaned roles
/// shows one alert at a time rather than three at once, and that an orphaned role's deletion is
/// asked for in the banner rather than at the bottom of the sheet (see [_showsDeleteAction]).
///
/// Every callback is always given by the caller (the mode always has a role selected while this
/// widget is built); [isReadOnly] is what this widget uses to null every one of them out before
/// handing it to the part that owns the affordance, so a control added later cannot be gated in
/// one place and forgotten in the other.
class OcptRoleSheet extends StatelessWidget {
  /// The role this sheet shows.
  final OcptRole role;

  /// The person cast in [role], or null while it is uncast.
  final OcptPerson? castMember;

  /// The other roles [castMember] holds, or empty while [role] is uncast or its cast member holds
  /// only this one.
  final List<OcptRole> otherRoles;

  /// The whole address book, offered by the cast member picker and, once the role's own
  /// candidates are excluded, by the candidates card's own picker.
  final List<OcptPerson> people;

  /// This role's own live candidacies, in their own `sortKey` order — what the candidates card
  /// draws.
  final List<OcptRoleCandidate> candidates;

  /// A candidacy's current note: a pending edit still sitting in the bloc's debounce, or the
  /// candidacy's own stored value. Mirrors [fieldValueOf], one level down.
  final String Function(String candidateId) candidateNotesValueOf;

  /// The whole elements catalogue: what the things card reads this role's links out of, and what
  /// its picker offers.
  final List<OcptElement> elements;

  /// Every episode of the project, in display order — what the episodes card reads out and offers,
  /// while there is more than one.
  final List<OcptEpisode> episodes;

  /// The orphaned-role alert to report inside this sheet, or null while [role] is not orphaned.
  final OcptRemovedRoleAlert? removedRoleAlert;

  /// The screenplay roles [removedRoleAlert] can be merged into, ignored while it is null. See
  /// `OcptResourcesState.mergeTargetsOf`.
  final List<OcptRole> mergeTargets;

  /// The name-collision alert to report inside this sheet, or null while [role] collides with
  /// nothing, or is itself [removedRoleAlert]'s own (the two variants are mutually exclusive on
  /// screen: an orphaned role's own alert always wins).
  final OcptRoleCollisionAlert? collisionAlert;

  /// Called with `(sourceRoleId, targetRoleId)` when a merge is requested, either variant. Null
  /// (or [isReadOnly]) withholds every merge affordance.
  final void Function(String sourceRoleId, String targetRoleId)? onMergeRequested;

  /// Whether what the mode shows is a project version being previewed read-only, which no callback
  /// of this sheet may write through.
  final bool isReadOnly;

  /// [role]'s current value for `field`: a pending edit still in the bloc's debounce, or the
  /// role's own stored value.
  final String Function(OcptRoleField field) fieldValueOf;

  /// Called with a field's raw text on every keystroke.
  final void Function(OcptRoleField field, String rawValue) onFieldChanged;

  /// Called with the person now cast in this role, or null to uncast it.
  final ValueChanged<String?> onCastChanged;

  /// Called with this role's newly picked kind.
  final ValueChanged<OcptRoleKind> onKindChanged;

  /// Called when the sheet's own delete action is clicked, the confirmation dialog being the
  /// caller's to open.
  final VoidCallback onDeleteRequested;

  /// Called when the orphaned role's alert is answered `Keep as a silent role`.
  final VoidCallback onOrphanedRoleKept;

  /// Called with a person's id when the header's cast member line is clicked.
  final ValueChanged<String> onPersonSheetOpenRequested;

  /// Called with a person's id when the candidates card's own picker adds them.
  final ValueChanged<String> onCandidateAdded;

  /// Called with a candidacy's id and its newly picked status — every status gesture the
  /// candidates card's `⋮` menu offers, `Retain` and `Drop` included.
  final void Function(String candidateId, OcptRoleCandidateStatus status) onCandidateStatusChanged;

  /// Called with a candidacy's id and its newly picked audition date (or null, once cleared).
  final void Function(String candidateId, DateTime? auditionedOn) onCandidateAuditionDateChanged;

  /// Called with a candidacy's id and its note's raw text on every keystroke.
  final void Function(String candidateId, String rawValue) onCandidateNotesChanged;

  /// Called with a candidacy's id when the candidates card's `⋮` menu's `Remove this candidate`
  /// entry is picked — only asks, the confirmation dialog being the caller's to open.
  final ValueChanged<String> onCandidateRemoveRequested;

  /// Called with an element's id when the things card's picker links it to this role.
  final ValueChanged<String> onElementLinked;

  /// Called with a link's id and its note once a things row's local edit is ready to be written.
  final void Function(String id, String notes, Map<String, Object?> bases) onRoleElementUpdated;

  /// Called with a link's id when a things row's remove control is clicked.
  final ValueChanged<String> onRoleElementRemoved;

  /// Called with the full new set of episode ids once the episodes card's own chips are toggled —
  /// only ever reachable for a hand-added role, see [OcptRoleSheetEpisodesCard]'s own doc comment.
  final ValueChanged<Set<String>> onEpisodesChanged;

  /// Tell whether deleting this role would actually remove it, which is what decides that the
  /// delete
  /// action exists at all.
  ///
  /// False for a role a dialogue cue still speaks: `OcptRoleIndexService.reconcile` only ever reads
  /// live rows, so the next save would insert that character right back as a fresh, uncast role —
  /// the deletion would cost the casting and the notes without removing anything. Its existence
  /// belongs to the screenplay, exactly as a scene's does to the scene index, so the way to remove
  /// it is to remove the character's cues.
  ///
  /// True for an **action-detected** role ([ocptRoleIsActionDetected]) even though the screenplay
  /// still names it: `OcptRoleIndexService.reconcile`'s own rule 3 refuses to recreate a role from
  /// a name matching a tombstoned, action-detected one — deliberately, since reading a name out of
  /// an action line is a convention, not a syntax, and an acronym or a shouted word read as a
  /// character needs a way out. Without this, that rule would have nothing to be reached by: the
  /// sheet would offer no gesture at all to reject a false positive.
  ///
  /// True as well for a hand-added role, and for an orphaned one (whose character is gone, so
  /// nothing will re-insert it) — the three cases this getter tells apart all share the one thing
  /// that matters here: nothing in the app will bring the row back once it is gone.
  bool get _canBeDeleted =>
      !role.isFromScreenplay ||
      role.orphanedName != null ||
      ocptRoleIsActionDetected(isFromScreenplay: role.isFromScreenplay, kind: role.kind);

  /// Tell whether the sheet shows its own `Delete this role` action at the bottom.
  ///
  /// An orphaned role is deletable but shows nothing here: the shared role alert banner's orphaned
  /// variant already offers that very answer, paired with the other one — keeping it as a silent
  /// role — and the two belong together. Repeating the action at the bottom of the sheet would ask
  /// the same question twice, once with its alternative and once without. The collision variant
  /// offers no delete of its own, so it never withholds this.
  bool get _showsDeleteAction => _canBeDeleted && removedRoleAlert == null;

  /// Class constructor
  const OcptRoleSheet({
    super.key,
    required this.role,
    required this.castMember,
    required this.otherRoles,
    required this.people,
    required this.candidates,
    required this.candidateNotesValueOf,
    required this.elements,
    required this.episodes,
    required this.removedRoleAlert,
    this.mergeTargets = const [],
    required this.collisionAlert,
    required this.onMergeRequested,
    this.isReadOnly = false,
    required this.fieldValueOf,
    required this.onFieldChanged,
    required this.onCastChanged,
    required this.onKindChanged,
    required this.onDeleteRequested,
    required this.onOrphanedRoleKept,
    required this.onPersonSheetOpenRequested,
    required this.onCandidateAdded,
    required this.onCandidateStatusChanged,
    required this.onCandidateAuditionDateChanged,
    required this.onCandidateNotesChanged,
    required this.onCandidateRemoveRequested,
    required this.onElementLinked,
    required this.onRoleElementUpdated,
    required this.onRoleElementRemoved,
    required this.onEpisodesChanged,
  });

  /// Build the role sheet as a [SingleChildScrollView].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final removedRoleAlert = this.removedRoleAlert;
    final collisionAlert = this.collisionAlert;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(26, 20, 26, 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OcptConflictInspectorGroup(
            tableName: 'roles',
            rowId: role.id,
            mode: OcptWorkspaceMode.resources,
          ),
          OcptRoleSheetHeader(
            role: role,
            castMember: castMember,
            fieldValueOf: fieldValueOf,
            onFieldChanged: isReadOnly ? null : onFieldChanged,
            onKindChanged: isReadOnly ? null : onKindChanged,
            onPersonSheetOpenRequested: onPersonSheetOpenRequested,
          ),
          if (removedRoleAlert != null) ...[
            const SizedBox(height: 16),
            OcptRoleAlertBanner.orphaned(
              alert: removedRoleAlert,
              mergeTargets: mergeTargets,
              isReadOnly: isReadOnly,
              onDeleteRequested: (_) => onDeleteRequested(),
              onKeepRequested: (_) => onOrphanedRoleKept(),
              onMergeRequested: onMergeRequested,
            ),
          ] else if (collisionAlert != null) ...[
            const SizedBox(height: 16),
            OcptRoleAlertBanner.collision(
              alert: collisionAlert,
              isReadOnly: isReadOnly,
              onMergeRequested: onMergeRequested,
            ),
          ],
          const SizedBox(height: 16),
          _CastingCard(sheet: this),
          const SizedBox(height: 12),
          OcptRoleSheetCandidatesCard(
            candidates: candidates,
            people: people,
            notesValueOf: candidateNotesValueOf,
            onCandidateAdded: isReadOnly ? null : onCandidateAdded,
            onStatusChanged: isReadOnly ? null : onCandidateStatusChanged,
            onAuditionDateChanged: isReadOnly ? null : onCandidateAuditionDateChanged,
            onNotesChanged: isReadOnly ? null : onCandidateNotesChanged,
            onCandidateRemoveRequested: isReadOnly ? null : onCandidateRemoveRequested,
          ),
          const SizedBox(height: 12),
          if (episodes.length > 1) ...[
            OcptRoleSheetEpisodesCard(
              episodes: episodes,
              selectedEpisodeIds: role.episodeIds.toSet(),
              onChanged: isReadOnly || role.isFromScreenplay ? null : onEpisodesChanged,
            ),
            const SizedBox(height: 12),
          ],
          OcptRoleSheetElementsCard(
            roleId: role.id,
            elements: elements,
            onElementLinked: isReadOnly ? null : onElementLinked,
            onLinkUpdated: isReadOnly ? null : onRoleElementUpdated,
            onLinkRemoved: isReadOnly ? null : onRoleElementRemoved,
          ),
          const SizedBox(height: 12),
          OcptResourcesSheetCard(
            title: tr.resourcesRoleCastingNotesLabel,
            child: OcptResourcesSheetField(
              ownerId: role.id,
              label: "",
              value: fieldValueOf(OcptRoleField.castingNotes),
              multiline: true,
              hintText: tr.resourcesRoleCastingNotesHint,
              onChanged: isReadOnly
                  ? null
                  : (value) => onFieldChanged(OcptRoleField.castingNotes, value),
              conflictTableName: 'roles',
              conflictColumnName: OcptRoleField.castingNotes.name,
            ),
          ),
          if (!isReadOnly && _showsDeleteAction) ...[
            const SizedBox(height: 20),
            OcptResourcesDeleteAction(
              label: tr.resourcesRoleDeleteAction,
              onDeleteRequested: onDeleteRequested,
            ),
          ],
        ],
      ),
    );
  }
}

/// Build the cast member picker: the shared [OcptResourcesPersonPicker] over the whole address
/// book, withheld (a plain badge, no menu) while the sheet may not be written to.
///
/// It offers no `↗` of its own: the header's cast member line already is the jump to their sheet,
/// and a second arrow next to the drop-down would compete with it (see `OcptRoleSheetHeader`).
class _CastPicker extends StatelessWidget {
  /// The widget this one belongs to.
  final OcptRoleSheet sheet;

  /// Class constructor
  const _CastPicker({required this.sheet});

  /// Build the cast picker as an [OcptResourcesPersonPicker].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    return OcptResourcesPersonPicker(
      people: sheet.people,
      selectedPerson: sheet.castMember,
      label: tr.resourcesRoleCastMemberLabel,
      emptyLabel: tr.resourcesRoleNotCast,
      onChanged: sheet.isReadOnly ? null : sheet.onCastChanged,
    );
  }
}

/// Build the casting card: the cast member picker, and the muted line naming the other roles
/// that same person holds — a read-only remark, the way to reach one of them being the cast list
/// of the left dock.
class _CastingCard extends StatelessWidget {
  /// The widget this one belongs to.
  final OcptRoleSheet sheet;

  /// Class constructor
  const _CastingCard({required this.sheet});

  /// Build the casting card as an [OcptResourcesSheetCard].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);

    return OcptResourcesSheetCard(
      title: tr.resourcesRoleCastingCardTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CastPicker(sheet: sheet),
          if (sheet.otherRoles.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              tr.resourcesRolesListOtherRolesLabel(
                sheet.otherRoles
                    .map((other) => other.name.isEmpty ? tr.resourcesRoleUnnamed : other.name)
                    .join(_otherRolesSeparator),
              ),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
