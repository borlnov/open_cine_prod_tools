// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Tell whether [uri] names the machine it is read on, which no other device can reach.
///
/// A project hosted in the app is paired with its own relay over `localhost`, so an address such
/// as this one is right for the host and useless to anybody else.
bool ocptIsLoopbackUri(Uri uri) {
  final host = uri.host;

  return host == 'localhost' || host == '127.0.0.1' || host == '::1' || host == '[::1]';
}
