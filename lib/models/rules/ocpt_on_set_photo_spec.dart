// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The length, in pixels, of the long side of the image of an on-set photo: small and legible at
/// the zoom, not beautiful. A detail (a label, a cuff button) is read by enlarging the photo, so
/// what counts is the number of pixels, paid for with a strong compression.
const ocptOnSetPhotoLongSide = 2048;

/// The JPEG quality, from 0 to 100, of the image of an on-set photo.
const ocptOnSetPhotoQuality = 60;

/// The length, in pixels, of the long side of the thumbnail of an on-set photo.
const ocptOnSetPhotoThumbnailLongSide = 320;

/// The JPEG quality, from 0 to 100, of the thumbnail of an on-set photo.
const ocptOnSetPhotoThumbnailQuality = 50;

/// How far the viewer of a photo zooms, as a factor of its fitted size.
const ocptOnSetPhotoMaxZoom = 4.0;
