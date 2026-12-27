// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/ocpt_role.dart';
import 'package:open_cine_prod_tools/models/ocpt_scene_ref.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_camera_body_use.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_editable_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_tracking_flag.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_element_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_element_sheet_on_set_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_element_sheet_scenes_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_element_sheet_sourcing_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_element_sheet_tracking_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_card_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_notes_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_sheet_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_sheet_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_inspector_group.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_delete_action.dart';

/// The resources mode's centre, once an element is selected: the whole element sheet, a single
/// scrolling column edited in place — the header (code, name, tracking badge, category,
/// sub-category, quantity), a two-column grid pairing where it comes from with how far along it is,
/// the read-only `On set` card of a camera body that has recorded something, the full-width scenes
/// card, the read-only card naming the roles concerned, the "why it is
/// needed" and notes card, and `Delete this element` at the very bottom.
///
/// It is `OcptPersonSheet`'s, `OcptRoleSheet`'s and `OcptLocationSheet`'s sibling and follows the
/// same grammar deliberately: the four tabs of the resources mode answer the same gesture — pick a
/// record on the left, edit it in the centre — so they share the header-then-cards shape and the
/// same card and field chrome (`OcptResourcesSheetCard`, `OcptResourcesSheetField`).
///
/// The mock-up shows this tab as a board of every element at once rather than as a sheet; the left
/// dock's list is what carries that grouping here, and the centre is where an item is actually
/// answered for — the tracking flags, the owner, the person bringing it and the scenes needing it
/// are all edits, and the board had nowhere to make them.
///
/// The scenes card is the one outside the grid: a row holds a scene, its own quantity and its own
/// note, which do not fit half a sheet's width — the same reason a person's unavailabilities sit
/// full-width.
///
/// Every callback is always given by the caller (the mode always has an element selected while this
/// widget is built); [isReadOnly] is what this widget uses to null every one of them out before
/// handing it to the part that owns the affordance, so a control added later cannot be gated in one
/// place and forgotten in the other. The mock-up's own "days" column is schedule data and is out of
/// scope here entirely, exactly as a person's and a location's are.
class OcptElementSheet extends StatelessWidget {
  /// The element this sheet shows.
  final OcptElement element;

  /// The person who owns it, or null while nobody of the address book does.
  final OcptPerson? owner;

  /// The person who brings it to set, or null while nobody does.
  final OcptPerson? bringer;

  /// What this element has done on set as the body of a camera, or null when it has nothing to
  /// say. Read for an element of the camera category only.
  final OcptCameraBodyUse? cameraBodyUse;

  /// The whole address book, offered by the owner and bringer pickers.
  final List<OcptPerson> people;

  /// The whole cast: what the `Roles concerned` card resolves this element's own links against.
  final List<OcptRole> roles;

  /// Every scene of the project's screenplay, in source order: what the scenes card names its links
  /// with and picks a new one from.
  final List<OcptSceneRef> scenes;

  /// The current project's currency, an ISO 4217 code, shown as the cost field's suffix.
  final String currencyCode;

  /// Whether what the mode shows is a project version being previewed read-only, which no callback
  /// of this sheet may write through.
  final bool isReadOnly;

  /// [element]'s current value for `field`: a pending edit still in the bloc's debounce, or the
  /// element's own stored value.
  final String Function(OcptElementField field) fieldValueOf;

  /// Called with a field's raw text on every keystroke.
  final void Function(OcptElementField field, String rawValue) onFieldChanged;

  /// Called with the newly picked category.
  final ValueChanged<OcptElementCategory> onCategoryChanged;

  /// Called when the photo slot's reference entry is picked, the native dialog being the caller's
  /// to open.
  final VoidCallback onPhotoPickRequested;

  /// Called when the photo slot's remove entry is picked.
  final VoidCallback onPhotoCleared;

  /// Whether a photo is being added.
  final bool isImportingPhoto;

  /// Called with the newly picked provenance.
  final ValueChanged<OcptElementSourceKind> onSourceKindChanged;

  /// Called with the person who now owns it, or null to clear it.
  final ValueChanged<String?> onOwnerChanged;

