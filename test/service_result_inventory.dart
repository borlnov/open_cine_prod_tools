// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The service methods that do not answer through the boundary yet, which
/// `service_result_test.dart` holds the project to.
///
/// An entry is `<Class>.<method>` for a public method that returns a `Future` without being
/// converted. Converting a service removes its entries: the guard fails on an entry that no longer
/// holds, so the list only ever shrinks, and it ends empty. What stays as it is for good is in
/// [permanentServiceExceptions], not here.
const pendingServiceMethods = <String>{};

/// What stays as it is for good, each with the reason it is allowed to.
///
/// An entry is `<Class>.<method>` for a public method that is not converted, and
/// `catch:<Class>.<member>` for a member of a service, an `Ops` class or the version codec that
/// holds a `try` with a `catch`: a service does not catch what the database raises outside the
/// boundary, so every other catch is named here. The guard fails on an entry that no longer holds.
const permanentServiceExceptions = <String, String>{
  'OcptProjectVersionsService.restoreVersion':
      'Answers its own restore status, which tells a failed write from a refused restore.',
  'OcptProjectPackageService.readPackage':
      'Answers its own package status, which tells an unreadable archive from a newer format.',
  'OcptProjectPackageService.writePackage':
      'Answers its own package status, which tells an unwritable destination from a missing file.',
  'OcptMergeService.applyChangeset':
      "Answers the merge's own status, which tells a refused changeset from an applied one; a "
      'failure of the database itself still raises, for the sync session to settle.',
  'OcptScreenplayService.snapshotBeforeRestore':
      "Runs inside the restore's own transaction, which rolls back on what it raises.",
  'OcptBudgetJournalService.discardStagedReceipt':
      'Takes back a file no row names: one that cannot be deleted stays, referred to by no row; it '
      'reads and writes no row.',
  'OcptMergeService.sealScreenplayTexts':
      "Hands on the answer of the screenplay merge service, which answers through the boundary, or "
      'an answer of its own when none is configured.',
  'catch:OcptMergeService.applyChangeset':
      'Catches its own refusal, thrown inside the transaction to roll it back, and answers it.',
  'catch:OcptBreakdownService.createElementAndTag':
      'Throws a private refusal inside the transaction to roll it back and catches it in the same '
      'method: it never reaches the caller.',
  'catch:OcptBreakdownService.createSetAndTag':
      'Throws a private refusal inside the transaction to roll it back and catches it in the same '
      'method: it never reaches the caller.',
  'catch:OcptOwnedDocumentReader.read':
      'A picked file that cannot be read answers that it is unreadable, which the bloc turns into '
      'a notice; it reads and writes no row.',
  'catch:OcptOwnedImageEncoder.encodeFile':
      "a picked file that cannot be read is the same answer as one that cannot be decoded",
  'catch:OcptOwnedImageEncoder.encode':
      'Answers null for a picture that cannot be decoded or that fails in its isolate, which the '
      'photos bloc turns into a refusal notice; it reads and writes no row.',
  'catch:OcptReferencedFileAdoptionService._copyOf':
      'A file that cannot be read or written leaves its row alone and the others are still '
      'copied: an error of the programmer is not caught.',
  'catch:OcptReferencedFileAccess._resolve':
      'Answers null for a file or folder that cannot be resolved, which the access reads as a '
      'file not to follow; it reads and writes no row.',
  'catch:OcptReferencedFileAdoptionService._namedPathOf':
      'Runs when a copy already failed, where raising would hide why: a database that cannot be '
      'asked leaves the written files where they are.',
  'catch:OcptOwnedImageStore.removeFolderOf':
      "Leaves a file the disk refuses to delete, for the next sweep: an erased person's files are "
      'best removed one folder at a time.',
  'catch:OcptOwnedImageStore._deleteWithEmptyFolder':
      'Takes back files a failed copy wrote: one that cannot be deleted stays, referred to by no '
      'row; it reads and writes no row.',
  'catch:_decodeOrNull':
      'Answers null for bytes a decoder throws on, which the encoder turns into a refusal; it '
      'reads and writes no row.',
  'catch:OcptPlatformOnSetPhotoPicker.pick':
      'Answers a failed pick for a platform plugin that threw, which the photos bloc turns into a '
      'notice; it reads and writes no row.',
  'catch:OcptProjectVersionsService.restoreVersion':
      'Answers its own restore status, which tells a failed write from a refused restore.',
  'catch:OcptProjectPackageService.readPackage':
      'Answers its own package status, which tells an unreadable archive from a newer format.',
  'catch:OcptProjectPackageService.writePackage':
      'Answers its own package status, which tells an unwritable destination from a missing file.',
  'catch:OcptProjectPackageService._unpackDecodedPackage':
      'Part of readPackage: answers its package status and cleans up its temporary folder.',
  'catch:OcptProjectPackageService._readManifest':
      'Reads a JSON file that may not be one: a manifest that cannot be parsed is not a manifest.',
  'catch:OcptProjectPackageService._deleteQuietly':
      'Runs in a finally, where raising would hide what actually went wrong.',
  'catch:OcptProjectPackageDestinationOps.plan':
      'Part of readPackage: a destination folder that cannot be listed answers its ioError status.',
  'catch:OcptProjectPackageDestinationOps.removeWritten':
      'Runs when an import already failed, where raising would hide what actually went wrong.',
  'catch:OcptUnpackedProjectDiscard.discard':
      'Runs when a join already failed, where raising would hide what actually went wrong.',
  'catch:OcptProjectPackageService.scanAssets':
      'Reads a project file with sqlite3 directly, not through a project database: a file that '
      'cannot be read as a project answers null.',
  'catch:OcptProjectFileCompatibilityService.probe':
      'Reads a project file with sqlite3 before any project database exists: a file that cannot be '
      'read as a project is a verdict, not a failure.',
  'catch:OcptProjectFileCompatibilityService.writeBackup':
      'Copies a project file with sqlite3 before its migration and answers whether it did.',
  'catch:OcptProjectVersionCodec.decode':
      'Decodes a JSON payload and answers its own payload status: it reads no database.',
  'OcptDocumentOpeningService.open':
      'Answers its own open status, what the platform did with a file; it reads and writes no row.',
  'OcptDocumentOpeningService.clear':
      'Removes the temporary copies, never raising; it reads and writes no row.',
  'catch:OcptDocumentOpeningService.open':
      'Answers a failed opening for a platform that threw; it reads and writes no row.',
  'catch:OcptDocumentOpeningService.clear':
      'A temporary directory that cannot be listed is left for the next call.',
  'catch:OcptDocumentOpeningService._remove':
      'A copy still open in another program is left for the next call.',
};

