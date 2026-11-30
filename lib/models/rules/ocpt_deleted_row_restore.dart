// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Tell whether a row of [tableName] (its SQL name) that somebody deleted can be brought back by
/// the person the conflict is shown to.
///
/// Everything can but a **scene**: a scene is deleted because its heading left the text of the
/// screenplay (or because another scene took its place), and a scene row lifted from its tombstone
/// would be live with no heading in the text to stand for it, which the next save of the text would
/// delete again. The card of a scene that somebody added work to offers only *Leave deleted*, and
/// lists what was added: the shots written under it are detached and stay listed, the rest stays
/// where it is, reachable through the card.
bool ocptCanRestoreDeletedRow(String tableName) => tableName != 'scenes';
