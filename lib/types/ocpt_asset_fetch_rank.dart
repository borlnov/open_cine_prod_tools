// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Which files are fetched first, the first value first.
enum OcptAssetFetchRank {
  /// A thumbnail.
  thumbnail,

  /// An image somebody named or asked for.
  asked,

  /// An image fetched ahead of anybody looking at it.
  ahead,
}
