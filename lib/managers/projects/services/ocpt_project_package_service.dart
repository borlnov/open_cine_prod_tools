// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:archive/archive_io.dart';
import 'package:open_cine_prod_tools/constants/ocpt_project_file.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_packaged_asset.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_export_report.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_import_report.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_manifest.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_report.dart';
import 'package:open_cine_prod_tools/models/ocpt_skipped_asset.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_erased_conflict_values.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_erased_person_scrub.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_safe_file_name.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_package_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

/// Read and write the **portable project package**: the project database plus every file it
/// references, as one archive somebody can send.
///
/// A `.ocpt` holds no bytes — a headshot, a scouting photo, a filming permit and a signed release
/// are `assets` rows holding an absolute path on the machine that recorded them
/// (`docs/adr/0013-binary-assets-referenced-by-path.md`). Copying that file to a colleague
/// therefore delivers a project whose every reference dangles. A package is what makes the project
/// travel whole.
///
/// **Everything here works from a file path, never from an open database.** That is what lets the
/// same code serve a project open in the workspace and a project card on the home page, and it is
/// why nothing in this file imports drift: a package may be built from a project file at **any**
/// schema version, including one this build would migrate, and opening it through drift would
/// migrate it as a side effect of sending it. The database is read through raw `sqlite3`, and
/// **read-only** — the user's project file is never written by an export, not even to checkpoint
/// its WAL.
///
/// What travels, and what does not:
/// - the database itself, at whatever schema version it is in;
/// - every referenced file that still exists, copied into the archive, its row rewritten to point
///   inside the package (a path travelling verbatim would leak the exporter's home directory
///   layout, and would resolve to nothing anyway);
/// - a referenced file that is **gone** does not travel: it is reported before the write
///   ([scanAssets]) and recorded in the manifest for the import to report again, and its row keeps
///   the path it always had, since a report has to be able to name what is missing;
/// - `project_versions` travels, **scrubbed**: a payload sealed before somebody was erased still
///   holds their full row, so every erased person is taken back out of the copied payloads and
///   `local_erasures` is emptied. Shipping the table instead of applying it would leave the phone
///   number, the address and the allergies of somebody who asked to be removed one `sqlite3` prompt
///   away on the recipient's machine, which is not erasure.
class OcptProjectPackageService extends AbsOcptService {
  /// The `assets` columns this service reads, by the names **SQL** knows them under.
  ///
  /// Watch the two naming worlds this file sits between: drift names a column in `snake_case`
  /// (`is_deleted`, `person_id`), while a version payload — hand-written by
  /// `OcptProjectVersionCodec` rather than generated — keys the very same fields in `camelCase`.
  /// Every statement here is in the first world and every payload key in the second, and mixing
  /// them up fails loudly at the query rather than quietly at the read.
  static const _assetColumns = "id, path, label";

  /// The folder name a package unpacks into when [OcptProjectPackageManifest.projectName] leaves
  /// [ocptSafeFileNameOf] nothing usable — every character was one Windows forbids, or the name was
  /// only dots and whitespace. Rare (the export reads the very same `project_info.name` the create
  /// dialog already required to be non-empty), but a colleague sending a package built by a much
  /// older version, or one hand-edited before being sent, is not something this side controls.
  static const _fallbackImportedProjectFolderName = "Imported project";

  /// The upgrade steps [_upgradedManifest] replays, keyed by the format each one upgrades **from**
  /// — the entry at `n` turns a format-`n` manifest JSON object into a format-`n + 1` one.
  ///
  /// Empty today, because [ocptCurrentPackageFormat] is `1`, the only format this service has ever
  /// written: there is nothing older to upgrade from yet. The seam exists so that the day a
  /// `packageFormat` `2` ships, its upgrade step has exactly one place to be added — this map is
  /// not here because it does anything now, but so nothing has to be restructured when it does.
  static const _packageManifestUpgrades =
      <int, Map<String, dynamic> Function(Map<String, dynamic> json)>{};

  /// Class constructor
  const OcptProjectPackageService({required super.logger});

  /// Stat every file the project at [projectFilePath] references, without writing anything.
  ///
  /// The question a package export asks before it writes a byte: continuing is the ordinary answer
  /// and skipping is honest, but it is never silent. Returns null when the file cannot be read as a
  /// project at all — there is nothing to ask about then, and [writePackage] reports the same
  /// failure with a status of its own.
  OcptProjectPackagePreflight? scanAssets({required String projectFilePath}) {
    OcptProjectPackagePreflight? preflight;
    try {
      preflight = _withReadOnlyDatabase(projectFilePath, (database) {
        final rows = _liveAssetRows(database);

        return OcptProjectPackagePreflight(
          referencedAssetCount: rows.length,
          missingAssets: [
            for (final row in rows)
              if (!_referencedFileExists(projectFilePath, row.path))
                OcptSkippedAsset(assetId: row.id, label: row.label, originalPath: row.path),
          ],
        );
      });
    } catch (error, stackTrace) {
      logger.e(
        "The assets of a project can't be scanned: "
        "${error.runtimeType}",
        null,
        stackTrace,
      );
    }

    return preflight;
  }

