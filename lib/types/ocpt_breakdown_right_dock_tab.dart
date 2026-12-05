// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// A tab of the breakdown mode's right dock, mirroring `OcptShotListRightDockTab`'s own two-tab
/// shape.
enum OcptBreakdownRightDockTab {
  /// The selected target's sheet (`OcptBreakdownTargetInspector`), or — while nothing is selected —
  /// the current scene's own breakdown sheet (`OcptBreakdownSceneInspector`).
  inspector,

  /// {@template open_cine_prod_tools.consistencyDockTab}
  /// The consistency alerts of the mode: objects two devices made twice and contradictions a merge
  /// left. Offered only while the project is shared, and never counted with the conflicts.
  /// {@endtemplate}
  alerts,

  /// {@template open_cine_prod_tools.versionsDockTab}
  /// The project's named versions: the production history the user creates, browses read-only and
  /// deletes.
  /// {@endtemplate}
  versions,

  /// {@template open_cine_prod_tools.conflictsDockTab}
  /// The conflicts the merges set aside: what two people changed at once and one version lost,
  /// shared by every mode (scoped to the mode, or to all of them), where they are resolved.
  /// {@endtemplate}
  conflicts,
}
