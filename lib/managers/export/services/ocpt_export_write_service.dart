// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_device_save_service.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_save_location_service.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_share_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_call_sheet_export_result.dart';
import 'package:open_cine_prod_tools/models/ocpt_export_outcome.dart';
import 'package:open_cine_prod_tools/models/ocpt_schedule_plan_snapshot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_day_convocation.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_safe_file_name.dart';
import 'package:open_cine_prod_tools/types/ocpt_device_save_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_export_destination.dart';
import 'package:open_cine_prod_tools/types/ocpt_share_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_xlsx_export_status.dart';
import 'package:path/path.dart' as p;

/// The staging folder of a call sheet run, and where its files go once written (null on desktop,
/// where they are written straight into the folder the user picked).
typedef OcptCallSheetFolder = ({String folderPath, OcptExportDestination? destination});

/// The write funnel every export goes through: the native save dialog on desktop, the OS share
/// sheet or the device's own pickers on mobile, and the folder run the call sheets write into.
///
/// A cancelled dialog is answered as a null outcome, which the callers leave unreported. A write
/// or a share that fails (a file open in another application, a read-only folder) is logged and
/// answered as [OcptExportFailed], which every caller words as a failed export.
class OcptExportWriteService extends AbsOcptService {
  /// The platform manager telling a desktop platform from a mobile one.
  final PlatformManager platformManager;

  /// The service showing the native save and folder dialogs.
  final OcptSaveLocationService _saveLocationService;

  /// The service handing files to the OS share sheet.
  final OcptShareService _shareService;

  /// The service saving files on an Android device and asking where an export goes.
  final OcptDeviceSaveService _deviceSaveService;

  /// Class constructor
  const OcptExportWriteService({
    required super.logger,
    required this._saveLocationService,
    required this._shareService,
    required this._deviceSaveService,
    required this.platformManager,
  });

  /// Show the native save dialog and write [bytes] to the chosen location — or, on
  /// [PlatformManager.isMobile], write them to a `path_provider` temporary file and hand that to
  /// the share sheet, or on Android to the device picker if the person chooses to save,
  /// [shareAnchor] anchoring the popover the share opens as on an iPad or a Mac.
  ///
  /// Returns [OcptExportSaved] with the written path, [OcptExportSavedOnDevice] once saved on the
  /// device, [OcptExportShared] once the bytes were handed to the share sheet, [OcptExportFailed]
  /// if the write or the share failed (logged), or null if the user cancelled.
  Future<OcptExportOutcome?> writeToPickedLocation({
    required String suggestedFileName,
    required String fileTypeLabel,
    required List<String> extensions,
    required Uint8List bytes,
    Rect? shareAnchor,
  }) async {
    if (platformManager.isMobile) {
      return switch (await _deviceSaveService.askDestination()) {
        null => null,
        OcptExportDestination.share => shareBytes(
          fileName: suggestedFileName,
          bytes: bytes,
          shareAnchor: shareAnchor,
        ),
        OcptExportDestination.save => _saveBytesOnDevice(fileName: suggestedFileName, bytes: bytes),
      };
    }

    final path = await _saveLocationService.pickSaveLocation(
      suggestedFileName: suggestedFileName,
      fileTypeLabel: fileTypeLabel,
      extensions: extensions,
    );
    if (path == null) {
      return null;
    }

    OcptExportOutcome? outcome;
    try {
      await File(path).writeAsBytes(bytes, flush: true);
      logger.i("An export was saved");
      outcome = OcptExportSaved(path);
    } catch (error, stackTrace) {
      logger.e(
        "A problem occurred when tried to write an export file, error: "
        "${error.runtimeType}",
        null,
        stackTrace,
      );
      outcome = const OcptExportFailed();
    }

    return outcome;
  }

  /// Run [writeToPickedLocation] for a workbook an XLSX service has just built.
  ///
  /// A workbook that could not be encoded is logged and answered as [OcptExportFailed], before any
  /// save dialog is shown: the caller words it as a failed export, not a cancellation.
  Future<OcptExportOutcome?> writeWorkbookToPickedLocation({
    required String suggestedFileName,
    required String fileTypeLabel,
    required List<String> extensions,
    required ResultWithStatus<OcptXlsxExportStatus, Uint8List> workbook,
    Rect? shareAnchor,
  }) async {
    final bytes = workbook.value;
    if (!workbook.status.isSuccess || bytes == null) {
      logger.e("A workbook could not be built for an export: ${workbook.status}");
      return const OcptExportFailed();
    }

    return writeToPickedLocation(
      suggestedFileName: suggestedFileName,
      fileTypeLabel: fileTypeLabel,
      extensions: extensions,
      bytes: bytes,
      shareAnchor: shareAnchor,
    );
  }

