// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/types/ocpt_page_format.dart';
import 'package:open_cine_prod_tools/types/ocpt_screenplay_language.dart';

/// The events handled by `OcptProjectSettingsBloc`.
sealed class OcptProjectSettingsEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptProjectSettingsEvent();
}

/// Report that the project goes by [name] since a rename this page did not make, a teammate's.
class OcptProjectSettingsProjectRenamedEvent extends OcptProjectSettingsEvent {
  /// The name the open project goes by now.
  final String name;

  /// Class constructor
  const OcptProjectSettingsProjectRenamedEvent({required this.name});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, name];
}

/// Report that the user committed a new name for the project.
class OcptProjectSettingsProjectNameChangedEvent extends OcptProjectSettingsEvent {
  /// The name the user committed.
  final String name;

  /// Class constructor
  const OcptProjectSettingsProjectNameChangedEvent({required this.name});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, name];
}

/// Report that the user picked a different currency in the picker.
class OcptProjectSettingsCurrencyChangedEvent extends OcptProjectSettingsEvent {
  /// The ISO 4217 code the user picked.
  final String currencyCode;

  /// Class constructor
  const OcptProjectSettingsCurrencyChangedEvent({required this.currencyCode});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, currencyCode];
}

/// Report that the user picked a different page format in the dropdown.
class OcptProjectSettingsPageFormatChangedEvent extends OcptProjectSettingsEvent {
  /// The page format the user picked.
  final OcptPageFormat pageFormat;

  /// Class constructor
  const OcptProjectSettingsPageFormatChangedEvent({required this.pageFormat});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, pageFormat];
}

/// Report that the user committed a new minimum rest, in minutes, or cleared it — [minutes] null
/// meaning the field was submitted empty, a real gesture as much as typing a figure is.
class OcptProjectSettingsMinimumRestMinutesChangedEvent extends OcptProjectSettingsEvent {
  /// The newly committed minimum, in minutes, or null to clear it.
  final int? minutes;

  /// Class constructor
  const OcptProjectSettingsMinimumRestMinutesChangedEvent({required this.minutes});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, minutes];
}

/// Report that the user committed a new default VAT rate, in basis points, or cleared it —
/// whether by submitting the field empty, submitting it negative, or tapping the card's own
/// `No rate` button; [basisPoints] null meaning "not recorded", a real gesture as much as recording
/// `0` (an explicit exemption) is.
class OcptProjectSettingsDefaultVatRateBasisPointsChangedEvent extends OcptProjectSettingsEvent {
  /// The newly committed rate, in basis points, or null to clear it.
  final int? basisPoints;

  /// Class constructor
  const OcptProjectSettingsDefaultVatRateBasisPointsChangedEvent({required this.basisPoints});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, basisPoints];
}

/// Report that the user committed a new meal price, in cents, or cleared it — [cents] null meaning
/// the field was submitted empty, a real gesture as much as typing a figure is.
class OcptProjectSettingsMealPriceCentsChangedEvent extends OcptProjectSettingsEvent {
  /// The newly committed price, in cents, or null to clear it.
  final int? cents;

  /// Class constructor
  const OcptProjectSettingsMealPriceCentsChangedEvent({required this.cents});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, cents];
}

/// Report that the user committed a new buffet price, in cents, or cleared it —
/// [OcptProjectSettingsMealPriceCentsChangedEvent]'s sibling.
class OcptProjectSettingsBuffetPriceCentsChangedEvent extends OcptProjectSettingsEvent {
  /// The newly committed price, in cents, or null to clear it.
  final int? cents;

  /// Class constructor
  const OcptProjectSettingsBuffetPriceCentsChangedEvent({required this.cents});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, cents];
}

/// Report that the user picked a different screenplay language in the dropdown, including "None"
/// (null) — a real gesture, turning the checker off for this screenplay, as much as picking one of
/// the two bundled languages is.
class OcptProjectSettingsScreenplayLanguageChangedEvent extends OcptProjectSettingsEvent {
  /// The screenplay language the user picked, or null for "None".
  final OcptScreenplayLanguage? screenplayLanguage;

