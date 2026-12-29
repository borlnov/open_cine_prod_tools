// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/types/ocpt_location_editable_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_owned_file_import_error.dart';
import 'package:open_cine_prod_tools/types/ocpt_set_editable_field.dart';

/// The state of `OcptResourcesLocationsBloc`: the free-text edits typed into the location sheet and
/// its sets card and not yet written.
class OcptResourcesLocationsState extends BlocStateForMixin<OcptResourcesLocationsState> {
  /// Every location field edit currently sitting in the field-edit autosave debounce, keyed by the
  /// location id and the field, holding the raw text last typed for it.
  ///
  /// What a field shows takes this map's entry over the location's own stored value whenever one is
  /// present, so typing is never overwritten by a reload triggered by an unrelated write.
  final Map<(String, OcptLocationField), String> pendingLocationFieldEdits;

  /// Every set field edit currently sitting in the field-edit autosave debounce, keyed by the
  /// **set** id and the field, holding the raw text last typed for it.
  ///
  /// Keyed by the set rather than by the location holding it: a location sheet shows every one of
  /// its sets at once, each with its own code, name and notes, so two sets being typed into are two
  /// pending edits (see `OcptSetField`). Rides the same debounce as [pendingLocationFieldEdits].
  final Map<(String, OcptSetField), String> pendingSetFieldEdits;

  /// The ids of the locations a scouting photo is being added to.
  final Set<String> importingPhotoLocationIds;

  /// The ids of the locations a permit document is being added to.
  final Set<String> importingDocumentLocationIds;

  /// Why the last picked file was not added, until it was shown.
  final OcptOwnedFileImportError? importError;

  /// Class constructor
  const OcptResourcesLocationsState({
    required this.pendingLocationFieldEdits,
    required this.pendingSetFieldEdits,
    this.importingPhotoLocationIds = const {},
    this.importingDocumentLocationIds = const {},
    this.importError,
  });

  /// Build the state of a bloc that holds no pending edit.
  const OcptResourcesLocationsState.init()
    : pendingLocationFieldEdits = const {},
      pendingSetFieldEdits = const {},
      importingPhotoLocationIds = const {},
      importingDocumentLocationIds = const {},
      importError = null;

  /// Copy this state, replacing what is given — each map always replaced wholesale, the caller
  /// computing the full next map.
  @override
  OcptResourcesLocationsState copyWith({
    Map<(String, OcptLocationField), String>? pendingLocationFieldEdits,
    Map<(String, OcptSetField), String>? pendingSetFieldEdits,
    Set<String>? importingPhotoLocationIds,
    Set<String>? importingDocumentLocationIds,
    OcptOwnedFileImportError? importError,
    bool clearsImportError = false,
  }) => OcptResourcesLocationsState(
    pendingLocationFieldEdits: pendingLocationFieldEdits ?? this.pendingLocationFieldEdits,
    pendingSetFieldEdits: pendingSetFieldEdits ?? this.pendingSetFieldEdits,
    importingPhotoLocationIds: importingPhotoLocationIds ?? this.importingPhotoLocationIds,
    importingDocumentLocationIds: importingDocumentLocationIds ?? this.importingDocumentLocationIds,
    importError: clearsImportError ? null : importError ?? this.importError,
  );

  /// Copy this state with a scouting photo being added, or no longer, to location [locationId].
  OcptResourcesLocationsState copyWithPhotoImport({
    required String locationId,
    required bool isImporting,
  }) => copyWith(
    importingPhotoLocationIds: isImporting
        ? {...importingPhotoLocationIds, locationId}
        : importingPhotoLocationIds.difference({locationId}),
  );

  /// Copy this state with a permit document being added, or no longer, to location [locationId].
  OcptResourcesLocationsState copyWithDocumentImport({
    required String locationId,
    required bool isImporting,
  }) => copyWith(
    importingDocumentLocationIds: isImporting
        ? {...importingDocumentLocationIds, locationId}
        : importingDocumentLocationIds.difference({locationId}),
  );

  /// Copy this state with [error] as the reason a picked file was not added, when there is one.
  OcptResourcesLocationsState copyWithImportError(OcptOwnedFileImportError? error) =>
      copyWith(importError: error);

  /// Copy this state once the reason a picked file was not added was shown.
  OcptResourcesLocationsState copyWithImportErrorDismissed() => copyWith(clearsImportError: true);

  /// Copy this state with every pending field edit dropped, of the locations and of their sets.
  OcptResourcesLocationsState copyWithFieldEditsCleared() =>
      copyWith(pendingLocationFieldEdits: const {}, pendingSetFieldEdits: const {});

  /// Copy this state with [pendingLocationFieldEdits] as the edits sitting in the debounce, a
  /// location's field having just been typed into.
  OcptResourcesLocationsState copyWithLocationFieldEditTyped({
    required Map<(String, OcptLocationField), String> pendingLocationFieldEdits,
  }) => copyWith(pendingLocationFieldEdits: pendingLocationFieldEdits);

  /// Copy this state with [pendingSetFieldEdits] as the edits sitting in the debounce, a set's
  /// field having just been typed into.
  OcptResourcesLocationsState copyWithSetFieldEditTyped({
    required Map<(String, OcptSetField), String> pendingSetFieldEdits,
  }) => copyWith(pendingSetFieldEdits: pendingSetFieldEdits);

  /// Copy this state with the edits left once the pending ones were written, each map replaced.
  OcptResourcesLocationsState copyWithFieldEditsWritten({
    required Map<(String, OcptLocationField), String> pendingLocationFieldEdits,
    required Map<(String, OcptSetField), String> pendingSetFieldEdits,
  }) => copyWith(
    pendingLocationFieldEdits: pendingLocationFieldEdits,
    pendingSetFieldEdits: pendingSetFieldEdits,
  );

  /// Copy this state with the edits left once a location was deleted, each map replaced.
  OcptResourcesLocationsState copyWithLocationDeleted({
    required Map<(String, OcptLocationField), String> pendingLocationFieldEdits,
    required Map<(String, OcptSetField), String> pendingSetFieldEdits,
  }) => copyWith(
    pendingLocationFieldEdits: pendingLocationFieldEdits,
    pendingSetFieldEdits: pendingSetFieldEdits,
  );

  /// Copy this state with [pendingSetFieldEdits] as the edits left once a set was removed.
  OcptResourcesLocationsState copyWithSetRemoved({
    required Map<(String, OcptSetField), String> pendingSetFieldEdits,
  }) => copyWith(pendingSetFieldEdits: pendingSetFieldEdits);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    pendingLocationFieldEdits,
    pendingSetFieldEdits,
    importingPhotoLocationIds,
    importingDocumentLocationIds,
    importError,
  ];
}
