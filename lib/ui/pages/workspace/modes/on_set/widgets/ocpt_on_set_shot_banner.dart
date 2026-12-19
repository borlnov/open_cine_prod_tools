// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_surfaces.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_control.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// One decision the status pill of the banner offers when it is tapped.
typedef OcptOnSetStatusChoice = ({String label, VoidCallback onPressed});

/// The banner of the on-set mode: the shot the mode is about — its code, what kind of shot it is
/// and where it stands.
///
/// It is a band tinted with the accent and closed by an accent hairline; a shot that is only viewed
/// is drawn with no fill and two hairlines instead. The code is large, the words `No sound` and
/// `Viewed` are small bordered tags beside it, and the size and the description sit under it,
/// ellipsised, ending in a discreet chevron that says the banner opens the sheet of the shot. At
/// the right, the status is a bordered, coloured pill, which is a button only when [statusChoices]
/// has something to offer, then the magnifier in a bordered square opens the list of all the shots.
///
/// It is at least [OcptOnSetMetrics.large] high, and taller only when its two lines of text need
/// it (the pointer metrics, a larger text size): its height depends on the text, never on the
/// shot's status, so the body under it does not move when the shot is validated.
class OcptOnSetShotBanner extends StatelessWidget {
  /// The shot the banner is about.
  final OcptShot shot;

  /// Whether the shot is viewed rather than the one being shot.
  final bool isConsulted;

  /// Called to open the sheet of the shot, or null when there is none to open.
  final VoidCallback? onTap;

  /// Called to open the list of all the shots, or null to withhold the magnifier.
  final VoidCallback? onAllShotsRequested;

  /// The decisions the status pill offers when tapped; the pill is a plain one when empty.
  final List<OcptOnSetStatusChoice> statusChoices;

  /// Whether the banner draws its own strip (the fill and the hairlines), which a head holding a
  /// gesture beside it draws once across both instead.
  final bool hasOwnStrip;

  /// Class constructor
  const OcptOnSetShotBanner({
    super.key,
    required this.shot,
    required this.isConsulted,
    this.hasOwnStrip = true,
    this.onTap,
    this.onAllShotsRequested,
    this.statusChoices = const [],
  });

  /// Build the banner as a [DecoratedBox] holding a [Row].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final metrics = OcptOnSetMetrics.of(context);
    final description = [
      if (shot.isSoundOnly) tr.shotListSoundOnlyCodeWord else shot.shotSize,
      if (!shot.isSoundOnly) shot.framing,
    ].where((part) => part.isNotEmpty).join(" · ");

    return DecoratedBox(
      decoration: hasOwnStrip ? stripOf(scheme, isConsulted: isConsulted) : const BoxDecoration(),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: metrics.large),
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                  child: Row(
                    spacing: 8,
                    children: [
                      if (shot.isSoundOnly) const Icon(Icons.mic_none, size: 28),
                      Expanded(
                        child: _OcptOnSetBannerTexts(
                          shot: shot,
                          isConsulted: isConsulted,
                          description: description,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: _OcptOnSetStatusPill(
                text: _statusText(tr),
                status: _statusKind(),
                choices: statusChoices,
              ),
            ),
            if (onAllShotsRequested != null)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: OcptOnSetControl(
                  width: metrics.small,
                  height: metrics.small,
                  tooltip: tr.onSetAllShotsTitle,
                  onPressed: onAllShotsRequested,
                  child: const Icon(Icons.search, size: 22),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Get the word of the status pill.
  String _statusText(Tr tr) => switch (shot.status) {
    OcptShotStatus.shot => tr.onSetStatusValidated,
    OcptShotStatus.retake => tr.onSetRedoShot,
    OcptShotStatus.toShoot => isConsulted ? tr.onSetStatusToShoot : tr.onSetStatusInProgress,
  };

  /// Get the look of the status pill.
  _OcptOnSetStatusKind _statusKind() => switch (shot.status) {
    OcptShotStatus.shot => _OcptOnSetStatusKind.validated,
    OcptShotStatus.retake => _OcptOnSetStatusKind.redo,
    OcptShotStatus.toShoot =>
      isConsulted ? _OcptOnSetStatusKind.toShoot : _OcptOnSetStatusKind.shooting,
  };

  /// Get the strip behind a banner: the accent tint and an accent hairline below, or for a shot
  /// that is only [isConsulted] no fill and two hairlines.
  static BoxDecoration stripOf(ColorScheme scheme, {required bool isConsulted}) {
    final line = BorderSide(
      color: isConsulted ? scheme.primary.withValues(alpha: 0.7) : scheme.onSetBannerLine,
    );

    return BoxDecoration(
      color: isConsulted ? null : scheme.onSetBannerFill,
      border: Border(top: isConsulted ? line : BorderSide.none, bottom: line),
    );
  }
}

/// The code of the shot with its tags, and its description with the chevron, in two lines.
class _OcptOnSetBannerTexts extends StatelessWidget {
  /// The shot shown.
  final OcptShot shot;

  /// Whether the shot is viewed rather than the one being shot.
  final bool isConsulted;

  /// The size and the framing of the shot, or an empty string.
  final String description;

  /// Class constructor
  const _OcptOnSetBannerTexts({
    required this.shot,
    required this.isConsulted,
    required this.description,
  });

  /// Build the two lines as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tags = [
      if (shot.isMos && !shot.isSoundOnly) (tr.onSetShotSheetWithoutSound, false),
      if (isConsulted) (tr.onSetConsulted, true),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The code keeps its natural width; the tags go under it when they do not fit beside it.
        Wrap(
          spacing: 8,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              ocptShotCodeLabelOf(tr, shot),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textScaler: OcptOnSetTypography.largeScalerOf(context),
              style: theme.textTheme.headlineSmall?.merge(OcptOnSetTypography.of(context).shotCode),
            ),
            if (shot.needsCheck)
              DecoratedBox(
                decoration: BoxDecoration(color: ocptWarningColor(context), shape: BoxShape.circle),
                child: const SizedBox.square(dimension: 8),
              ),
            for (final (text, isAccent) in tags)
              _OcptOnSetBannerTag(text: text, isAccent: isAccent),
          ],
        ),
        Row(
          children: [
            if (description.isNotEmpty)
              Flexible(
                child: Text(
                  description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            Icon(Icons.chevron_right, size: 16, color: scheme.onSurfaceVariant),
          ],
        ),
      ],
    );
  }
}

/// A small bordered tag next to the code of the shot: `No sound`, `Viewed`.
class _OcptOnSetBannerTag extends StatelessWidget {
  /// The words of the tag.
  final String text;