  /// Get [writeToPickedLocation]'s mobile branch: writes [bytes] to [fileName] in a staging folder
  /// of [OcptShareService.stagingDirectory] and hands that file to `shareService`, anchored at
  /// [shareAnchor].
  ///
  /// Returns [OcptExportShared] once the share went through (or the platform cannot say), null if
  /// the user dismissed the share sheet, or [OcptExportFailed] if the temporary file could not be
  /// written or the share sheet itself could not be shown (logged, exactly like the desktop write).
  Future<OcptExportOutcome?> shareBytes({
    required String fileName,
    required Uint8List bytes,
    Rect? shareAnchor,
  }) async {
    OcptExportOutcome? outcome;
    try {
      final directory = await _shareService.stagingDirectory();
      final path = p.join(directory.path, ocptFileNameWithoutFolders(fileName));
      await File(path).writeAsBytes(bytes, flush: true);

      final shared = await _shareService.shareFiles(
        paths: [path],
        sharePositionOrigin: shareAnchor,
      );
      outcome = switch (shared) {
        OcptShareStatus.shared => const OcptExportShared(),
        OcptShareStatus.dismissed => null,
        OcptShareStatus.failed => const OcptExportFailed(),
      };
      if (outcome is OcptExportShared) {
        logger.i("An export was handed to the share sheet");
      }
    } catch (error, stackTrace) {
      logger.e(
        "A problem occurred when tried to share a file, error: ${error.runtimeType}",
        null,
        stackTrace,
      );
      outcome = const OcptExportFailed();
    }

    return outcome;
  }

  /// Write [bytes] to `[folderPath]/[fileName]`, returning whether it succeeded — logged on
  /// failure, exactly like [writeToPickedLocation]'s own write.
  Future<bool> writeBytesInFolder({
    required String folderPath,
    required String fileName,
    required Uint8List bytes,
  }) async {
    final path = p.join(folderPath, ocptFileNameWithoutFolders(fileName));
    var isWritten = false;
    try {
      await File(path).writeAsBytes(bytes, flush: true);
      logger.i("An export was saved");
      isWritten = true;
    } catch (error, stackTrace) {
      logger.e(
        "A problem occurred when tried to write an export file, error: "
        "${error.runtimeType}",
        null,
        stackTrace,
      );
    }

    return isWritten;
  }

  /// Resolve the folder `exportGeneralCallSheets`/`exportNamedCallSheets` write into: the folder
  /// the user picks through the native "choose a folder" dialog on desktop, or a `path_provider`
  /// temporary directory on mobile, where the destination is asked first.
  ///
  /// Null when the user cancelled the dialog or closed the question.
  Future<OcptCallSheetFolder?> resolveCallSheetFolder({required String confirmButtonText}) async {
    if (platformManager.isMobile) {
      final destination = await _deviceSaveService.askDestination();
      if (destination == null) {
        return null;
      }

      final directory = await _shareService.stagingDirectory();
      return (folderPath: directory.path, destination: destination);
    }

    final path = await _saveLocationService.pickDirectory(confirmButtonText: confirmButtonText);

    return path == null ? null : (folderPath: path, destination: null);
  }