  /// Write the project at [projectFilePath] as a package at [packageFilePath], and say what
  /// travelled.
  ///
  /// [projectName] is the project's display name, [appVersion] the version of the app writing this,
  /// both handed in by the caller: this service reads the database for its rows, never for the
  /// facts a manager already holds.
  ///
  /// With [leavesOutDigestedFiles], the files of the owned assets whose row carries a
  /// `content_digest` are not packaged and not reported as missing: what a snapshot does, since a
  /// device that joins downloads them by digest afterwards.
  ///
  /// The archive is streamed to disk entry by entry, never assembled in memory. An existing file at
  /// [packageFilePath] is replaced — the caller got that path from a native save dialog, which has
  /// already asked.
  Future<ResultWithStatus<OcptProjectPackageStatus, OcptProjectPackageExportReport>> writePackage({
    required String projectFilePath,
    required String packageFilePath,
    required String projectName,
    required String appVersion,
    required DateTime exportedAt,
    bool leavesOutDigestedFiles = false,
  }) async {
    if (!File(projectFilePath).existsSync()) {
      logger.e("A project can't be packaged: no such file");
      return const ResultWithStatus(status: OcptProjectPackageStatus.sourceNotFound);
    }

    Directory? workingDirectory;
    ResultWithStatus<OcptProjectPackageStatus, OcptProjectPackageExportReport> result;
    try {
      workingDirectory = await Directory.systemTemp.createTemp("ocpt_package_");
      final stagedDatabasePath = p.join(workingDirectory.path, ocptPackageDatabaseEntry);

      // `VACUUM INTO` rather than a file copy: it writes one consistent single file out of a
      // database that another connection may have open, folding in whatever its WAL still holds,
      // and it preserves `PRAGMA user_version`. Copying the bytes under the running app is the bug
      // that only ever appears on somebody else's machine.
      final schemaVersion = _withReadOnlyDatabase(projectFilePath, (database) {
        database.execute("VACUUM INTO ?", [stagedDatabasePath]);
        return _userVersion(database);
      });

      final packaged = <OcptPackagedAsset>[];
      final skipped = <OcptSkippedAsset>[];

      final staged = sqlite3.open(stagedDatabasePath);
      try {
        _scrubErasedPeople(staged);
        _planAndRewriteAssets(
          staged,
          projectFilePath: projectFilePath,
          packaged: packaged,
          skipped: skipped,
          leavesOutDigestedFiles: leavesOutDigestedFiles,
        );
      } finally {
        staged.dispose();
      }

      final manifest = OcptProjectPackageManifest(
        packageFormat: ocptCurrentPackageFormat,
        appVersion: appVersion,
        schemaVersion: schemaVersion,
        projectName: projectName,
        exportedAt: exportedAt,
        assets: packaged,
        skippedAssets: skipped,
      );

      await _writeArchive(
        packageFilePath: packageFilePath,
        stagedDatabasePath: stagedDatabasePath,
        manifest: manifest,
      );

      result = ResultWithStatus(
        status: OcptProjectPackageStatus.ok,
        value: OcptProjectPackageExportReport(
          packagePath: packageFilePath,
          packagedAssetCount: {for (final asset in packaged) asset.assetId}.length,
          skippedAssets: skipped,
        ),
      );
    } catch (error, stackTrace) {
      logger.e("A project can't be packaged: ${error.runtimeType}", null, stackTrace);
      result = const ResultWithStatus(status: OcptProjectPackageStatus.ioError);
    } finally {
      await _deleteQuietly(workingDirectory);
    }

    return result;
  }

