// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The error raised when a secret has to be written and the system's secure storage cannot take
/// it — no Secret Service running on a Linux session, a locked or broken keystore elsewhere.
///
/// Reads and deletions never raise it (a secret that cannot be read is a secret that is not
/// there), so only a caller that stores a secret has one to settle.
class OcptSecretsUnavailableException implements Exception {
  /// The type of the failure the secure storage raised, kept to be logged: its message can name
  /// anything the platform plugin put in it.
  final String causeType;

  /// Class constructor
  const OcptSecretsUnavailableException(this.causeType);

  /// Get the description of this error.
  @override
  String toString() => 'OcptSecretsUnavailableException: secure storage failed ($causeType)';
}
