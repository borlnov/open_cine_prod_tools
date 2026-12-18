// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/ui/pages/sharing/hosting_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/sharing/hosting_event.dart';
import 'package:open_cine_prod_tools/ui/pages/sharing/hosting_state.dart';
import 'package:open_cine_prod_tools/ui/pages/sharing/sharing_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/sharing/sharing_event.dart';
import 'package:open_cine_prod_tools/ui/pages/sharing/sharing_state.dart';
import 'package:open_cine_prod_tools/ui/pages/sharing/widgets/ocpt_hosting_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/sharing/widgets/ocpt_sharing_configure_view.dart';
import 'package:open_cine_prod_tools/ui/pages/sharing/widgets/ocpt_sharing_invite_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_name_prompt_dialog.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_show_notice.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_readout_chip.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_secure_storage_unavailable_card.dart';

/// The Partager screen's own segments — the [SegmentedButton] at the top of its body.
enum _OcptSharingSegment {
  /// The existing pair→invite flow against a remote relay — the screen's own historical, and only,
  /// content before this segment existed.
  remote,

  /// The "Héberger sur ce poste" panel, desktop only.
  host,
}

/// The content of `OcptSharingPage`, separated from it so `OcptSharingPage` only wires the
/// [OcptSharingBloc] up.
///
/// Public, like `OcptProjectSettingsView`, for the same reason: a widget test pumps it directly
/// with a `BlocProvider.value` wrapping an [OcptSharingBloc] built over injected managers.
class OcptSharingView extends StatelessWidget {
  /// The platform manager handed in by the caller, or null to use the registered one.
  final PlatformManager? _platformManager;

  /// Whether the caller forces the read-only state, or null to read it from the current project.
  final bool? _isReadOnly;

  /// Class constructor
  ///
  /// [_platformManager] and [_isReadOnly] are the injectable seams over `globalGetIt()` a widget
  /// test hands in instead — see [_isDesktop]/[_readOnly]'s own doc comments, exactly
  /// `OcptSyncStatusIndicator`'s own `syncManager`/`isReadOnly` reasoning.
  const OcptSharingView({super.key, this._platformManager, this._isReadOnly});

  /// Build the sharing view as a [BlocConsumer].
  @override
  Widget build(BuildContext context) => BlocConsumer<OcptSharingBloc, OcptSharingState>(
    listenWhen: (previous, current) => current.pairingFailed && !previous.pairingFailed,
    listener: _onPairingFailed,
    builder: (context, state) {
      if (state.isLoading) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }

      final tr = Tr.of(context);
      final theme = Theme.of(context);
      final isPaired = state.invite != null;
      final showHosting = _isDesktop(context) && !_readOnly(context);

      return Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: () => globalGetIt().get<OcptRouterManager>().pop()),
          title: Text(tr.sharingPageTitle(state.projectName)),
          actions: [
            OcptReadoutChip(
              label: isPaired ? tr.sharingStepInviteChip : tr.sharingStepConfigureChip,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 8),
            OcptReadoutChip(
              label: isPaired ? tr.sharingStatusSyncedChip : tr.sharingStatusUnpairedChip,
              color: isPaired ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 16),
          ],
        ),
        body: !state.isSecureStorageAvailable
            ? const _OcptSharingSecureStorageBody()
            : showHosting
            ? _OcptSharingSegmentedBody(
                isDeviceNameMissing: state.isDeviceNameMissing,
                isHostedHere: state.invite?.pointsAtThisMachine ?? false,
                remoteBody: _OcptSharingRemoteBody(view: this, state: state),
              )
            : _OcptSharingRemoteBody(view: this, state: state),
      );
    },
  );

  /// Get [_platformManager]'s own `isDesktop`, or the one `globalGetIt()` holds when there is an
  /// app-wide manager environment that actually registered one, or false otherwise — the segmented
  /// button (and the whole "Héberger sur ce poste" segment) never renders without a real desktop
  /// platform underneath it, whether that is because a mode's own widget test never registered one
  /// (harmless: nothing here tests hosting) or because the running build genuinely is mobile.
  bool _isDesktop(BuildContext context) {
    final override = _platformManager;
    if (override != null) {
      return override.isDesktop;
    }
    if (AbsGlobalManager.instance == null) {
      return false;
    }

    final managers = globalGetIt();
    return managers.isRegistered<PlatformManager>() && managers.get<PlatformManager>().isDesktop;
  }

  /// Get [_isReadOnly], or [OcptProjectsManager.currentProject]'s own `isReadOnly` when an app-wide
  /// manager environment registered one, or false otherwise — see [_isDesktop]'s own doc comment
  /// for why a missing registration reads as the harmless case rather than a crash.
  bool _readOnly(BuildContext context) {
    final override = _isReadOnly;
    if (override != null) {
      return override;
    }
    if (AbsGlobalManager.instance == null) {
      return false;
    }

    final managers = globalGetIt();
    if (!managers.isRegistered<OcptProjectsManager>()) {
      return false;
    }

    return managers.get<OcptProjectsManager>().currentProject?.isReadOnly ?? false;
  }

  /// Show [OcptSharingState.pairingFailed]'s own snack bar, then dispatch the event that clears
  /// it, so a later rebuild doesn't show it again — `OcptEditorPage`'s own `hasSaveError` handling.
  void _onPairingFailed(BuildContext context, OcptSharingState state) {
    ocptShowNotice(context, Tr.of(context).sharingPairingErrorMessage, isError: true);
    context.read<OcptSharingBloc>().add(const OcptSharingPairingErrorDismissedEvent());
  }

  /// Ask `OcptConfirmDialog` whether sharing really is to stop, then dispatch the confirmed
  /// event if the user agreed.
  Future<void> _onUnshareRequested(BuildContext context) async {
    final bloc = context.read<OcptSharingBloc>();
    final tr = Tr.of(context);

    final confirmed = await OcptConfirmDialog.show(
      context,
      title: tr.sharingUnshareConfirmTitle,
      message: tr.sharingUnshareConfirmMessage,
      cancelLabel: tr.sharingUnshareConfirmCancelAction,
      confirmLabel: tr.sharingUnshareConfirmConfirmAction,
    );
    if (confirmed != true) {
      return;
    }

    bloc.add(const OcptSharingUnpairConfirmedEvent());
  }
}

