// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:path/path.dart' as p;

/// A binary file the resources mode or the budget mode refers to by path, mirroring
/// `OcptAssetsTable` — see its own doc comment and
/// `docs/adr/0013-binary-assets-referenced-by-path.md` for why this never carries bytes.
///
/// `OcptLocationsService` and `OcptBudgetJournalService` are, so far, the two services that load
/// and write `assets` rows — a location's scouting photos and its permit document, a journal
/// entry's own voucher. A person's headshot (`OcptPerson.photoAssetId`) and an element's photo
/// (`OcptElement.photoAssetId`) still carry nothing but their nullable id: their own tabs reference
/// a file the day they offer a picker for one, on the shape this model already fixes.
class OcptAssetRef extends Equatable {
  /// The stable, unique id of this asset (a UUID).
  final String id;

  /// What subject this asset illustrates or documents.
  final OcptAssetKind kind;

  /// The path the row holds: the absolute path of a referenced file on the machine that recorded
  /// it, or the path, relative to the project file, of a file the app owns. See the class doc
  /// comment: a "file not found" marker, not an error, is the expected outcome of a stale one.
  final String path;

  /// The file [path] names on this device, or the empty string when there is none to look for, an
  /// address this device may not follow among them. It says where to look, not that the file is
  /// there.
  final String localPath;

  /// A user-facing label for this asset, free text.
  final String label;

  /// The date and time at which this asset reference was added.
  final DateTime addedAt;

  /// The person this asset belongs to, or null.
  final String? personId;

  /// The location this asset belongs to, or null.
  final String? locationId;

  /// The element this asset belongs to, or null.
  final String? elementId;

  /// The journal entry this asset is the voucher for, or null — see `OcptAssetsTable
  /// .budgetEntryId`'s own doc comment for why this is different in nature from [personId]/
  /// [locationId]/[elementId] even though it fills the same "exactly one of four" slot.
  ///
  /// **Defaulted to null, unlike its three siblings, rather than `required`**: every existing
  /// caller of this constructor predates this field, and every one of them is a person's, a
  /// location's or an element's own asset, which never sets it.
  final String? budgetEntryId;

  /// The date this asset's document becomes valid, or null while nobody has recorded one — never
  /// "valid from the start of time". See `OcptAssetsTable.validFrom`.
  final DateTime? validFrom;

  /// The date this asset's document stops being valid, or null. See [validFrom].
  final DateTime? validUntil;

  /// Get the name the user knows the file by: the label of a file the app owns, whose own name is
  /// a digest, else the name of the referenced file. Empty when an owned file has no label.
  String get displayName => ocptIsOwnedAssetPath(path) ? label : p.basename(path);

  /// Class constructor
  const OcptAssetRef({
    required this.id,
    required this.kind,
    required this.path,
    required this.localPath,
    required this.label,
    required this.addedAt,
    required this.personId,
    required this.locationId,
    required this.elementId,
    this.budgetEntryId,
    required this.validFrom,
    required this.validUntil,
  });

  /// Build an [OcptAssetRef] from its stored [row], whose file on this device is [localPath]:
  /// what the access to the files of the project answers for that row.
  factory OcptAssetRef.fromRow(OcptAssetRow row, {required String localPath}) => OcptAssetRef(
    id: row.id,
    kind: row.kind,
    path: row.path,
    localPath: localPath,
    label: row.label,
    addedAt: row.addedAt,
    personId: row.personId,
    locationId: row.locationId,
    elementId: row.elementId,
    budgetEntryId: row.budgetEntryId,
    validFrom: row.validFrom,
    validUntil: row.validUntil,
  );

  /// Get a string representation of the object, which names neither the file nor its label: what a
  /// person owns is theirs.
  @override
  String toString() => "OcptAssetRef(id: $id, kind: $kind)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    id,
    kind,
    path,
    localPath,
    label,
    addedAt,
    personId,
    locationId,
    elementId,
    budgetEntryId,
    validFrom,
    validUntil,
  ];
}
