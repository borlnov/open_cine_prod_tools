// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_local_storage_manager/act_local_storage_manager.dart';

/// The one place saying what a failed read of a stored value gives: the same as a value that was
/// never stored.
///
/// A caller that writes back what it read must not use this: it has to tell the two apart, with
/// [AbsStorageItem.load]'s own status, or it would overwrite what is stored with a default.
extension OcptStorageItemExtension<T> on AbsStorageItem<T> {
  /// Get the stored value, or null when nothing is stored or the read failed.
  Future<T?> loadOrNull() async {
    final result = await load();

    return result.isSuccess ? result.value : null;
  }

  /// Get the stored value, or [defaultValue] when nothing is stored or the read failed.
  Future<T> loadOr(T defaultValue) async => await loadOrNull() ?? defaultValue;
}