/// The body shown instead of the sharing forms when the system's secure storage is unavailable.
class _OcptSharingSecureStorageBody extends StatelessWidget {
  /// Class constructor
  const _OcptSharingSecureStorageBody();

  /// Build the sharing secure storage body as a centered [OcptSecureStorageUnavailableCard].
  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(padding: EdgeInsets.all(24), child: OcptSecureStorageUnavailableCard()),
  );
}

/// The remote-relay segment's own content: the ① Configure / ② Invite switch.
class _OcptSharingRemoteBody extends StatelessWidget {
  /// The sharing view whose unshare confirmation the body asks.
  final OcptSharingView view;

  /// The state the body is drawn from.
  final OcptSharingState state;

  /// Class constructor
  const _OcptSharingRemoteBody({required this.view, required this.state});

  /// Build the sharing remote body as the configure or invite view the state calls for.
  @override
  Widget build(BuildContext context) {
    final state = this.state;

    return switch (state.invite) {
      null => OcptSharingConfigureView(
        isPairing: state.isPairing,
        onPairRequested: (relayBaseUri, enrolmentSecret) => unawaited(
          _requestPairing(context, relayBaseUri: relayBaseUri, enrolmentSecret: enrolmentSecret),
        ),
      ),
      final invite => OcptSharingInviteView(
        projectName: state.projectName,
        invite: invite,
        onUnshareRequested: () => unawaited(view._onUnshareRequested(context)),
      ),
    };
  }

  /// Ask for the name of this device when none is stored (`Later` leaves it for the next time),
  /// then ask the bloc to pair the project.
  Future<void> _requestPairing(
    BuildContext context, {
    required Uri relayBaseUri,
    required String enrolmentSecret,
  }) async {
    final bloc = context.read<OcptSharingBloc>();
    final deviceName = state.isDeviceNameMissing ? await OcptNamePromptDialog.show(context) : null;
    if (!context.mounted || bloc.isClosed) {
      return;
    }

    bloc.add(
      OcptSharingPairRequestedEvent(
        relayBaseUri: relayBaseUri,
        enrolmentSecret: enrolmentSecret,
        deviceName: deviceName,
      ),
    );
  }
}

