// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_specific_colors.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/join_failure.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/join_step.dart';

/// The Rejoindre screen's own blocking modal, covering the whole page for as long as a join is in
/// flight and for the success state that follows it.
///
/// A full-bleed layer over the rest of the page — meant to sit as the last child of a `Stack`, see
/// `OcptJoiningView` — rather than a `showDialog` route: it is driven entirely by
/// `OcptJoiningBloc`'s own state (appearing and disappearing as `isJoining`/`joinSucceeded`
/// change), and painting it as an ordinary widget layer keeps that one state stream the only thing
/// that decides whether it's on screen, with no separate open/close call to keep in sync with it.
/// It paints over the scanner and the manual form so neither can be triggered again while a join
/// is in flight or its result is waiting to be opened — Benoit's own mobile testing found both the
/// scanner staying live and a successful join dropping straight into the project with no
/// confirmation.
///
/// Three states, the failure one winning over the others when [failure] is set:
/// - busy: a spinner, [step]'s own label, and an "Annuler" button — best-effort only, see
///   `OcptJoiningCancelledEvent`'s own doc comment for what it cannot stop.
/// - success: a check mark, "Projet récupéré", and an "Ouvrir" button. The page never navigates to
///   the workspace on its own once a join succeeds — only pressing this button does, through
///   `OcptJoiningOpenRequestedEvent`.
/// - failure: an icon, the cause in plain words, what to do about it, and "Fermer" / "Réessayer".
///   It stays on screen until one of the two is pressed, unlike the short notice a failure used to
///   leave behind.
class OcptJoiningStatusOverlay extends StatelessWidget {
  /// The join's current phase, shown while busy. Null only for a frame that cannot actually occur
  /// in practice — `OcptJoiningBloc._join` always sets a step in the very same emit that raises
  /// `isJoining` — but is handled defensively rather than assumed away.
  final OcptJoinStep? step;

  /// Why the join failed, or null when it did not: switches the overlay to the failure state.
  final OcptJoinFailure? failure;

  /// Whether the download is being tried again after a network failure, which the busy state says
  /// under [step]'s label.
  final bool isRetrying;

  /// Whether the join succeeded: switches the overlay from the busy state to the success one.
  final bool succeeded;

  /// Called when "Annuler" is pressed, busy state only.
  final VoidCallback onCancelRequested;

  /// Called when "Ouvrir" is pressed, success state only.
  final VoidCallback onOpenRequested;

  /// Called when "Fermer" is pressed, failure state only.
  final VoidCallback? onCloseRequested;

  /// Called when "Réessayer" is pressed, failure state only.
  final VoidCallback? onRetryRequested;

  /// Class constructor
  const OcptJoiningStatusOverlay({
    required this.step,
    required this.succeeded,
    this.isRetrying = false,
    this.failure,
    required this.onCancelRequested,
    required this.onOpenRequested,
    this.onCloseRequested,
    this.onRetryRequested,
    super.key,
  });

  /// Build the joining status overlay as a [Positioned].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);

