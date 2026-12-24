// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_camera_body_use.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// A camera body element.
OcptElement _body(String id, {bool isReturned = false}) => OcptElement(
  id: id,
  category: OcptElementCategory.camera,
  subCategory: '',
  name: 'Alexa',
  code: '',
  quantity: '',
  sourceKind: OcptElementSourceKind.rented,
  ownerPersonId: null,
  ownerNotes: '',
  broughtByPersonId: null,
  storageNotes: '',
  status: OcptElementStatus.toFind,
  isSecured: false,
  isReadyForShoot: false,
  isReturned: isReturned,
  returnDate: null,
  returnMinute: null,
  cost: null,
  purposeNotes: '',
  notes: '',
  photoAssetId: null,
  photo: null,
  sceneLinks: const [],
  roleLinks: const [],
);

/// A device of [kind] called [label].
OcptRecordingDevice _device(
  String label, {
  OcptRecordingDeviceKind kind = OcptRecordingDeviceKind.camera,
}) => OcptRecordingDevice(
  id: label,
  kind: kind,
  label: label,
  numbering: OcptFileNumbering.sequential,
  sortKey: label,
);

/// The take [id], recorded [minute] minutes into the day.
OcptTake _take(String id, int minute) => OcptTake(
  id: id,
  shotId: 'shot',
  takeNumber: minute,
  shootingDayId: 'day',
  verdict: OcptTakeVerdict.undecided,
  isCircled: false,
  isMos: true,
  durationMs: null,
  recordedAt: DateTime(2026, 3, 12, 9, minute),
);

/// The line of the camera [device] on the take [take], with [body] on the reel [reel].
OcptTakeMedia _line(String take, String device, String? body, {String? reel}) => OcptTakeMedia(
  id: '$take-$device',
  takeId: take,
  deviceId: device,
  loadId: reel,
  fileNumber: 'C001',
  lens: '',
  elementId: body,
  isVerified: false,
  verdict: OcptTakeVerdict.undecided,
);

/// The reel [label] of the camera [device].
OcptMediaLoad _reel(String label, {String device = 'A'}) =>
    OcptMediaLoad(id: label, deviceId: device, label: label, mountedAt: DateTime(2026, 3, 12));

/// Run the tests of [ocptCameraBodyUsesOf].
void main() {
  Map<String, OcptCameraBodyUse> usesOf({
    required List<OcptTakeMedia> lines,
    List<OcptElement>? elements,
    List<OcptTake>? takes,
  }) => ocptCameraBodyUsesOf(
    elements: elements ?? [_body('one'), _body('two')],
    devices: [
      _device('A'),
      _device('B'),
      _device('S', kind: OcptRecordingDeviceKind.soundRecorder),
    ],
    loads: [
      _reel('A001'),
      _reel('A002'),
      _reel('B001', device: 'B'),
    ],
    lines: lines,
    takes: takes ?? [_take('t1', 1), _take('t2', 2), _take('t3', 3)],
  );

  test('a change of body in the middle of a reel keeps both bodies on it', () {
    final uses = usesOf(
      lines: [
        _line('t2', 'A', 'two', reel: 'A001'),
        _line('t1', 'A', 'one', reel: 'A001'),
        _line('t3', 'A', 'two', reel: 'A002'),
      ],
    );

    expect(uses['one'], const OcptCameraBodyUse(cameraLabels: [], reelLabels: ['A001']));
    expect(uses['two'], const OcptCameraBodyUse(cameraLabels: ['A'], reelLabels: ['A001', 'A002']));
  });

  test('a body is in service on every camera it is last on, the reels in the order of takes', () {
    final uses = usesOf(
      lines: [
        _line('t2', 'A', 'one', reel: 'A001'),
        _line('t1', 'B', 'one', reel: 'B001'),
      ],
    );

    expect(
      uses['one'],
      const OcptCameraBodyUse(cameraLabels: ['A', 'B'], reelLabels: ['B001', 'A001']),
    );
  });

  test('a returned body is in service nowhere and keeps its reels', () {
    final uses = usesOf(
      elements: [_body('one', isReturned: true)],
      lines: [_line('t1', 'A', 'one', reel: 'A001')],
    );

    expect(uses['one'], const OcptCameraBodyUse(cameraLabels: [], reelLabels: ['A001']));
  });

  test('the lines of a take that is gone do not count', () {
    final uses = usesOf(
      takes: [_take('t1', 1)],
      lines: [
        _line('t1', 'A', 'one', reel: 'A001'),
        _line('gone', 'A', 'two', reel: 'A002'),
      ],
    );

    expect(uses.keys, ['one']);
    expect(uses['one']!.cameraLabels, ['A']);
  });

  test('a last line naming no body takes the body before out of service', () {
    final uses = usesOf(lines: [_line('t1', 'A', 'one'), _line('t2', 'A', null)]);

    expect(uses, isEmpty);
  });

  test('a camera with no line, a recorder and a body that recorded nothing say nothing', () {
    expect(usesOf(lines: const []), isEmpty);
    expect(usesOf(lines: [_line('t1', 'S', 'one')]), isEmpty);
  });
}
