// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_camera_body_choice.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_camera_body_choice.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_day_minute.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_element_return.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_list_row.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_camera_body_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_minute_clock.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_popup_dialog.dart';

/// Ask for the camera body of the device [deviceId] on the take [takeId], then tell the devices
/// bloc; nothing is written when the dialog is dismissed.
Future<void> ocptOnSetChooseCameraBody(
  BuildContext context, {
  required OcptOnSetState state,
  required String takeId,
  required String deviceId,
}) async {
  final bloc = context.read<OcptOnSetMediaBloc>();
  final mounted = state.mediaForTake(takeId).lineOf(takeId, deviceId)?.elementId;
  final choice = await ocptOnSetAskCameraBody(
    context,
    choices: ocptCameraBodyChoicesOf(
      elements: state.elements,
      lines: state.media.lines,
      mountedElementId: mounted,
    ),
    mountedElementId: mounted,
  );
  switch (choice) {
    case null:
      return;
    case OcptOnSetCameraBodyPicked(:final elementId):
      bloc.add(
        OcptOnSetMediaCameraBodySetEvent(takeId: takeId, deviceId: deviceId, elementId: elementId),
      );
    case OcptOnSetCameraBodyNamed(:final name):
      bloc.add(
        OcptOnSetMediaCameraBodyCreatedEvent(takeId: takeId, deviceId: deviceId, name: name),
      );
  }
}

/// Ask which of [choices] is the body of a camera, the one [mountedElementId] names being marked,
/// and answer the choice made, or null when the dialog was dismissed.
Future<OcptOnSetCameraBodyChoice?> ocptOnSetAskCameraBody(
  BuildContext context, {
  required List<OcptElement> choices,
  required String? mountedElementId,
}) => ocptShowPopupDialog<OcptOnSetCameraBodyChoice>(
  context,
  builder: (context) =>
      OcptOnSetCameraBodyDialog(choices: choices, mountedElementId: mountedElementId),
);

/// The dialog asking for the body of a camera: the elements that can be it, no body, and a field
/// naming a new one.
class OcptOnSetCameraBodyDialog extends StatefulWidget {
  /// The elements offered, in the order they are listed.
  final List<OcptElement> choices;

  /// The id of the element mounted, or null when none is.
  final String? mountedElementId;

  /// Asks what time it is, which decides what is said of the return of an element.
  final DateTime Function() clock;

  /// Class constructor
  const OcptOnSetCameraBodyDialog({
    super.key,
    required this.choices,
    required this.mountedElementId,
    this.clock = DateTime.now,
  });

  /// Create the state owning the field.
  @override
  State<OcptOnSetCameraBodyDialog> createState() => _OcptOnSetCameraBodyDialogState();
}

/// The state of [OcptOnSetCameraBodyDialog]: the field naming a new body.
class _OcptOnSetCameraBodyDialogState extends State<OcptOnSetCameraBodyDialog> {
  /// The controller of the field.
  final TextEditingController _controller = TextEditingController();

  /// Build the dialog as an [OcptPopupDialog].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);

    return OcptPopupDialog(
      isScrollable: true,
      title: Text(tr.onSetCameraBodyDialogTitle),
      content: OcptMinuteClock(
        clock: widget.clock,
        builder: (context, now) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: metrics.gap,
          children: [
            for (final element in widget.choices)
              OcptOnSetListRow(
                sideMargin: 0,
                title: Text(element.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: _OcptOnSetCameraBodyDetail(element: element, now: now),
                trailing: element.id == widget.mountedElementId ? const Icon(Icons.check) : null,
                isSelected: element.id == widget.mountedElementId,
                onTap: () => _answer(OcptOnSetCameraBodyPicked(elementId: element.id)),
              ),
            OcptOnSetListRow(
              sideMargin: 0,
              title: Text(tr.onSetCameraBodyNone),
              trailing: widget.mountedElementId == null ? const Icon(Icons.check) : null,
              isSelected: widget.mountedElementId == null,
              onTap: () => _answer(const OcptOnSetCameraBodyPicked(elementId: null)),
            ),
            TextField(
              controller: _controller,
              decoration: InputDecoration(labelText: tr.onSetCameraBodyNewLabel),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => globalGetIt().get<OcptRouterManager>().pop(),
          child: Text(tr.onSetCancelAction),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder: (context, value, _) => FilledButton(
            onPressed: value.text.trim().isEmpty ? null : _submit,
            child: Text(tr.onSetSaveAction),
          ),
        ),
      ],
    );
  }

  /// Answer the name typed, when one is.
  void _submit() {
    final name = _controller.text.trim();
    if (name.isNotEmpty) {
      _answer(OcptOnSetCameraBodyNamed(name: name));
    }
  }

  /// Close the dialog on [choice].
  void _answer(OcptOnSetCameraBodyChoice choice) =>
      globalGetIt().get<OcptRouterManager>().pop(choice);

  /// Release the controller.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

/// The grey line under an element of the dialog: its code, then its return if it has one.
class _OcptOnSetCameraBodyDetail extends StatelessWidget {
  /// The element.
  final OcptElement element;

  /// The time it is.
  final DateTime now;

  /// Class constructor
  const _OcptOnSetCameraBodyDetail({required this.element, required this.now});

  /// Build the line.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final mark = ocptOnSetCameraBodyMarkOf(context, element, now);
    final date = element.returnDate;
    final minute = element.returnMinute;
    final later =
        date == null || ocptElementReturnStateOf(element, now) != OcptElementReturnState.later
        ? null
        : tr.onSetCameraBodyReturnOn(
            [
              MaterialLocalizations.of(context).formatShortMonthDay(date),
              if (minute != null) ocptFormatDayMinute(minute),
            ].join(' '),
          );

    return Text.rich(
      TextSpan(
        text: element.code,
        children: [
          if (mark != null)
            TextSpan(
              text: ' · ${mark.text}',
              style: TextStyle(color: mark.color),
            ),
          if (later != null) TextSpan(text: ' · $later'),
        ],
      ),
    );
  }
}
