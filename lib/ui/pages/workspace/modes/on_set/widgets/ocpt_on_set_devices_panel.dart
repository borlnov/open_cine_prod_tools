// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_recorder_numbering.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_prefill.dart';
import 'package:open_cine_prod_tools/types/ocpt_mic_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_cards_sub_sheet.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_media_sub_sheet.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_add_camera_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_add_device_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_camera_body_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_card_change_flow.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_devices_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_lens_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_microphone_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_microphones_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_new_reel_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_numbering_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_rename_camera_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shift_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_text_dialog.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_card_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

/// The panel of the recording devices of a take: the sheet of the cards, or the short sheet the
/// devices bloc has open over it.
///
/// The mode opens the confirmation of a removal and the dialogs typing a number or a lens from
/// here, so the widgets below only ask. Under a read-only preview every gesture that writes is
/// withheld. Leaving the panel by another route than its close button (the bottom bar, the day
/// chip) tells the devices bloc, which still asks what the corrected numbers owe the takes that
/// follow.
class OcptOnSetDevicesPanel extends StatefulWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetDevicesPanel({super.key, required this.state});

  /// Create the state that tells the devices bloc when the panel leaves the tree.
  @override
  State<OcptOnSetDevicesPanel> createState() => _OcptOnSetDevicesPanelState();
}

/// The state of [OcptOnSetDevicesPanel]: it keeps the devices bloc to tell it, once the panel
/// leaves the tree, where the context can no longer be read.
class _OcptOnSetDevicesPanelState extends State<OcptOnSetDevicesPanel> {
  /// The devices bloc, read once the panel is mounted.
  late final OcptOnSetMediaBloc _bloc;

  /// The cards bloc, read once the panel is mounted.
  late final OcptOnSetCardsBloc _cardsBloc;

  /// Read the devices bloc while the context can still be read.
  @override
  void initState() {
    super.initState();
    _bloc = context.read<OcptOnSetMediaBloc>();
    _cardsBloc = context.read<OcptOnSetCardsBloc>();
  }

  /// Build the body of the panel.
  @override
  Widget build(BuildContext context) => _OcptOnSetDevicesPanelBody(state: widget.state);

  /// Tell the devices bloc and the cards bloc the panel is gone, unless the blocs are closing with
  /// the mode.
  @override
  void dispose() {
    if (!_bloc.isClosed) {
      _bloc.add(const OcptOnSetMediaSheetLeftEvent());
    }
    if (!_cardsBloc.isClosed) {
      _cardsBloc.add(const OcptOnSetCardsDeviceSheetLeftEvent());
    }
    super.dispose();
  }
}

