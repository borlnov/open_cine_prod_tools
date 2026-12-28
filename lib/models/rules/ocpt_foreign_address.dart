// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:path/path.dart' as p;

/// Get [address], an absolute path another device wrote, in the normalized form in which it lies
/// inside one of [folders] as written, or null when it does not: the form to read, never [address]
/// itself. [context] is the path style of this system. Nothing is asked of the disk.
///
/// On Windows an address starting with two separators, of any kind, names a server, and asking for
/// it sends the user's credentials there: it is taken only as a share the folder itself is on. The
/// device forms (`\\?\`, `\\.\`) are refused, and so is an address with no drive of its own, which
/// `package:path` compares as being on the folder's and Windows may read otherwise.
String? ocptForeignAddressWithin({
  required String address,
  required Iterable<String> folders,
  required p.Context context,
}) {
  final isWindows = context.style == p.Style.windows;
  final written = isWindows ? address.replaceAll('/', r'\') : address;
  if (!context.isAbsolute(written) || (isWindows && _isRefusedOnWindows(written))) {
    return null;
  }

  final normalized = context.normalize(written);

  return folders.any((folder) => context.isWithin(folder, normalized)) ? normalized : null;
}

/// Tell whether [address], written with backslashes, is one of the Windows forms never followed: a
/// root with no drive, or a device form.
bool _isRefusedOnWindows(String address) {
  if (!address.startsWith(r'\\')) {
    return address.startsWith(r'\');
  }

  final server = address.substring(2).split(r'\').first;

  return server.isEmpty || server == '?' || server == '.';
}
