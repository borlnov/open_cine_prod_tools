// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_notice_message.dart';

import 'ocpt_conflicts_test_doubles.dart';

/// Run the tests of the words a notice about the conflicts uses.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr');
    await initializeDateFormatting('en_GB');
  });

  /// Get the message of [notice] in [locale].
  Future<String> message(OcptConflictsNotice notice, Locale locale) async {
    final tr = await Tr.load(locale);

    return ocptConflictsNoticeMessage(tr, testConflictsState(), notice, locale.toString());
  }

  test('a field changed at the same time names who, the field and the object', () async {
    const notice = OcptConflictsNotice(
      count: 1,
      otherDeviceId: 'device-julie',
      tableName: 'shots',
      rowId: 'shot-1',
      columnName: 'framing',
    );

    expect(
      await message(notice, const Locale('en', 'GB')),
      'Julie changed Framing & composition of Shot 12/1 at the same time as you',
    );
    expect(
      await message(notice, const Locale('fr')),
      allOf(contains('Julie a modifié'), contains('Plan 12/1'), contains('en même temps')),
    );
  });

  test('a delete of an object this device edited names who and the object', () async {
    const notice = OcptConflictsNotice(
      count: 1,
      otherDeviceId: 'device-julie',
      tableName: 'people',
      rowId: 'p1',
    );

    expect(
      await message(notice, const Locale('en', 'GB')),
      'Julie deleted Paul Renaud while you were editing it',
    );
  });

  test('the outcomes that wrote nothing each have their own words', () async {
    final tr = await Tr.load(const Locale('en', 'GB'));
    final state = testConflictsState();
    String of(OcptConflictResolveOutcome outcome) =>
        ocptConflictsNoticeMessage(tr, state, OcptConflictsNotice(outcome: outcome), 'en_GB');

    final words = {
      for (final outcome in [
        OcptConflictResolveOutcome.readOnly,
        OcptConflictResolveOutcome.nothingToResolve,
        OcptConflictResolveOutcome.rowDeleted,
        OcptConflictResolveOutcome.changed,
      ])
        of(outcome),
    };

    expect(words, hasLength(4));
  });

  test('a delete this device made is told as its own, and a reopening as one', () async {
    const own = OcptConflictsNotice(
      count: 1,
      otherDeviceId: 'device-julie',
      tableName: 'people',
      rowId: 'p1',
      isOwnDeletion: true,
    );
    const reopened = OcptConflictsNotice(
      count: 1,
      otherDeviceId: 'device-julie',
      tableName: 'shots',
      rowId: 'shot-1',
      columnName: 'framing',
      isReopening: true,
    );

    expect(
      await message(own, const Locale('en', 'GB')),
      'You deleted Paul Renaud while Julie was editing it',
    );
    expect(await message(own, const Locale('fr')), contains('Vous avez supprimé'));
    expect(
      await message(reopened, const Locale('en', 'GB')),
      'Julie decided Shot 12/1 differently: the conflict is open again',
    );
  });

  test('a device nobody named is told by its unnamed label', () async {
    const notice = OcptConflictsNotice(
      count: 1,
      otherDeviceId: 'device-without-name-a3f',
      tableName: 'people',
      rowId: 'p1',
      columnName: 'notes',
    );

    expect(
      await message(notice, const Locale('en', 'GB')),
      startsWith('Unnamed device · a3f changed'),
    );
  });

  test('a passage notice and a batch keep their words', () async {
    final tr = await Tr.load(const Locale('en', 'GB'));
    const passage = OcptConflictsNotice(count: 1, otherDeviceId: 'device-julie');
    const batch = OcptConflictsNotice(count: 3);
    final state = testConflictsState();

    expect(
      ocptConflictsNoticeMessage(tr, state, passage, 'en_GB'),
      tr.conflictsNewNoticeOne('Julie'),
    );
    expect(ocptConflictsNoticeMessage(tr, state, batch, 'en_GB'), tr.conflictsNewNoticeMany(3));
  });

  test('the outcomes of a decision that was refused are told', () async {
    final tr = await Tr.load(const Locale('en', 'GB'));
    final state = testConflictsState();
    String of(OcptConflictResolveOutcome outcome) =>
        ocptConflictsNoticeMessage(tr, state, OcptConflictsNotice(outcome: outcome), 'en_GB');

    expect(of(OcptConflictResolveOutcome.changed), tr.conflictChangedNotice);
    expect(of(OcptConflictResolveOutcome.parentStillDeleted), tr.conflictRestoreParentDeleted);
    expect(of(OcptConflictResolveOutcome.referenceDeleted), tr.conflictReferenceDeleted);
    expect(
      ocptConflictsNoticeMessage(tr, state, const OcptConflictsNotice(isFailure: true), 'en_GB'),
      tr.conflictResolveFailed,
    );
  });
}