/// The body of [OcptOnSetDevicesPanel]: the cards, or the short sheet open over them.
class _OcptOnSetDevicesPanelBody extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const _OcptOnSetDevicesPanelBody({required this.state});

  /// Build the panel as a [BlocBuilder] over the devices bloc.
  @override
  Widget build(BuildContext context) => BlocBuilder<OcptOnSetMediaBloc, OcptOnSetMediaState>(
    builder: (context, mediaState) {
      final takeId = mediaState.sheetTakeId;
      final take = takeId == null ? null : state.takeById(takeId);
      if (takeId == null || take == null) {
        return const SizedBox.shrink();
      }

      final cardsState = context.watch<OcptOnSetCardsBloc>().state;
      if (cardsState.takeId == takeId &&
          (cardsState.subSheet == OcptOnSetCardsSubSheet.change ||
              (cardsState.subSheet == OcptOnSetCardsSubSheet.add &&
                  cardsState.isAddingFromChange))) {
        return OcptOnSetCardChangeFlow(state: state, cardsState: cardsState);
      }

      final bloc = context.read<OcptOnSetMediaBloc>();
      final media = state.mediaForTake(takeId);
      final isEditable = !state.isReadOnly;
      final deviceId = mediaState.subSheetDeviceId;
      final device = deviceId == null ? null : media.deviceOf(deviceId);
      final tr = Tr.of(context);
      void closeSub() => bloc.add(const OcptOnSetMediaSubSheetClosedEvent());

      void openSub(OcptOnSetMediaSubSheet subSheet, {String? deviceId, String? inputId}) =>
          bloc.add(
            OcptOnSetMediaSubSheetOpenedEvent(
              subSheet: subSheet,
              deviceId: deviceId,
              inputId: inputId,
            ),
          );
      final isRecorder = device?.kind == OcptRecordingDeviceKind.soundRecorder;
      switch (mediaState.subSheet) {
        case OcptOnSetMediaSubSheet.addDevice:
          return OcptOnSetAddDeviceSheet(
            onKindChosen: (kind) => openSub(
              kind == OcptRecordingDeviceKind.camera
                  ? OcptOnSetMediaSubSheet.addCamera
                  : OcptOnSetMediaSubSheet.addRecorder,
            ),
            onClosed: closeSub,
          );
        case OcptOnSetMediaSubSheet.addCamera:
          return OcptOnSetAddCameraSheet(
            absentCameras: [
              for (final camera in media.devices)
                if (camera.kind == OcptRecordingDeviceKind.camera &&
                    media.lineOf(takeId, camera.id) == null)
                  camera,
            ],
            suggestedLabel: ocptNextDeviceLabel([
              for (final camera in media.devices)
                if (camera.kind == OcptRecordingDeviceKind.camera) camera.label,
            ]),
            onExistingChosen: (id) =>
                bloc.add(OcptOnSetMediaCameraAddedEvent(takeId: takeId, deviceId: id)),
            onNewCreated: (label) =>
                bloc.add(OcptOnSetMediaCameraCreatedEvent(takeId: takeId, label: label)),
            onClosed: closeSub,
          );
        case OcptOnSetMediaSubSheet.addRecorder:
          return OcptOnSetAddCameraSheet(
            isRecorder: true,
            absentCameras: [
              for (final recorder in media.devices)
                if (recorder.kind == OcptRecordingDeviceKind.soundRecorder &&
                    media.lineOf(takeId, recorder.id) == null)
                  recorder,
            ],
            suggestedLabel: ocptNextRecorderLabel([
              for (final recorder in media.devices)
                if (recorder.kind == OcptRecordingDeviceKind.soundRecorder) recorder.label,
            ]),
            onExistingChosen: (id) =>
                bloc.add(OcptOnSetMediaRecorderAddedEvent(takeId: takeId, deviceId: id)),
            onNewCreated: (label) =>
                bloc.add(OcptOnSetMediaRecorderCreatedEvent(takeId: takeId, label: label)),
            onClosed: closeSub,
          );
        case OcptOnSetMediaSubSheet.rename when device != null:
          return OcptOnSetRenameCameraSheet(
            label: device.label,
            isRecorder: isRecorder,
            onRenamed: (label) =>
                bloc.add(OcptOnSetMediaDeviceRenamedEvent(deviceId: device.id, label: label)),
            onClosed: closeSub,
          );
        case OcptOnSetMediaSubSheet.newReel when device != null:
          final line = media.lineOf(takeId, device.id);
          final current = media.loadOf(line?.loadId)?.label;
          return OcptOnSetNewReelSheet(
            cameraLabel: device.label,
            isRecorder: isRecorder,
            proposedReelLabel: isRecorder
                ? ocptNextDayFolderLabel(current ?? '')
                : (current == null ? ocptFirstReelLabel(device.label) : ocptNextReelLabel(current)),
            firstClipNumber: ocptRestartedFileNumber(line?.fileNumber ?? ''),
            onConfirmed: (label) => bloc.add(
              OcptOnSetMediaNewReelStartedEvent(
                takeId: takeId,
                deviceId: device.id,
                reelLabel: label,
              ),
            ),
            onClosed: closeSub,
          );
        case OcptOnSetMediaSubSheet.numbering when device != null:
          return OcptOnSetNumberingSheet(
            deviceName: isRecorder ? device.label : tr.onSetCameraName(device.label),
            current: device.numbering,
            onChosen: isEditable
                ? (numbering) => bloc.add(
                    OcptOnSetMediaNumberingSetEvent(
                      takeId: takeId,
                      deviceId: device.id,
                      numbering: numbering,
                    ),
                  )
                : null,
            onClosed: closeSub,
          );
        case OcptOnSetMediaSubSheet.microphones when device != null:
          return OcptOnSetMicrophonesSheet(
            recorderLabel: device.label,
            inputs: media.inputsOf(device.id),
            wearerNameOf: media.wearerNameOf,
            onInputPressed: isEditable
                ? (input) => openSub(
                    OcptOnSetMediaSubSheet.microphone,
                    deviceId: device.id,
                    inputId: input.id,
                  )
                : null,
            onAddRequested: isEditable
                ? () => openSub(OcptOnSetMediaSubSheet.microphone, deviceId: device.id)
                : null,
            onClosed: closeSub,
          );
        case OcptOnSetMediaSubSheet.microphone when device != null:
          final inputId = mediaState.subSheetInputId;
          final input = media.inputsOf(device.id).where((input) => input.id == inputId).firstOrNull;
          return OcptOnSetMicrophoneSheet(
            key: ValueKey(input?.id ?? 'new-microphone'),
            initialLabel: input?.label ?? '',
            initialKind: input?.kind ?? OcptMicKind.other,
            initialRoleId: input?.roleId,
            wearers: media.wearers,
            isNew: input == null,
            onSaved: (label, kind, roleId) => bloc.add(
              OcptOnSetMediaInputSavedEvent(
                deviceId: device.id,
                inputId: input?.id,
                label: label,
                kind: kind,
                roleId: roleId,
              ),
            ),
            onRemoveRequested: isEditable && input != null
                ? () => _requestMicrophoneRemoval(context, bloc, input.id, input.label)
                : null,
            onClosed: () => openSub(OcptOnSetMediaSubSheet.microphones, deviceId: device.id),
          );
        case OcptOnSetMediaSubSheet.shift when mediaState.shiftQuestions.isNotEmpty:
          return OcptOnSetShiftSheet(
            laterCount: mediaState.shiftQuestions.first.laterCount,
            onAnswered: (isShifted) =>
                bloc.add(OcptOnSetMediaShiftAnsweredEvent(isShifted: isShifted)),
          );
        case OcptOnSetMediaSubSheet.none:
        case OcptOnSetMediaSubSheet.rename:
        case OcptOnSetMediaSubSheet.newReel:
        case OcptOnSetMediaSubSheet.numbering:
        case OcptOnSetMediaSubSheet.microphones:
        case OcptOnSetMediaSubSheet.microphone:
        case OcptOnSetMediaSubSheet.shift:
          break;
      }
      final shot = take.shotId == null || take.isImprovisedSoundOnly
          ? null
          : state.plan?.shotsById[take.shotId];
      final report = mediaState.verification;
      final departure = cardsState.departure;

      return OcptOnSetDevicesSheet(
        takeNumber: take.takeNumber,
        takeId: takeId,
        media: media,
        hasSound: !take.isMos,
        isPlannedWithoutSound: shot?.isMos ?? false,
        verificationText: report == null ? null : tr.onSetVerificationReport(report.carriedCount),
        onNumberLowered: isEditable
            ? (id) =>
                  bloc.add(OcptOnSetMediaNumberSteppedEvent(takeId: takeId, deviceId: id, step: -1))
            : null,
        onNumberRaised: isEditable
            ? (id) =>
                  bloc.add(OcptOnSetMediaNumberSteppedEvent(takeId: takeId, deviceId: id, step: 1))
            : null,
        onNumberTyping: isEditable ? (id) => _typeNumber(context, bloc, takeId, id) : null,
        onLockPressed: isEditable
            ? (id) => bloc.add(OcptOnSetMediaVerificationToggledEvent(takeId: takeId, deviceId: id))
            : null,
        onOpinionSelected: isEditable
            ? (id, verdict) => bloc.add(
                OcptOnSetMediaVerdictSelectedEvent(takeId: takeId, deviceId: id, verdict: verdict),
              )
            : null,
        onSoundChanged: isEditable
            ? (hasSound) =>
                  bloc.add(OcptOnSetMediaTakeSoundSetEvent(takeId: takeId, hasSound: hasSound))
            : null,
        onNewReelRequested: isEditable
            ? (id) => openSub(OcptOnSetMediaSubSheet.newReel, deviceId: id)
            : null,
        cardLabelByReelId: state.tracksMediaOffload
            ? {
                for (final reel in media.loads)
                  if (reel.cardId != null && media.cardOf(reel.cardId) != null)
                    reel.id: media.cardOf(reel.cardId)!.label,
              }
            : const {},
        onChangeCardRequested: isEditable && state.tracksMediaOffload
            ? (id) => context.read<OcptOnSetCardsBloc>().add(
                OcptOnSetCardsChangeRequestedEvent(deviceId: id, takeId: takeId),
              )
            : null,
        departureText: departure == null || departure.takeId != takeId
            ? null
            : tr.onSetCardsDeparture(
                departure.cardLabel,
                ocptOnSetReelPlaceOf(tr, departure.kind, departure.reelLabel),
              ),
        onNumberingRequested: isEditable
            ? (id) => openSub(OcptOnSetMediaSubSheet.numbering, deviceId: id)
            : null,
        onMicrophonesRequested: isEditable
            ? (id) => openSub(OcptOnSetMediaSubSheet.microphones, deviceId: id)
            : null,
        onLensRequested: isEditable ? (id) => _typeLens(context, bloc, takeId, id) : null,
        cameraBodyNameById: {for (final element in state.elements) element.id: element.name},
        onCameraBodyRequested: isEditable
            ? (id) => ocptOnSetChooseCameraBody(context, state: state, takeId: takeId, deviceId: id)
            : null,
        onRenameRequested: isEditable
            ? (id) => openSub(OcptOnSetMediaSubSheet.rename, deviceId: id)
            : null,
        onRemoveRequested: isEditable ? (id) => _requestRemoval(context, bloc, takeId, id) : null,
        isSoundOnly: take.isSoundOnly,
        scope: mediaState.sheetScope,
        onScopeWidened: () => bloc.add(const OcptOnSetMediaSheetScopeWidenedEvent()),
        onAddDeviceRequested: isEditable
            ? () => openSub(switch (mediaState.sheetScope) {
                _ when take.isSoundOnly => OcptOnSetMediaSubSheet.addRecorder,
                OcptRecordingDeviceKind.camera => OcptOnSetMediaSubSheet.addCamera,
                OcptRecordingDeviceKind.soundRecorder => OcptOnSetMediaSubSheet.addRecorder,
                null => OcptOnSetMediaSubSheet.addDevice,
              })
            : null,
        onVerificationUndone: isEditable
            ? () => bloc.add(const OcptOnSetMediaVerificationUndoneEvent())
            : null,
        onClosed: () => bloc.add(const OcptOnSetMediaSheetCloseRequestedEvent()),
      );
    },
  );

  /// Ask for a number to type on the line of [deviceId], then tell the bloc.
  Future<void> _typeNumber(
    BuildContext context,
    OcptOnSetMediaBloc bloc,
    String takeId,
    String deviceId,
  ) async {
    final tr = Tr.of(context);
    final typed = await OcptOnSetTextDialog.show(
      context,
      title: tr.onSetFileNumberDialogTitle,
      label: tr.onSetFileNumberLabel,
      initialText: state.mediaForTake(takeId).lineOf(takeId, deviceId)?.fileNumber ?? '',
    );
    if (typed == null || typed.isEmpty) {
      return;
    }

    bloc.add(OcptOnSetMediaNumberTypedEvent(takeId: takeId, deviceId: deviceId, fileNumber: typed));
  }

  /// Ask for the lens mounted on [deviceId], then tell the bloc.
  Future<void> _typeLens(
    BuildContext context,
    OcptOnSetMediaBloc bloc,
    String takeId,
    String deviceId,
  ) async {
    final mounted = state.mediaForTake(takeId).lineOf(takeId, deviceId)?.lens ?? '';
    final shotId = state.takeById(takeId)?.shotId;
    final typed = await ocptOnSetAskLens(
      context,
      initialText: mounted.isEmpty ? (state.plan?.shotsById[shotId]?.lens ?? '') : mounted,
      knownLenses: state.knownLenses,
    );
    if (typed == null) {
      return;
    }

    bloc.add(OcptOnSetMediaLensSetEvent(takeId: takeId, deviceId: deviceId, lens: typed));
  }

  /// Ask `OcptConfirmDialog` whether the device is really to leave the take, then tell the bloc.
  Future<void> _requestRemoval(
    BuildContext context,
    OcptOnSetMediaBloc bloc,
    String takeId,
    String deviceId,
  ) async {
    final tr = Tr.of(context);
    final device = state.mediaForTake(takeId).deviceOf(deviceId);
    final label = device?.label ?? '';
    final confirmed = await OcptConfirmDialog.show(
      context,
      title: tr.onSetRemoveCameraTitle(
        device?.kind == OcptRecordingDeviceKind.soundRecorder ? label : tr.onSetCameraName(label),
      ),
      message: tr.onSetRemoveCameraMessage,
      cancelLabel: tr.onSetCancelAction,
      confirmLabel: tr.onSetRemoveCameraAction,
    );
    if (confirmed != true) {
      return;
    }

    bloc.add(OcptOnSetMediaRemovedFromTakeEvent(takeId: takeId, deviceId: deviceId));
  }

  /// Ask `OcptConfirmDialog` whether the microphone is really to leave its recorder, then tell the
  /// bloc.
  Future<void> _requestMicrophoneRemoval(
    BuildContext context,
    OcptOnSetMediaBloc bloc,
    String inputId,
    String label,
  ) async {
    final tr = Tr.of(context);
    final confirmed = await OcptConfirmDialog.show(
      context,
      title: tr.onSetMicrophoneRemoveTitle(label),
      message: tr.onSetMicrophoneRemoveMessage,
      cancelLabel: tr.onSetCancelAction,
      confirmLabel: tr.onSetMicrophoneRemoveAction,
    );
    if (confirmed != true) {
      return;
    }

    bloc.add(OcptOnSetMediaInputRemovedEvent(inputId: inputId));
  }
}
