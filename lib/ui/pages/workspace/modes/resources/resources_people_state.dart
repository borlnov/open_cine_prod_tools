// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/types/ocpt_owned_file_import_error.dart';
import 'package:open_cine_prod_tools/types/ocpt_person_editable_field.dart';

/// The state of `OcptResourcesPeopleBloc`: the free-text edits typed into the person sheet and not
/// yet written, and the files being added to a person.
class OcptResourcesPeopleState extends BlocStateForMixin<OcptResourcesPeopleState> {
  /// Every field edit currently sitting in the field-edit autosave debounce, keyed by the person id
  /// and the field, holding the raw text last typed for it.
  ///
  /// What a field shows takes this map's entry over the person's own stored value whenever one is
  /// present, so typing is never overwritten by a reload triggered by an unrelated write. An entry
  /// is removed the moment its write lands, whether through the debounce elapsing or an explicit
  /// flush.
  final Map<(String, OcptPersonField), String> pendingFieldEdits;

  /// The ids of the people whose photo is being read and copied into the project.
  final Set<String> importingPhotoPersonIds;

  /// The ids of the people whose document is being read and copied into the project.
  final Set<String> importingDocumentPersonIds;

  /// Why the last picked file was not added, or null when there is nothing to tell.
  final OcptOwnedFileImportError? importError;

  /// Class constructor
  const OcptResourcesPeopleState({
    required this.pendingFieldEdits,
    this.importingPhotoPersonIds = const {},
    this.importingDocumentPersonIds = const {},
    this.importError,
  });

  /// Build the state of a bloc that holds no pending edit.
  const OcptResourcesPeopleState.init()
    : pendingFieldEdits = const {},
      importingPhotoPersonIds = const {},
      importingDocumentPersonIds = const {},
      importError = null;

  /// Copy this state, replacing what is given — each map and set wholesale, the caller computing
  /// the full next one. [importError] is replaced by [clearsImportError] when true.
  @override
  OcptResourcesPeopleState copyWith({
    Map<(String, OcptPersonField), String>? pendingFieldEdits,
    Set<String>? importingPhotoPersonIds,
    Set<String>? importingDocumentPersonIds,
    OcptOwnedFileImportError? importError,
    bool clearsImportError = false,
  }) => OcptResourcesPeopleState(
    pendingFieldEdits: pendingFieldEdits ?? this.pendingFieldEdits,
    importingPhotoPersonIds: importingPhotoPersonIds ?? this.importingPhotoPersonIds,
    importingDocumentPersonIds: importingDocumentPersonIds ?? this.importingDocumentPersonIds,
    importError: clearsImportError ? null : importError ?? this.importError,
  );

  /// Copy this state with person [personId]'s photo marked as being added or not.
  OcptResourcesPeopleState copyWithPhotoImport({
    required String personId,
    required bool isImporting,
  }) => copyWith(
    importingPhotoPersonIds: isImporting
        ? {...importingPhotoPersonIds, personId}
        : importingPhotoPersonIds.difference({personId}),
  );

  /// Copy this state with person [personId]'s document marked as being added or not.
  OcptResourcesPeopleState copyWithDocumentImport({
    required String personId,
    required bool isImporting,
  }) => copyWith(
    importingDocumentPersonIds: isImporting
        ? {...importingDocumentPersonIds, personId}
        : importingDocumentPersonIds.difference({personId}),
  );

  /// Copy this state with [error] to tell, or as it is when there is none.
  OcptResourcesPeopleState copyWithImportError(OcptOwnedFileImportError? error) =>
      copyWith(importError: error);

  /// Copy this state with the reason a file was not added forgotten.
  OcptResourcesPeopleState copyWithImportErrorDismissed() => copyWith(clearsImportError: true);

  /// Copy this state with every pending field edit dropped.
  OcptResourcesPeopleState copyWithFieldEditsCleared() => copyWith(pendingFieldEdits: const {});

  /// Copy this state with [pendingFieldEdits] as the edits sitting in the debounce, a person's
  /// field having just been typed into.
  OcptResourcesPeopleState copyWithFieldEditTyped({
    required Map<(String, OcptPersonField), String> pendingFieldEdits,
  }) => copyWith(pendingFieldEdits: pendingFieldEdits);

  /// Copy this state with [pendingFieldEdits] as the edits left once the pending ones were
  /// written.
  OcptResourcesPeopleState copyWithFieldEditsWritten({
    required Map<(String, OcptPersonField), String> pendingFieldEdits,
  }) => copyWith(pendingFieldEdits: pendingFieldEdits);

  /// Copy this state with [pendingFieldEdits] as the edits left once a person was erased.
  OcptResourcesPeopleState copyWithPersonErased({
    required Map<(String, OcptPersonField), String> pendingFieldEdits,
  }) => copyWith(pendingFieldEdits: pendingFieldEdits);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    pendingFieldEdits,
    importingPhotoPersonIds,
    importingDocumentPersonIds,
    importError,
  ];
}
