// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_app_life_cycle_manager/act_app_life_cycle_manager.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;

/// Tell when the app is back in the foreground after having been in the background, so that a
/// session whose relay socket died while the device slept recovers at once.
///
/// A locked phone suspends the app: the relay's `events` socket then dies, often without ever
/// reporting it, and nothing but the session's own timer would notice. A mere `inactive`, which a
/// desktop emits at every window focus change, is not a return and leaves a healthy socket alone.
/// A return is a `resumed` that follows a `paused` or a `hidden`: Android and iOS emit `paused` for
/// a locked screen, macOS emits `hidden` for a window another one covers fully, and Windows and
/// Linux for a minimised one, so those reconnect too.
class OcptSyncForegroundRecovery {
  /// The manager telling when the app leaves and returns to the foreground, or null to resolve the
  /// registered one when [start] runs (and to do without when there is none).
  final AppLifeCycleManager? _appLifeCycleManager;

  /// Called each time the app is back in the foreground after the background.
  final Future<void> Function() _onReturned;

  /// The subscription to the app's life cycle, open from [start] to [stop].
  // ignore: cancel_subscriptions
  StreamSubscription<AppLifecycleState?>? _subscription;

  /// Whether the app went to the background since it was last in the foreground.
  bool _wasBackgrounded = false;

  /// Class constructor
  OcptSyncForegroundRecovery({required this._appLifeCycleManager, required this._onReturned});

  /// Start listening to the app's life cycle. Does nothing when no manager is registered, as in a
  /// test that registers none.
  void start() {
    _subscription = (_appLifeCycleManager ?? _registeredLifeCycleManager())?.lifeCycleStream.listen(
      _onLifeCycleChanged,
    );
  }

  /// Stop listening to the app's life cycle.
  Future<void> stop() async {
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
  }

  /// Get the registered [AppLifeCycleManager], or null when there is none.
  AppLifeCycleManager? _registeredLifeCycleManager() {
    if (AbsGlobalManager.instance == null || !globalGetIt().isRegistered<AppLifeCycleManager>()) {
      return null;
    }

    return globalGetIt().get<AppLifeCycleManager>();
  }

  /// Note the app going to the background, or tell it came back.
  void _onLifeCycleChanged(AppLifecycleState? lifeCycleState) {
    switch (lifeCycleState) {
      case AppLifecycleState.paused || AppLifecycleState.hidden:
        _wasBackgrounded = true;
      case AppLifecycleState.resumed:
        if (_wasBackgrounded) {
          _wasBackgrounded = false;
          unawaited(_onReturned());
        }
      case AppLifecycleState.inactive || AppLifecycleState.detached || null:
        break;
    }
  }
}
