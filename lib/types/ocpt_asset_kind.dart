// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What subject an `assets` row's referenced file illustrates or documents.
///
/// See `docs/adr/0013-binary-assets-referenced-by-path.md`: the row holds a path, never bytes —
/// the path of a file the app only reads, or of one it wrote itself
/// (`docs/adr/0039-owned-photos-next-to-the-project.md`) — and this is what a reader uses to know
/// which owner column of the row to expect populated and what kind of thumbnail to attempt.
enum OcptAssetKind {
  /// A person's headshot/photo.
  personPhoto,

  /// A location's scouting photo.
  locationPhoto,

  /// An element's photo.
  elementPhoto,

  /// A document: a signed image rights release, a filming permit, or similar paperwork.
  document,

  /// A till receipt, an invoice PDF or a bank slip standing as the voucher of a journal entry
  /// (`budget_entries`).
  receipt,

  /// A storyboard panel's imported frame (`storyboard_panels.imageAssetId`).
  ///
  /// Sets **none** of `assets`' four owner columns: the panel's own `imageAssetId` is the only
  /// link, the way `people.photoAssetId` is — see `OcptAssetsTable`'s own doc comment, amended by
  /// `docs/adr/0013-binary-assets-referenced-by-path.md`'s storyboard follow-up to say these two
  /// kinds set none.
  storyboardPanelImage,

  /// A floor plan set's underlay photo or plan (`floor_plan_sets.underlayAssetId`).
  ///
  /// Sets none of the four owner columns either, for the same reason [storyboardPanelImage] does.
  floorPlanUnderlay,

  /// A continuity photo taken or imported on set, a file the app owns and wrote next to the
  /// project (`docs/adr/0039-owned-photos-next-to-the-project.md`).
  ///
  /// Sets none of the four owner columns: it is about one of `assets.sceneId`, `assets.shotId` and
  /// `assets.takeId`, under an `assets.topic`.
  onSetPhoto,
}
