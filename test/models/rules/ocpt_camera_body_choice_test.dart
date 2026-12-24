// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_camera_body_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// Build an element called [name].
OcptElement _element(
  String id,
  String name, {
  OcptElementCategory category = OcptElementCategory.camera,
  bool isReturned = false,
}) => OcptElement(
  id: id,
  category: category,
  subCategory: '',
  name: name,
  code: id.toUpperCase(),
  quantity: '',
  sourceKind: OcptElementSourceKind.rented,
  status: OcptElementStatus.toFind,
  ownerPersonId: null,
  ownerNotes: '',
  broughtByPersonId: null,
  storageNotes: '',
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

/// Build a line naming [elementId] as its body.
OcptTakeMedia _line(String elementId) => OcptTakeMedia(
  id: 'line-$elementId',
  takeId: 'take',
  deviceId: 'camera',
  loadId: null,
  fileNumber: 'C001',
  lens: '',
  elementId: elementId,
  isVerified: false,
  verdict: OcptTakeVerdict.undecided,
);

/// Run the tests of the rules choosing the body of a camera.
void main() {
  test('offers the cameras not returned and the one mounted, those used first, then by name', () {
    final elements = [
      _element('zoom', 'Zed'),
      _element('alpha', 'alpha'),
      _element('used', 'Mike'),
      _element('gone', 'Bravo', isReturned: true),
      _element('mounted', 'Delta', isReturned: true),
      _element('lamp', 'Aaa', category: OcptElementCategory.prop),
    ];

    final choices = ocptCameraBodyChoicesOf(
      elements: elements,
      lines: [_line('used')],
      mountedElementId: 'mounted',
    );

    expect(choices.map((element) => element.id), ['used', 'alpha', 'mounted', 'zoom']);
  });

  test('finds a camera by its name, case and spaces aside, preferring one not returned', () {
    final elements = [
      _element('old', 'Alexa', isReturned: true),
      _element('new', ' alexa '),
      _element('lamp', 'Venice', category: OcptElementCategory.prop),
    ];

    expect(ocptCameraBodyCalled(elements, 'ALEXA  ')?.id, 'new');
    expect(ocptCameraBodyCalled(elements.take(1), 'alexa')?.id, 'old');
    expect(ocptCameraBodyCalled(elements, 'Venice'), isNull);
  });
}
