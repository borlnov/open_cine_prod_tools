// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_local_storage_manager/act_local_storage_manager.dart';
import 'package:open_cine_prod_tools/managers/legacy_app_data/ocpt_legacy_app_data_manager.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/managers/ocpt_config_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_secrets_unavailable_exception.dart';

/// Build the [OcptSecretsManager] instance registered by the global manager.
class OcptSecretsManagerBuilder
    extends AbstractSecretsBuilder<OcptPropertiesManager, OcptConfigManager, OcptSecretsManager> {
  /// Class constructor
  OcptSecretsManagerBuilder()
    : super(
        () => OcptSecretsManager(
          propertiesGetter: () => globalGetIt().get<OcptPropertiesManager>(),
          confGetter: () => globalGetIt().get<OcptConfigManager>(),
        ),
      );

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  ///
  /// The legacy application data migration comes first: it may bring over the secure storage file
  /// this manager reads.
  @override
  Iterable<Type> dependsOn() => [...super.dependsOn(), OcptLegacyAppDataManager];
}

/// The app's own confidential-data storage, wrapping `act_local_storage_manager`'s
/// [AbstractSecretsManager] (itself wrapping `flutter_secure_storage`).
///
/// This app stores two secrets today. A project's relay pairing token
/// (`docs/architecture/sync.md`) — never the relay base URL, which is not a secret and lives in
/// `sync_pairings` instead, nor the enrolment secret a joiner presents once, which is a
/// create-time-only value used by the transport and never persisted at all. A device can pair more
/// than one project with a relay over its lifetime, so [loadProjectToken], [saveProjectToken] and
/// [deleteProjectToken] all key the token by the project id rather than exposing a single fixed
/// secret. The second is a project's own **hosting enrolment secret** (`OcptRelayHostManager`): a
/// stable per-project value minted once so the "Héberger sur ce poste" enrolment QR stays the same
/// across restarts; it grants project creation on the hosted relay, so it lives in secure storage
/// here, never in the `.ocpt`.
///
/// **The secure storage may not exist at all** (a Linux session with no Secret Service, which makes
/// libsecret answer with a message that is not UTF-8, so even reading the error throws): the app
/// must still start. [initLifeCycle] therefore settles whatever the first-start cleanup raises and
/// [isAvailable] says so, every read answers "nothing stored", a deletion is a no-op, and a write
/// raises [OcptSecretsUnavailableException] for its caller to turn into words. Every operation
/// updates [isAvailable], so a keyring started later makes sharing work again without a restart.
class OcptSecretsManager extends AbstractSecretsManager {
  /// The logger category linked to this manager.
  static const _loggerCategory = "secrets_manager";

  /// Whether the secure storage answered the last time it was asked.
  bool _isAvailable = true;

  /// Tell whether the system's secure storage answered the last time it was asked: when false,
  /// nothing that needs a secret (sharing, joining, syncing) can work on this device.
  bool get isAvailable => _isAvailable;

  /// Class constructor
  OcptSecretsManager({required super.propertiesGetter, required super.confGetter});

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  ///
  /// Never fails: a secure storage that cannot be reached is reported by [isAvailable] instead of
  /// stopping the whole start of the app.
  @override
  Future<void> initLifeCycle() async {
    try {
      await super.initLifeCycle();
    } catch (error) {
      _noteFailure('starting', error);
    }
  }

  /// Get the project token stored for [projectId], or null when none has ever been stored — the
  /// state
  /// the pairing service treats as "not paired" (see `OcptPairingService`'s own doc comment).
  Future<String?> loadProjectToken(String projectId) => _load(_projectTokenKey(projectId));

  /// Store [token] as the project token for [projectId], replacing whatever was stored before.
  Future<void> saveProjectToken({required String projectId, required String token}) async {
    await _store(_projectTokenKey(projectId), token);
  }

  /// Delete the project token stored for [projectId], if any.
  Future<void> deleteProjectToken(String projectId) => _delete(_projectTokenKey(projectId));

  /// Get the hosting enrolment secret stored for [projectId], or null when none has ever been
  /// minted —
  /// the state `OcptRelayHostManager.startHosting` treats as "mint one now".
  Future<String?> loadHostingEnrolmentSecret(String projectId) =>
      _load(_hostingEnrolmentSecretKey(projectId));

  /// Store [secret] as the hosting enrolment secret for [projectId], replacing whatever was
  /// stored before.
  Future<void> saveHostingEnrolmentSecret({
    required String projectId,
    required String secret,
  }) async {
    await _store(_hostingEnrolmentSecretKey(projectId), secret);
  }

  /// Read the secret stored under [key], or null when none is or the secure storage cannot be
  /// reached.
  Future<String?> _load(String key) async {
    String? value;
    try {
      value = await SecretItem<String>(key).load();
      _isAvailable = true;
    } catch (error) {
      _noteFailure('reading', error);
      value = null;
    }

    return value;
  }

  /// Write [value] under [key], raising [OcptSecretsUnavailableException] when the secure storage
  /// cannot be reached.
  Future<void> _store(String key, String value) async {
    try {
      await SecretItem<String>(key).store(value);
      _isAvailable = true;
    } catch (error) {
      _noteFailure('writing', error);
      throw OcptSecretsUnavailableException(error.runtimeType.toString());
    }
  }

  /// Delete the secret stored under [key]; a secure storage that cannot be reached holds nothing to
  /// delete as far as this app can tell.
  Future<void> _delete(String key) async {
    try {
      await SecretItem<String>(key).delete();
      _isAvailable = true;
    } catch (error) {
      _noteFailure('deleting', error);
    }
  }

  /// Remember the secure storage failed while [action], and log it by type only: the message of a
  /// platform error is not trusted to be readable.
  void _noteFailure(String action, Object error) {
    _isAvailable = false;
    buildOcptLogsHelper(_loggerCategory)
        .w('The secure storage failed while $action: ${error.runtimeType}');
  }

  /// Get the secure-storage key [projectId]'s own token is stored under.
  static String _projectTokenKey(String projectId) => 'PROJECT_TOKEN_$projectId';

  /// Get the secure-storage key [projectId]'s own hosting enrolment secret is stored under.
  static String _hostingEnrolmentSecretKey(String projectId) =>
      'HOSTING_ENROLMENT_SECRET_$projectId';
}
