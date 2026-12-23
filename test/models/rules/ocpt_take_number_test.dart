// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_number.dart';

/// Run the tests of the number the next take of a shot gets, and of the take's id.
void main() {
  group("ocptNextTakeNumber", () {
    test("the first take of a shot is 1", () {
      expect(ocptNextTakeNumber(liveNumbers: const []), 1);
    });

    test("it is the highest live number plus one, whatever the order", () {
      expect(ocptNextTakeNumber(liveNumbers: const [1, 2, 3]), 4);
      expect(ocptNextTakeNumber(liveNumbers: const [3, 1, 2]), 4);
    });

    test("a hole left by a take deleted in the middle is not filled", () {
      expect(ocptNextTakeNumber(liveNumbers: const [1, 3]), 4);
    });

    test("deleting the last take gives its number back", () {
      // Takes 1, 2 and 3 existed; 3 was deleted, so only 1 and 2 are live.
      expect(ocptNextTakeNumber(liveNumbers: const [1, 2]), 3);
    });

    test("a number asked for is honoured upward only", () {
      expect(ocptNextTakeNumber(liveNumbers: const [1, 2], skipTo: 10), 10);
      expect(ocptNextTakeNumber(liveNumbers: const [1, 2], skipTo: 3), 3);
      expect(ocptNextTakeNumber(liveNumbers: const [1, 2], skipTo: 2), 3);
      expect(ocptNextTakeNumber(liveNumbers: const [1, 2], skipTo: 1), 3);
      expect(ocptNextTakeNumber(liveNumbers: const [], skipTo: 5), 5);
    });
  });

  group("ocptTakeId", () {
    test("it is the same on every replica for the same shot and number", () {
      expect(
        ocptTakeId(shotId: "shot-1", takeNumber: 4),
        ocptTakeId(shotId: "shot-1", takeNumber: 4),
      );
    });

    test("it differs with the shot and with the number", () {
      final id = ocptTakeId(shotId: "shot-1", takeNumber: 4);

      expect(ocptTakeId(shotId: "shot-2", takeNumber: 4), isNot(id));
      expect(ocptTakeId(shotId: "shot-1", takeNumber: 5), isNot(id));
      // The parents are told apart: shot "a" take 11 is not shot "a1" take 1.
      expect(
        ocptTakeId(shotId: "a", takeNumber: 11),
        isNot(ocptTakeId(shotId: "a1", takeNumber: 1)),
      );
    });
  });
}