/// The methods that take the caller's `stamps`, so run inside the caller's transaction and stay
/// raising: the transaction rolls back on an exception, and a status answered instead would let it
/// commit.
///
/// The list is frozen. The guard fails on a method that takes `stamps` and is not here, and on an
/// entry that no longer takes it, so a new participant is a decision made here and not a parameter
/// name that happens to fit. None of them is called from `lib/ui`.
const serviceStampParticipants = <String>{
  'OcptAssetsService.erasePersonAssets',
  'OcptAssetsService.insertAsset',
  'OcptAssetsService.insertOwnedAsset',
  'OcptAssetsService.tombstoneAsset',
  'OcptBreakdownService.reconcileTags',
  'OcptBreakdownService.tombstoneBreakdownOfScenes',
  'OcptElementsService.tombstoneRoleLinksOfRole',
  'OcptElementsService.tombstoneSceneElementsOfScenes',
  'OcptFloorPlanService.tombstoneFloorPlanRowsOfSet',
  'OcptFloorPlanService.tombstoneFloorPlanRowsOfShot',
  'OcptLocationsService.tombstoneSceneSetsOfScenes',
  'OcptRoleCandidatesService.eraseCandidaciesOfPerson',
  'OcptRoleCandidatesService.tombstoneCandidatesOfRole',
  'OcptRoleIndexService.reconcile',
  'OcptRoleIndexService.tombstoneEpisodeLinks',
  'OcptSceneIndexService.reconcile',
  'OcptSceneIndexService.tombstoneScenesOfScreenplay',
  'OcptScheduleService.tombstoneShotBlocks',
  'OcptScreenplayService.reconcileDerivedData',
  'OcptScreenplayService.followFoldsAndDetach',
  'OcptScreenplayService.reconcileScreenplayText',
  'OcptShotCoverageService.refreshStaleness',
  'OcptShotListService.detachShotsFromDeletedScenes',
  'OcptShotListService.tombstoneShotsOfScreenplay',
  'OcptStoryboardService.tombstonePanelsOfShot',
};
