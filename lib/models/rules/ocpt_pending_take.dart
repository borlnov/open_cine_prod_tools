// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_number.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';

/// What the first take of a shot is made of before anybody made a gesture on it: the shot, the
/// number it carries and the day it is shot on.
typedef OcptPendingTakeTarget = ({OcptShot shot, int takeNumber, String dayId});

/// Get what the pending take is made of, or null when there is none.
///
/// A pending take is the first take of the shot being shot ([liveShot]) on the day [dayId], shown
/// ready while the shot has no live take ([liveTakes]) and is not validated. It carries the number
/// the next take would, or [askedNumber] when the person asked for a higher one. There is none
/// under a [isReadOnly] preview, which writes nothing.
OcptPendingTakeTarget? ocptPendingTakeTarget({
  required OcptShot? liveShot,
  required String? dayId,
  required List<OcptTake> liveTakes,
  required bool isReadOnly,
  int? askedNumber,
}) {
  if (isReadOnly ||
      liveShot == null ||
      dayId == null ||
      liveTakes.isNotEmpty ||
      liveShot.status == OcptShotStatus.shot) {
    return null;
  }

  return (
    shot: liveShot,
    takeNumber: ocptNextTakeNumber(liveNumbers: const [], skipTo: askedNumber),
    dayId: dayId,
  );
}

/// Get the shot the central gesture shoots while none is being shot on the day [dayId].
///
/// It is the first shot of [lines], in the order the day runs, that is neither validated nor marked
/// to redo and that has no take **made on this day**: a shot carried over from an earlier day is
/// offered although it has takes. Failing that, the first shot marked to redo. Failing that, null:
/// nothing is left to shoot.
OcptShot? ocptOnSetFirstShotToShoot({
  required List<OcptOnSetLine> lines,
  required Map<String, List<OcptTake>> takesByShotId,
  required String? dayId,
}) {
  OcptShot? toRedo;
  for (final line in lines) {
    if (line is! OcptOnSetShotLine) {
      continue;
    }

    final shot = line.shot;
    if (shot.status == OcptShotStatus.toShoot &&
        !(takesByShotId[shot.id] ?? const []).any((take) => take.shootingDayId == dayId)) {
      return shot;
    }

    if (shot.status == OcptShotStatus.retake) {
      toRedo ??= shot;
    }
  }

  return toRedo;
}

/// Tell whether [panel] is a sheet about a take: the devices of a take, its notes and its cards.
/// Such a sheet keeps the pending take it was opened on until it closes.
bool ocptOnSetPanelIsAboutTake(OcptOnSetPanel panel) =>
    panel == OcptOnSetPanel.devices ||
    panel == OcptOnSetPanel.notes ||
    panel == OcptOnSetPanel.cards;
