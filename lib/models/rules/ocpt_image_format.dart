// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

/// Tell whether [bytes] start like a JPEG file (the start-of-image marker followed by the first
/// byte of another marker).
///
/// The platform picker may hand back another format than the one asked for (a HEIC photo reduced
/// on iOS, say), which Linux and Windows cannot display: a photo is only stored once what is
/// written is a JPEG, and this reads the first bytes rather than trust the file name.
bool ocptIsJpeg(Uint8List bytes) =>
    bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF;