  /// Class constructor
  const OcptProjectSettingsScreenplayLanguageChangedEvent({required this.screenplayLanguage});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, screenplayLanguage];
}

/// Report the words `OcptProjectDictionaryDialog` added and removed from its working copy —
/// that dialog only reports, so this event is what actually applies the diff to the project's
/// dictionary, through `OcptProjectDictionaryService` (`docs/architecture/foundations.md`).
class OcptProjectSettingsDictionaryEditedEvent extends OcptProjectSettingsEvent {
  /// The words the dialog's working copy gained that the project's dictionary didn't already
  /// hold.
  final List<String> addedWords;

  /// The words the project's dictionary held that the dialog's working copy no longer does.
  final List<String> removedWords;

  /// Class constructor
  const OcptProjectSettingsDictionaryEditedEvent({
    required this.addedWords,
    required this.removedWords,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, addedWords, removedWords];
}

/// Report that the `Episodes` card's `+ Add` action was tapped, appending a new episode.
class OcptProjectSettingsEpisodeAddedEvent extends OcptProjectSettingsEvent {
  /// Class constructor
  const OcptProjectSettingsEpisodeAddedEvent();
}

/// Report that the user committed a new title for episode [screenplayId] — the empty string is a
/// legal title, read as "untitled" (`OcptEpisode.title`'s own doc comment), not a reversion.
class OcptProjectSettingsEpisodeTitleChangedEvent extends OcptProjectSettingsEvent {
  /// The id of the episode (a `screenplays` row) whose title was committed.
  final String screenplayId;

  /// The newly committed title, or the empty string.
  final String title;

  /// Class constructor
  const OcptProjectSettingsEpisodeTitleChangedEvent({
    required this.screenplayId,
    required this.title,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, screenplayId, title];
}

/// Report that the user committed a new printed number for episode [screenplayId]. Carries no
/// uniqueness guarantee of its own — two episodes sharing a number is a state the user reaches by
/// hand and repairs by hand (`docs/adr/0019-one-project-several-episodes.md`).
class OcptProjectSettingsEpisodeNumberChangedEvent extends OcptProjectSettingsEvent {
  /// The id of the episode (a `screenplays` row) whose number was committed.
  final String screenplayId;

  /// The newly committed number.
  final int number;

  /// Class constructor
  const OcptProjectSettingsEpisodeNumberChangedEvent({
    required this.screenplayId,
    required this.number,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, screenplayId, number];
}

/// Report that episode [screenplayId] was moved to [newPosition] (0-based, among the project's
/// live episodes) through the card's own `▲`/`▼` controls. Only `sortKey` is affected — the
/// printed `number` is never renumbered by a reorder.
class OcptProjectSettingsEpisodeMovedEvent extends OcptProjectSettingsEvent {
  /// The id of the episode (a `screenplays` row) being moved.
  final String screenplayId;

  /// The 0-based position it is moved to among the project's live episodes.
  final int newPosition;

  /// Class constructor
  const OcptProjectSettingsEpisodeMovedEvent({
    required this.screenplayId,
    required this.newPosition,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, screenplayId, newPosition];
}

/// Request the deletion of the episode [screenplayId], which nothing has confirmed yet.
class OcptProjectSettingsEpisodeDeletionRequestedEvent extends OcptProjectSettingsEvent {
  /// The id of the episode (a `screenplays` row) whose deletion is asked for.
  final String screenplayId;

  /// Class constructor
  const OcptProjectSettingsEpisodeDeletionRequestedEvent({required this.screenplayId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, screenplayId];
}

/// Report that the view took over the deletion the state handed to it.
class OcptProjectSettingsEpisodeDeletionPromptDismissedEvent extends OcptProjectSettingsEvent {
  /// Class constructor
  const OcptProjectSettingsEpisodeDeletionPromptDismissedEvent();
}

/// Report that the user confirmed, through `OcptConfirmDialog` (opened by the page, never by the
/// card), deleting episode [screenplayId].
class OcptProjectSettingsEpisodeDeletionConfirmedEvent extends OcptProjectSettingsEvent {
  /// The id of the episode (a `screenplays` row) to delete.
  final String screenplayId;