  /// Unpack the package at [packageFilePath] into a new folder inside [parentDirectoryPath], and
  /// say what landed.
  ///
  /// This never opens the unpacked `.ocpt` through drift — see this class's own doc comment for
  /// why — so it never migrates the file it just wrote either. The caller opens it afterwards
  /// through `OcptProjectsManager.probeProjectFile`/`openProject`, which is what states a migration
  /// for a package built by an older build; this method's whole job stops at "a project file now
  /// exists on disk, at whatever schema it travelled in, every reference inside it pointing at a
  /// real file beside it".
  ///
  /// The destination folder is created only once every check that can fail *before* touching disk
  /// has passed (the archive reads, the manifest parses, the format is one this build knows, the
  /// folder isn't already there) — and if anything goes wrong once it exists, that folder is
  /// deleted before this returns [OcptProjectPackageStatus.ioError]: a half-unpacked folder looks
  /// like a project and is not one, and leaving it behind would be a worse failure than the one
  /// that caused it.
  ///
  /// When [parentDirectoryPath] is itself a folder named after the project (the name
  /// [ocptSafeFileNameOf] gives it) and empty, the project is unpacked directly into it, as
  /// `<parent>/<name>.ocpt`, rather than into a second folder of the same name inside it. That
  /// folder is the person's own, so a failure leaves it and deletes only the files this import wrote
  /// and the folders it made there. When that folder already holds `<name>.ocpt`, it is the taken destination: refused, or with
  /// [numberIfTaken] a numbered folder is made beside it, never inside.
  ///
  /// With [numberIfTaken], a destination folder already there is no refusal: the project is
  /// unpacked into the first free numbered folder beside it instead (`Name (2)`, `Name (3)`…, the
  /// numbering `ocptFreeFilePath` gives a file), and the report's
  /// [OcptProjectPackageImportReport.takenProjectFilePath] names the project file the taken folder
  /// would have held, so a caller can tell whether it already holds this very project.
  Future<ResultWithStatus<OcptProjectPackageStatus, OcptProjectPackageImportReport>> readPackage({
    required String packageFilePath,
    required String parentDirectoryPath,
    bool numberIfTaken = false,
  }) async {
    Archive? archive;
    try {
      archive = ZipDecoder().decodeStream(InputFileStream(packageFilePath));
    } catch (error, stackTrace) {
      logger.e(
        "A package can't be read as a zip archive: "
        "${error.runtimeType}",
        null,
        stackTrace,
      );
    }

    if (archive == null) {
      return const ResultWithStatus(status: OcptProjectPackageStatus.unreadableArchive);
    }

    try {
      return await _unpackDecodedPackage(
        archive: archive,
        packageFilePath: packageFilePath,
        parentDirectoryPath: parentDirectoryPath,
        numberIfTaken: numberIfTaken,
      );
    } finally {
      // Decoding a zip does not read it: every entry keeps the `.ocptz` open so its bytes can be
      // streamed out later, and nothing closes those handles on its own. Left open, the package the
      // user just imported stays held by the app — which on Windows means a file they cannot move,
      // rename or delete until they quit it.
      await archive.clear();
    }
  }

  /// Stream [manifest] and the staged database into the zip at [packageFilePath], followed by
  /// every file [OcptProjectPackageManifest.assets] names.
  ///
  /// Each file is added through `ZipFileEncoder.addFile`, which reads it as a stream: the two
  /// hundred scouting photos of an ordinary location scout never sit in memory at once.
  Future<void> _writeArchive({
    required String packageFilePath,
    required String stagedDatabasePath,
    required OcptProjectPackageManifest manifest,
  }) async {
    final encoder = ZipFileEncoder();
    encoder.create(packageFilePath);

    try {
      final manifestBytes = utf8.encode(
        const JsonEncoder.withIndent("  ").convert(manifest.toJson()),
      );
      encoder.addArchiveFile(ArchiveFile.bytes(ocptPackageManifestEntry, manifestBytes));

      await encoder.addFile(File(stagedDatabasePath), ocptPackageDatabaseEntry);

      for (final asset in manifest.assets) {
        await encoder.addFile(File(asset.originalPath), asset.entry);
      }
    } finally {
      await encoder.close();
    }
  }

