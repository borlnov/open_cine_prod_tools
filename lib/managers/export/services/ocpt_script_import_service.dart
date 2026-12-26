// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_dart_result/act_dart_result.dart';
import 'package:flutter/foundation.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_fountain_io_service.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_allowed_file_extension.dart';
import 'package:open_cine_prod_tools/types/ocpt_screenplay_import_status.dart';
import 'package:script_import_kit/script_import_kit.dart';

/// Turn the bytes of a picked screenplay file into the Fountain text the app stores, whichever of
/// the three formats it came in as.
///
/// A `.fountain` file needs no conversion and goes straight to [fountainIoService]; an `.fdx` and a
/// `.celtx` go through `script_import_kit`, which converts them one-way (see that package's
/// `README.md` for what each conversion loses). This is also where a [ScriptImportException] — the
/// only thing that package knows how to say — becomes an [OcptScreenplayImportStatus]: the kit
/// knows nothing about ACT nor about `Tr`, so naming the failure to a user starts here.
///
/// This is pure bytes/text logic with no I/O of its own — no dialog, no file system access, not
/// even a logger: the developer-facing detail of a refusal travels back as the result's own
/// `extraInfo`, for the manager to log. It's owned by `OcptExportManager` and exposed as a public
/// final field, reached through the manager rather than through `globalGetIt()`.
class OcptScriptImportService extends AbsOcptService {
  /// The extension of a Final Draft screenplay file, without its leading dot.
  static const finalDraftFileExtension = "fdx";

  /// The extension of a legacy Celtx project file, without its leading dot.
  static const celtxFileExtension = "celtx";

  /// Every extension the two import gestures accept, in the order the native dialog lists them.
  ///
  /// Fountain comes first: it is the app's own source of truth, the two others being doors into it.
  static const importableExtensions = [
    OcptFountainIoService.fountainFileExtension,
    finalDraftFileExtension,
    celtxFileExtension,
  ];

  /// The bytes a zip file starts with.
  static const _zipSignature = [0x50, 0x4B, 0x03, 0x04];

  /// The bytes a PDF file starts with.
  static const _pdfSignature = [0x25, 0x50, 0x44, 0x46];

  /// The start of the root element of a Final Draft file.
  static const _finalDraftRootElement = "<FinalDraft";

  /// How many of a file's first bytes are searched for [_finalDraftRootElement].
  static const _recognisedBytesCount = 4096;

  /// The reader converting a foreign screenplay file to Fountain.
  static const _importer = ScriptImporter();

  /// The service decoding a `.fountain` file's own bytes, which need no conversion at all.
  final OcptFountainIoService fountainIoService;

  /// Class constructor
  const OcptScriptImportService({required super.logger, required this.fountainIoService});

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  ///
  /// Initialises the services this one owns, in the order they are listed in its constructor.
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    await fountainIoService.initLifeCycle();
  }

  /// Read [bytes] as a screenplay, picking what to do with them from [fileName]'s extension.
  ///
  /// Returns [OcptScreenplayImportStatus.ok] with the Fountain text, or
  /// [OcptScreenplayImportStatus.unreadableFile] when the file is not the screenplay its name
  /// claims — carrying the [ScriptImportException] as the result's `extraInfo`, which is where a
  /// caller with a logger finds what exactly was refused. An extension this app doesn't import is
  /// that same refusal: the native dialog filters them out, so one reaching here is a file the
  /// user renamed by hand.
  ///
  /// With [isExtensionReliable] false, such an extension may be the platform's own doing (see
  /// `openSelectorIgnoringCase`), and the format is recognised from [bytes] instead.
  ResultWithStatus<OcptScreenplayImportStatus, String> readScreenplay({
    required Uint8List bytes,
    required String fileName,
    bool isExtensionReliable = true,
  }) {
    final recognisedExtension =
        isExtensionReliable || ocptHasAllowedFileExtension(fileName, importableExtensions)
        ? null
        : _recognisedExtension(bytes);
    final readFileName = recognisedExtension == null ? fileName : "$fileName.$recognisedExtension";

    if (_isFountainFile(readFileName)) {
      return ResultWithStatus(
        status: OcptScreenplayImportStatus.ok,
        value: fountainIoService.decodeFountainBytes(bytes),
      );
    }

    ResultWithStatus<OcptScreenplayImportStatus, String> imported;
    try {
      final result = _importer.read(bytes: bytes, fileName: readFileName);
      imported = ResultWithStatus(
        status: OcptScreenplayImportStatus.ok,
        value: result.fountainText,
      );
    } on ScriptImportException catch (error, stackTrace) {
      // Only the kind of failure is logged: the exception's details come from the XML parser and
      // can quote the file's own text.
      logger.w(
        "A foreign screenplay file could not be read: ${error.failure.name}",
        null,
        stackTrace,
      );
      imported = ResultWithStatus(
        status: OcptScreenplayImportStatus.unreadableFile,
        extraInfo: error,
      );
    }

    return imported;
  }

  /// Tell whether [fileName]'s extension names a plain Fountain file, the one format read without
  /// any
  /// conversion.
  bool _isFountainFile(String fileName) {
    final dotIndex = fileName.lastIndexOf(".");
    if (dotIndex == -1) {
      return false;
    }

    return fileName.substring(dotIndex + 1).toLowerCase() ==
        OcptFountainIoService.fountainFileExtension;
  }

  /// Get the extension of the format [bytes] are written in, or null when they are none of
  /// [importableExtensions].
  ///
  /// A `.celtx` is a zip and an `.fdx` names its own root element. A Fountain file is plain text
  /// with nothing to know it by, so any other text is taken for one: what holds a null byte is not
  /// text, and a PDF, which may hold none, is told by how it starts.
  static String? _recognisedExtension(Uint8List bytes) {
    if (_startsWith(bytes, _zipSignature)) {
      return celtxFileExtension;
    }
    if (_startsWith(bytes, _pdfSignature) || bytes.contains(0)) {
      return null;
    }

    final start = String.fromCharCodes(bytes.take(_recognisedBytesCount));

    return start.contains(_finalDraftRootElement)
        ? finalDraftFileExtension
        : OcptFountainIoService.fountainFileExtension;
  }

  /// Tell whether [bytes] start with [signature].
  static bool _startsWith(Uint8List bytes, List<int> signature) =>
      bytes.length >= signature.length && listEquals(bytes.sublist(0, signature.length), signature);

  /// {@macro act_life_cycle.MixinWithLifeCycleDispose.disposeLifeCycle}
  ///
  /// Disposes the services this one owns, in the reverse order they were initialised.
  @override
  Future<void> disposeLifeCycle() async {
    await fountainIoService.disposeLifeCycle();

    return super.disposeLifeCycle();
  }
}
