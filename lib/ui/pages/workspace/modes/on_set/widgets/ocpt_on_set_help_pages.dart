// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_help_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_layout.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_central_gesture.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_help_bar_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_help_columns_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_help_day_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_help_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_help_shot_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_help_take_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_page.dart';

/// Tell whether the help of the on-set mode may open by itself: not under a read-only preview
/// ([isReadOnly]), not over a sheet ([isSheetOpen]), and only on a day ([hasDay]), since a project
/// with no shooting day shows a screen with nothing of what the pages talk about (the shot, the
/// takes, the bar). The help is then left for the next opening of the mode, and stays reachable
/// from the menu.
bool ocptOnSetCanOpenHelp({
  required bool isReadOnly,
  required bool isSheetOpen,
  required bool hasDay,
}) => !isReadOnly && !isSheetOpen && hasDay;

/// Make the four pages of the help of the on-set mode, drawn and worded for the layout the width
/// of the screen calls for (a layout with a bottom bar, or the wide one with its three columns) and
/// for the [role] of this device.
///
/// [context] is the context of the dialog; the width read from it is the one of the window, which
/// is also the one of the area the mode is drawn in, since the mode has no dock. The drawings
/// carry the [metrics] and the [textSize] of this device, and the [dayNumber] of the day followed,
/// so that the chip drawn on the last page is the one on the screen. What the second and the third
/// pages say of the take and of the big button is what the mode offers to that role: the roles
/// that see the same thing share a wording ([OcptOnSetHelpKind]). The first page ends, for the
/// director and the set, props and effects role, by saying where the pictures of the shot are.
List<OcptModeHelpPage> ocptOnSetHelpPagesOf(
  BuildContext context, {
  required OcptOnSetMetrics metrics,
  required OcptOnSetTextSize textSize,
  required OcptOnSetRole role,
  required int dayNumber,
}) {
  final tr = Tr.of(context);
  final isWide =
      OcptOnSetLayout.ofWidth(MediaQuery.sizeOf(context).width) == OcptOnSetLayout.landscape;
  final kind = OcptOnSetHelpKind.of(role);
  final gesture = _gestureOf(tr, role);
  final where = isWide ? tr.onSetHelpGestureWhereWide : tr.onSetHelpGestureWhereBar;

  // The words follow the text size chosen for the mode, unless the system asks for a larger one.
  final textScaler = textSize.scale > MediaQuery.textScalerOf(context).scale(1)
      ? TextScaler.linear(textSize.scale)
      : null;

  /// Make a page whose [drawing] is drawn as the mode draws its own widgets.
  OcptModeHelpPage page(Widget drawing, String title, String body) => OcptModeHelpPage(
    drawing: OcptOnSetHelpScope(metrics: metrics, textSize: textSize, child: drawing),
    title: title,
    body: body,
    textScaler: textScaler,
  );

  final shotBody = switch ((kind.designates, isWide)) {
    (true, false) => tr.onSetHelpShotBody(tr.onSetNextUpTitle, tr.onSetMakeCurrent),
    (true, true) => tr.onSetHelpShotBodyWide(tr.onSetNextUpTitle, tr.onSetMakeCurrent),
    (false, false) => tr.onSetHelpShotBodyViewer(tr.onSetNextUpTitle),
    (false, true) => tr.onSetHelpShotBodyViewerWide(tr.onSetNextUpTitle),
  };
  final picturesBody = switch (role) {
    OcptOnSetRole.director =>
      isWide ? tr.onSetHelpShotPicturesWide : tr.onSetHelpShotPicturesDirector,
    OcptOnSetRole.setAndProps =>
      isWide
          ? tr.onSetHelpShotPicturesWide
          : tr.onSetHelpShotPicturesSetAndProps(tr.onSetPrepSegmentPrepare),
    OcptOnSetRole.scriptSupervisor ||
    OcptOnSetRole.cinematographer ||
    OcptOnSetRole.sound ||
    OcptOnSetRole.production ||
    OcptOnSetRole.hairMakeUpCostume => null,
  };
  final (takeTitle, takeBody) = switch (kind) {
    OcptOnSetHelpKind.scriptSupervisor => (
      tr.onSetHelpTakeTitle,
      tr.onSetHelpTakeBody(tr.onSetVerdictGood, tr.onSetVerdictPartial, tr.onSetVerdictNoGood),
    ),
    OcptOnSetHelpKind.director => (tr.onSetHelpTakeTitleDirector, tr.onSetHelpTakeBodyDirector),
    OcptOnSetHelpKind.devices => (
      tr.onSetHelpTakeTitleDevices,
      tr.onSetHelpTakeBodyDevices(
        tr.onSetVerdictGood,
        tr.onSetVerdictPartial,
        tr.onSetVerdictNoGood,
      ),
    ),
    OcptOnSetHelpKind.trades => (
      tr.onSetHelpTakeTitleTrades,
      role == OcptOnSetRole.production
          ? "${tr.onSetHelpTakeBodyTrades} "
                "${tr.onSetHelpTakeBodyProduction(tr.onSetProdReturnTitle)}"
          : tr.onSetHelpTakeBodyTrades,
    ),
  };
  final gestureBody = switch (role) {
    OcptOnSetRole.scriptSupervisor || OcptOnSetRole.director => tr.onSetHelpGestureTake(where),
    OcptOnSetRole.sound => tr.onSetHelpGestureSound(where, gesture.label),
    OcptOnSetRole.cinematographer ||
    OcptOnSetRole.production ||
    OcptOnSetRole.hairMakeUpCostume ||
    OcptOnSetRole.setAndProps => tr.onSetHelpGesturePhoto(where, gesture.label),
  };

  final columnsBody = tr.onSetHelpColumnsBody(
    tr.onSetNextUpTitle,
    tr.onSetTextAccess,
    tr.onSetContinuityAccess,
    tr.onSetTakesAccess,
  );
  final barBody = tr.onSetHelpBarBody(
    tr.onSetTextAccess,
    tr.onSetContinuityAccess,
    tr.onSetTakesAccess,
    tr.onSetNextUpTitle,
  );

  return [
    page(
      OcptOnSetHelpShotDrawing(isWide: isWide),
      tr.onSetHelpShotTitle,
      picturesBody == null ? shotBody : "$shotBody $picturesBody",
    ),
    page(
      OcptOnSetHelpTakeDrawing(kind: kind, isSound: role == OcptOnSetRole.sound, gesture: gesture),
      takeTitle,
      takeBody,
    ),
    if (isWide)
      page(
        OcptOnSetHelpColumnsDrawing(gesture: gesture),
        tr.onSetHelpColumnsTitle,
        "$columnsBody $gestureBody",
      )
    else
      page(
        OcptOnSetHelpBarDrawing(gesture: gesture),
        tr.onSetHelpBarTitle,
        "$barBody $gestureBody",
      ),
    page(
      OcptOnSetHelpDayDrawing(dayNumber: dayNumber, role: role, textSize: textSize),
      tr.onSetHelpDayTitle,
      kind == OcptOnSetHelpKind.devices
          ? "${tr.onSetHelpDayBody} ${tr.onSetHelpDayBodyCards}"
          : tr.onSetHelpDayBody,
    ),
  ];
}

/// Get the big button the mode offers [role] while a shot is being shot, as its bar or its head
/// draws it: the words and the icon of `ocptOnSetCentralGestureOf`, pressing nothing.
OcptOnSetCentralGesture _gestureOf(Tr tr, OcptOnSetRole role) => switch (role) {
  OcptOnSetRole.scriptSupervisor || OcptOnSetRole.director => (
    label: tr.onSetTimerStart,
    icon: Icons.timer_outlined,
    onPressed: _doNothing,
  ),
  OcptOnSetRole.cinematographer ||
  OcptOnSetRole.production ||
  OcptOnSetRole.hairMakeUpCostume ||
  OcptOnSetRole.setAndProps => (
    label: tr.onSetContinuityPhoto,
    icon: Icons.photo_camera_outlined,
    onPressed: _doNothing,
  ),
  OcptOnSetRole.sound => (
    label: tr.onSetSoundOnlyGesture,
    icon: Icons.mic_none,
    onPressed: _doNothing,
  ),
};

/// Do nothing: what a drawing's button answers.
void _doNothing() {}
