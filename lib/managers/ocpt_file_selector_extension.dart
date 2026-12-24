// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_allowed_file_extension.dart';

/// The way every picker of the app opens a file: the extension of the picked file is checked
/// without caring about its case, which [FileSelectorManager.openSelector] cannot do.
extension OcptFileSelectorManagerExtension on FileSelectorManager {
  /// Open a file selector dialog, and refuse the picked file when its extension is none of
  /// [allowedExtensions], whatever the case it is written in (`.JPG` is accepted by `jpg`).
  ///
  /// The dialog is handed both spellings of each extension (`jpg` and `JPG`), since some platforms
  /// build case-sensitive filters from them (a GTK `*.jpg` pattern would hide `P1050262.JPG`).
  ///
  /// With [isExtensionReliable] false, no extension is refused and the caller tells from the content
  /// what the picked file is. That is Android, where the picked file is a copy named after the type
  /// its provider states: a file of the app's own, whose type no provider knows, comes back as a
  /// `.bin`.
  ///
  /// A refused file answers an error status and logs a warning, as the manager's own strict check
  /// does; a cancelled dialog answers a success holding no file.
  Future<ResultWithBoolStatus<XFile>> openSelectorIgnoringCase({
    required List<String> allowedExtensions,
    required String label,
    bool isExtensionReliable = true,
  }) async {
    final selection = await openSelector(
      allowedExtensions: ocptBothCaseExtensions(allowedExtensions),
      label: label,
      strictOnExtensions: false,
    );

    final file = selection.value;
    if (!selection.status.isSuccess || file == null) {
      return selection;
    }

    if (isExtensionReliable && !ocptHasAllowedFileExtension(file.name, allowedExtensions)) {
      appLogger().w(
        "The selected file: ${file.name}, has not one of the allowed extension: "
        "$allowedExtensions",
      );

      return const ResultWithBoolStatus(status: BoolResultStatus.error);
    }

    return selection;
  }

  /// Open a file selector dialog as [openSelectorIgnoringCase] does, and read the bytes of the
  /// picked file.
  ///
  /// A cancelled dialog answers a success holding no bytes, and a refused or unreadable file an
  /// error status.
  Future<ResultWithBoolStatus<Uint8List>> openSelectorAndGetBytesIgnoringCase({
    required List<String> allowedExtensions,
    required String label,
  }) async {
    final selection = await openSelectorIgnoringCase(
      allowedExtensions: allowedExtensions,
      label: label,
    );

    final file = selection.value;
    if (!selection.status.isSuccess || file == null) {
      return ResultWithBoolStatus(status: selection.status);
    }

    final bytes = await XFileUtilities.getBinaryFileContent(xFile: file);
    if (bytes == null) {
      return const ResultWithBoolStatus(status: BoolResultStatus.error);
    }

    return ResultWithBoolStatus(status: BoolResultStatus.success, value: bytes);
  }
}

/// Get [extensions] with the upper-case spelling of each added beside its lower-case one, without
/// duplicates, in order.
List<String> ocptBothCaseExtensions(List<String> extensions) => {
  for (final extension in extensions) ...[extension.toLowerCase(), extension.toUpperCase()],
}.toList();
