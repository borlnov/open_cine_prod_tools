// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card_alert.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card_state.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_cards_summary.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_media_card_rules.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_age.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_alert_level.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_cards_summary_level.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// Run the tests of the rules about the physical cards.
void main() {
  const cameraA = OcptRecordingDevice(
    id: 'cam-a',
    kind: OcptRecordingDeviceKind.camera,
    label: 'A',
    numbering: OcptFileNumbering.sequential,
    sortKey: 'a0',
  );
  const cameraB = OcptRecordingDevice(
    id: 'cam-b',
    kind: OcptRecordingDeviceKind.camera,
    label: 'B',
    numbering: OcptFileNumbering.sequential,
    sortKey: 'a1',
  );

  OcptMediaCard card(
    String id, {
    String sortKey = 'a0',
    OcptRecordingDeviceKind kind = OcptRecordingDeviceKind.camera,
  }) => OcptMediaCard(id: id, kind: kind, label: id, sortKey: sortKey);

  OcptMediaLoad reel(
    String id, {
    String deviceId = 'cam-a',
    int hour = 7,
    String? cardId,
    String? dayId = 'day-2',
    bool offloaded = false,
    int copies = 0,
  }) => OcptMediaLoad(
    id: id,
    deviceId: deviceId,
    label: id,
    mountedAt: DateTime.utc(2026, 12, 8, hour),
    cardId: cardId,
    shootingDayId: dayId,
    offloadedAt: offloaded ? DateTime.utc(2026, 12, 8, 20) : null,
    backupCount: copies,
  );

  final dayDates = {'day-1': DateTime.utc(2026, 12, 7), 'day-2': DateTime.utc(2026, 12, 8)};

  group('ocptCurrentReelOf', () {
    test('is the latest reel of the device', () {
      final loads = [reel('A001'), reel('A002', hour: 11), reel('B001', deviceId: 'cam-b')];

      expect(ocptCurrentReelOf('cam-a', loads)?.id, 'A002');
      expect(ocptCurrentReelOf('cam-b', loads)?.id, 'B001');
    });

    test('is nothing when the latest reel is offloaded', () {
      final loads = [reel('A001'), reel('A002', hour: 11, offloaded: true, copies: 1)];

      expect(ocptCurrentReelOf('cam-a', loads), isNull);
      expect(ocptLatestReelOf('cam-a', loads)?.id, 'A002');
    });

    test('ignores an earlier reel that was offloaded, and a device with no reel', () {
      final loads = [reel('A001', offloaded: true, copies: 2), reel('A002', hour: 11)];

      expect(ocptCurrentReelOf('cam-a', loads)?.id, 'A002');
      expect(ocptCurrentReelOf('cam-b', loads), isNull);
    });
  });

  group('ocptMediaCardStateOf', () {
    OcptMediaCardStatus statusOf(List<OcptMediaLoad> loads, {OcptMediaCard? of}) =>
        ocptMediaCardStateOf(
          card: of ?? card('c1'),
          loads: loads,
          devices: [cameraA, cameraB],
        ).status;

    test('a card that never held a reel is reusable, with no reel and no device', () {
      final state = ocptMediaCardStateOf(card: card('c1'), loads: const [], devices: [cameraA]);

      expect(state.status, OcptMediaCardStatus.reusable);
      expect(state.reel, isNull);
      expect(state.device, isNull);
    });

    test('a card on the reel its device shoots is in the device, and names both', () {
      final state = ocptMediaCardStateOf(
        card: card('c1'),
        loads: [reel('A001', cardId: 'c1')],
        devices: [cameraA],
      );

      expect(state.status, OcptMediaCardStatus.inDevice);
      expect(state.reel?.id, 'A001');
      expect(state.device?.id, 'cam-a');
    });

    test('a card whose device moved on to another reel is to be offloaded', () {
      expect(
        statusOf([reel('A001', cardId: 'c1'), reel('A002', hour: 11, cardId: 'c2')]),
        OcptMediaCardStatus.toOffload,
      );
      expect(
        statusOf([reel('A001', cardId: 'c1'), reel('A002', hour: 11)]),
        OcptMediaCardStatus.toOffload,
      );
    });

    test('a card in a device that is gone is to be offloaded', () {
      final state = ocptMediaCardStateOf(
        card: card('c1'),
        loads: [reel('A001', cardId: 'c1')],
        devices: [cameraB],
      );

      expect(state.status, OcptMediaCardStatus.toOffload);
      expect(state.device, isNull);
    });

    test('an offloaded reel makes the card a single copy, then reusable from two copies', () {
      expect(
        statusOf([reel('A001', cardId: 'c1', offloaded: true, copies: 1)]),
        OcptMediaCardStatus.singleCopy,
      );
      expect(
        statusOf([reel('A001', cardId: 'c1', offloaded: true, copies: 2)]),
        OcptMediaCardStatus.reusable,
      );
      expect(
        statusOf([reel('A001', cardId: 'c1', offloaded: true, copies: 3)]),
        OcptMediaCardStatus.reusable,
      );
    });

    test('the state is read from the latest reel of the card, not from an earlier one', () {
      expect(
        statusOf([
          reel('A001', cardId: 'c1', offloaded: true, copies: 2),
          reel('B001', deviceId: 'cam-b', hour: 12, cardId: 'c1'),
        ]),
        OcptMediaCardStatus.inDevice,
      );
    });

    test('a reel with no card is never read as the state of a card', () {
      expect(statusOf([reel('A001')]), OcptMediaCardStatus.reusable);
    });
  });

  group('ocptMediaCardStates', () {
    test('lists to offload first, then a single copy, then in a device, then reusable', () {
      final cards = [
        card('reusable'),
        card('inDevice', sortKey: 'a1'),
        card('single', sortKey: 'a2'),
        card('late', sortKey: 'a3'),
        card('early', sortKey: 'a4'),
      ];
      final loads = [
        reel('A001', cardId: 'single', offloaded: true, copies: 1),
        reel('A002', hour: 9, cardId: 'late'),
        reel('A003', hour: 10, cardId: 'early'),
        reel('A004', hour: 11),
        reel('B001', deviceId: 'cam-b', hour: 9, cardId: 'inDevice'),
      ];

      final states = ocptMediaCardStates(cards: cards, loads: loads, devices: [cameraA, cameraB]);

      expect(states.map((state) => state.card.id), [
        'late',
        'early',
        'single',
        'inDevice',
        'reusable',
      ]);
      expect(states.map((state) => state.status), [
        OcptMediaCardStatus.toOffload,
        OcptMediaCardStatus.toOffload,
        OcptMediaCardStatus.singleCopy,
        OcptMediaCardStatus.inDevice,
        OcptMediaCardStatus.reusable,
      ]);
    });

    test('breaks ties by the sort key, then by the id', () {
      final states = ocptMediaCardStates(
        cards: [
          card('z'),
          card('b', sortKey: 'a1'),
          card('a', sortKey: 'a1'),
        ],
        loads: const [],
        devices: const [],
      );

      expect(states.map((state) => state.card.id), ['z', 'a', 'b']);
    });
  });

  group('ocptMediaCardsToOffloadCount', () {
    test('counts the cards to offload, for a kind or for all', () {
      final cards = [
        card('c1'),
        card('c2'),
        card('s1', kind: OcptRecordingDeviceKind.soundRecorder),
        card('c3'),
      ];
      final loads = [
        reel('A001', cardId: 'c1'),
        reel('A002', hour: 9, cardId: 'c2'),
        reel('A003', hour: 11, cardId: 'c3'),
        reel('S001', deviceId: 'rec', hour: 8, cardId: 's1'),
        reel('S002', deviceId: 'rec', hour: 12),
      ];
      final states = ocptMediaCardStates(
        cards: cards,
        loads: loads,
        devices: [
          cameraA,
          const OcptRecordingDevice(
            id: 'rec',
            kind: OcptRecordingDeviceKind.soundRecorder,
            label: 'Son',
            numbering: OcptFileNumbering.sequential,
            sortKey: 'a2',
          ),
        ],
      );

      expect(ocptMediaCardsToOffloadCount(states), 3);
      expect(ocptMediaCardsToOffloadCount(states, kind: OcptRecordingDeviceKind.camera), 2);
      expect(ocptMediaCardsToOffloadCount(states, kind: OcptRecordingDeviceKind.soundRecorder), 1);
    });
  });

  group('ocptMediaCardAlert', () {
    test('is nothing while the option is off', () {
      expect(
        ocptMediaCardAlert(
          tracksMediaOffload: false,
          loads: [reel('A001', cardId: 'c1', dayId: 'day-1')],
          currentDayId: 'day-2',
          dayDates: dayDates,
          isLastShotValidated: true,
        ),
        isNull,
      );
    });

    test('is red when a reel of an earlier day is not offloaded, without waiting for the end', () {
      final alert = ocptMediaCardAlert(
        tracksMediaOffload: true,
        loads: [
          reel('A001', cardId: 'c1', dayId: 'day-1'),
          reel('A002', hour: 9, cardId: 'c2', dayId: 'day-1', offloaded: true, copies: 1),
        ],
        currentDayId: 'day-2',
        dayDates: dayDates,
        isLastShotValidated: false,
      );

      expect(alert?.level, OcptMediaCardAlertLevel.earlierDay);
      expect(alert?.count, 1);
      expect(alert?.reels.single.id, 'A001');
    });

    for (final kind in OcptRecordingDeviceKind.values) {
      test('leaves the old reel of a card put back in service without offload ($kind)', () {
        final deviceId = kind == OcptRecordingDeviceKind.camera ? 'cam-a' : 'rec-a';
        final loads = [
          reel('A001', deviceId: deviceId, cardId: 'c1', dayId: 'day-1'),
          reel('A002', deviceId: deviceId, hour: 9, cardId: 'c1'),
        ];

        final states = ocptMediaCardStates(
          cards: [card('c1', kind: kind)],
          loads: loads,
          devices: [
            OcptRecordingDevice(
              id: deviceId,
              kind: kind,
              label: 'A',
              numbering: OcptFileNumbering.sequential,
              sortKey: 'a0',
            ),
          ],
        );

        expect(
          ocptMediaCardAlert(
            tracksMediaOffload: true,
            loads: loads,
            currentDayId: 'day-2',
            dayDates: dayDates,
            isLastShotValidated: false,
          ),
          isNull,
          reason: 'the card reads from its latest reel, which is in its device mid-day',
        );
        expect(states.single.status, OcptMediaCardStatus.inDevice);
        expect(
          ocptMediaCardAlert(
            tracksMediaOffload: true,
            loads: loads,
            currentDayId: 'day-2',
            dayDates: dayDates,
            isLastShotValidated: true,
          )?.reels.map((load) => load.id),
          ['A002'],
          reason: 'at the end of the day it is the latest reel that counts',
        );
      });
    }

    test('is amber when the last shot is validated and a reel of the day is not offloaded', () {
      final alert = ocptMediaCardAlert(
        tracksMediaOffload: true,
        loads: [
          reel('A001', cardId: 'c1'),
          reel('A002', hour: 11, cardId: 'c2'),
          reel('A003', hour: 12, cardId: 'c3', offloaded: true, copies: 1),
        ],
        currentDayId: 'day-2',
        dayDates: dayDates,
        isLastShotValidated: true,
      );

      expect(alert?.level, OcptMediaCardAlertLevel.endOfDay);
      expect(alert?.reels.map((load) => load.id), ['A001', 'A002']);
    });

    test('counts a card still in its device once the last shot is validated', () {
      final alert = ocptMediaCardAlert(
        tracksMediaOffload: true,
        loads: [reel('A001', cardId: 'c1')],
        currentDayId: 'day-2',
        dayDates: dayDates,
        isLastShotValidated: true,
      );

      expect(alert?.level, OcptMediaCardAlertLevel.endOfDay);
    });

    test('is nothing during the shoot: a card in the camera is no alert', () {
      expect(
        ocptMediaCardAlert(
          tracksMediaOffload: true,
          loads: [reel('A001', cardId: 'c1')],
          currentDayId: 'day-2',
          dayDates: dayDates,
          isLastShotValidated: false,
        ),
        isNull,
      );
    });

    test('an earlier day wins over the end of the day', () {
      final alert = ocptMediaCardAlert(
        tracksMediaOffload: true,
        loads: [
          reel('A001', cardId: 'c1', dayId: 'day-1'),
          reel('A002', hour: 9, cardId: 'c2'),
        ],
        currentDayId: 'day-2',
        dayDates: dayDates,
        isLastShotValidated: true,
      );

      expect(alert?.level, OcptMediaCardAlertLevel.earlierDay);
      expect(alert?.count, 1);
    });

    test('is nothing once everything is offloaded', () {
      expect(
        ocptMediaCardAlert(
          tracksMediaOffload: true,
          loads: [
            reel('A001', cardId: 'c1', dayId: 'day-1', offloaded: true, copies: 1),
            reel('A002', hour: 9, cardId: 'c2', offloaded: true, copies: 2),
          ],
          currentDayId: 'day-2',
          dayDates: dayDates,
          isLastShotValidated: true,
        ),
        isNull,
      );
    });

    test('only counts the reels that carry a card, so turning the option on mid-shoot is calm', () {
      expect(
        ocptMediaCardAlert(
          tracksMediaOffload: true,
          loads: [
            reel('A001', dayId: 'day-1'),
            reel('A002', hour: 9),
          ],
          currentDayId: 'day-2',
          dayDates: dayDates,
          isLastShotValidated: true,
        ),
        isNull,
      );
    });

    test('is nothing with no current day, or for a reel of an unknown day', () {
      final loads = [reel('A001', cardId: 'c1', dayId: 'day-9')];

      expect(
        ocptMediaCardAlert(
          tracksMediaOffload: true,
          loads: loads,
          currentDayId: null,
          dayDates: dayDates,
          isLastShotValidated: true,
        ),
        isNull,
      );
      expect(
        ocptMediaCardAlert(
          tracksMediaOffload: true,
          loads: loads,
          currentDayId: 'day-2',
          dayDates: dayDates,
          isLastShotValidated: true,
        ),
        isNull,
      );
    });
  });

  group('ocptNextMediaCardLabel', () {
    test('is the number alone with no pattern', () {
      expect(ocptNextMediaCardLabel(const []), '1');
      expect(ocptNextMediaCardLabel(const ['1', '2']), '3');
    });

    test('writes the number in the translated pattern, at the first free one', () {
      expect(ocptNextMediaCardLabel(const [], pattern: 'Carte {number}'), 'Carte 1');
      expect(
        ocptNextMediaCardLabel(const ['Carte 1', 'carte 2', 'Carte 4'], pattern: 'Carte {number}'),
        'Carte 3',
      );
    });

    test('keeps counting past the labels the crew gave itself', () {
      expect(
        ocptNextMediaCardLabel(const ['Rouge', 'Carte 1'], pattern: 'Carte {number}'),
        'Carte 2',
      );
    });
  });

  group('a reel no take ever wrote to', () {
    test('out of its device, it is reusable and not to offload', () {
      final loads = [
        reel('a1', cardId: 'c1', offloaded: true, copies: 1, hour: 6),
        reel('a2', cardId: 'c1', dayId: null, hour: 8),
        reel('a3', hour: 9),
      ];

      final state = ocptMediaCardStateOf(card: card('c1'), loads: loads, devices: [cameraA]);

      expect(state.status, OcptMediaCardStatus.reusable);
      expect(state.reel!.id, 'a2');
      expect(ocptMediaCardsToOffloadCount([state]), 0);
    });

    test('in its device, it is a card in the device', () {
      final state = ocptMediaCardStateOf(
        card: card('c1'),
        loads: [reel('a1', cardId: 'c1', dayId: null)],
        devices: [cameraA],
      );

      expect(state.status, OcptMediaCardStatus.inDevice);
    });

    test('raises no alert, on the day it is mounted nor before', () {
      final alert = ocptMediaCardAlert(
        tracksMediaOffload: true,
        loads: [reel('a1', cardId: 'c1', dayId: null)],
        currentDayId: 'day-2',
        dayDates: dayDates,
        isLastShotValidated: true,
      );

      expect(alert, isNull);
    });
  });

  group('ocptReelMountedAfterLastLine', () {
    final lastLine = DateTime.utc(2026, 12, 8, 8);

    test('is the latest reel when it is open and was mounted after the last line', () {
      final loads = [reel('a1'), reel('a2', hour: 9)];

      expect(ocptReelMountedAfterLastLine(loads: loads, lastLineRecordedAt: lastLine)!.id, 'a2');
    });

    test('is none when the latest reel was mounted before the last line', () {
      final loads = [reel('a1', hour: 6), reel('a2')];

      expect(ocptReelMountedAfterLastLine(loads: loads, lastLineRecordedAt: lastLine), isNull);
    });

    test('is none when the latest reel is offloaded', () {
      final loads = [reel('a1'), reel('a2', hour: 9, offloaded: true, copies: 1)];

      expect(ocptReelMountedAfterLastLine(loads: loads, lastLineRecordedAt: lastLine), isNull);
    });

    test('is the latest open reel of a device with no line, and none without a reel', () {
      expect(ocptReelMountedAfterLastLine(loads: [reel('a1')], lastLineRecordedAt: null)!.id, 'a1');
      expect(ocptReelMountedAfterLastLine(loads: const [], lastLineRecordedAt: null), isNull);
    });
  });

  group('ocptNextFreeReelLabel', () {
    String next(String label) => '${label.substring(0, 1)}${int.parse(label.substring(1)) + 1}';

    test('is the label after the latest one', () {
      expect(
        ocptNextFreeReelLabel(latestLabel: 'A3', usedLabels: const ['A1', 'A3'], nextLabelOf: next),
        'A4',
      );
    });

    test('passes over the labels the device already carries', () {
      expect(
        ocptNextFreeReelLabel(
          latestLabel: 'A1',
          usedLabels: const ['A1', 'A2', 'A3'],
          nextLabelOf: next,
        ),
        'A4',
      );
    });
  });

  group('ocptIsMediaCardLabelTaken', () {
    test('compares the trimmed label case apart, all kinds together', () {
      final cards = [card('Card 1'), card('Card S1', kind: OcptRecordingDeviceKind.soundRecorder)];

      expect(ocptIsMediaCardLabelTaken(' card 1 ', cards), isTrue);
      expect(ocptIsMediaCardLabelTaken('CARD S1', cards), isTrue);
      expect(ocptIsMediaCardLabelTaken('Card 2', cards), isFalse);
    });

    test('lets a card keep its own name', () {
      expect(ocptIsMediaCardLabelTaken('c1', [card('c1')], exceptCardId: 'c1'), isFalse);
    });
  });

  group('ocptReelProposedForCardChange', () {
    const recorder = OcptRecordingDevice(
      id: 'rec',
      kind: OcptRecordingDeviceKind.soundRecorder,
      label: 'S',
      numbering: OcptFileNumbering.sequential,
      sortKey: 'a2',
    );

    OcptTakeMedia line(String loadId) => OcptTakeMedia(
      id: 'line-$loadId',
      takeId: 'take-1',
      deviceId: 'cam-a',
      loadId: loadId,
      fileNumber: 'A001C001',
      lens: '',
      isVerified: false,
      verdict: OcptTakeVerdict.undecided,
    );

    test('is the first reel of a camera that has none', () {
      expect(
        ocptReelProposedForCardChange(
          device: cameraA,
          loads: const [],
          lines: const [],
          isBetweenTakes: true,
        ),
        'A001',
      );
    });

    test('keeps the current reel when it has no card', () {
      final loads = [reel('A001')];

      expect(
        ocptReelProposedForCardChange(
          device: cameraA,
          loads: loads,
          lines: [line('A001')],
          isBetweenTakes: false,
        ),
        'A001',
      );
    });

    test('keeps a reel with a card that holds no line between two takes', () {
      final loads = [reel('A001', cardId: 'c1')];

      expect(
        ocptReelProposedForCardChange(
          device: cameraA,
          loads: loads,
          lines: const [],
          isBetweenTakes: true,
        ),
        'A001',
      );
    });

    test('goes to the next free label when the reel with a card holds a line', () {
      final loads = [reel('A001', cardId: 'c1'), reel('A002', hour: 9, deviceId: 'cam-b')];

      expect(
        ocptReelProposedForCardChange(
          device: cameraA,
          loads: loads,
          lines: [line('A001')],
          isBetweenTakes: true,
        ),
        'A002',
      );
      expect(
        ocptReelProposedForCardChange(
          device: cameraA,
          loads: loads,
          lines: const [],
          isBetweenTakes: false,
        ),
        'A002',
      );
    });

    test('passes over the labels the device already carries', () {
      final loads = [
        reel('A001', cardId: 'c1', hour: 6),
        reel('A002', cardId: 'c2', hour: 5),
        reel('A003', cardId: 'c3'),
      ];

      expect(
        ocptReelProposedForCardChange(
          device: cameraA,
          loads: loads,
          lines: [line('A003')],
          isBetweenTakes: false,
        ),
        'A004',
      );
    });

    test('takes the folder of the day for a recorder on a new day', () {
      final loads = [
        OcptMediaLoad(
          id: 'f1',
          deviceId: 'rec',
          label: '261207',
          mountedAt: DateTime.utc(2026, 12, 7, 8),
          cardId: 'c1',
          shootingDayId: 'day-1',
          offloadedAt: DateTime.utc(2026, 12, 7, 20),
          backupCount: 2,
        ),
      ];

      expect(
        ocptReelProposedForCardChange(
          device: recorder,
          loads: loads,
          lines: const [],
          isBetweenTakes: true,
          dayFolderLabel: '261208',
        ),
        '261208',
      );
    });

    test('takes the next folder of the day for a recorder already on it', () {
      final loads = [
        OcptMediaLoad(
          id: 'f1',
          deviceId: 'rec',
          label: '261208',
          mountedAt: DateTime.utc(2026, 12, 8, 8),
          cardId: 'c1',
          shootingDayId: 'day-2',
        ),
      ];

      expect(
        ocptReelProposedForCardChange(
          device: recorder,
          loads: loads,
          lines: [line('f1')],
          isBetweenTakes: false,
          dayFolderLabel: '261208',
        ),
        '261208-2',
      );
    });
  });

  group('ocptIsMediaCardAlertFromYesterday', () {
    final today = DateTime.utc(2026, 12, 9);
    final dates = {...dayDates, 'day-0': DateTime.utc(2026, 12)};

    test('is true when every reel is of the day before the one followed', () {
      final alert = OcptMediaCardAlert(
        level: OcptMediaCardAlertLevel.earlierDay,
        reels: [reel('a1')],
      );

      expect(ocptIsMediaCardAlertFromYesterday(alert, today, dates), isTrue);
    });

    test('is false as soon as one reel is older, or has no day', () {
      final older = OcptMediaCardAlert(
        level: OcptMediaCardAlertLevel.earlierDay,
        reels: [
          reel('a1'),
          reel('a2', dayId: 'day-0'),
        ],
      );
      final noDay = OcptMediaCardAlert(
        level: OcptMediaCardAlertLevel.earlierDay,
        reels: [reel('a1', dayId: null)],
      );

      expect(ocptIsMediaCardAlertFromYesterday(older, today, dates), isFalse);
      expect(ocptIsMediaCardAlertFromYesterday(noDay, today, dates), isFalse);
    });

    test('counts the distinct cards the reels sit on', () {
      final alert = OcptMediaCardAlert(
        level: OcptMediaCardAlertLevel.earlierDay,
        reels: [
          reel('a1', cardId: 'c1'),
          reel('a2', cardId: 'c1'),
          reel('a3', cardId: 'c2'),
        ],
      );

      expect(alert.count, 3);
      expect(alert.cardCount, 2);
    });
  });
  group('ocptMediaCardsSummaryOf', () {
    final today = DateTime.utc(2026, 12, 8);
    final camera = OcptRecordingDeviceKind.camera;

    OcptMediaCardsSummary summary(
      List<OcptMediaCardState> states, {
      OcptRecordingDeviceKind? kind,
      bool isLastShotValidated = false,
    }) => ocptMediaCardsSummaryOf(
      states,
      kind: kind ?? camera,
      dayDates: dayDates,
      currentDate: today,
      currentDayId: 'day-2',
      isLastShotValidated: isLastShotValidated,
    );

    List<OcptMediaCardState> statesOf(List<OcptMediaCard> cards, List<OcptMediaLoad> loads) =>
        ocptMediaCardStates(cards: cards, loads: loads, devices: [cameraA, cameraB]);

    test('is none when the trade declared no card', () {
      final states = statesOf([card('s1', kind: OcptRecordingDeviceKind.soundRecorder)], const []);

      expect(summary(states).level, OcptMediaCardsSummaryLevel.none);
      expect(summary(const []).level, OcptMediaCardsSummaryLevel.none);
    });

    test('is quiet when nothing is to offload and no copy is single', () {
      final states = statesOf([card('c1'), card('c2', sortKey: 'a1')], [reel('a1', cardId: 'c1')]);

      expect(summary(states).level, OcptMediaCardsSummaryLevel.quiet);
    });

    test('counts the cards to offload, of the day, with no age', () {
      final states = statesOf(
        [card('c1'), card('c2', sortKey: 'a1')],
        [
          reel('a1', cardId: 'c1'),
          reel('a2', cardId: 'c2', deviceId: 'cam-b'),
          reel('a3', hour: 9, cardId: 'c3'),
        ],
      );

      final result = summary(states);

      expect(result.level, OcptMediaCardsSummaryLevel.toOffload);
      expect(result.count, 1);
      expect(result.age, isNull);
    });

    test('says yesterday when the older reels were opened the day before', () {
      final states = statesOf(
        [card('c1'), card('c2', sortKey: 'a1')],
        [
          reel('a1', cardId: 'c1', dayId: 'day-1'),
          reel('b1', cardId: 'c2', deviceId: 'cam-b'),
          reel('a2', hour: 9),
        ],
      );

      final result = summary(states);

      expect(result.level, OcptMediaCardsSummaryLevel.toOffload);
      expect(result.age, OcptMediaCardAge.yesterday);
    });

    test('says earlier when a reel is older than the day before', () {
      final dates = {...dayDates, 'day-0': DateTime.utc(2026, 12, 5)};
      final states = statesOf(
        [card('c1')],
        [reel('a1', cardId: 'c1', dayId: 'day-0'), reel('a2', hour: 9)],
      );

      final result = ocptMediaCardsSummaryOf(
        states,
        kind: camera,
        dayDates: dates,
        currentDate: today,
        currentDayId: 'day-2',
        isLastShotValidated: false,
      );

      expect(result.age, OcptMediaCardAge.earlier);
    });

    test('says single copy once nothing is to offload', () {
      final states = statesOf(
        [card('c1'), card('c2', sortKey: 'a1')],
        [
          reel('a1', cardId: 'c1', offloaded: true, copies: 1),
          reel('a2', hour: 9, cardId: 'c2', offloaded: true, copies: 2),
        ],
      );

      final result = summary(states);

      expect(result.level, OcptMediaCardsSummaryLevel.singleCopy);
      expect(result.count, 1);
    });

    test('does not count the other trade, even when its card is to offload', () {
      final states = statesOf(
        [card('c1'), card('s1', kind: OcptRecordingDeviceKind.soundRecorder, sortKey: 'a1')],
        [
          reel('a1', cardId: 'c1', offloaded: true, copies: 2),
          reel('s-reel', deviceId: 'rec', cardId: 's1'),
        ],
      );

      expect(summary(states).level, OcptMediaCardsSummaryLevel.quiet);
      final sound = summary(states, kind: OcptRecordingDeviceKind.soundRecorder);
      expect(sound.level, OcptMediaCardsSummaryLevel.toOffload);
      expect(sound.count, 1);
    });

    group('a card still in its device', () {
      OcptMediaCardsSummary read({required String dayId, required bool isLastShotValidated}) =>
          summary(
            statesOf([card('c1')], [reel('a1', cardId: 'c1', dayId: dayId)]),
            isLastShotValidated: isLastShotValidated,
          );

      test('stays quiet in the middle of the day, whatever its reel', () {
        expect(
          read(dayId: 'day-2', isLastShotValidated: false).level,
          OcptMediaCardsSummaryLevel.quiet,
        );
      });

      test('is to offload once the last shot of the day is validated', () {
        final result = read(dayId: 'day-2', isLastShotValidated: true);

        expect(result.level, OcptMediaCardsSummaryLevel.toOffload);
        expect(result.count, 1);
        expect(result.age, isNull);
      });

      test('is to offload, from yesterday, when its reel is of an earlier day', () {
        final result = read(dayId: 'day-1', isLastShotValidated: false);

        expect(result.level, OcptMediaCardsSummaryLevel.toOffload);
        expect(result.age, OcptMediaCardAge.yesterday);
      });

      test('says what the alert says, for the cards of its trade', () {
        final loads = [reel('a1', cardId: 'c1', dayId: 'day-1')];
        final alert = ocptMediaCardAlert(
          tracksMediaOffload: true,
          loads: loads,
          currentDayId: 'day-2',
          dayDates: dayDates,
          isLastShotValidated: false,
        );
        final result = summary(statesOf([card('c1')], loads));

        expect(alert?.cardCount, result.count);
      });
    });
  });
}
