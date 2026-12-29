// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The tables whose rows only a person owns, and the column naming them: what an erasure
/// tombstones and blanks, and what a merge that brought the person's data back has to blank again.
///
/// Deleting a person erases what the project holds about them, so a conflict or a decision about
/// one of these rows, or holding their id in a value it kept, is erased with them, and no
/// edit-versus-delete conflict concerns them. A row that merely **links** a person (a crew
/// assignment, a location's contact, a budget line) is not theirs and is left alone.
const ocptPersonOwnedColumns = <String, String>{
  'person_positions': 'person_id',
  'person_skills': 'person_id',
  'person_unavailabilities': 'person_id',
  'role_candidates': 'person_id',
  'assets': 'person_id',
  'task_assignees': 'person_id',
};

/// The columns an erasure empties on the rows of [ocptPersonOwnedColumns], by SQL table name.
const ocptPersonOwnedBlankedColumns = <String, Map<String, String>>{
  'person_positions': {},
  'person_skills': {'label': ''},
  'person_unavailabilities': {'reason': ''},
  'role_candidates': {'notes': ''},
  'assets': {'path': '', 'label': ''},
  'task_assignees': {},
};