  /// Unpack [archive], already decoded out of the package at [packageFilePath], into a new folder
  /// inside [parentDirectoryPath], or directly into it when it is an empty folder already named
  /// after the project.
  ///
  /// Split out of [readPackage] so that every way out of the unpacking — the four refusals, the
  /// failures and the success alike — passes through the one place that closes the archive again.
  Future<ResultWithStatus<OcptProjectPackageStatus, OcptProjectPackageImportReport>>
  _unpackDecodedPackage({
    required Archive archive,
    required String packageFilePath,
    required String parentDirectoryPath,
    required bool numberIfTaken,
  }) async {
    final entriesByName = {
      for (final entry in archive.files)
        if (entry.isFile) entry.name: entry,
    };

    final manifest = _readManifest(entriesByName[ocptPackageManifestEntry]);
    if (manifest == null) {
      logger.e("A package carries no readable manifest");
      return const ResultWithStatus(status: OcptProjectPackageStatus.unreadableArchive);
    }

    // An archive without the project database is not a package, whatever else it holds — the
    // manifest alone describes one without being one.
    if (!entriesByName.containsKey(ocptPackageDatabaseEntry)) {
      logger.e("A package carries no $ocptPackageDatabaseEntry");
      return const ResultWithStatus(status: OcptProjectPackageStatus.unreadableArchive);
    }

    if (manifest.packageFormat <= 0) {
      logger.e(
        "A package states no readable packageFormat: "
        "refused rather than guessed",
      );
      return const ResultWithStatus(status: OcptProjectPackageStatus.unreadableArchive);
    }

    if (manifest.packageFormat > ocptCurrentPackageFormat) {
      logger.w(
        "A package is in format "
        "${manifest.packageFormat}, which this build (format $ocptCurrentPackageFormat) doesn't "
        "know how to read: refused, nothing written",
      );
      return const ResultWithStatus(status: OcptProjectPackageStatus.unsupportedPackageFormat);
    }

    final baseFolderName = ocptSafeFileNameOf(
      manifest.projectName,
      fallback: _fallbackImportedProjectFolderName,
    );
    final plan = _planDestination(
      parentDirectoryPath: parentDirectoryPath,
      baseFolderName: baseFolderName,
      numberIfTaken: numberIfTaken,
    );
    final refusal = plan.refusal;
    if (refusal != null) {
      return ResultWithStatus(status: refusal);
    }

    final folderName = plan.folderName;
    final takenProjectFilePath = plan.takenProjectFilePath;
    final isReusingParent = plan.isReusingParent;
    final destinationDirectory = plan.destinationDirectory;
    final writtenPaths = <String>[];

    ResultWithStatus<OcptProjectPackageStatus, OcptProjectPackageImportReport> result;
    try {
      destinationDirectory.createSync(recursive: true);

      final projectFilePath = p.join(
        destinationDirectory.path,
        "$folderName.$ocptProjectFileExtension",
      );
      final escapingEntry = await _unpackEntries(
        archive: archive,
        destinationDirectory: destinationDirectory,
        projectFilePath: projectFilePath,
        writtenPaths: writtenPaths,
      );
      if (escapingEntry != null) {
        // The archive itself is the problem, not the I/O: an entry engineered to land outside the
        // folder the user picked. The entry's name is the archive's own wording, so it isn't
        // logged.
        logger.e("A package can't be trusted: an entry resolves outside the destination folder");
        await _discardUnpacked(
          destinationDirectory,
          isReusingParent: isReusingParent,
          writtenPaths: writtenPaths,
        );
        result = const ResultWithStatus(status: OcptProjectPackageStatus.unreadableArchive);
      } else {
        _rewireUnpackedAssetPaths(
          projectFilePath: projectFilePath,
          destinationDirectory: destinationDirectory,
          assets: manifest.assets,
        );

        result = ResultWithStatus(
          status: OcptProjectPackageStatus.ok,
          value: OcptProjectPackageImportReport(
            projectFilePath: projectFilePath,
            projectName: manifest.projectName,
            importedAssetCount: {for (final asset in manifest.assets) asset.assetId}.length,
            skippedAssets: manifest.skippedAssets,
            takenProjectFilePath: takenProjectFilePath,
          ),
        );
      }
    } catch (error, stackTrace) {
      logger.e(
        "A package can't be unpacked: "
        "${error.runtimeType}",
        null,
        stackTrace,
      );
      await _discardUnpacked(
        destinationDirectory,
        isReusingParent: isReusingParent,
        writtenPaths: writtenPaths,
      );
      result = const ResultWithStatus(status: OcptProjectPackageStatus.ioError);
    }

    return result;
  }

