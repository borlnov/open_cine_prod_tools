// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The full-height sheet the on-set mode shows over its shot banner and body, if any. The bottom
/// bar and the shell stay visible beside it.
enum OcptOnSetPanel {
  /// No sheet: the shot banner and the body show.
  none,

  /// The day and the text size, opened by the toolbar chip.
  day,

  /// What the day still holds, in the order the schedule runs it.
  nextUp,

  /// The log of the takes of the shot shown, the most recent first.
  takes,

  /// The legend of the marks: the verdict, the opinion of a device and the circled take.
  legend,

  /// The recording devices of a take: a card per camera, with its reel and its file number.
  devices,

  /// The nature of a sound-only take about to be recorded: the four choices.
  soundOnlyKinds,

  /// The sheet of a sound-only take improvised on set.
  soundOnly,

  /// The notes of a take: the tags on it, the most used ones, the families and the field typing a
  /// note.
  notes,

  /// The sheet adding a shot during the shoot: the code it will get, its sequence, whether it takes
  /// over the current shot, and the two ways to add it.
  newShot,

  /// The sheet of a shot of the day: what the shot list says of it, editable on set.
  shotSheet,

  /// The text of the episode, a short sheet over the shot area that opens on the passage of the
  /// shot shown.
  text,

  /// The continuity notes of the sequence of the shot shown.
  continuity,

  /// The sheet writing or editing one continuity note.
  note,

  /// Every shot of the project, to look at another one.
  allShots,

  /// The short choice between the camera and the gallery of a phone, which a photo starts with.
  photoSource,

  /// The sheet saying what a photo just taken or imported shows.
  photo,

  /// The full-screen viewer of a continuity photo, which zooms.
  photoViewer,

  /// The floor plan of the shot shown, in full.
  floorPlan,

  /// The storyboard panels of the shot shown, in full, one at a time.
  storyboard,

  /// The option tracking the offload of the physical cards, opened from the day sheet.
  cardTracking,

  /// The physical cards: the list of them, the record of one, the change of the card of a device.
  cards,
}
