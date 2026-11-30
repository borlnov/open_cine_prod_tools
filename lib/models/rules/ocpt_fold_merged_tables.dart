// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The tables whose rows a fold of two scenes merges or tombstones although they hold what people
/// typed (the notes and status of a scene's breakdown, the quantity and notes of an element of a
/// scene): what the engine writes there is detected against a concurrent edit like a person's
/// write, so that nothing typed vanishes silently.
const ocptFoldMergedTables = {'scene_breakdowns', 'scene_elements'};