  /// Read and parse [entry] as [OcptProjectPackageManifest], or null when it is missing or is not
  /// the JSON object the manifest is always written as.
  ///
  /// [OcptProjectPackageManifest.fromJson] is tolerant of a missing field (it may be reading an
  /// older format), which is exactly why the shape is checked here first: a manifest that isn't
  /// even a JSON object is not an older format of anything, it is not a manifest.
  OcptProjectPackageManifest? _readManifest(ArchiveFile? entry) {
    if (entry == null) {
      return null;
    }

    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(entry.readBytes() ?? const []));
    } catch (_) {
      decoded = null;
    }

    if (decoded is! Map<String, dynamic>) {
      return null;
    }

    final packageFormat = decoded["packageFormat"];
    final upgraded = packageFormat is int
        ? _upgradedManifest(decoded, packageFormat: packageFormat)
        : decoded;

    return OcptProjectPackageManifest.fromJson(upgraded);
  }

  /// Get [json], a manifest read at [packageFormat], upgraded step by step up to
  /// [ocptCurrentPackageFormat] through [_packageManifestUpgrades] — a no-op today, since that map
  /// is still empty (see its own doc comment).
  ///
  /// Mirrors `OcptProjectVersionCodec.decode`'s own loop: a format this build has no documented
  /// step for stops the loop rather than guessing at one, and whatever [OcptProjectPackageManifest.
  /// fromJson] then makes of the result is the same tolerant reading it already gives a field an
  /// older format never wrote.
  Map<String, dynamic> _upgradedManifest(Map<String, dynamic> json, {required int packageFormat}) {
    var upgraded = json;
    for (var format = packageFormat; format < ocptCurrentPackageFormat; format++) {
      final step = _packageManifestUpgrades[format];
      if (step == null) {
        break;
      }
      upgraded = step(upgraded);
    }
    return upgraded;
  }

  /// Stream every file [archive] holds — except its manifest — onto disk under
  /// [destinationDirectory], `project.ocpt` landing at [projectFilePath] and every other entry at
  /// its own relative path underneath.
  ///
  /// Each entry's path is checked against [destinationDirectory] **before** anything is written for
  /// it: the archive may come from anywhere, and an entry engineered as `../../../etc/something`
  /// must never be allowed to resolve outside the folder the user picked. `project.ocpt` itself
  /// never goes through that check against its own name — it always lands at [projectFilePath],
  /// which this method computes, never at whatever [ocptPackageDatabaseEntry] states.
  ///
  /// Every path about to be written is appended to [writtenPaths] first, so a caller that has to
  /// undo the unpacking in a folder it does not own removes exactly those.
  ///
  /// Returns the name of the first entry that would have landed outside [destinationDirectory], and
  /// stops there, or null once every entry is written.
  Future<String?> _unpackEntries({
    required Archive archive,
    required Directory destinationDirectory,
    required String projectFilePath,
    required List<String> writtenPaths,
  }) async {
    for (final entry in archive.files) {
      if (!entry.isFile || entry.name == ocptPackageManifestEntry) {
        continue;
      }

      final targetPath = entry.name == ocptPackageDatabaseEntry
          ? projectFilePath
          : _nativePathForEntry(destinationDirectory.path, entry.name);

      if (!_isWithinDestination(destinationDirectory.path, targetPath)) {
        return entry.name;
      }

      Directory(p.dirname(targetPath)).createSync(recursive: true);
      writtenPaths.add(targetPath);
      final output = OutputFileStream(targetPath);
      try {
        entry.writeContent(output);
      } finally {
        await output.close();
      }
    }

    return null;
  }

  /// Rewrite the unpacked `.ocpt` at [projectFilePath] so every `assets` row [assets] names points
  /// at the absolute path the file now sits at under [destinationDirectory], keyed off `assetId` —
  /// never off a drift schema, exactly as [_planAndRewriteAssets] rewrites the staged copy on the
  /// way out.
  ///
  /// Opened through raw `sqlite3`, read-write this time: the file may be at any schema version,
  /// including one this build would migrate, and opening it through drift here would migrate it as
  /// a side effect of importing it — the compatibility gate the caller runs afterwards is what
  /// states that instead. [_hasTable] is reused for the same reason it exists on the write side: a
  /// package built before the `assets` table existed has nothing to rewrite, and a manifest entry
  /// naming a row this database doesn't hold is not a failure — the `UPDATE` simply matches
  /// nothing.
  void _rewireUnpackedAssetPaths({
    required String projectFilePath,
    required Directory destinationDirectory,
    required List<OcptPackagedAsset> assets,
  }) {
    if (assets.isEmpty) {
      return;
    }

    final database = sqlite3.open(projectFilePath);
    try {
      if (!_hasTable(database, "assets")) {
        return;
      }

      for (final asset in assets) {
        // A file the app owns keeps the path relative to the project file it was written with: it
        // landed at exactly that path beside the unpacked `.ocpt`.
        if (asset.isOwned) {
          continue;
        }

        final absolutePath = p.absolute(
          _nativePathForEntry(destinationDirectory.path, asset.entry),
        );
        database.execute("UPDATE assets SET path = ? WHERE id = ?", [absolutePath, asset.assetId]);
      }
    } finally {
      database.dispose();
    }
  }

  /// Get [entryName] — a `/`-separated path as a zip entry always names one — turned into a path
  /// built
  /// with the platform's own separator, under [destinationDirectoryPath].
  ///
  /// A zip entry is `/`-separated on every platform that wrote it, Windows included; joining it
  /// onto a native path as a single segment would leave the two mixed on Windows, which is why
  /// this splits on the archive's own separator and rejoins with [p.joinAll] instead of a plain
  /// [p.join].
  String _nativePathForEntry(String destinationDirectoryPath, String entryName) =>
      p.joinAll([destinationDirectoryPath, ...p.posix.split(entryName)]);

  /// Tell whether [candidatePath] resolves to somewhere inside [destinationPath] once both are
  /// canonicalised — the zip-slip guard [_unpackEntries] checks before writing a single byte of
  /// any entry.
  ///
  /// [p.canonicalize] only normalises `..`/`.` segments and makes the path absolute; it never
  /// touches the filesystem, so this is safe to call before [candidatePath] exists.
  bool _isWithinDestination(String destinationPath, String candidatePath) =>
      p.isWithin(p.canonicalize(destinationPath), p.canonicalize(candidatePath));

  /// Take every erased person back out of the staged copy's version payloads, and empty
  /// `local_erasures`.
  ///
  /// A version payload is never rewritten once captured — that rule is about the **project file**,
  /// and it is not bent here: this runs on a copy that exists only to be packaged, and whose
  /// history is the truth minus what was erased.
  ///
  /// A rewritten row loses its `contentDigest`: the stored digest is the SHA-256 of the payload it
  /// no longer holds, and recomputing one would mean restating the codec's canonicalisation in a
  /// file that deliberately knows nothing about the schema. Null is a value that column already
  /// takes, and it reads as "unknown", which the app treats as *modified* — the fail-safe
  /// direction. Only the rows actually scrubbed are touched, so a project nobody was erased from
  /// travels with its digests intact.
  void _scrubErasedPeople(Database staged) {
    final erasedPersonIds = {
      for (final table in const ["local_erasures", "person_erasures"])
        if (_hasTable(staged, table))
          for (final row in staged.select("SELECT person_id FROM $table"))
            row["person_id"] as String,
    };

    if (erasedPersonIds.isEmpty) {
      return;
    }

    _scrubErasedConflicts(staged, erasedPersonIds);

    if (_hasTable(staged, "project_versions")) {
      for (final row in staged.select("SELECT id, payload FROM project_versions")) {
        final decoded = jsonDecode(row["payload"] as String);
        if (decoded is! Map<String, dynamic>) {
          continue;
        }

        final scrubbed = ocptScrubErasedPeopleFromPayload(
          payload: decoded,
          erasedPersonIds: erasedPersonIds,
        );
        if (!scrubbed.changed) {
          continue;
        }

        staged.execute(
          "UPDATE project_versions SET payload = ?, content_digest = NULL WHERE id = ?",
          [jsonEncode(scrubbed.payload), row["id"]],
        );
      }
    }

    if (_hasTable(staged, "local_erasures")) {
      staged.execute("DELETE FROM local_erasures");
    }
  }

  /// Empty and tombstone, in the staged copy, the conflicts about [erasedPersonIds] (the person's
  /// row, the rows only they own, or a value that holds their id) and the decisions about them,
  /// and drop the changesets waiting parked, whose payloads may hold what the erasure took out.
  /// The `person_erasures` facts stay: they hold an id and a date, and are what keeps the erasure
  /// binding where the project goes.
  void _scrubErasedConflicts(Database staged, Set<String> erasedPersonIds) {
    if (_hasTable(staged, "sync_conflicts")) {
      final ids = erasedPersonIds.toList();
      final marks = ids.map((_) => "?").join(", ");
      final owned = {
        "person_positions": "person_id",
        "person_skills": "person_id",
        "person_unavailabilities": "person_id",
        "role_candidates": "person_id",
        "assets": "person_id",
      };
      final clauses = [
        "(target_table_name = 'people' AND row_id IN ($marks))",
        for (final entry in owned.entries)
          if (_hasTable(staged, entry.key))
            "(target_table_name = '${entry.key}' AND row_id IN "
                "(SELECT id FROM ${entry.key} WHERE ${entry.value} IN ($marks)))",
      ];
      final arguments = [
        ...ids,
        for (final entry in owned.entries)
          if (_hasTable(staged, entry.key)) ...ids,
      ];
      staged.execute(
        "UPDATE sync_conflicts SET base_text = '', winner_text = '', loser_text = '', "
        "context_before = '', context_after = '', is_deleted = 1 WHERE ${clauses.join(" OR ")}",
        arguments,
      );
      _scrubErasedValues(staged, erasedPersonIds);
      if (_hasTable(staged, "sync_conflict_decisions")) {
        staged.execute(
          "UPDATE sync_conflict_decisions SET outcome_text = '', outcome_digest = '', "
          "discarded_text = '', is_deleted = 1 WHERE conflict_id IN "
          "(SELECT id FROM sync_conflicts WHERE is_deleted = 1)",
        );
      }
    }

    if (_hasTable(staged, "sync_parked_changesets")) {
      staged.execute("DELETE FROM sync_parked_changesets");
    }
  }

  /// Empty and tombstone, in the staged copy, the conflicts of a single column whose kept value is
  /// the id of one of [erasedPersonIds], and take that id out of the edited values of the card of
  /// another row, which stays with its other values.
  void _scrubErasedValues(Database staged, Set<String> erasedPersonIds) {
    for (final row in staged.select(
      "SELECT id, kind, winner_text, loser_text, base_text FROM sync_conflicts "
      "WHERE is_deleted = 0",
    )) {
      final isCard = row["kind"] == OcptSyncConflictKind.editVersusDelete.name;
      if (isCard) {
        final kept = ocptWithoutErasedEntries(row["loser_text"] as String, erasedPersonIds);
        if (kept != null) {
          staged.execute("UPDATE sync_conflicts SET loser_text = ? WHERE id = ?", [
            kept,
            row["id"],
          ]);
        }
      } else if ([
        row["winner_text"] as String,
        row["loser_text"] as String,
        row["base_text"] as String,
      ].any((value) => ocptValueIsErasedPerson(value, erasedPersonIds))) {
        staged.execute(
          "UPDATE sync_conflicts SET base_text = '', winner_text = '', loser_text = '', "
          "context_before = '', context_after = '', is_deleted = 1 WHERE id = ?",
          [row["id"]],
        );
      }
    }
  }

  /// Decide what travels, and rewrite the staged copy's `assets` rows onto their entry inside the
  /// package.
  ///
  /// A row whose file is gone is left exactly as it was: the import has to be able to report *which
  /// file* is missing, and the row is drawn as a dangling reference on either machine anyway.
  ///
  /// A file the app owns (a relative path: an on-set photo) travels at **that same relative path**
  /// and its row is left alone, with its thumbnail beside it when there is one: the import unpacks
  /// both next to the project file, where the row already points.
  void _planAndRewriteAssets(
    Database staged, {
    required String projectFilePath,
    required List<OcptPackagedAsset> packaged,
    required List<OcptSkippedAsset> skipped,
    required bool leavesOutDigestedFiles,
  }) {
    final digested = leavesOutDigestedFiles ? _digestedAssetIds(staged) : const <String>{};
    for (final row in _liveAssetRows(staged)) {
      if (digested.contains(row.id) && ocptIsOwnedAssetPath(row.path)) {
        continue;
      }

      if (!_referencedFileExists(projectFilePath, row.path)) {
        skipped.add(OcptSkippedAsset(assetId: row.id, label: row.label, originalPath: row.path));
        continue;
      }

      if (ocptIsOwnedAssetPath(row.path)) {
        _planOwnedAsset(projectFilePath, row.id, row.path, packaged);
        continue;
      }

      // The asset's own id names its folder, so two files called `photo.jpg` referenced by two
      // different rows cannot collide, and the name the user knows the file by is kept.
      final entry = p.url.join(ocptPackageAssetsDirectory, row.id, p.basename(row.path));
      packaged.add(OcptPackagedAsset(assetId: row.id, entry: entry, originalPath: row.path));
      staged.execute("UPDATE assets SET path = ? WHERE id = ?", [entry, row.id]);
    }
  }

  /// Get the ids of the live assets of [database] whose row carries the digest of its file, or none
  /// when the file predates the column.
  Set<String> _digestedAssetIds(Database database) {
    final hasColumn = database
        .select("PRAGMA table_info('assets')")
        .any((column) => column["name"] == "content_digest");
    if (!hasColumn) {
      return const {};
    }

    return {
      for (final row in database.select(
        "SELECT id FROM assets WHERE is_deleted = 0 AND content_digest IS NOT NULL",
      ))
        row["id"] as String,
    };
  }

  /// Add the image of the owned asset [assetId] at [path], and its thumbnail when the file is
  /// there, to [packaged], each at its own relative path.
  void _planOwnedAsset(
    String projectFilePath,
    String assetId,
    String path,
    List<OcptPackagedAsset> packaged,
  ) {
    final thumbnailPath = ocptOnSetPhotoThumbnailPathOf(path);
    for (final relativePath in [path, thumbnailPath]) {
      final localPath = ocptAssetLocalPathOf(projectFilePath, relativePath);
      if (relativePath == path || File(localPath).existsSync()) {
        packaged.add(
          OcptPackagedAsset(
            assetId: assetId,
            entry: relativePath,
            originalPath: localPath,
            isOwned: true,
          ),
        );
      }
    }
  }

  /// Get every live `assets` row of [database], or none at all when the table is not part of that
  /// file's schema yet.
  List<({String id, String path, String label})> _liveAssetRows(Database database) {
    if (!_hasTable(database, "assets")) {
      return const [];
    }

    return [
      for (final row in database.select(
        "SELECT $_assetColumns FROM assets WHERE is_deleted = 0 ORDER BY id",
      ))
        (
          id: row["id"] as String,
          path: (row["path"] as String?) ?? "",
          label: (row["label"] as String?) ?? "",
        ),
    ];
  }

  /// Tell whether the file an `assets` row references is still where the row says.
  ///
  /// An empty path is not a file that moved: it is a row an erasure blanked, and there is nothing
  /// there to look for or to report.
  ///
  /// A relative path names a file the app owns and is looked for beside [projectFilePath].
  bool _referencedFileExists(String projectFilePath, String path) =>
      path.isNotEmpty && File(ocptAssetLocalPathOf(projectFilePath, path)).existsSync();

  /// Tell whether [database] holds a table called [name].
  ///
  /// A package can be built from a project file at any schema version, so every table this service
  /// touches beyond `assets` is asked for rather than assumed.
  bool _hasTable(Database database, String name) => database.select(
    "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
    [name],
  ).isNotEmpty;

  /// Get the `PRAGMA user_version` of [database]: the schema version the file states about itself.
  int _userVersion(Database database) =>
      database.select("PRAGMA user_version").first.values.first! as int;

  /// Run [action] against [path] opened **read-only**, and close it whatever happens.
  ///
  /// Read-only is a promise rather than a precaution: an export must never write to the project it
  /// is copying — not a page, not a WAL checkpoint, not a `user_version`. SQLite reads through
  /// another connection's uncommitted-to-disk WAL from here all the same, which is what makes
  /// exporting an open project safe.
  T _withReadOnlyDatabase<T>(String path, T Function(Database database) action) {
    final database = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      return action(database);
    } finally {
      database.dispose();
    }
  }

  /// Decide where the project is unpacked: the folder, the name its file carries, whether the
  /// folder is the one the person picked, and the project file a taken destination already holds.
  ///
  /// The usual destination is `<parent>/<name>`. A [parentDirectoryPath] that is itself named
  /// [baseFolderName] (compared without regard to case on Windows, whose folders are not case
  /// sensitive) is the person's own folder for this project: when it is empty the project is
  /// unpacked directly into it, and when it already holds `<name>.ocpt` it is the taken
  /// destination, so a second import is refused, or with [numberIfTaken] unpacked into a numbered
  /// folder beside it, and a copy is never nested inside. A folder that cannot be listed answers
  /// [OcptProjectPackageStatus.ioError].
  ({
    OcptProjectPackageStatus? refusal,
    Directory destinationDirectory,
    String folderName,
    String? takenProjectFilePath,
    bool isReusingParent,
  })
  _planDestination({
    required String parentDirectoryPath,
    required String baseFolderName,
    required bool numberIfTaken,
  }) {
    var destinationParent = parentDirectoryPath;
    String? takenProjectFilePath;
    var isTaken = false;

    final parentName = p.basename(parentDirectoryPath);
    final isNamedForProject = Platform.isWindows
        ? parentName.toLowerCase() == baseFolderName.toLowerCase()
        : parentName == baseFolderName;
    if (isNamedForProject && Directory(parentDirectoryPath).existsSync()) {
      List<FileSystemEntity> content;
      try {
        content = Directory(parentDirectoryPath).listSync();
      } catch (error, stackTrace) {
        logger.e("A destination folder can't be listed: ${error.runtimeType}", null, stackTrace);

        return (
          refusal: OcptProjectPackageStatus.ioError,
          destinationDirectory: Directory(parentDirectoryPath),
          folderName: baseFolderName,
          takenProjectFilePath: null,
          isReusingParent: false,
        );
      }

      if (content.isEmpty) {
        return (
          refusal: null,
          destinationDirectory: Directory(parentDirectoryPath),
          folderName: baseFolderName,
          takenProjectFilePath: null,
          isReusingParent: true,
        );
      }

      final ownProjectFile = p.join(
        parentDirectoryPath,
        "$baseFolderName.$ocptProjectFileExtension",
      );
      if (File(ownProjectFile).existsSync()) {
        isTaken = true;
        takenProjectFilePath = ownProjectFile;
        destinationParent = p.dirname(parentDirectoryPath);
      }
    }

    var folderName = baseFolderName;
    if (!isTaken && Directory(p.join(parentDirectoryPath, baseFolderName)).existsSync()) {
      isTaken = true;
      takenProjectFilePath = p.join(
        parentDirectoryPath,
        baseFolderName,
        "$baseFolderName.$ocptProjectFileExtension",
      );
    }

    if (isTaken) {
      if (!numberIfTaken) {
        logger.w("The import of a package is refused: its destination folder already exists");

        return (
          refusal: OcptProjectPackageStatus.destinationExists,
          destinationDirectory: Directory(parentDirectoryPath),
          folderName: baseFolderName,
          takenProjectFilePath: null,
          isReusingParent: false,
        );
      }

      var attempt = 2;
      while (Directory(p.join(destinationParent, "$baseFolderName ($attempt)")).existsSync()) {
        attempt++;
      }
      folderName = "$baseFolderName ($attempt)";
    }

    return (
      refusal: null,
      destinationDirectory: Directory(p.join(destinationParent, folderName)),
      folderName: folderName,
      takenProjectFilePath: takenProjectFilePath,
      isReusingParent: false,
    );
  }

  /// Remove what a failed import wrote into [destinationDirectory].
  ///
  /// A folder the import created is deleted whole. A folder the person picked
  /// ([isReusingParent]) is theirs and stays: only the files this import wrote, the paths in
  /// [writtenPaths], are deleted, one at a time, and then the folders it made that are left empty,
  /// deepest first, so a file someone added there meanwhile is never touched.
  Future<void> _discardUnpacked(
    Directory destinationDirectory, {
    required bool isReusingParent,
    required List<String> writtenPaths,
  }) async {
    if (!isReusingParent) {
      await _deleteQuietly(destinationDirectory);
      return;
    }

    final folders = <String>{};
    for (final path in writtenPaths) {
      try {
        final file = File(path);
        if (file.existsSync()) {
          file.deleteSync();
        }
      } catch (error, stackTrace) {
        logger.w(
          "A file of a failed import can't be removed: ${error.runtimeType}",
          null,
          stackTrace,
        );
      }

      var folder = p.dirname(path);
      while (p.isWithin(destinationDirectory.path, folder)) {
        folders.add(folder);
        folder = p.dirname(folder);
      }
    }

    final deepestFirst = folders.toList()..sort((a, b) => b.length.compareTo(a.length));
    for (final folder in deepestFirst) {
      try {
        final directory = Directory(folder);
        if (directory.existsSync() && directory.listSync().isEmpty) {
          directory.deleteSync();
        }
      } catch (error, stackTrace) {
        logger.w(
          "A folder of a failed import can't be removed: ${error.runtimeType}",
          null,
          stackTrace,
        );
      }
    }
  }

  /// Delete [directory] and everything under it, reporting a failure without raising it.
  ///
  /// This runs in a `finally`, where throwing would replace whatever actually went wrong with a
  /// complaint about a temporary folder.
  Future<void> _deleteQuietly(Directory? directory) async {
    if (directory == null || !directory.existsSync()) {
      return;
    }

    try {
      await directory.delete(recursive: true);
    } catch (error, stackTrace) {
      logger.w(
        "A temporary packaging folder can't be deleted: "
        "${error.runtimeType}",
        null,
        stackTrace,
      );
    }
  }
}
