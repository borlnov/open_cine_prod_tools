// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_mode.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// One object on the way to another, as a person finds it: a scene, a shot, a person, a shooting
/// day. It holds the data the object is named by and no word: the interface words it.
class OcptPlaceStep extends Equatable {
  /// The SQL name of the table of the object.
  final String tableName;

  /// The id of the object.
  final String rowId;

  /// What names the object: a name, a label, a code, a scene number; empty when it has none.
  final String text;

  /// A rank or a time that names the object when it has no text of its own (the minute a block
  /// is anchored at, the rank of a shooting day, of a panel); negative when there is none.
  final int number;

  /// Whether this replica holds no row of that id.
  final bool isMissing;

  /// Whether the row is deleted.
  final bool isDeleted;

  /// Class constructor
  const OcptPlaceStep({
    required this.tableName,
    required this.rowId,
    this.text = '',
    this.number = -1,
    this.isMissing = false,
    this.isDeleted = false,
  });

  /// Get this step as if its row were not deleted.
  OcptPlaceStep copyWithoutDeletion() => OcptPlaceStep(
    tableName: tableName,
    rowId: rowId,
    text: text,
    number: number,
    isMissing: isMissing,
  );

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [tableName, rowId, text, number, isMissing, isDeleted];
}

/// Where an object stands: the objects it belongs to, outermost first, ending with the object
/// itself. A parent that is deleted or that this replica does not hold is a step like another,
/// flagged as such.
class OcptObjectPlace extends Equatable {
  /// The SQL name of the table of the object.
  final String tableName;

  /// The id of the object.
  final String rowId;

  /// The objects on the way, the object last.
  final List<OcptPlaceStep> steps;

  /// Get the production mode the object is edited in, or null when it has none: a document is
  /// edited where the object that owns it is shown (a receipt in the budget, a panel's image in
  /// the shot list), and in the resources when nothing is known of its owner.
  OcptWorkspaceMode? get mode {
    final owner = steps.length > 1 ? steps[steps.length - 2].tableName : null;

    return tableName == 'assets' && owner != null
        ? ocptConflictModeOfTable(owner)
        : ocptConflictModeOfTable(tableName);
  }

  /// Get the object itself.
  OcptPlaceStep get object => steps.last;

  /// Class constructor
  const OcptObjectPlace({required this.tableName, required this.rowId, required this.steps});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [tableName, rowId, steps];
}

/// Get the key an object is looked up by in a map of places.
String ocptPlaceKey(String tableName, String rowId) => '$tableName/$rowId';

/// What a person needs, besides the conflicts themselves, to read the objects and the values they
/// are about.
class OcptFieldConflictContext extends Equatable {
  /// The places of the objects the conflicts are about and of the objects their values name, by
  /// [ocptPlaceKey].
  final Map<String, OcptObjectPlace> places;

  /// The ISO 4217 code of the currency the project counts in.
  final String currencyCode;

  /// Class constructor
  const OcptFieldConflictContext({required this.places, required this.currencyCode});

  /// Create a context that knows nothing.
  const OcptFieldConflictContext.empty() : places = const {}, currencyCode = 'EUR';

  /// Get the place of the object [rowId] of [tableName], or null when the context does not know it.
  OcptObjectPlace? placeOf(String tableName, String rowId) =>
      places[ocptPlaceKey(tableName, rowId)];

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [places, currencyCode];
}
