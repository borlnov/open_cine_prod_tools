// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_owned_document.dart';

/// What reading a document the user picked gave.
sealed class OcptOwnedDocumentReading extends Equatable {
  /// Class constructor
  const OcptOwnedDocumentReading();

  /// List the fields that decide equality.
  @override
  List<Object?> get props => const [];
}

/// The document was read.
final class OcptOwnedDocumentRead extends OcptOwnedDocumentReading {
  /// The document.
  final OcptOwnedDocument document;

  /// Class constructor
  const OcptOwnedDocumentRead(this.document);

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [document];
}

/// The file weighs more than a document of the project may.
final class OcptOwnedDocumentTooLarge extends OcptOwnedDocumentReading {
  /// Class constructor
  const OcptOwnedDocumentTooLarge();
}

/// The file is of a type the project takes none of.
final class OcptOwnedDocumentRefused extends OcptOwnedDocumentReading {
  /// Class constructor
  const OcptOwnedDocumentRefused();
}

/// The file could not be read.
final class OcptOwnedDocumentUnreadable extends OcptOwnedDocumentReading {
  /// Class constructor
  const OcptOwnedDocumentUnreadable();
}