/// The Partager screen's own [SegmentedButton] and the segment-specific body it selects between —
/// [_OcptSharingSegment.remote] (unchanged) and [_OcptSharingSegment.host] (the "Héberger sur ce
/// account" panel, driven by the very same [OcptHostingBloc] `OcptSharingPage` already provides).
///
/// A `StatefulWidget` for the one piece of state that belongs to this screen alone: which segment
/// is selected — defaulting to [_OcptSharingSegment.remote], per the approved layout, unless the
/// project is paired with the relay this machine hosts, whose invites are on the other segment.
class _OcptSharingSegmentedBody extends StatefulWidget {
  /// The remote-relay segment's own content, built once by [OcptSharingView] so it isn't rebuilt
  /// every time the segment selection itself changes.
  final Widget remoteBody;

  /// Whether no name is stored for this device yet, which starting to host asks for.
  final bool isDeviceNameMissing;

  /// Whether the project is paired with the relay this machine hosts, which opens the screen on
  /// [_OcptSharingSegment.host].
  final bool isHostedHere;

  /// Class constructor
  const _OcptSharingSegmentedBody({
    required this.remoteBody,
    required this.isDeviceNameMissing,
    required this.isHostedHere,
  });

  /// Create the [_OcptSharingSegmentedBodyState] holding the state of the sharing segmented body.
  @override
  State<_OcptSharingSegmentedBody> createState() => _OcptSharingSegmentedBodyState();
}

/// The state of [_OcptSharingSegmentedBody].
class _OcptSharingSegmentedBodyState extends State<_OcptSharingSegmentedBody> {
  /// The segment of the page showing, remote by default.
  late _OcptSharingSegment _segment;

  /// Open on the hosting segment when the project is hosted here, on the remote one otherwise.
  @override
  void initState() {
    super.initState();
    _segment = widget.isHostedHere ? _OcptSharingSegment.host : _OcptSharingSegment.remote;
  }

  /// Build the sharing segmented body as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: SegmentedButton<_OcptSharingSegment>(
            segments: [
              ButtonSegment(
                value: _OcptSharingSegment.remote,
                label: Text(tr.sharingSegmentRemote),
              ),
              ButtonSegment(value: _OcptSharingSegment.host, label: Text(tr.sharingSegmentHost)),
            ],
            selected: {_segment},
            onSelectionChanged: (selection) => setState(() => _segment = selection.first),
          ),
        ),
        Expanded(
          child: switch (_segment) {
            _OcptSharingSegment.remote => widget.remoteBody,
            _OcptSharingSegment.host => BlocBuilder<OcptHostingBloc, OcptHostingState>(
              builder: (context, state) => state.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : OcptHostingPanel(
                      state: state,
                      onStartStopRequested: (start) => unawaited(_requestStartStop(context, start)),
                      onAutoRestartChanged: (value) => context.read<OcptHostingBloc>().add(
                        OcptHostingAutoRestartChangedEvent(value: value),
                      ),
                      onReconcileRequested: (inviteText) => context.read<OcptHostingBloc>().add(
                        OcptHostingReconcileRequestedEvent(inviteText),
                      ),
                      onReconcileDismissed: () => context.read<OcptHostingBloc>().add(
                        const OcptHostingReconcileDismissedEvent(),
                      ),
                      onAdvertisedAddressChanged: (address) => context.read<OcptHostingBloc>().add(
                        OcptHostingAdvertisedAddressChangedEvent(address),
                      ),
                      onPortChangeRequested: (port) => context.read<OcptHostingBloc>().add(
                        OcptHostingPortChangeRequestedEvent(port),
                      ),
                      onQrKindChanged: (kind) =>
                          context.read<OcptHostingBloc>().add(OcptHostingQrKindChangedEvent(kind)),
                    ),
            ),
          },
        ),
      ],
    );
  }

  /// Ask for the name of this device when hosting is to start and none is stored (`Later` leaves
  /// it for the next time), then ask the hosting bloc to start or stop hosting.
  Future<void> _requestStartStop(BuildContext context, bool start) async {
    final hostingBloc = context.read<OcptHostingBloc>();
    final sharingBloc = context.read<OcptSharingBloc>();
    final deviceName = start && widget.isDeviceNameMissing
        ? await OcptNamePromptDialog.show(context)
        : null;
    if (!context.mounted || hostingBloc.isClosed) {
      return;
    }

    if (deviceName != null && !sharingBloc.isClosed) {
      sharingBloc.add(const OcptSharingDeviceNameStoredEvent());
    }
    hostingBloc.add(OcptHostingStartStopRequestedEvent(start: start, deviceName: deviceName));
  }
}
