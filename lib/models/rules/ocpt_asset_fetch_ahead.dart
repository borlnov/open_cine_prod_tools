// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';

/// Tell whether [kind] is a file read rather than looked at, a signed release, a permit or a
/// receipt: its author sends it, and another device fetches it only when asked to, one at a time,
/// since each may weigh what twenty photos do.
bool ocptIsDocumentAssetKind(OcptAssetKind kind) =>
    kind == OcptAssetKind.document || kind == OcptAssetKind.receipt;

/// Tell whether [kind] is a photo of the address book or of the catalogue: a person's, a
/// location's or an element's. Its thumbnail reaches every device ahead, and its image is fetched
/// when somebody opens it.
bool ocptIsResourcePhotoAssetKind(OcptAssetKind kind) =>
    kind == OcptAssetKind.personPhoto ||
    kind == OcptAssetKind.locationPhoto ||
    kind == OcptAssetKind.elementPhoto;

/// Tell whether every device fetches in full the pictures of [kind] as soon as it can, without
/// anyone asking for them: the storyboard images and the floor plan underlays. The continuity
/// photos of the on-set mode are fetched for the day worked on, or when one is opened.
bool ocptIsAssetFetchedAhead(OcptAssetKind kind) => switch (kind) {
  OcptAssetKind.storyboardPanelImage || OcptAssetKind.floorPlanUnderlay => true,
  OcptAssetKind.onSetPhoto ||
  OcptAssetKind.personPhoto ||
  OcptAssetKind.locationPhoto ||
  OcptAssetKind.elementPhoto ||
  OcptAssetKind.document ||
  OcptAssetKind.receipt => false,
};
