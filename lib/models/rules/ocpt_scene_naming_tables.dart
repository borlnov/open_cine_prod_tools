// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The SQL names of the tables whose rows name a scene by id, the table of the scene folds and
/// `scenes` itself: a changeset that touches one of them can leave a row under a scene that
/// another replica folded away or cut from the text.
const ocptSceneNamingTables = {
  'scenes',
  'scene_folds',
  'shots',
  'shot_coverages',
  'breakdown_tags',
  'scene_breakdowns',
  'scene_sets',
  'scene_elements',
  'take_scenes',
  'on_set_notes',
  'assets',
  'shooting_day_blocks',
  'floor_plan_symbols',
};