    return Positioned.fill(
      child: ColoredBox(
        color: theme.colorScheme.scrim.withValues(alpha: 0.45),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: failure != null
                    ? _OcptJoiningFailureContent(
                        failure: failure!,
                        onCloseRequested: onCloseRequested,
                        onRetryRequested: onRetryRequested,
                      )
                    : succeeded
                    ? _OcptJoiningSuccessContent(onOpenRequested: onOpenRequested)
                    : _OcptJoiningBusyContent(
                        stepLabel: _stepLabel(tr),
                        retryingLabel: isRetrying ? tr.joiningRetrying : null,
                        onCancelRequested: onCancelRequested,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Get [step]'s own label, falling back to the generic "Retrieving the project…" wording for the
  /// null case this class's own doc comment explains cannot actually occur.
  String _stepLabel(Tr tr) => switch (step) {
    OcptJoinStep.connecting => tr.joiningStepConnecting,
    OcptJoinStep.downloading => tr.joiningStepDownloading,
    OcptJoinStep.opening => tr.joiningStepOpening,
    null => tr.joiningProgressTitle,
  };
}

/// The busy state: spinner, current step label, "Annuler".
class _OcptJoiningBusyContent extends StatelessWidget {
  /// The current step's label.
  final String stepLabel;

  /// The "Trying again…" subtitle, or null when the step is on its first attempt.
  final String? retryingLabel;

  /// Called when "Annuler" is pressed.
  final VoidCallback onCancelRequested;

  /// Class constructor
  const _OcptJoiningBusyContent({
    required this.stepLabel,
    required this.retryingLabel,
    required this.onCancelRequested,
  });

  /// Build the joining busy content as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(width: 32, height: 32, child: CircularProgressIndicator(strokeWidth: 3)),
        const SizedBox(height: 16),
        Text(stepLabel, style: theme.textTheme.titleSmall, textAlign: TextAlign.center),
        if (retryingLabel != null) ...[
          const SizedBox(height: 6),
          Text(
            retryingLabel!,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: 20),
        OutlinedButton(onPressed: onCancelRequested, child: Text(tr.joiningCancelAction)),
      ],
    );
  }
}

/// The success state: check mark, "Projet récupéré", "Ouvrir".
class _OcptJoiningSuccessContent extends StatelessWidget {
  /// Called when "Ouvrir" is pressed.
  final VoidCallback onOpenRequested;

  /// Class constructor
  const _OcptJoiningSuccessContent({required this.onOpenRequested});

  /// Build the joining success content as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final successColor =
        theme.extension<OcptSpecificColors>()?.shotStatusShot ?? theme.colorScheme.primary;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.check_circle, size: 40, color: successColor),
        const SizedBox(height: 16),
        Text(
          tr.joiningSuccessTitle,
          style: theme.textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        FilledButton(onPressed: onOpenRequested, child: Text(tr.joiningOpenAction)),
      ],
    );
  }
}

/// The failure state: icon, title, cause and advice, "Fermer" and "Réessayer".
class _OcptJoiningFailureContent extends StatelessWidget {
  /// Why the join failed.
  final OcptJoinFailure failure;

  /// Called when "Fermer" is pressed.
  final VoidCallback? onCloseRequested;

  /// Called when "Réessayer" is pressed.
  final VoidCallback? onRetryRequested;

  /// Class constructor
  const _OcptJoiningFailureContent({
    required this.failure,
    required this.onCloseRequested,
    required this.onRetryRequested,
  });

  /// Build the joining failure content as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final (title, message) = switch (failure) {
      OcptJoinFailure.unreachable => (
        tr.joiningFailureUnreachableTitle,
        tr.joiningFailureUnreachableMessage,
      ),
      OcptJoinFailure.rejected => (
        tr.joiningFailureRejectedTitle,
        tr.joiningFailureRejectedMessage,
      ),
      OcptJoinFailure.emptyRelay => (
        tr.joiningFailureEmptyRelayTitle,
        tr.joiningFailureEmptyRelayMessage,
      ),
      OcptJoinFailure.snapshotUnreadable => (
        tr.joiningFailureSnapshotTitle,
        tr.joiningFailureSnapshotMessage,
      ),
      OcptJoinFailure.openFailed => (tr.joiningFailureOpenTitle, tr.joiningFailureOpenMessage),
      OcptJoinFailure.secureStorageUnavailable => (
        tr.joiningFailureSecureStorageTitle,
        tr.joiningFailureSecureStorageMessage,
      ),
      OcptJoinFailure.unexpected => (
        tr.joiningFailureUnexpectedTitle,
        tr.joiningFailureUnexpectedMessage,
      ),
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.error_outline, size: 40, color: theme.colorScheme.error),
        const SizedBox(height: 16),
        Text(title, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(
          message,
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            OutlinedButton(onPressed: onCloseRequested, child: Text(tr.joiningFailureCloseAction)),
            FilledButton(onPressed: onRetryRequested, child: Text(tr.joiningFailureRetryAction)),
          ],
        ),
      ],
    );
  }
}
