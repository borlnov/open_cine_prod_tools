// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_config_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_secrets_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_secrets_unavailable_exception.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// The method channel `flutter_secure_storage` talks over.
const _secureStorageChannel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

/// Back the secure storage channel with a platform that fails every call the way libsecret does
/// with no Secret Service: by raising a [FormatException] while decoding its own error message.
void _mockBrokenSecureStorage() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    _secureStorageChannel,
    (call) async => throw const FormatException('Unexpected extension byte'),
  );
}

/// Back the secure storage channel with a platform that answers every call with nothing.
void _mockWorkingSecureStorage(Map<String, String> store) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    _secureStorageChannel,
    (call) async {
      final arguments = call.arguments as Map<Object?, Object?>?;
      final key = arguments?['key'] as String?;
      switch (call.method) {
        case 'read':
          return store[key];
        case 'write':
          store[key!] = arguments!['value']! as String;
          return null;
        default:
          return null;
      }
    },
  );
}

/// Run the tests of [OcptSecretsManager] against a secure storage that does not answer.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late OcptSecretsManager manager;
  late OcptConfigManager configManager;

  setUpAll(() async {
    OcptGlobalManager.instance;
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
    configManager = OcptConfigManager();
    await configManager.initLifeCycle();

    manager = OcptSecretsManager(
      propertiesGetter: () => propertiesManager,
      confGetter: () => configManager,
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      _secureStorageChannel,
      null,
    );
  });

  test('starting never throws when the secure storage does not answer', () async {
    _mockBrokenSecureStorage();

    await manager.initLifeCycle();
  });

  test('a read answers nothing and reports the storage unavailable', () async {
    _mockBrokenSecureStorage();
    await manager.initLifeCycle();

    expect(await manager.loadProjectToken('p'), isNull);
    expect(await manager.loadHostingEnrolmentSecret('p'), isNull);
    expect(manager.isAvailable, isFalse);
  });

  test('a deletion is silent when the secure storage does not answer', () async {
    _mockBrokenSecureStorage();
    await manager.initLifeCycle();

    await manager.deleteProjectToken('p');

    expect(manager.isAvailable, isFalse);
  });

  test('a write raises the typed error when the secure storage does not answer', () async {
    _mockBrokenSecureStorage();
    await manager.initLifeCycle();

    await expectLater(
      manager.saveProjectToken(projectId: 'p', token: 't'),
      throwsA(isA<OcptSecretsUnavailableException>()),
    );
    await expectLater(
      manager.saveHostingEnrolmentSecret(projectId: 'p', secret: 's'),
      throwsA(isA<OcptSecretsUnavailableException>()),
    );
    expect(manager.isAvailable, isFalse);
  });

  test('asking whether the storage is available tells it, and notices a recovery', () async {
    _mockBrokenSecureStorage();
    await manager.initLifeCycle();

    expect(await manager.checkAvailability(), isFalse);
    expect(manager.isAvailable, isFalse);

    _mockWorkingSecureStorage(<String, String>{});

    expect(await manager.checkAvailability(), isTrue);
    expect(manager.isAvailable, isTrue);
  });

  test('the secrets are not cleared on the first start', () {
    expect(configManager.cleanSecretStorageWhenReinstall.load(), isFalse);
  });

  test('the storage is available again once it answers', () async {
    _mockBrokenSecureStorage();
    await manager.initLifeCycle();
    expect(await manager.loadProjectToken('p'), isNull);
    expect(manager.isAvailable, isFalse);

    final store = <String, String>{};
    _mockWorkingSecureStorage(store);
    await manager.saveProjectToken(projectId: 'p', token: 't');

    expect(manager.isAvailable, isTrue);
    expect(await manager.loadProjectToken('p'), 't');
  });
}