  /// Called with the person who now brings it, or null to clear it.
  final ValueChanged<String?> onBringerChanged;

  /// Called with the tracking flag ticked or unticked and what it now holds.
  final void Function(OcptElementTrackingFlag flag, {required bool value}) onTrackingFlagChanged;

  /// Called with the day and the time the element now goes back and the values the change started
  /// from.
  final void Function(DateTime? date, int? minute, {required Map<String, Object?> bases})
  onReturnChanged;

  /// Called with a scene's id when the scenes card's picker adds it.
  final ValueChanged<String> onSceneAssigned;

  /// Called with a link's id and its two fields once a row's local edit is ready to be written.
  final void Function(
    String id, {
    String? quantity,
    String? notes,
    required Map<String, Object?> bases,
  })
  onLinkUpdated;

  /// Called with a link's id when its row's remove control is clicked.
  final ValueChanged<String> onLinkRemoved;

  /// Called when the sheet's own delete action is clicked, the confirmation dialog being the
  /// caller's to open.
  final VoidCallback onDeleteRequested;

  /// Called with a person's id when the `↗` beside the owner or the bringer is clicked.
  final ValueChanged<String> onPersonSheetOpenRequested;

  /// Called with a role's id when one of the `Roles concerned` chips is clicked.
  ///
  /// Given even under a read-only preview, and on purpose: selecting a role writes nothing, and
  /// reading a version is exactly when following a link matters. It is the sibling of
  /// [onPersonSheetOpenRequested], which is handed over unconditionally for the same reason.
  final ValueChanged<String> onRoleSheetOpenRequested;

  /// Get the roles wearing, carrying or made up with this element, in the order its links came in —
  /// the cast's own. A link naming a role the cast no longer holds is left out by
  /// `OcptElementsService.loadElements` already, so nothing here has to guard against one.
  List<OcptRole> get _rolesConcerned {
    final roleById = {for (final role in roles) role.id: role};

    return [
      for (final link in element.roleLinks)
        if (roleById[link.roleId] case final role?) role,
    ];
  }

  /// Class constructor
  const OcptElementSheet({
    super.key,
    required this.element,
    required this.owner,
    required this.bringer,
    required this.people,
    required this.roles,
    required this.scenes,
    required this.currencyCode,
    this.cameraBodyUse,
    this.isReadOnly = false,
    required this.fieldValueOf,
    required this.onFieldChanged,
    required this.onCategoryChanged,
    required this.onPhotoPickRequested,
    required this.onPhotoCleared,
    this.isImportingPhoto = false,
    required this.onSourceKindChanged,
    required this.onOwnerChanged,
    required this.onBringerChanged,
    required this.onTrackingFlagChanged,
    required this.onReturnChanged,
    required this.onSceneAssigned,
    required this.onLinkUpdated,
    required this.onLinkRemoved,
    required this.onDeleteRequested,
    required this.onPersonSheetOpenRequested,
    required this.onRoleSheetOpenRequested,
  });

