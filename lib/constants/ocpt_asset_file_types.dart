// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The file extensions the native picker offers when a photo is being added — a person's
/// headshot, a location's scouting photo, an element's picture.
///
/// Only what the app reads as an image: the photo is reduced to a JPEG copy of the project
/// (`docs/adr/0046-every-file-of-a-project-is-its-own.md`).
const ocptImageFileExtensions = ["jpg", "jpeg", "png", "webp", "bmp", "gif"];

/// The file extensions the native picker offers when a document is being added — a signed
/// image-rights release, a granted filming permit, a receipt. A document is copied as it is, and a
/// file of the project is admitted under these extensions alone.
///
/// Images are in the list beside `pdf`: a permit granted by email and photographed, or scanned to
/// a JPEG, is the ordinary case on a short film.
const ocptDocumentFileExtensions = ["pdf", ...ocptImageFileExtensions];

/// The file extensions the native picker offers when a storyboard panel's frame is being imported
/// or replaced.
///
/// Narrower than [ocptImageFileExtensions] on purpose: the storyboard PDF embeds a panel's image
/// bytes at render time, and the `pdf`
/// package only embeds JPEG and PNG, so a format this filter let through but that export couldn't
/// draw would work on screen and fail on paper. A frame in another format is converted before
/// import.
const ocptStoryboardPanelImageFileExtensions = ["jpg", "jpeg", "png"];

/// The file extensions the native picker offers when a floor plan set's underlay (a photo or a
/// scanned plan) is being imported or replaced.
///
/// The same narrowing as [ocptStoryboardPanelImageFileExtensions], for the same reason: the
/// floor-plans PDF embeds a set's underlay at render time through the `pdf` package, which only
/// embeds JPEG and PNG. A plan in another format is converted before import.
const ocptFloorPlanUnderlayImageFileExtensions = ["jpg", "jpeg", "png"];
