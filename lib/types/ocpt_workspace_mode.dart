// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// A production mode the workspace shell can host, selected through its bottom mode switcher.
///
/// Declared in the order the mode switcher displays them wherever it shows them all, a phone having
/// an order of its own. It is the order the work happens in (write, break down, shoot-list,
/// resource, schedule, on set), then [budget], which reads every other mode's own figures rather
/// than being one anybody starts from, then [production], the plan of the whole project, added
/// last. The active mode is not persisted: opening a
/// project always starts on [OcptWorkspaceMode.screenplay] (`OcptWorkspaceBloc.initAsyncBloc`), and
/// switching between a project's own episodes leaves whichever mode is active untouched.
enum OcptWorkspaceMode {
  /// The Fountain screenplay editor, the app's founding feature.
  screenplay,

  /// The script breakdown pass (dépouillement): reading the script once and tagging what the
  /// shoot must provide.
  breakdown,

  /// The shot list (découpage technique), the second mode to get real content.
  shotList,

  /// The address book, cast, locations and physical elements catalogue.
  resources,

  /// The shooting schedule: planning the shoot day by day.
  schedule,

  /// The shoot itself: the day's shots followed on set, from the phone in somebody's hand.
  onSet,

  /// The budget tracker: the production's quote, cash journal, financing and revenue sharing.
  budget,

  /// The production's plan: the milestones that hold the project and the tasks left before each.
  production;

  /// Tell whether this mode has real content today, rather than the shared "coming in a future
  /// version" empty state.
  ///
  /// Every value answers true but [production], whose content is still to come: the getter is an
  /// explicit list, so that a mode added ahead of its own content has a single, obvious place to be
  /// left out of.
  bool get isImplemented =>
      this == OcptWorkspaceMode.screenplay ||
      this == OcptWorkspaceMode.breakdown ||
      this == OcptWorkspaceMode.shotList ||
      this == OcptWorkspaceMode.resources ||
      this == OcptWorkspaceMode.schedule ||
      this == OcptWorkspaceMode.onSet ||
      this == OcptWorkspaceMode.budget;
}