  /// Build the element sheet as a [SingleChildScrollView].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(26, 20, 26, 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OcptConflictInspectorGroup(
            tableName: 'elements',
            rowId: element.id,
            mode: OcptWorkspaceMode.resources,
          ),
          OcptElementSheetHeader(
            element: element,
            fieldValueOf: fieldValueOf,
            onFieldChanged: isReadOnly ? null : onFieldChanged,
            onCategoryChanged: isReadOnly ? null : onCategoryChanged,
            onPhotoPickRequested: isReadOnly ? null : onPhotoPickRequested,
            onPhotoCleared: isReadOnly ? null : onPhotoCleared,
            isImportingPhoto: isImportingPhoto,
          ),
          const SizedBox(height: 16),
          OcptResourcesCardRow(
            children: [
              OcptElementSheetSourcingCard(
                element: element,
                owner: owner,
                bringer: bringer,
                people: people,
                currencyCode: currencyCode,
                fieldValueOf: fieldValueOf,
                onFieldChanged: isReadOnly ? null : onFieldChanged,
                onSourceKindChanged: isReadOnly ? null : onSourceKindChanged,
                onOwnerChanged: isReadOnly ? null : onOwnerChanged,
                onBringerChanged: isReadOnly ? null : onBringerChanged,
                onPersonSheetOpenRequested: onPersonSheetOpenRequested,
              ),
              OcptElementSheetTrackingCard(
                element: element,
                fieldValueOf: fieldValueOf,
                onFieldChanged: isReadOnly ? null : onFieldChanged,
                onTrackingFlagChanged: isReadOnly ? null : onTrackingFlagChanged,
                onReturnChanged: isReadOnly ? null : onReturnChanged,
              ),
            ],
          ),
          if (element.category == OcptElementCategory.camera)
            if (cameraBodyUse case final use?) ...[
              const SizedBox(height: 12),
              OcptElementSheetOnSetCard(use: use),
            ],
          const SizedBox(height: 12),
          OcptElementSheetScenesCard(
            sceneLinks: element.sceneLinks,
            scenes: scenes,
            onSceneAssigned: isReadOnly ? null : onSceneAssigned,
            onLinkUpdated: isReadOnly ? null : onLinkUpdated,
            onLinkRemoved: isReadOnly ? null : onLinkRemoved,
          ),
          if (_rolesConcerned case final rolesConcerned when rolesConcerned.isNotEmpty) ...[
            const SizedBox(height: 12),
            _RolesConcernedCard(
              rolesConcerned: rolesConcerned,
              onRoleSheetOpenRequested: onRoleSheetOpenRequested,
            ),
          ],
          const SizedBox(height: 12),
          OcptResourcesSheetCard(
            title: tr.resourcesElementPurposeLabel,
            child: OcptResourcesSheetField(
              ownerId: element.id,
              label: "",
              value: fieldValueOf(OcptElementField.purposeNotes),
              multiline: true,
              onChanged: isReadOnly
                  ? null
                  : (value) => onFieldChanged(OcptElementField.purposeNotes, value),
              conflictTableName: 'elements',
              conflictColumnName: OcptElementField.purposeNotes.name,
            ),
          ),
          const SizedBox(height: 12),
          OcptResourcesNotesCard(
            title: tr.resourcesNotesTitle,
            ownerId: element.id,
            value: fieldValueOf(OcptElementField.notes),
            onChanged: isReadOnly ? null : (value) => onFieldChanged(OcptElementField.notes, value),
            conflictTableName: 'elements',
            conflictColumnName: OcptElementField.notes.name,
          ),
          if (!isReadOnly) ...[
            const SizedBox(height: 20),
            OcptDeleteAction(
              label: tr.resourcesDeleteElementAction,
              onDeleteRequested: onDeleteRequested,
            ),
          ],
        ],
      ),
    );
  }
}

/// The `Roles concerned` card: one chip per role, clicked to land on that role's own sheet.
///
/// **Read-only, whatever the sheet's own state.** A role's things are added and removed from the
/// role's sheet, which is where that question belongs; this card is the answer read from the
/// other side, and offering the same edit twice would only invite the two to disagree. It is
/// therefore rendered identically under a version preview — there is nothing here to withhold —
/// and it is absent altogether while no role names this element, an empty card saying nothing a
/// missing one doesn't.
class _RolesConcernedCard extends StatelessWidget {
  /// The roles that name the element.
  final List<OcptRole> rolesConcerned;

  /// Called with the id of the role whose sheet the user asked to open.
  final ValueChanged<String> onRoleSheetOpenRequested;

  /// Class constructor
  const _RolesConcernedCard({required this.rolesConcerned, required this.onRoleSheetOpenRequested});

  /// Build the roles concerned card as an [OcptResourcesSheetCard].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return OcptResourcesSheetCard(
      title: tr.resourcesElementRolesCardTitle,
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final role in rolesConcerned)
            ActionChip(
              label: Text(role.name.isEmpty ? tr.resourcesRoleUnnamed : role.name),
              onPressed: () => onRoleSheetOpenRequested(role.id),
            ),
        ],
      ),
    );
  }
}
