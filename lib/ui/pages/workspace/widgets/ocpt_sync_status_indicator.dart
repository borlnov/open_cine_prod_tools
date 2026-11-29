// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_global_manager/act_global_manager.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_specific_colors.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_parked_changeset_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_route.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The workspace status bar's sync indicator, straight from the mock-up: the one on-screen entry
/// point into a project's own sync session.
///
/// Renders nothing at all while [OcptSyncManager.syncStatus] is null — no session is running,
/// either because the project isn't paired or because the workspace hasn't started one yet — the
/// mock-up's own "absent" case for an unpaired project: the primary sharing entry stays the Home
/// card's own menu (a later wiring commit), never this indicator.
///
/// Seeds its very first frame from [OcptSyncManager.syncStatus] (the getter) and then listens to
/// [OcptSyncManager.syncStatusChanges], **not** the running session's own status stream: a
/// project's session starts only *after* the workspace has already built this indicator, so a
/// per-session stream would be null at build time and this badge would never learn the session
/// arrived. [OcptSyncManager.syncStatusChanges] is the one stream that outlives every session — it
/// carries the status when a session starts and a null when it stops — so the badge appears the
/// moment syncing begins and hides again when it ends. [StreamBuilder]'s own `initialData` (the
/// seed) covers the other order, a session already running by the time this is built.
///
/// A tap opens a small panel naming the current state — the offline count or the relay's own error
/// message, whichever applies — with four actions: `Synchroniser maintenant`
/// ([OcptSyncManager.syncNow]); `Afficher le QR d'invitation` / `Ré-appairer…`, which both simply
/// open the Partager screen ([OcptRoute.sharing]) already showing the invite QR and the way to
/// replace a pairing; and `Changer de relais…`, which opens the repointing screen
/// ([OcptRoute.repointing]) to move the project's ongoing sync onto a different relay. Under a
/// read-only preview (`isReadOnly`) all four are withheld — a null callback, never merely a
/// disabled one, exactly as every other affordance that writes does.
class OcptSyncStatusIndicator extends StatelessWidget {
  /// The sync manager handed in by the caller, or null to use the registered one.
  final OcptSyncManager? _syncManager;

  /// The router manager handed in by the caller, or null to use the registered one.
  final OcptRouterManager? _routerManager;

  /// Whether the caller forces the read-only state, or null to read it from the current project.
  final bool? _isReadOnly;

  /// Get [_syncManager], or the one `globalGetIt()` holds when there is an app-wide manager
  /// environment that actually registered one, or null otherwise.
  ///
  /// Null is not an edge case this indicator merely tolerates: it is exactly the "no session
  /// running" case [OcptSyncManager.syncStatus] itself would report for an unpaired project, so a
  /// mode's own widget test — most of which build a bare mode page with no reason to ever register
  /// a sync manager of their own, this feature being no part of what they test — renders the very
  /// same "nothing to show" this indicator already gives an unpaired project, rather than crashing
  /// on a `globalGetIt()` lookup nobody asked it to satisfy.
  OcptSyncManager? get _sync {
    final override = _syncManager;
    if (override != null) {
      return override;
    }
    if (AbsGlobalManager.instance == null) {
      return null;
    }

    final managers = globalGetIt();
    return managers.isRegistered<OcptSyncManager>() ? managers.get<OcptSyncManager>() : null;
  }

  /// Get the router manager: [_routerManager], or the one `globalGetIt()` holds.
  OcptRouterManager get _router => _routerManager ?? globalGetIt().get<OcptRouterManager>();

