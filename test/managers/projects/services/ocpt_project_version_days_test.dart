// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_version_codec.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_versions_payload_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_version_payload.dart';
import 'package:open_cine_prod_tools/types/ocpt_page_format.dart';

/// Run the tests of the calendar days a project version holds.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  const codec = OcptProjectVersionCodec(logger: SilentLogger());

  /// Get the payload of a project whose days are all written as [text].
  Future<OcptProjectVersionPayload> captureWithDaysWritten(String text) async {
    final database = OcptProjectDatabase.memory();
    addTearDown(database.close);
    await database
        .into(database.ocptProjectInfoTable)
        .insert(
          OcptProjectInfoTableCompanion.insert(
            name: 'Movie',
            createdAt: DateTime.utc(2026),
            appVersionAtCreation: '0.1.0',
            pageFormat: OcptPageFormat.a4,
          ),
        );
    await database.customStatement('INSERT INTO shooting_days (id, date) VALUES (?, ?)', [
      'day',
      text,
    ]);
    await database.customStatement('INSERT INTO people (id, birth_date) VALUES (?, ?)', [
      'person',
      text,
    ]);
    await database.customStatement(
      'INSERT INTO tasks (id, start_date, deadline) VALUES (?, ?, ?)',
      ['task', text, text],
    );

    return OcptProjectVersionsPayloadOps.capturePayload(
      database: database,
      pageMargins: const FountainPageMargins(
        leftInches: 1.5,
        rightInches: 1,
        topInches: 0.75,
        bottomInches: 1.25,
      ),
    );
  }

  test('a payload holds a day with no zone, whatever zone it was written in', () async {
    final payload = await captureWithDaysWritten('2026-03-02T00:00:00.000 +14:00');

    final encoded = codec.encode(payload);

    expect(encoded, contains('"date":"2026-03-02T00:00:00.000"'));
    expect(encoded, contains('"birthDate":"2026-03-02T00:00:00.000"'));
    expect(encoded, contains('"deadline":"2026-03-02T00:00:00.000"'));
  });

  test('the digest of a project does not depend on how its days are written', () async {
    final canonical = codec.contentDigest(await captureWithDaysWritten('2026-03-02T00:00:00.000Z'));

    for (final form in const [
      '2026-03-02T00:00:00.000 +14:00',
      '2026-03-02T00:00:00.000 -11:00',
      '2026-03-02T00:00:00.000',
    ]) {
      expect(codec.contentDigest(await captureWithDaysWritten(form)), canonical, reason: form);
    }
  });

  for (final zone in const ['', 'Z', ' +14:00', ' -11:00']) {
    test('a day written "2026-03-02T00:00:00.000$zone" in a payload reads as that day', () async {
      final payload = await captureWithDaysWritten('2026-03-02T00:00:00.000Z');
      final encoded = codec
          .encode(payload)
          .replaceAll('2026-03-02T00:00:00.000', '2026-03-02T00:00:00.000$zone');

      final decoded = codec.decode(encoded).value!;

      expect(decoded.shootingDays.single.date, DateTime(2026, 3, 2));
      expect(decoded.people.single.birthDate, DateTime(2026, 3, 2));
      expect(decoded.tasks.single.startDate, DateTime(2026, 3, 2));
      expect(decoded.tasks.single.deadline, DateTime(2026, 3, 2));
      expect(
        codec.encode(decoded),
        codec.encode(payload),
        reason: 'the round trip changes nothing',
      );
    });
  }
}
