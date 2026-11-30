// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_conflict_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_policy.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_conflict_cards.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_synchronised_tables.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict_card.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';

/// The bloc of the `Conflicts` view every mode's right dock hosts, and of the signals that tell
/// there are open conflicts: it holds the cards of the open project, reads them again whenever a
/// sync applied something or the project changed, and writes the decisions.
///
/// **One bloc for the whole workspace**, provided by the workspace page rather than by a mode:
/// the conflicts of a project are one list whichever mode shows them, and the mode switcher's dots,
/// the sync indicator's count and every mode's tab must agree on it. It therefore takes no mode
/// bloc (unlike a view bloc of one mode, ADR 0034) and filters by mode when it is read
/// ([OcptConflictsState.openCountOf]). It reads the project through [OcptProjectsManager] and the
/// conflict and device services of [OcptSyncManager], and tolerates their absence (a state with no
/// card) so that a widget test of a mode needs none of them.
///
/// A conflict that arrives is announced once, and only when it is about an edit of this device
/// ([OcptConflictsNotice]), in one notice for a batch. What a read did not announce (one that
/// announces nothing, or one made while a read-only preview is open) stays to be announced by the
/// next that does: only the conflicts of a project when it opens are not news. A card is told of
/// by what the lost passage is and the decisions that stand, not by its rows, so a duplicate row
/// that joins it is not told again, and a reopening is, once.
class OcptConflictsBloc extends BlocForMixin<OcptConflictsState>
    with MixinAsyncInitBloc<OcptConflictsState> {
  /// The logger category linked to this BLoC.
  static const _loggerCategory = "conflicts_bloc";

  /// The tables whose rows being applied always call for a new read: the conflicts and their
  /// decisions, the names of the devices, and the texts and scenes the cards of a passage locate
  /// it in. A change of any other watched table is read only when it touched what a conflict shows
  /// (see `OcptConflictService.loadFingerprint`).
  static const _alwaysReadTableNames = {
    'sync_conflicts',
    'sync_conflict_decisions',
    'sync_devices',
    'screenplays',
    'scenes',
  };

  /// The tables whose rows being applied can change what the cards say: the conflicts and their
  /// decisions, the names of the devices, the texts and scenes the cards locate their passage in,
  /// and every table a conflict about a field can be about (the value in place, the name of the
  /// object, where it stands).
  static final _watchedTableNames = {..._alwaysReadTableNames, ...ocptConflictPolicyTableNames};

  /// The logger this BLoC writes to.
  final LogsHelper _logger;

  /// The manager reading the open project and telling when it changes, or null when none is
  /// registered.
  final OcptProjectsManager? _projectsManager;

  /// The manager owning the conflict and device services, and announcing what a sync applied, or
  /// null when none is registered.
  final OcptSyncManager? _syncManager;

  /// The manager holding this device's id, or null when none is registered.
  final OcptPropertiesManager? _propertiesManager;

  /// The keys of the cards already announced, so a notice is never repeated.
  final Set<String> _announcedIds;

  /// What the open modes hold unsaved and must write before a decision reads the text.
  final List<Future<void> Function()> _flushers;

  /// The path of the project the last read was about, to tell a project that just opened (whose
  /// conflicts are not news) from the same one read again.
  String? _knownProjectPath;

  /// Whether a decision is being written: a second one asked meanwhile (a double click) is
  /// ignored, since it would only meet the first and be refused.
  bool _isDeciding = false;

  /// The timer of the debounced read a local save asks for, or null when none is pending.
  Timer? _reloadTimer;

  /// The subscription to what the syncs applied, cancelled when this bloc closes.
  StreamSubscription<OcptAppliedChanges>? _appliedChangesSubscription;

  /// The subscription to the local edits, cancelled when this bloc closes.
  StreamSubscription<void>? _localEditsSubscription;

  /// The subscription to the open project changing, cancelled when this bloc closes.
  StreamSubscription<Object?>? _projectSubscription;

  /// Class constructor
  ///
  /// The managers default to the registered ones, and are null when there is none.
  OcptConflictsBloc({
    OcptProjectsManager? projectsManager,
    OcptSyncManager? syncManager,
    OcptPropertiesManager? propertiesManager,
  }) : _logger = buildOcptLogsHelper(_loggerCategory),
       _projectsManager = projectsManager ?? _registered<OcptProjectsManager>(),
       _syncManager = syncManager ?? _registered<OcptSyncManager>(),
       _propertiesManager = propertiesManager ?? _registered<OcptPropertiesManager>(),
       _announcedIds = {},
       _flushers = [],
       super(const OcptConflictsState.init());

  /// Register [flusher], which writes what a mode holds unsaved, to be awaited before a decision
  /// reads the text; answers what unregisters it.
  ///
  /// The sync flushes it too before it applies a changeset of another replica, unless
  /// [isFlushedBeforeApply] is false (the screenplay editor merges a received text by its base).
  VoidCallback registerFlusher(
    Future<void> Function() flusher, {
    bool isFlushedBeforeApply = true,
  }) {
    _flushers.add(flusher);
    final unregisterFromSync = isFlushedBeforeApply
        ? _syncManager?.pendingEdits.register(flusher)
        : null;

    return () {
      _flushers.remove(flusher);
      unregisterFromSync?.call();
    };
  }

  /// Await every registered flusher, in registration order: what the open modes hold unsaved is
  /// written before a decision reads the database. A flusher that throws stops the decision.
  Future<void> flushPendingEdits() async {
    for (final flusher in List.of(_flushers)) {
      await flusher();
    }
  }

  /// Write what the modes hold unsaved before a dialog edits the text of a conflict, so that the
  /// text it starts from is the one the project holds, and answer whether it could be written.
  /// When it could not, the person is told as of a decision that failed, and the dialog stays shut.
  Future<bool> flushBeforeEdit() async {
    var isFlushed = true;
    try {
      await flushPendingEdits();
    } catch (error, stackTrace) {
      isFlushed = false;
      _logger.w("What the modes hold could not be written: ${error.runtimeType}", null, stackTrace);
      if (!isClosed) {
        add(const OcptConflictsFlushFailedEvent());
      }
    }

    return isFlushed;
  }

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptConflictsFlushFailedEvent>(
      (event, emit) => emit(state.copyWithNotice(const OcptConflictsNotice(isFailure: true))),
    );
    on<OcptConflictsReloadRequestedEvent>(_onReloadRequested);
    on<OcptConflictsJournalToggledEvent>(_onJournalToggled);
    on<OcptConflictsScopeSelectedEvent>(
      (event, emit) => emit(state.copyWithScope(isAllModes: event.isAllModes)),
    );
    on<OcptConflictsResolveRequestedEvent>(_onResolveRequested);
    on<OcptConflictsResolveFieldRequestedEvent>(_onResolveFieldRequested);
    on<OcptConflictsTakeBackRequestedEvent>(_onTakeBackRequested);
    on<OcptConflictsTabRequestedEvent>((event, emit) => emit(state.copyWithTabRequested()));
    on<OcptConflictsNoticeConsumedEvent>((event, emit) => emit(state.copyWithNoticeConsumed()));
    on<OcptConflictsConfirmationConsumedEvent>(
      (event, emit) => emit(state.copyWithConfirmationConsumed()),
    );

    _appliedChangesSubscription = _syncManager?.appliedChanges.listen((changes) {
      if (!isClosed && changes.tableNames.any(_watchedTableNames.contains)) {
        // A burst of local saves is read once, a moment after the last.
        _reloadTimer?.cancel();
        final isAlwaysRead = changes.tableNames.any(_alwaysReadTableNames.contains);
        _reloadTimer = Timer(const Duration(milliseconds: 300), () {
          if (!isClosed) {
            add(OcptConflictsReloadRequestedEvent(announce: true, skipIfUnchanged: !isAlwaysRead));
          }
        });
      }
    });
    _localEditsSubscription = _syncManager?.localEdits.listen((_) {
      // A card or an entry shows the value in place: once somebody saves a field, it is read
      // again, but only when there is one to keep right.
      if (!isClosed && (state.fieldCards.any((card) => card.isOpen) || state.journal.isNotEmpty)) {
        _reloadTimer?.cancel();
        _reloadTimer = Timer(const Duration(milliseconds: 300), () {
          if (!isClosed) {
            add(const OcptConflictsReloadRequestedEvent(skipIfUnchanged: true));
          }
        });
      }
    });
    _projectSubscription = _projectsManager?.currentProjectStream.listen((_) {
      if (!isClosed) {
        // Closing a preview reads the same project again: what arrived meanwhile is announced
        // then, and a project that just opened announces nothing (see [_readInto]).
        add(const OcptConflictsReloadRequestedEvent(announce: true));
      }
    });
  }

  /// {@macro act_flutter_utility.MixinAsyncInitBloc.initAsyncBloc}
  ///
  /// Reads the conflicts once, announcing none: what was there when the project opened is not news.
  @protected
  @override
  Future<void> initAsyncBloc({required Emitter<OcptConflictsState> emit}) async {
    await super.initAsyncBloc(emit: emit);
    await _read(emit, announce: false);
  }

  /// Read the conflicts again, unless the event allows to skip a read that would find nothing new
  /// and the project holds nothing the conflicts depend on that the last read did not see.
  Future<void> _onReloadRequested(
    OcptConflictsReloadRequestedEvent event,
    Emitter<OcptConflictsState> emit,
  ) async {
    if (event.skipIfUnchanged && await _isUnchangedSinceRead()) {
      return;
    }

    await _read(emit, announce: event.announce);
  }

  /// Open or close the section of the journal: the places of its entries are read when it opens,
  /// and the next reads keep them up to date for as long as it stays open.
  Future<void> _onJournalToggled(
    OcptConflictsJournalToggledEvent event,
    Emitter<OcptConflictsState> emit,
  ) async {
    if (!event.isExpanded) {
      emit(state.copyWithJournalExpanded(isExpanded: false, fieldContext: state.fieldContext));

      return;
    }

    final project = _projectsManager?.currentProject;
    final service = _syncManager?.conflictService;
    var context = state.fieldContext;
    if (project != null && service != null) {
      try {
        final read = await service.loadFieldContext(
          fileDatabase: project.fileDatabase,
          conflicts: OcptFieldConflicts(conflicts: const [], journal: state.journal),
        );
        if (!read.isError) {
          context = OcptFieldConflictContext(
            places: {...state.fieldContext.places, ...read.value!.places},
            currencyCode: state.fieldContext.currencyCode,
          );
        }
      } catch (error, stackTrace) {
        _logger.w("The journal could not be read: ${error.runtimeType}", null, stackTrace);
      }
    }

    emit(state.copyWithJournalExpanded(isExpanded: true, fieldContext: context));
  }

  /// Tell whether the project holds, as far as the conflicts go, what the last read found: it is
  /// false whenever that cannot be told.
  Future<bool> _isUnchangedSinceRead() async {
    final project = _projectsManager?.currentProject;
    final service = _syncManager?.conflictService;
    if (project == null || service == null || state.readFingerprint.isEmpty) {
      return false;
    }

    var isUnchanged = false;
    try {
      final fingerprint = await service.loadFingerprint(fileDatabase: project.fileDatabase);
      isUnchanged = !fingerprint.isError && fingerprint.value == state.readFingerprint;
    } catch (error, stackTrace) {
      _logger.w("The conflicts could not be compared: ${error.runtimeType}", null, stackTrace);
    }

    return isUnchanged;
  }

  /// Write the decision [event] asks for, then read the conflicts again and tell how it ended.
  Future<void> _onResolveRequested(
    OcptConflictsResolveRequestedEvent event,
    Emitter<OcptConflictsState> emit,
  ) async {
    final project = _projectsManager?.currentProject;
    final service = _syncManager?.conflictService;
    if (project == null || service == null || project.isReadOnly || _isDeciding) {
      return;
    }

    if (event.group.isFullText &&
        event.choice == OcptConflictChoice.takeOther &&
        !event.isConfirmed) {
      // Putting another whole text in place of the screenplay replaces what was written since:
      // the page asks the person first.
      emit(
        state.copyWithConfirmation(
          OcptConflictsConfirmation(group: event.group, takenDecisionId: event.takenDecisionId),
        ),
      );

      return;
    }

    OcptConflictResolveOutcome? outcome;
    _isDeciding = true;
    try {
      await flushPendingEdits();
      final resolved = await service.resolve(
        database: project.database,
        group: event.group,
        choice: event.choice,
        editedText: event.editedText,
        takenDecisionId: event.takenDecisionId,
        expectedStandingIds: [for (final d in event.group.verdict.standing) d.id],
      );
      outcome = resolved.isError ? null : resolved.value;
      if (outcome == OcptConflictResolveOutcome.resolved ||
          outcome == OcptConflictResolveOutcome.resolvedWithoutPlacing) {
        emit(state.copyWithLocalDecision());
        // The modes read the text, and what derives from it, again.
        _syncManager?.announceLocalChanges(
          OcptAppliedChanges(
            tableNames: {...ocptDerivedTableNames, 'sync_conflict_decisions'},
            screenplayIds: {event.group.screenplayId},
          ),
        );
      }
    } catch (error, stackTrace) {
      _logger.w("A conflict could not be resolved: ${error.runtimeType}", null, stackTrace);
    } finally {
      _isDeciding = false;
    }

    await _read(emit, announce: false);
    final failed = outcome == null;
    if (failed ||
        outcome == OcptConflictResolveOutcome.changed ||
        outcome == OcptConflictResolveOutcome.passageNotFound ||
        outcome == OcptConflictResolveOutcome.readOnly ||
        outcome == OcptConflictResolveOutcome.nothingToResolve ||
        outcome == OcptConflictResolveOutcome.resolvedWithoutPlacing) {
      emit(state.copyWithNotice(OcptConflictsNotice(outcome: outcome, isFailure: failed)));
    }
  }

  /// Write the decision [event] asks for about a field or an object, then read the conflicts again
  /// and tell how it ended.
  Future<void> _onResolveFieldRequested(
    OcptConflictsResolveFieldRequestedEvent event,
    Emitter<OcptConflictsState> emit,
  ) => _decideField(
    emit,
    tableName: event.card.tableName,
    decide: (service, database) => service.resolveFieldCard(
      database: database,
      card: event.card,
      choice: event.choice,
      editedValue: event.editedValue,
      takenConflictId: event.takenConflictId,
      takenDecisionId: event.takenDecisionId,
    ),
  );

  /// Take back the value the journal entry of [event] tells of, then read the conflicts again.
  Future<void> _onTakeBackRequested(
    OcptConflictsTakeBackRequestedEvent event,
    Emitter<OcptConflictsState> emit,
  ) => _decideField(
    emit,
    tableName: event.entry.tableName,
    decide: (service, database) => service.resolveField(
      database: database,
      conflictId: event.entry.id,
      choice: OcptConflictChoice.takeOther,
      expectedStandingIds: [for (final decision in event.entry.verdict.standing) decision.id],
      expectedInPlace: ocptEncodeFieldValue(event.entry.currentValue),
    ),
  );

  /// Run [decide] against the open project, which writes a decision about an object of the table
  /// [tableName], then read the conflicts again and tell how it ended.
  Future<void> _decideField(
    Emitter<OcptConflictsState> emit, {
    required String tableName,
    required Future<OcptDatabaseResult<OcptConflictResolveOutcome>> Function(
      OcptConflictService service,
      OcptProjectDatabase database,
    )
    decide,
  }) async {
    final project = _projectsManager?.currentProject;
    final service = _syncManager?.conflictService;
    if (project == null || service == null || project.isReadOnly || _isDeciding) {
      return;
    }

    OcptConflictResolveOutcome? outcome;
    _isDeciding = true;
    try {
      await flushPendingEdits();
      final resolved = await decide(service, project.database);
      outcome = resolved.isError ? null : resolved.value;
      if (outcome == OcptConflictResolveOutcome.resolved) {
        emit(state.copyWithLocalDecision());
        // The modes read what changed again.
        _syncManager?.announceLocalChanges(
          OcptAppliedChanges(
            tableNames: {tableName, 'sync_conflict_decisions'},
            screenplayIds: const {},
          ),
        );
      }
    } catch (error, stackTrace) {
      _logger.w("A conflict could not be resolved: ${error.runtimeType}", null, stackTrace);
    } finally {
      _isDeciding = false;
    }

    await _read(emit, announce: false);
    final failed = outcome == null;
    if (failed ||
        outcome == OcptConflictResolveOutcome.changed ||
        outcome == OcptConflictResolveOutcome.parentStillDeleted ||
        outcome == OcptConflictResolveOutcome.referenceDeleted ||
        outcome == OcptConflictResolveOutcome.readOnly ||
        outcome == OcptConflictResolveOutcome.nothingToResolve ||
        outcome == OcptConflictResolveOutcome.rowDeleted) {
      emit(state.copyWithNotice(OcptConflictsNotice(outcome: outcome, isFailure: failed)));
    }
  }

  /// Read the cards, the names and the read-only state, and announce the cards that are new when
  /// [announce] is true.
  Future<void> _read(Emitter<OcptConflictsState> emit, {required bool announce}) async {
    final project = _projectsManager?.currentProject;
    final syncManager = _syncManager;
    if (project == null || syncManager == null) {
      return;
    }

    try {
      await _readInto(emit, project: project, syncManager: syncManager, announce: announce);
    } catch (error, stackTrace) {
      _logger.w("The conflicts could not be read: ${error.runtimeType}", null, stackTrace);
    }
  }

  /// Read what [_read] describes from [project] and emit it, when every read succeeded.
  Future<void> _readInto(
    Emitter<OcptConflictsState> emit, {
    required OcptOpenProjectModel project,
    required OcptSyncManager syncManager,
    required bool announce,
  }) async {
    final ownDeviceId = state.ownDeviceId.isNotEmpty
        ? state.ownDeviceId
        : (await _propertiesManager?.loadOrCreateDeviceId()) ?? '';
    // Taken before the rows are read: a save landing meanwhile makes the next comparison differ.
    final fingerprint = await syncManager.conflictService.loadFingerprint(
      fileDatabase: project.fileDatabase,
    );
    final groups = await syncManager.conflictService.loadGroups(fileDatabase: project.fileDatabase);
    final names = await syncManager.deviceService.loadNames(database: project.fileDatabase);
    final author = await syncManager.conflictService.loadLatestForeignAuthors(
      fileDatabase: project.fileDatabase,
      ownDeviceId: ownDeviceId,
    );
    final fields = await syncManager.conflictService.loadFieldConflicts(
      fileDatabase: project.fileDatabase,
    );
    // The places are read for what is shown: the cards, and the entries of the journal that wait
    // for a look (the ones the person has not taken back or left) once its section is open.
    final fieldContext = fields.isError
        ? null
        : await syncManager.conflictService.loadFieldContext(
            fileDatabase: project.fileDatabase,
            conflicts: OcptFieldConflicts(
              conflicts: fields.value!.conflicts,
              journal: [
                if (state.isJournalExpanded)
                  for (final entry in fields.value!.journal)
                    if (entry.isOpen) entry,
              ],
            ),
          );
    if (!groups.isError && !names.isError && !fields.isError && !(fieldContext?.isError ?? true)) {
      final cards = groups.value!;
      final fieldCards = ocptFieldConflictCards(fields.value!.conflicts);
      final isOpening = _knownProjectPath != project.path;
      _knownProjectPath = project.path;
      OcptConflictsNotice? notice;
      if (isOpening) {
        // What a project holds when it opens is not news.
        _announcedIds
          ..clear()
          ..addAll(cards.where((card) => card.isOpen).map(_announcementKey))
          ..addAll(fieldCards.where((card) => card.isOpen).map(_fieldAnnouncementKey));
      } else if (announce && !project.isReadOnly) {
        notice = _noticeFor(cards, fieldCards, ownDeviceId);
        _announcedIds
          ..addAll(cards.where((card) => card.isOpen).map(_announcementKey))
          ..addAll(fieldCards.where((card) => card.isOpen).map(_fieldAnnouncementKey));
      }

      emit(
        state.copyWithRead(
          groups: cards,
          fieldCards: fieldCards,
          journal: [
            for (final entry in fields.value!.journal.reversed)
              if (entry.isOpen) entry,
          ],
          fieldContext: fieldContext!.value!,
          deviceNames: names.value ?? const {},
          ownDeviceId: ownDeviceId,
          latestForeignAuthorIds: author.isError ? const {} : (author.value ?? const {}),
          isReadOnly: project.isReadOnly,
          notice: notice,
          readFingerprint: fingerprint.isError ? '' : (fingerprint.value ?? ''),
        ),
      );
    }
  }

  /// Get what says a card was told of: the lost passage it is about and the decisions that stand,
  /// so a card that reopens is told again, once, and a row joining it is not news.
  String _announcementKey(OcptConflictGroup card) =>
      '${card.screenplayId}/${card.loserDeviceId}/${card.baseText}/${card.loserText}/'
      '${card.verdict.standing.map((d) => d.id).join(',')}';

  /// Get what says a field card was told of: the values it holds apart and the decisions that
  /// stand, so a card that reopens is told again, once, and a row joining it is not news.
  String _fieldAnnouncementKey(OcptFieldConflictCard card) =>
      '${card.tableName}/${card.rowId}/${card.columnName}/${card.kind.name}/'
      '${card.openRows.map((row) => '${row.loserDeviceId}:${ocptEncodeFieldValue(row.loserValue)}:'
          '${ocptEncodeFieldValues(row.editedValues)}').toSet().join(',')}/'
      '${card.openRows.expand((row) => row.verdict.standing).map((d) => d.id).join(',')}';

  /// Tell whether [card] involves an edit of [ownDeviceId].
  bool _involvesOwnEdit(OcptFieldConflictCard card, String ownDeviceId) =>
      card.head.winnerDeviceId == ownDeviceId ||
      card.openRows.any(
        (row) =>
            row.loserDeviceId == ownDeviceId ||
            row.verdict.standing.any((decision) => decision.deviceId == ownDeviceId),
      );

  /// Get the notice for the open cards of [cards] and [fieldCards] not announced before that
  /// involve an edit of [ownDeviceId], or null when there is none.
  OcptConflictsNotice? _noticeFor(
    List<OcptConflictGroup> cards,
    List<OcptFieldConflictCard> fieldCards,
    String ownDeviceId,
  ) {
    final fresh = [
      for (final card in cards)
        if (card.isOpen &&
            !_announcedIds.contains(_announcementKey(card)) &&
            (card.winnerDeviceId == ownDeviceId ||
                card.loserDeviceId == ownDeviceId ||
                card.verdict.standing.any((d) => d.deviceId == ownDeviceId)))
          card,
    ];
    final freshFields = [
      for (final card in fieldCards)
        if (card.isOpen &&
            !_announcedIds.contains(_fieldAnnouncementKey(card)) &&
            _involvesOwnEdit(card, ownDeviceId))
          card,
    ];
    final count = fresh.length + freshFields.length;
    if (count == 0) {
      return null;
    }

    final only = fresh.length == 1 && freshFields.isEmpty ? fresh.single : null;
    final onlyField = freshFields.length == 1 && fresh.isEmpty ? freshFields.single : null;
    // The deleter wins an edit-versus-delete conflict and the editor is the one set aside.
    final isOwnDeletion =
        onlyField != null &&
        onlyField.kind == OcptSyncConflictKind.editVersusDelete &&
        onlyField.head.winnerDeviceId == ownDeviceId;
    final isReopening = onlyField != null && onlyField.isReopened;
    final reopener = isReopening
        ? onlyField.openRows
              .expand((row) => row.verdict.standing)
              .where((decision) => decision.deviceId != ownDeviceId)
              .map((decision) => decision.deviceId)
              .firstOrNull
        : null;
    final otherDeviceId = only != null
        ? (only.winnerDeviceId == ownDeviceId ? only.loserDeviceId : only.winnerDeviceId)
        : onlyField == null
        ? null
        : (reopener ??
              (onlyField.head.winnerDeviceId == ownDeviceId
                  ? onlyField.openRows.first.loserDeviceId
                  : onlyField.head.winnerDeviceId));

    return OcptConflictsNotice(
      count: count,
      otherDeviceId: otherDeviceId,
      tableName: onlyField?.tableName,
      rowId: onlyField?.rowId,
      columnName: onlyField?.columnName ?? '',
      isOwnDeletion: isOwnDeletion,
      isReopening: isReopening && reopener != null,
    );
  }

  /// Get the registered manager of type [T], or null when none is.
  static T? _registered<T extends Object>() {
    if (AbsGlobalManager.instance == null) {
      return null;
    }

    final managers = globalGetIt();

    return managers.isRegistered<T>() ? managers.get<T>() : null;
  }

  /// {@macro act_flutter_utility.BlocForMixin.close}
  @override
  Future<void> close() async {
    _reloadTimer?.cancel();
    await _appliedChangesSubscription?.cancel();
    await _projectSubscription?.cancel();
    await _localEditsSubscription?.cancel();

    return super.close();
  }
}