  /// Whether the tag is drawn in the accent rather than in grey.
  final bool isAccent;

  /// Class constructor
  const _OcptOnSetBannerTag({required this.text, required this.isAccent});

  /// Build the tag as a bordered [DecoratedBox].
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = isAccent ? scheme.primary : scheme.onSurfaceVariant;

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: isAccent ? scheme.onSetTintBorder : scheme.outline),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: color, fontWeight: FontWeight.w700, fontSize: 10),
        ),
      ),
    );
  }
}

/// Where a shot stands, as the status pill draws it.
enum _OcptOnSetStatusKind {
  /// The shot being shot.
  shooting,

  /// A shot that is validated.
  validated,

  /// A shot to redo.
  redo,

  /// A shot still to shoot, only looked at.
  toShoot,
}

/// The status of the shot as a bordered, coloured pill: a button only when it has [choices].
class _OcptOnSetStatusPill extends StatelessWidget {
  /// The word of the pill.
  final String text;

  /// Where the shot stands.
  final _OcptOnSetStatusKind status;

  /// The decisions offered when the pill is tapped, none for a plain pill.
  final List<OcptOnSetStatusChoice> choices;

  /// Class constructor
  const _OcptOnSetStatusPill({required this.text, required this.status, required this.choices});

  /// Build the pill, wrapped in a menu when it offers choices.
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final metrics = OcptOnSetMetrics.of(context);
    final warning = ocptWarningColor(context);
    // The word is in the text colour in every look: the tinted fill and border carry the colour,
    // which a word in that colour would not read on in both themes.
    final (fill, line, color) = switch (status) {
      _OcptOnSetStatusKind.shooting => (
        scheme.primary.withValues(alpha: 0.2),
        scheme.primary.withValues(alpha: 0.5),
        scheme.onSurface,
      ),
      _OcptOnSetStatusKind.validated => (
        scheme.surfaceContainerHigh,
        scheme.outline,
        scheme.onSurface,
      ),
      _OcptOnSetStatusKind.redo => (
        warning.withValues(alpha: 0.14),
        warning.withValues(alpha: 0.5),
        scheme.onSurface,
      ),
      _OcptOnSetStatusKind.toShoot => (scheme.surfaceContainer, scheme.outline, scheme.onSurface),
    };
    if (choices.isEmpty) {
      // Nothing to offer: a small, fully rounded tag, never a button-sized control.
      return DecoratedBox(
        decoration: BoxDecoration(
          color: line.withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(13),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 26),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                text,
                maxLines: 2,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: color,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
            ),
          ),
        ),
      );
    }
    final pill = DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(ocptOnSetControlRadiusFor(metrics.small)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: metrics.small, minWidth: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  text,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: color,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                  ),
                ),
              ),
              Icon(Icons.arrow_drop_down, size: 18, color: color),
            ],
          ),
        ),
      ),
    );
    return PopupMenuButton<VoidCallback>(
      tooltip: text,
      padding: EdgeInsets.zero,
      onSelected: (action) => action(),
      itemBuilder: (context) => [
        for (final choice in choices)
          PopupMenuItem(value: choice.onPressed, child: Text(choice.label)),
      ],
      child: pill,
    );
  }
}
