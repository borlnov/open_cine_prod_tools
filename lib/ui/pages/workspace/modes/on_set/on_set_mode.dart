// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_photo_encoder.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_photo_picker.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_photo_rejection.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_all_shots_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_notes_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_notes_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_notes_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_sheet_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_sheet_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_sheet_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_sound_only_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_sound_only_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_sound_only_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_conflict_host.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_status_bar_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_shell.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_schedule_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_show_notice.dart';

/// The on-set production mode: following the shoot from the set, one shot at a time.
///
/// It is phone-first: the centre is a single column, with no dock. The toolbar's chip names the
/// day followed and opens the sheet to change it; the bottom bar opens what the day still holds.
class OcptOnSetMode extends StatelessWidget {
  /// The object a conflict is about, to bring into view, or null.
  final OcptObjectRevealRequest? objectRevealRequest;

  /// The control heights to use, or null to choose them from the platform: finger-sized targets on
  /// a touch platform, the density of the rest of the app on a pointer one.
  final OcptOnSetMetrics? metrics;

  /// What asks the platform for the picture of a photo, or null for the real picker: the seam a
  /// test replaces so that no platform channel is reached.
  final OcptOnSetPhotoPicker? photoPicker;

  /// What reduces the picture of a photo, or null for the real encoder.
  final OcptOnSetPhotoEncoder? photoEncoder;

  /// Whether the device is a phone or a tablet, or null to ask the platform: it decides between
  /// the choice of a camera and a gallery and a file chooser, and between the touch and the pointer
  /// metrics.
  final bool? isMobile;

  /// Create the on-set mode.
  const OcptOnSetMode({
    super.key,
    this.objectRevealRequest,
    this.metrics,
    this.photoPicker,
    this.photoEncoder,
    this.isMobile,
  });

