// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:typed_data';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';

import 'package:act_global_manager/act_global_manager.dart';

/// A picked file whose content is held back until [release] is called.
class SlowReceiptFile extends XFile {
  /// What completes once the content may be answered.
  final Completer<void> _held = Completer<void>();

  /// Class constructor
  SlowReceiptFile() : super("/slow/ticket.pdf");

  /// The name of the file.
  @override
  String get name => "ticket.pdf";

  /// Let the content be answered.
  void release() => _held.complete();

  /// Get the size of the file.
  @override
  Future<int> length() async => 3;

  /// Read the content, once released.
  @override
  Future<Uint8List> readAsBytes() async {
    await _held.future;

    return Uint8List.fromList([1, 2, 3]);
  }
}

/// A file selector manager answering the picker with [file].
class ReceiptFileSelectorManager extends FileSelectorManager {
  /// The file the next pick answers with.
  final XFile file;

  /// Class constructor
  ReceiptFileSelectorManager(this.file);

  /// Answer with [file] instead of opening the platform's own dialog.
  @override
  Future<ResultWithBoolStatus<XFile>> openSelector({
    required List<String> allowedExtensions,
    required String label,
    bool strictOnExtensions = true,
  }) async => ResultWithBoolStatus(status: BoolResultStatus.success, value: file);
}

/// Register a file selector manager answering [file].
Future<void> registerReceiptFile(XFile file) async {
  final managers = globalGetIt();
  if (managers.isRegistered<FileSelectorManager>()) {
    await managers.unregister<FileSelectorManager>();
  }
  managers.registerSingleton<FileSelectorManager>(ReceiptFileSelectorManager(file));
}