  /// Class constructor
  const OcptProjectSettingsEpisodeDeletionConfirmedEvent({required this.screenplayId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, screenplayId];
}

/// Report that the `Mileage rates` card's `Add a rate` action was tapped, appending a new,
/// blank rate.
class OcptProjectSettingsMileageRateAddedEvent extends OcptProjectSettingsEvent {
  /// Class constructor
  const OcptProjectSettingsMileageRateAddedEvent();
}

/// Report that the user committed a new label for mileage rate [rateId] — the empty string is a
/// legal label, exactly as an episode's title is.
class OcptProjectSettingsMileageRateLabelChangedEvent extends OcptProjectSettingsEvent {
  /// The id of the mileage rate whose label was committed.
  final String rateId;

  /// The newly committed label, or the empty string.
  final String label;

  /// Class constructor
  const OcptProjectSettingsMileageRateLabelChangedEvent({
    required this.rateId,
    required this.label,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, rateId, label];
}

/// Report that the user committed a new per-kilometre rate for mileage rate [rateId], in
/// thousandths of a cent.
class OcptProjectSettingsMileageRateAmountChangedEvent extends OcptProjectSettingsEvent {
  /// The id of the mileage rate whose amount was committed.
  final String rateId;

  /// The newly committed rate, in thousandths of a cent.
  final int ratePerKmMilliCents;

  /// Class constructor
  const OcptProjectSettingsMileageRateAmountChangedEvent({
    required this.rateId,
    required this.ratePerKmMilliCents,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, rateId, ratePerKmMilliCents];
}

/// Report that the `Project file` card's own `Show in folder` action was tapped.
class OcptProjectSettingsShowInFolderRequestedEvent extends OcptProjectSettingsEvent {
  /// Class constructor
  const OcptProjectSettingsShowInFolderRequestedEvent();
}

/// Report that the `Project file` card's own `Move…` action was tapped: shows the native
/// save-file dialog, suggesting the project's current file name inside its current folder, and
/// moves the project's file there once the user picks a destination.
class OcptProjectSettingsMoveRequestedEvent extends OcptProjectSettingsEvent {
  /// The label of the project file type shown in the native save-file dialog.
  final String fileTypeLabel;

  /// Class constructor
  const OcptProjectSettingsMoveRequestedEvent({required this.fileTypeLabel});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, fileTypeLabel];
}

/// Dismiss the `Show in folder` failure once the page has shown it.
class OcptProjectSettingsShowInFolderFailureDismissedEvent extends OcptProjectSettingsEvent {
  /// Class constructor
  const OcptProjectSettingsShowInFolderFailureDismissedEvent();
}

/// Dismiss the transient move error currently shown, if any.
class OcptProjectSettingsMoveErrorDismissedEvent extends OcptProjectSettingsEvent {
  /// Class constructor
  const OcptProjectSettingsMoveErrorDismissedEvent();
}

/// Report that the user confirmed, through `OcptConfirmDialog` (opened by the page, never by the
/// card), deleting mileage rate [rateId].
///
/// This tombstones the row (`OcptBudgetFinancingService.deleteMileageRate`, ADR 0010) rather than
/// erasing it: a live person may still name it through `people.mileageRateId`, and the FK stays
/// satisfied either way — the travel reading of such a person then finds no live rate and reads
/// "no rate", exactly the honest state a person who never named one reads as.
class OcptProjectSettingsMileageRateDeletionConfirmedEvent extends OcptProjectSettingsEvent {
  /// The id of the mileage rate to delete.
  final String rateId;

  /// Class constructor
  const OcptProjectSettingsMileageRateDeletionConfirmedEvent({required this.rateId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, rateId];
}