  /// Build the on-set mode as a [MultiBlocProvider].
  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider(create: (context) => OcptOnSetBloc()),
      // Built with the mode rather than on first read: a view bloc registers itself with the mode
      // bloc when it is built.
      BlocProvider(
        lazy: false,
        create: (context) => OcptOnSetShotBloc(modeBloc: context.read<OcptOnSetBloc>()),
      ),
      BlocProvider(
        lazy: false,
        create: (context) => OcptOnSetTakesBloc(modeBloc: context.read<OcptOnSetBloc>()),
      ),
      BlocProvider(
        lazy: false,
        create: (context) => OcptOnSetMediaBloc(modeBloc: context.read<OcptOnSetBloc>()),
      ),
      BlocProvider(
        lazy: false,
        create: (context) => OcptOnSetCardsBloc(modeBloc: context.read<OcptOnSetBloc>()),
      ),
      BlocProvider(
        lazy: false,
        create: (context) => OcptOnSetSoundOnlyBloc(modeBloc: context.read<OcptOnSetBloc>()),
      ),
      BlocProvider(
        lazy: false,
        create: (context) => OcptOnSetTagsBloc(modeBloc: context.read<OcptOnSetBloc>()),
      ),
      BlocProvider(
        lazy: false,
        create: (context) => OcptOnSetShotSheetBloc(modeBloc: context.read<OcptOnSetBloc>()),
      ),
      BlocProvider(
        lazy: false,
        create: (context) => OcptOnSetNewShotBloc(modeBloc: context.read<OcptOnSetBloc>()),
      ),
      BlocProvider(
        lazy: false,
        create: (context) => OcptOnSetNotesBloc(modeBloc: context.read<OcptOnSetBloc>()),
      ),
      BlocProvider(
        lazy: false,
        create: (context) => OcptOnSetPhotosBloc(
          modeBloc: context.read<OcptOnSetBloc>(),
          picker: photoPicker,
          encoder: photoEncoder,
          isMobile: isMobile,
        ),
      ),
      BlocProvider(
        lazy: false,
        create: (context) => OcptOnSetAllShotsBloc(modeBloc: context.read<OcptOnSetBloc>()),
      ),
    ],
    child: OcptOnSetConflictHost(
      request: objectRevealRequest,
      child: MultiBlocListener(
        listeners: [
          BlocListener<OcptOnSetShotBloc, OcptOnSetShotState>(
            listenWhen: (previous, current) => !previous.hasWriteError && current.hasWriteError,
            listener: (context, state) {
              ocptShowNotice(context, Tr.of(context).onSetWriteError, isError: true);
              context.read<OcptOnSetShotBloc>().add(const OcptOnSetShotWriteErrorDismissedEvent());
            },
          ),
          BlocListener<OcptOnSetTakesBloc, OcptOnSetTakesState>(
            listenWhen: (previous, current) => !previous.hasWriteError && current.hasWriteError,
            listener: (context, state) {
              ocptShowNotice(context, Tr.of(context).onSetWriteError, isError: true);
              context.read<OcptOnSetTakesBloc>().add(
                const OcptOnSetTakesWriteErrorDismissedEvent(),
              );
            },
          ),
          BlocListener<OcptOnSetSoundOnlyBloc, OcptOnSetSoundOnlyState>(
            listenWhen: (previous, current) => !previous.hasWriteError && current.hasWriteError,
            listener: (context, state) {
              ocptShowNotice(context, Tr.of(context).onSetWriteError, isError: true);
              context.read<OcptOnSetSoundOnlyBloc>().add(
                const OcptOnSetSoundOnlyWriteErrorDismissedEvent(),
              );
            },
          ),
          BlocListener<OcptOnSetTagsBloc, OcptOnSetTagsState>(
            listenWhen: (previous, current) => !previous.hasWriteError && current.hasWriteError,
            listener: (context, state) {
              ocptShowNotice(context, Tr.of(context).onSetWriteError, isError: true);
              context.read<OcptOnSetTagsBloc>().add(const OcptOnSetTagsWriteErrorDismissedEvent());
            },
          ),
          BlocListener<OcptOnSetShotSheetBloc, OcptOnSetShotSheetState>(
            listenWhen: (previous, current) => !previous.hasWriteError && current.hasWriteError,
            listener: (context, state) {
              ocptShowNotice(context, Tr.of(context).onSetWriteError, isError: true);
              context.read<OcptOnSetShotSheetBloc>().add(
                const OcptOnSetShotSheetWriteErrorDismissedEvent(),
              );
            },
          ),
          BlocListener<OcptOnSetNewShotBloc, OcptOnSetNewShotState>(
            listenWhen: (previous, current) => !previous.hasWriteError && current.hasWriteError,
            listener: (context, state) {
              ocptShowNotice(context, Tr.of(context).onSetWriteError, isError: true);
              context.read<OcptOnSetNewShotBloc>().add(
                const OcptOnSetNewShotWriteErrorDismissedEvent(),
              );
            },
          ),
          BlocListener<OcptOnSetNotesBloc, OcptOnSetNotesState>(
            listenWhen: (previous, current) => !previous.hasWriteError && current.hasWriteError,
            listener: (context, state) {
              ocptShowNotice(context, Tr.of(context).onSetWriteError, isError: true);
              context.read<OcptOnSetNotesBloc>().add(
                const OcptOnSetNotesWriteErrorDismissedEvent(),
              );
            },
          ),
          BlocListener<OcptOnSetPhotosBloc, OcptOnSetPhotosState>(
            listenWhen: (previous, current) => !previous.hasWriteError && current.hasWriteError,
            listener: (context, state) {
              ocptShowNotice(context, Tr.of(context).onSetWriteError, isError: true);
              context.read<OcptOnSetPhotosBloc>().add(
                const OcptOnSetPhotosWriteErrorDismissedEvent(),
              );
            },
          ),
          BlocListener<OcptOnSetPhotosBloc, OcptOnSetPhotosState>(
            listenWhen: (previous, current) =>
                previous.rejection == OcptOnSetPhotoRejection.none &&
                current.rejection != OcptOnSetPhotoRejection.none,
            listener: (context, state) {
              final tr = Tr.of(context);
              ocptShowNotice(
                context,
                state.rejection == OcptOnSetPhotoRejection.pickFailed
                    ? tr.onSetPhotoPickFailed
                    : tr.onSetPhotoNotAPicture,
                isError: true,
              );
              context.read<OcptOnSetPhotosBloc>().add(
                const OcptOnSetPhotoRejectionDismissedEvent(),
              );
            },
          ),
          BlocListener<OcptOnSetMediaBloc, OcptOnSetMediaState>(
            listenWhen: (previous, current) => !previous.hasWriteError && current.hasWriteError,
            listener: (context, state) {
              ocptShowNotice(context, Tr.of(context).onSetWriteError, isError: true);
              context.read<OcptOnSetMediaBloc>().add(
                const OcptOnSetMediaWriteErrorDismissedEvent(),
              );
            },
          ),
          BlocListener<OcptOnSetCardsBloc, OcptOnSetCardsState>(
            listenWhen: (previous, current) => !previous.hasWriteError && current.hasWriteError,
            listener: (context, state) {
              ocptShowNotice(context, Tr.of(context).onSetWriteError, isError: true);
              context.read<OcptOnSetCardsBloc>().add(
                const OcptOnSetCardsWriteErrorDismissedEvent(),
              );
            },
          ),
        ],
        child: _OnSetShell(
          metrics:
              metrics ??
              ((isMobile ?? globalGetIt().get<PlatformManager>().isMobile)
                  ? OcptOnSetMetrics.touch
                  : OcptOnSetMetrics.pointer),
        ),
      ),
    ),
  );
}

/// The shell of [OcptOnSetMode], separated from it so [OcptOnSetMode] only wires the blocs up.
class _OnSetShell extends StatelessWidget {
  /// The control heights of the mode.
  final OcptOnSetMetrics metrics;

  /// Class constructor
  const _OnSetShell({required this.metrics});

  /// Build the shell as a [BlocBuilder] over the workspace shell.
  @override
  Widget build(BuildContext context) => BlocBuilder<OcptOnSetBloc, OcptOnSetState>(
    builder: (context, state) {
      if (state.isLoading) {
        return const Center(child: CircularProgressIndicator());
      }

      final tr = Tr.of(context);
      final day = state.selectedDay;
      final modeBloc = context.read<OcptOnSetBloc>();

      return OcptWorkspaceShell(
        title: state.title,
        isDirty: false,
        isReadOnly: state.isReadOnly,
        onBack: () => modeBloc.add(const OcptOnSetBackRequestedEvent()),
        modeLabel: tr.workspaceModeLabelOnSet,
        toolbarActions: [
          if (day != null)
            Tooltip(
              message: tr.onSetDayChipTooltip,
              child: TextButton.icon(
                onPressed: () =>
                    modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.day)),
                icon: const Icon(Icons.arrow_drop_down),
                iconAlignment: IconAlignment.end,
                label: Text(
                  tr.onSetDayChipLabel(
                    ocptScheduleDayTagLabel(tr, day.dayNumber),
                    ocptOnSetRoleChipLabel(tr, state.role),
                  ),
                ),
              ),
            ),
        ],
        centre: OcptOnSetView(metrics: metrics),
        statusBar: OcptOnSetStatusBarView(state: state),
      );
    },
  );
}
