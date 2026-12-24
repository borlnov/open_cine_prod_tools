// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_elements_list.dart';

/// The height the list of the drawing is laid out at, in logical pixels.
const double _listHeight = 160;

/// The moment the drawing is read at, so that its marks never change.
final DateTime _drawnAt = DateTime(2026, 3, 12, 12);

/// Get the moment the drawing is read at.
DateTime _drawingClock() => _drawnAt;

/// The drawing of the help page on the returns: the elements list with a camera due this evening
/// and a monitor that is overdue.
class OcptResourcesHelpReturnsDrawing extends StatelessWidget {
  /// Class constructor
  const OcptResourcesHelpReturnsDrawing({super.key});

  /// Build the list over two sample elements.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return SizedBox(
      height: _listHeight,
      child: OcptElementsList(
        elements: [
          _sample(
            id: "help-camera",
            name: tr.resourcesHelpSampleCamera,
            category: OcptElementCategory.camera,
            returnDate: _drawnAt,
            returnMinute: 18 * 60,
          ),
          _sample(
            id: "help-monitor",
            name: tr.resourcesHelpSampleMonitor,
            category: OcptElementCategory.camera,
            returnDate: _drawnAt.subtract(const Duration(days: 1)),
            returnMinute: null,
          ),
        ],
        selectedElementId: null,
        searchQuery: "",
        onElementSelected: (_) {},
        clock: _drawingClock,
      ),
    );
  }

  /// Get a rented element of the drawing.
  OcptElement _sample({
    required String id,
    required String name,
    required OcptElementCategory category,
    required DateTime returnDate,
    required int? returnMinute,
  }) => OcptElement(
    id: id,
    category: category,
    subCategory: "",
    name: name,
    code: "",
    quantity: "",
    sourceKind: OcptElementSourceKind.rented,
    ownerPersonId: null,
    ownerNotes: "",
    broughtByPersonId: null,
    storageNotes: "",
    status: OcptElementStatus.toFind,
    isSecured: true,
    isReadyForShoot: false,
    isReturned: false,
    returnDate: returnDate,
    returnMinute: returnMinute,
    cost: null,
    purposeNotes: "",
    notes: "",
    photoAssetId: null,
    photo: null,
    sceneLinks: const [],
    roleLinks: const [],
  );
}
