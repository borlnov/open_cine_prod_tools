// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The columns that name a person, by the SQL name of the synchronised table they are in: every row
/// of those tables is about the person its column names, whatever else it says.
///
/// Deleting a person erases what the project holds about them (`OcptPeopleService.deletePerson`),
/// so a conflict or a decision about one of these rows, or holding the id of the person in a value
/// it kept, is erased with them: no edit-versus-delete conflict concerns an erased person, and no
/// value of theirs is kept in what a merge set aside.
const ocptPersonLinkColumns = <String, List<String>>{
  'person_positions': ['person_id'],
  'person_skills': ['person_id'],
  'person_unavailabilities': ['person_id'],
  'role_candidates': ['person_id'],
  'assets': ['person_id'],
  'roles': ['person_id'],
  'budget_allowances': ['person_id'],
  'budget_resources': ['person_id'],
  'budget_shares': ['person_id'],
  'budget_entries': ['person_id'],
  'shooting_slot_crew': ['person_id'],
  'shooting_slot_guests': ['person_id'],
  'elements': ['owner_person_id', 'brought_by_person_id'],
  'locations': ['contact_person_id'],
};

/// The tables whose rows an erasure tombstones, and the column naming the person: what the
/// erasure blanks and what a merge that brought the person's data back has to blank again.
const ocptPersonOwnedColumns = <String, String>{
  'person_positions': 'person_id',
  'person_skills': 'person_id',
  'person_unavailabilities': 'person_id',
  'role_candidates': 'person_id',
  'assets': 'person_id',
};

/// The columns an erasure empties on the rows of [ocptPersonOwnedColumns], by SQL table name.
const ocptPersonOwnedBlankedColumns = <String, Map<String, String>>{
  'person_positions': {},
  'person_skills': {'label': ''},
  'person_unavailabilities': {'reason': ''},
  'role_candidates': {'notes': ''},
  'assets': {'path': '', 'label': ''},
};
