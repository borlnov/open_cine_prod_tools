// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_version_codec.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_version_payload.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
import 'package:open_cine_prod_tools/types/ocpt_mic_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_version_payload_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

import 'ocpt_project_version_codec_test_doubles.dart';

/// Run the tests of the project version codec round trip of the takes and of the recording devices.
void main() {
  // The codec logs through appLogger(), which requires a global manager instance to be set; merely
  // accessing it creates the (otherwise unused) singleton.
  setUpAll(() => OcptGlobalManager.instance);

  const codec = OcptProjectVersionCodec(logger: SilentLogger());

  /// [buildRichPayload] serialized and read back.
  OcptProjectVersionPayload roundTrip(OcptProjectVersionPayload payload) {
    final result = codec.decode(codec.encode(payload));

    expect(result.status, OcptProjectVersionPayloadStatus.ok);
    return result.value!;
  }

  group('OcptProjectVersionCodec round trip', () {
    test('every column of the takes round trips, verdicts, timing and tombstone included', () {
      final roundTripped = roundTrip(buildRichPayload());

      final good = roundTripped.takes.firstWhere((row) => row.id == "take-1");
      expect(good.shotId, "shot-1");
      expect(good.takeNumber, 1);
      expect(good.shootingDayId, "day-1");
      expect(good.result, OcptTakeVerdict.good);
      expect(good.isCircled, isTrue);
      expect(good.isMos, isFalse);
      expect(good.durationMs, 42000);
      expect(good.recordedAt, DateTime.utc(2026, 12, 8, 9, 30));
      expect(good.sortKey, "a0");
      expect(good.isDeleted, isFalse);

      // The tombstone and the null duration are a row like any other: a payload without them would
      // bring a deleted take back to life on a restore.
      final tombstone = roundTripped.takes.firstWhere((row) => row.id == "take-2");
      expect(tombstone.result, OcptTakeVerdict.undecided);
      expect(tombstone.isMos, isTrue);
      expect(tombstone.durationMs, isNull);
      expect(tombstone.isDeleted, isTrue);

      final partly = roundTripped.takes.firstWhere((row) => row.id == "take-3");
      expect(partly.result, OcptTakeVerdict.partial);
    });

    test('a version written before the takes existed decodes with none', () {
      final encoded = jsonDecode(codec.encode(buildRichPayload())) as Map<String, dynamic>;
      final legacy = {
        for (final entry in encoded.entries)
          if (entry.key != "takes") entry.key: entry.value,
        "payloadFormat": 4,
      };

      final result = codec.decode(jsonEncode(legacy));

      expect(result.value!.takes, isEmpty);
    });

    test('every column of the devices, their microphones, their reels and lines round trips', () {
      final roundTripped = roundTrip(buildRichPayload());

      final recorder = roundTripped.recordingDevices.firstWhere((row) => row.id == "device-b");
      expect(recorder.kind, OcptRecordingDeviceKind.soundRecorder);
      expect(recorder.numbering, OcptFileNumbering.slate);
      expect(recorder.isDeleted, isTrue);

      final boom = roundTripped.recordingInputs.firstWhere((row) => row.id == "input-1");
      expect(boom.deviceId, "device-b");
      expect(boom.label, "Boom");
      expect(boom.kind, OcptMicKind.boom);
      expect(boom.roleId, isNull);
      expect(boom.sortKey, "a0");
      final radio = roundTripped.recordingInputs.firstWhere((row) => row.id == "input-2");
      expect(radio.kind, OcptMicKind.lavalier);
      expect(radio.roleId, "role-1");
      expect(radio.isDeleted, isTrue);

      final reel = roundTripped.mediaLoads.firstWhere((row) => row.id == "load-1");
      expect(reel.deviceId, "device-a");
      expect(reel.label, "A003");
      expect(reel.cardId, "card-1");
      expect(reel.shootingDayId, "day-1");
      expect(reel.offloadedAt, DateTime.utc(2026, 12, 8, 19));
      expect(reel.offloadedBy, "DIT");
      expect(reel.backupCount, 2);
      expect(reel.notes, "Formatted after the second copy");
      final bare = roundTripped.mediaLoads.firstWhere((row) => row.id == "load-2");
      expect(bare.cardId, isNull);
      expect(bare.offloadedAt, isNull);
      expect(bare.isDeleted, isTrue);

      final line = roundTripped.takeMedia.firstWhere((row) => row.id == "media-1");
      expect(line.takeId, "take-1");
      expect(line.loadId, "load-1");
      expect(line.fileNumber, "C012");
      expect(line.lens, "35 mm");
      expect(line.isVerified, isTrue);
      expect(line.verdict, OcptTakeVerdict.good);
      final proposed = roundTripped.takeMedia.firstWhere((row) => row.id == "media-2");
      expect(proposed.verdict, OcptTakeVerdict.partial);
      expect(proposed.loadId, isNull);
      expect(proposed.isDeleted, isTrue);
    });

    test('a version written before the recording devices existed decodes with none', () {
      final encoded = jsonDecode(codec.encode(buildRichPayload())) as Map<String, dynamic>;
      final legacy = {
        for (final entry in encoded.entries)
          if (![
            "recordingDevices",
            "recordingInputs",
            "mediaLoads",
            "takeMedia",
          ].contains(entry.key))
            entry.key: entry.value,
        "payloadFormat": 4,
      };

      final result = codec.decode(jsonEncode(legacy));

      expect(result.value!.recordingDevices, isEmpty);
      expect(result.value!.recordingInputs, isEmpty);
      expect(result.value!.mediaLoads, isEmpty);
      expect(result.value!.takeMedia, isEmpty);
    });

    test('every column of the cards and of the crew choices round trips', () {
      final roundTripped = roundTrip(buildRichPayload());

      final card = roundTripped.mediaCards.firstWhere((row) => row.id == "card-1");
      expect(card.kind, OcptRecordingDeviceKind.camera);
      expect(card.label, "Carte 1");
      expect(card.sortKey, "a0");
      expect(card.isDeleted, isFalse);
      final buried = roundTripped.mediaCards.firstWhere((row) => row.id == "card-2");
      expect(buried.kind, OcptRecordingDeviceKind.soundRecorder);
      expect(buried.isDeleted, isTrue);

      final settings = roundTripped.onSetSettings.single;
      expect(settings.id, "settings-1");
      expect(settings.tracksMediaOffload, isTrue);
      expect(settings.isDeleted, isFalse);
    });

    test('a version written before the cards existed reads as no card and the option off', () {
      final encoded = jsonDecode(codec.encode(buildRichPayload())) as Map<String, dynamic>;
      // Still format 5: the two tables joined it while it was open, so the keys are simply absent.
      final earlier = {
        for (final entry in encoded.entries)
          if (!["mediaCards", "onSetSettings"].contains(entry.key)) entry.key: entry.value,
      };

      final result = codec.decode(jsonEncode(earlier));

      expect(result.status, OcptProjectVersionPayloadStatus.ok);
      expect(result.value!.mediaCards, isEmpty);
      expect(result.value!.onSetSettings, isEmpty);
      expect(result.value!.mediaLoads, isNotEmpty);
    });
  });
}