  /// Get [_isReadOnly], or [OcptProjectsManager.currentProject]'s own `isReadOnly` when an app-wide
  /// manager environment registered one, or false otherwise — see [_sync]'s own doc comment for
  /// why a missing registration reads as the harmless case rather than a crash.
  bool get _readOnly {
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

  /// Class constructor
  ///
  /// [_syncManager] and [_routerManager] are the injectable seams over `globalGetIt()` a widget
  /// test hands in instead. [_isReadOnly] defaults to reading
  /// [OcptProjectsManager.currentProject]'s own `isReadOnly` through `globalGetIt()`, so a test can
  /// simply pass the boolean it wants rather than fake the whole projects manager for it.
  const OcptSyncStatusIndicator({
    super.key,
    this._syncManager,
    this._routerManager,
    this._isReadOnly,
  });

  /// Build the sync status indicator as a [StreamBuilder].
  @override
  Widget build(BuildContext context) {
    final manager = _sync;
    if (manager == null) {
      return const SizedBox.shrink();
    }

    return StreamBuilder<OcptSyncStatus?>(
      initialData: manager.syncStatus,
      stream: manager.syncStatusChanges,
      builder: (context, snapshot) {
        final status = snapshot.data;
        if (status == null) {
          return const SizedBox.shrink();
        }

        final isReadOnly = _readOnly;

        return OcptConflictsBuilder(
          builder: (context, conflicts) => Padding(
            padding: const EdgeInsets.only(left: 8),
            child: _OcptSyncStatusBadge(
              status: status,
              openConflictCount: conflicts.openCount,
              onConflictsRequested: () =>
                  ocptAddConflictsEvent(context, const OcptConflictsTabRequestedEvent()),
              onSyncNowRequested: isReadOnly ? null : () => unawaited(manager.syncNow()),
              onSharingRequested: isReadOnly
                  ? null
                  : () => unawaited(_router.push(OcptRoute.sharing)),
              onSwitchRelayRequested: isReadOnly
                  ? null
                  : () => unawaited(_router.push(OcptRoute.repointing)),
            ),
          ),
        );
      },
    );
  }
}

/// The compact badge shown in the status bar: [_labelFor]'s text, tinted by [_colorFor], with a
/// small spinner in place of the leading dot while [OcptSyncStatusSyncing]. Opens
/// [_OcptSyncStatusPanel] on tap, over the exact `MenuAnchor`/`builder` idiom
/// `OcptLocationSheetHeader`'s own colour bar already uses for a popover triggered by a badge.
class _OcptSyncStatusBadge extends StatelessWidget {
  /// The status this badge (and the panel it opens) renders.
  final OcptSyncStatus status;

  /// How many conflicts wait for a decision, counted beside the status and in the panel.
  final int openConflictCount;

  /// Called when the panel's `Voir` action asks for the conflicts tab.
  final VoidCallback onConflictsRequested;

  /// Called when the panel's `Synchroniser maintenant` action is chosen, or null while the badge
  /// must withhold it (a read-only preview).
  final VoidCallback? onSyncNowRequested;

  /// Called when either of the panel's `Afficher le QR d'invitation` / `Ré-appairer…` actions is
  /// chosen, or null while the badge must withhold them (a read-only preview).
  final VoidCallback? onSharingRequested;

  /// Called when the panel's `Changer de relais…` action is chosen, or null while the badge must
  /// withhold it (a read-only preview).
  final VoidCallback? onSwitchRelayRequested;

  /// Class constructor
  const _OcptSyncStatusBadge({
    required this.status,
    required this.openConflictCount,
    required this.onConflictsRequested,
    required this.onSyncNowRequested,
    required this.onSharingRequested,
    required this.onSwitchRelayRequested,
  });

  /// Build the sync status badge as a [MenuAnchor].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final color = _colorFor(context, status);

    return MenuAnchor(
      menuChildren: [
        _OcptSyncStatusPanel(
          status: status,
          openConflictCount: openConflictCount,
          onConflictsRequested: onConflictsRequested,
          onSyncNowRequested: onSyncNowRequested,
          onSharingRequested: onSharingRequested,
          onSwitchRelayRequested: onSwitchRelayRequested,
        ),
      ],
      builder: (context, controller, child) => InkWell(
        mouseCursor: ocpt_theme.ocptClickableCursor,
        borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusLarge),
        onTap: () => controller.isOpen ? controller.close() : controller.open(),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: ocpt_theme.ocptSelectedStateAlpha),
            borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusLarge),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _OcptSyncStatusGlyph(status: status, color: color),
              const SizedBox(width: 4),
              Text(
                _labelFor(tr, status),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (openConflictCount > 0) ...[
                const SizedBox(width: 6),
                Text(
                  tr.conflictsSyncBadge(openConflictCount),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: ocptWarningColor(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The badge's leading glyph: a small spinner while [OcptSyncStatusSyncing], a static dot
/// otherwise — the mock-up's own "small spinner" for the one state actually in flight.
class _OcptSyncStatusGlyph extends StatelessWidget {
  /// The status deciding whether this glyph spins.
  final OcptSyncStatus status;

  /// The colour tinting the glyph, matching the badge's own text.
  final Color color;

  /// Class constructor
  const _OcptSyncStatusGlyph({required this.status, required this.color});

  /// Build the sync status glyph as a [Container].
  @override
  Widget build(BuildContext context) {
    if (status is OcptSyncStatusSyncing) {
      return SizedBox.square(
        dimension: 10,
        child: CircularProgressIndicator(strokeWidth: 1.5, color: color),
      );
    }

    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

/// The panel [_OcptSyncStatusBadge] opens on tap: the current state (plus the relay's own error
/// message, when there is one) and the three actions the mock-up gives the indicator.
class _OcptSyncStatusPanel extends StatelessWidget {
  /// The status this panel describes.
  final OcptSyncStatus status;

  /// How many conflicts wait for a decision.
  final int openConflictCount;

  /// Called when `Voir` asks for the conflicts tab.
  final VoidCallback onConflictsRequested;

  /// Forwarded from [_OcptSyncStatusBadge], see its own doc comment.
  final VoidCallback? onSyncNowRequested;

  /// Forwarded from [_OcptSyncStatusBadge], see its own doc comment.
  final VoidCallback? onSharingRequested;

  /// Forwarded from [_OcptSyncStatusBadge], see its own doc comment.
  final VoidCallback? onSwitchRelayRequested;

  /// Class constructor
  const _OcptSyncStatusPanel({
    required this.status,
    required this.openConflictCount,
    required this.onConflictsRequested,
    required this.onSyncNowRequested,
    required this.onSharingRequested,
    required this.onSwitchRelayRequested,
  });

  /// Build the sync status panel as a [SizedBox].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final status = this.status;

    return SizedBox(
      width: 260,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_labelFor(tr, status, namesParked: false), style: theme.textTheme.titleSmall),
                if (status is OcptSyncStatusError) ...[
                  const SizedBox(height: 4),
                  Text(
                    tr.workspaceSyncPanelErrorDetail(status.message),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (status.parked.isWaiting) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr.workspaceSyncParkedTitle(status.parked.count),
                    style: theme.textTheme.titleSmall?.copyWith(color: ocptWarningColor(context)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _parkedDetailFor(tr, status.parked.dominantReason),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (openConflictCount > 0) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      tr.conflictsSyncPanelLine(openConflictCount),
                      style: theme.textTheme.titleSmall?.copyWith(color: ocptWarningColor(context)),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      MenuController.maybeOf(context)?.close();
                      onConflictsRequested();
                    },
                    child: Text(tr.conflictsSyncPanelView),
                  ),
                ],
              ),
            ),
          ],
          const Divider(height: 1),
          MenuItemButton(onPressed: onSyncNowRequested, child: Text(tr.workspaceSyncActionSyncNow)),
          MenuItemButton(onPressed: onSharingRequested, child: Text(tr.workspaceSyncActionShowQr)),
          MenuItemButton(onPressed: onSharingRequested, child: Text(tr.workspaceSyncActionRepair)),
          MenuItemButton(
            onPressed: onSwitchRelayRequested,
            child: Text(tr.workspaceSyncActionSwitchRelay),
          ),
        ],
      ),
    );
  }
}