  /// Finish a call sheet run: on mobile, hands every file in [written] together to the OS share
  /// sheet, anchored at [shareAnchor], or saves them into a folder picked on the device, according
  /// to [folder]'s destination. A no-op on desktop.
  ///
  /// Null answers a share or a folder choice the person closed. A share which could not be shown,
  /// or had nothing to hand over because every write failed, is told by the result. A file which
  /// could not be saved on the device is reported as failed.
  Future<OcptCallSheetExportResult?> finishCallSheetExport({
    required OcptCallSheetFolder folder,
    required List<String> written,
    required List<String> failed,
    Rect? shareAnchor,
  }) async {
    final paths = [for (final fileName in written) p.join(folder.folderPath, fileName)];
    var writtenNames = written;
    var failedNames = failed;
    var wasShared = false;
    var hasShareFailed = false;
    var wasSavedOnDevice = false;
    if (folder.destination == OcptExportDestination.share) {
      if (written.isEmpty) {
        hasShareFailed = failed.isNotEmpty;
      } else {
        final status = await _shareService.shareFiles(
          paths: paths,
          sharePositionOrigin: shareAnchor,
        );
        if (status == OcptShareStatus.dismissed) {
          return null;
        }

        wasShared = status == OcptShareStatus.shared;
        hasShareFailed = status == OcptShareStatus.failed;
      }
    } else if (folder.destination == OcptExportDestination.save) {
      var isCancelled = false;
      if (written.isNotEmpty) {
        final saved = await _deviceSaveService.saveStagedFiles(paths);
        isCancelled = saved.status == OcptDeviceSaveStatus.cancelled;
        writtenNames = [...written.where(saved.savedNames.contains)];
        failedNames = [...failed, ...written.where((name) => !saved.savedNames.contains(name))];
      }
      await _shareService.discardStagingDirectory(folder.folderPath);
      if (isCancelled) {
        return null;
      }

      wasSavedOnDevice = true;
    }

    return OcptCallSheetExportResult(
      folderPath: folder.folderPath,
      writtenFileNames: writtenNames,
      failedFileNames: failedNames,
      wasShared: wasShared,
      hasShareFailed: hasShareFailed,
      wasSavedOnDevice: wasSavedOnDevice,
    );
  }

  /// Stage [bytes] as [fileName] in a folder of its own and save that file on the device.
  Future<OcptExportOutcome?> _saveBytesOnDevice({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final directory = await _shareService.stagingDirectory();
    OcptExportOutcome? outcome = const OcptExportFailed();
    if (await writeBytesInFolder(folderPath: directory.path, fileName: fileName, bytes: bytes)) {
      final status = await _deviceSaveService.saveStagedFile(
        p.join(directory.path, ocptFileNameWithoutFolders(fileName)),
      );
      outcome = _outcomeOfSave(status);
    }
    await _shareService.discardStagingDirectory(directory.path);

    return outcome;
  }

  /// Get [fileName], suffixed with `-2`, `-3`… while [written] or [failed] already holds it.
  ///
  /// Two convoked people sharing one display name — or, far more likely, two whose name is still
  /// blank and which therefore both fall back to the same label — would otherwise be handed the
  /// same file name, and the second write would overwrite the first: one person on the call list
  /// silently ending the export with no call sheet at all. A suffixed duplicate is a name somebody
  /// has to read twice; a missing file is somebody who never gets told when to turn up.
  static String uniqueFileName(String fileName, List<String> written, List<String> failed) {
    if (!written.contains(fileName) && !failed.contains(fileName)) {
      return fileName;
    }

    final extension = p.extension(fileName);
    final base = p.basenameWithoutExtension(fileName);
    for (var suffix = 2; ; suffix++) {
      final candidate = "$base-$suffix$extension";
      if (!written.contains(candidate) && !failed.contains(candidate)) {
        return candidate;
      }
    }
  }

  /// Get the name a named call sheet's own file is built from for [convocation]: the person's own
  /// display name for a crew or cast recipient, the **candidate's** own for a candidacy — read
  /// through `plan.roleCandidateById`, the candidacy being what points at the person — and the
  /// role's own name for an uncast role, which names nobody else.
  ///
  /// An empty string is a perfectly ordinary answer here, for a recipient the project has not named
  /// yet or a candidacy the file no longer holds: `OcptCallSheetPdfService.namedCallSheetFileName`
  /// falls back to its own localized unnamed-person label for it, and the sheet still gets a
  /// readable file name rather than none.
  static String namedCallSheetRecipientNameOf(
    OcptSchedulePlanSnapshot plan,
    OcptDayConvocation convocation,
  ) {
    final personId = convocation.personId;
    if (personId != null) {
      return plan.personById[personId]?.displayName ?? "";
    }

    return plan.roleById[convocation.roleId]?.name ?? "";
  }

  /// Get the outcome of an export whose save on the device answered [status].
  static OcptExportOutcome? _outcomeOfSave(OcptDeviceSaveStatus status) {
    switch (status) {
      case OcptDeviceSaveStatus.saved:
        return const OcptExportSavedOnDevice();
      case OcptDeviceSaveStatus.cancelled:
        return null;
      case OcptDeviceSaveStatus.failed:
        return const OcptExportFailed();
    }
  }
}
