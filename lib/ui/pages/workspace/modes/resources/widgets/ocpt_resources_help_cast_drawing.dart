// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/ocpt_role_candidate.dart';
import 'package:open_cine_prod_tools/types/ocpt_image_rights_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_candidate_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_role_sheet_candidates_card.dart';

/// The drawing of the help page on choosing an actor: the candidates card of a role, one person
/// retained and the control that adds another.
class OcptResourcesHelpCastDrawing extends StatelessWidget {
  /// Class constructor
  const OcptResourcesHelpCastDrawing({super.key});

  /// Build the card over a sample person.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final person = _personOf(
      id: "help-person",
      firstName: tr.resourcesHelpSampleFirstName,
      lastName: tr.resourcesHelpSampleLastName,
    );
    // Somebody of the address book who is not a candidate yet, so that the card offers the control
    // that adds one, as it does as soon as the address book holds anybody else.
    final other = _personOf(
      id: "help-other-person",
      firstName: tr.resourcesHelpSampleOtherFirstName,
      lastName: tr.resourcesHelpSampleOtherLastName,
    );

    return OcptRoleSheetCandidatesCard(
      candidates: [
        OcptRoleCandidate(
          id: "help-candidate",
          roleId: "help-role",
          person: person,
          status: OcptRoleCandidateStatus.retained,
          auditionedOn: null,
          notes: "",
        ),
      ],
      people: [person, other],
      notesValueOf: (_) => "",
      onCandidateAdded: (_) {},
      onStatusChanged: (_, _) {},
      onAuditionDateChanged: (_, _) {},
      onNotesChanged: (_, _) {},
      onCandidateRemoveRequested: (_) {},
    );
  }

  /// Build a sample person named [firstName] [lastName], who has nothing else filled in.
  OcptPerson _personOf({required String id, required String firstName, required String lastName}) =>
      OcptPerson(
        id: id,
        firstName: firstName,
        lastName: lastName,
        email: "",
        phone: "",
        addressLine1: "",
        addressLine2: "",
        postalCode: "",
        city: "",
        region: "",
        country: "",
        colorIndex: 0,
        birthDate: null,
        minorNotes: "",
        maxDailyPresenceMinutes: null,
        isTransportAutonomous: null,
        accommodationNotes: "",
        travelNotes: "",
        dietaryNotes: "",
        allergies: "",
        measurementHeight: "",
        measurementChest: "",
        measurementWaist: "",
        measurementHips: "",
        sizeTop: "",
        sizeBottom: "",
        sizeShoes: "",
        hmcNotes: "",
        imageRightsStatus: OcptImageRightsStatus.notApplicable,
        imageRightsDate: null,
        imageRightsAssetId: null,
        photoAssetId: null,
        photo: null,
        imageRightsDocument: null,
        notes: "",
        commuteKmMilli: null,
        mileageRateId: null,
        positions: const [],
        skills: const [],
        unavailabilities: const [],
      );
}