/// Get the sentence telling why [reason], the one most of the waiting changes are parked for,
/// keeps them from applying.
String _parkedDetailFor(Tr tr, OcptParkedChangesetReason? reason) => switch (reason) {
  OcptParkedChangesetReason.newerPeer => tr.workspaceSyncParkedNewerPeer,
  OcptParkedChangesetReason.olderPeer => tr.workspaceSyncParkedOlderPeer,
  OcptParkedChangesetReason.unreadable => tr.workspaceSyncParkedUnreadable,
  OcptParkedChangesetReason.missingDependency || null => tr.workspaceSyncParkedMissingDependency,
};

/// Get [status]'s own label, shared by the badge and the panel's header so the two never say
/// something different about the very same status.
///
/// An in-sync status with changes waiting is labelled by their count, unless [namesParked] is
/// false: the panel says it in a block of its own, below its header.
String _labelFor(Tr tr, OcptSyncStatus status, {bool namesParked = true}) => switch (status) {
  OcptSyncStatusInSync(parked: final parked) when namesParked && parked.isWaiting =>
    tr.workspaceSyncParkedTitle(parked.count),
  OcptSyncStatusInSync() => tr.workspaceSyncStatusInSync,
  OcptSyncStatusSyncing() => tr.workspaceSyncStatusSyncing,
  OcptSyncStatusOffline(pendingEditCount: final count) =>
    count == null
        ? tr.workspaceSyncStatusOfflineUnknown
        : tr.workspaceSyncStatusOfflinePending(count),
  OcptSyncStatusError() => tr.workspaceSyncStatusError,
};

/// Get [status]'s own colour: the calm green of a shot already accepted for
/// [OcptSyncStatusInSync] (reused generically here, exactly as the breakdown/schedule/resources
/// labels already do), the app's one violet accent while [OcptSyncStatusSyncing], the app's amber
/// "needs attention" colour for [OcptSyncStatusOffline], and `error` for [OcptSyncStatusError].
Color _colorFor(BuildContext context, OcptSyncStatus status) {
  final theme = Theme.of(context);

  return switch (status) {
    OcptSyncStatusInSync(parked: final parked) when parked.isWaiting => ocptWarningColor(context),
    OcptSyncStatusInSync() =>
      theme.extension<OcptSpecificColors>()?.shotStatusShot ?? theme.colorScheme.primary,
    OcptSyncStatusSyncing() => theme.colorScheme.primary,
    OcptSyncStatusOffline() => ocptWarningColor(context),
    OcptSyncStatusError() => theme.colorScheme.error,
  };
}
