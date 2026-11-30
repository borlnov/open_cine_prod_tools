// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_roll_up.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict_card.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// What the person is to be told in passing about the conflicts.
class OcptConflictsNotice extends Equatable {
  /// How many conflicts arrived in the batch the notice is about.
  final int count;

  /// The device that changed the same thing as this one, when the batch is a single conflict.
  final String? otherDeviceId;

  /// How a decision just ended, when the notice reports one instead of an arrival.
  final OcptConflictResolveOutcome? outcome;

  /// Whether writing the decision failed.
  final bool isFailure;

  /// The SQL name of the table of the object, when the batch is a single conflict about a field or
  /// a row.
  final String? tableName;

  /// The id of the object, when the batch is a single conflict about a field or a row.
  final String? rowId;

  /// The column, spelt as a stamp spells it, when the batch is a single conflict about a field;
  /// empty for a row that was deleted.
  final String columnName;

  /// Whether the batch, a single deletion, is one this device made against an edit of another.
  final bool isOwnDeletion;

  /// Whether the batch, a single card, is one a decision of another device opened again.
  final bool isReopening;

  /// Class constructor
  const OcptConflictsNotice({
    this.count = 0,
    this.otherDeviceId,
    this.outcome,
    this.isFailure = false,
    this.tableName,
    this.rowId,
    this.columnName = '',
    this.isOwnDeletion = false,
    this.isReopening = false,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    count,
    otherDeviceId,
    outcome,
    isFailure,
    tableName,
    rowId,
    columnName,
    isOwnDeletion,
    isReopening,
  ];
}

/// A decision the person has to confirm before it is written: the page opens the dialog, and sends
/// the same decision again, confirmed, when they agree.
class OcptConflictsConfirmation extends Equatable {
  /// The card the decision is about.
  final OcptConflictGroup group;

  /// The candidate of a reopened conflict the decision puts in the text, or null.
  final String? takenDecisionId;

  /// Class constructor
  const OcptConflictsConfirmation({required this.group, this.takenDecisionId});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [group, takenDecisionId];
}

/// The state of the conflicts bloc: every conflict of the open project, grouped into cards, and
/// what the panels, the signals and the notices read of them.
class OcptConflictsState extends BlocStateForMixin<OcptConflictsState> {
  /// Every live card, oldest first.
  final List<OcptConflictGroup> groups;

  /// The names the devices go by, by device id.
  final Map<String, String> deviceNames;

  /// This replica's own device id, or the empty string until it is known.
  final String ownDeviceId;

  /// Whether the project is a read-only version preview: no decision can be written.
  final bool isReadOnly;

  /// Whether the panel shows the conflicts of every mode rather than the active one.
  final bool isAllModes;

  /// For each screenplay, the device that wrote its latest revision not written by this one: who a
  /// merge that changed the text under the caret is credited to.
  final Map<String, String> latestForeignAuthorIds;

  /// The notice waiting to be shown, or null.
  final OcptConflictsNotice? notice;

  /// The decision waiting for the person's confirmation, or null.
  final OcptConflictsConfirmation? confirmation;

  /// How many confirmations were asked for so far, so two equal ones are still told apart.
  final int confirmationEpoch;

  /// How many notices were raised so far, so two equal ones are still told apart.
  final int noticeEpoch;

  /// How many decisions this replica wrote so far: the editor that reloads after one does not tell
  /// its person that somebody changed the passage.
  final int localDecisionEpoch;

  /// How many times the conflicts tab was asked for (by the sync indicator, say), for each mode to
  /// open it.
  final int tabRequestEpoch;

  /// Every card about a field or a row of any mode, oldest first.
  final List<OcptFieldConflictCard> fieldCards;

  /// The entries of the journal of what was overwritten automatically that were not taken back,
  /// the newest first.
  final List<OcptFieldConflict> journal;

  /// What the cards need to be read: where their objects stand, and the project's currency. The
  /// places of the entries of the journal are in it only while [isJournalExpanded].
  final OcptFieldConflictContext fieldContext;

  /// Whether the section of the journal is open, which is when the places of its entries are read.
  final bool isJournalExpanded;

  /// What the last read of the project found of what the conflicts depend on (see
  /// `OcptConflictService.loadFingerprint`), or the empty string before any: a read that would find
  /// the same is not worth making.
  final String readFingerprint;

  /// The cards that wait for a decision, worked out once with the state.
  final List<OcptConflictGroup> openGroups;

  /// The cards about a field or a row that wait for a decision, worked out once with the state.
  final List<OcptFieldConflictCard> openFieldCards;

  /// The cards about a field or a row that were decided, latest decision first, worked out once
  /// with the state.
  final List<OcptFieldConflictCard> resolvedFieldCards;

  /// The cards that were decided, latest decision first, worked out once with the state.
  final List<OcptConflictGroup> resolvedGroups;

  /// The open field cards by object, worked out once with the state.
  final Map<String, List<OcptFieldConflictCard>> _openByObject;

  /// The open field cards by column of an object, worked out once with the state.
  final Map<String, List<OcptFieldConflictCard>> _openByColumn;

  /// The open field cards under every live object they are about or sit inside, worked out once
  /// with the state.
  final Map<String, List<OcptFieldConflictCard>> _openWithin;

  /// Get how many cards wait for a decision, every mode together: the passages of the screenplay
  /// and the fields and rows of every mode, never the journal.
  int get openCount => openGroups.length + openFieldCards.length;

  /// Get the modes that have an open conflict.
  Set<OcptWorkspaceMode> get modesWithOpenConflicts => {
    for (final group in openGroups) ?group.mode,
    for (final card in openFieldCards) ?card.mode,
  };

  /// Class constructor
  OcptConflictsState({
    required this.groups,
    required this.deviceNames,
    required this.ownDeviceId,
    required this.isReadOnly,
    required this.isAllModes,
    required this.latestForeignAuthorIds,
    required this.notice,
    required this.noticeEpoch,
    required this.tabRequestEpoch,
    required this.localDecisionEpoch,
    this.fieldCards = const [],
    this.journal = const [],
    this.fieldContext = const OcptFieldConflictContext.empty(),
    this.isJournalExpanded = false,
    this.readFingerprint = '',
    this.confirmation,
    this.confirmationEpoch = 0,
  }) : openGroups = _openOf(groups),
       resolvedGroups = _resolvedOf(groups),
       openFieldCards = [
         for (final card in fieldCards)
           if (card.isOpen) card,
       ],
       resolvedFieldCards = _resolvedFieldCardsOf(fieldCards),
       _openByObject = _openIndex(fieldCards, (card) => ocptPlaceKey(card.tableName, card.rowId)),
       _openByColumn = _openIndex(
         fieldCards,
         (card) => '${ocptPlaceKey(card.tableName, card.rowId)}/${card.columnName}',
       ),
       _openWithin = ocptConflictRollUp(fieldCards, fieldContext.places);

  /// Create the state of a project with no conflict read yet.
  const OcptConflictsState.init()
    : groups = const [],
      deviceNames = const {},
      ownDeviceId = '',
      isReadOnly = false,
      isAllModes = false,
      latestForeignAuthorIds = const {},
      notice = null,
      noticeEpoch = 0,
      tabRequestEpoch = 0,
      localDecisionEpoch = 0,
      confirmation = null,
      confirmationEpoch = 0,
      fieldCards = const [],
      journal = const [],
      fieldContext = const OcptFieldConflictContext.empty(),
      isJournalExpanded = false,
      readFingerprint = '',
      openGroups = const [],
      resolvedGroups = const [],
      openFieldCards = const [],
      resolvedFieldCards = const [],
      _openByObject = const {},
      _openByColumn = const {},
      _openWithin = const {};

  /// Get how many cards of [mode] wait for a decision.
  int openCountOf(OcptWorkspaceMode mode) =>
      openGroups.where((group) => group.mode == mode).length +
      openFieldCards.where((card) => card.mode == mode).length;

  /// Get the open cards about the object [rowId] of the table [tableName] (its SQL name), whatever
  /// the column, or about its column [columnName] (as a stamp spells it) when it is given.
  ///
  /// Answered from an index built once per state, so a row of a list may ask on every build.
  List<OcptFieldConflictCard> openFor(String tableName, String rowId, [String? columnName]) =>
      (columnName == null
          ? _openByObject[ocptPlaceKey(tableName, rowId)]
          : _openByColumn['${ocptPlaceKey(tableName, rowId)}/$columnName']) ??
      const [];

  /// Get the open cards about the object [rowId] of the table [tableName] or about anything it
  /// contains, narrowed to the objects [mode] edits when it is given: what a row of a list showing
  /// that object is marked with.
  ///
  /// Answered from an index built once per state, so a row of a list may ask on every build.
  List<OcptFieldConflictCard> openWithin(
    String tableName,
    String rowId, {
    OcptWorkspaceMode? mode,
  }) {
    final cards = _openWithin[ocptPlaceKey(tableName, rowId)] ?? const [];

    return mode == null
        ? cards
        : [
            for (final card in cards)
              if (card.mode == mode) card,
          ];
  }

  /// Get the open cards about the column [columnName] of the rows of [cardTableName] that sit
  /// under the object [rowId] of [tableName]: what tints a field whose row has no id of its own
  /// on screen (a sequence's breakdown notes).
  List<OcptFieldConflictCard> openWithinColumn(
    String tableName,
    String rowId, {
    required String cardTableName,
    required String columnName,
  }) => [
    for (final card in openWithin(tableName, rowId))
      if (card.tableName == cardTableName && card.columnName == columnName) card,
  ];

  /// Get the open cards about the screenplay [screenplayId], or about any when it is null.
  List<OcptConflictGroup> openGroupsOfScreenplay(String? screenplayId) => [
    for (final group in openGroups)
      if (screenplayId == null || group.screenplayId == screenplayId) group,
  ];

  /// {@macro act_flutter_utility.BlocStateForMixin.copyWith}
  @override
  OcptConflictsState copyWith({
    List<OcptConflictGroup>? groups,
    List<OcptFieldConflictCard>? fieldCards,
    List<OcptFieldConflict>? journal,
    OcptFieldConflictContext? fieldContext,
    bool? isJournalExpanded,
    String? readFingerprint,
    Map<String, String>? deviceNames,
    String? ownDeviceId,
    bool? isReadOnly,
    bool? isAllModes,
    Map<String, String>? latestForeignAuthorIds,
    OcptConflictsNotice? notice,
    bool forceNoticeValue = false,
    int? noticeEpoch,
    int? tabRequestEpoch,
    int? localDecisionEpoch,
    OcptConflictsConfirmation? confirmation,
    bool forceConfirmationValue = false,
    int? confirmationEpoch,
  }) => OcptConflictsState(
    groups: groups ?? this.groups,
    fieldCards: fieldCards ?? this.fieldCards,
    journal: journal ?? this.journal,
    fieldContext: fieldContext ?? this.fieldContext,
    isJournalExpanded: isJournalExpanded ?? this.isJournalExpanded,
    readFingerprint: readFingerprint ?? this.readFingerprint,
    deviceNames: deviceNames ?? this.deviceNames,
    ownDeviceId: ownDeviceId ?? this.ownDeviceId,
    isReadOnly: isReadOnly ?? this.isReadOnly,
    isAllModes: isAllModes ?? this.isAllModes,
    latestForeignAuthorIds: latestForeignAuthorIds ?? this.latestForeignAuthorIds,
    notice: notice ?? (forceNoticeValue ? null : this.notice),
    noticeEpoch: noticeEpoch ?? this.noticeEpoch,
    tabRequestEpoch: tabRequestEpoch ?? this.tabRequestEpoch,
    localDecisionEpoch: localDecisionEpoch ?? this.localDecisionEpoch,
    confirmation: confirmation ?? (forceConfirmationValue ? null : this.confirmation),
    confirmationEpoch: confirmationEpoch ?? this.confirmationEpoch,
  );

  /// Get this state with the section of the journal open or closed, and [fieldContext] read for
  /// what that shows.
  OcptConflictsState copyWithJournalExpanded({
    required bool isExpanded,
    required OcptFieldConflictContext fieldContext,
  }) => copyWith(isJournalExpanded: isExpanded, fieldContext: fieldContext);

  /// Get this state showing the conflicts of every mode when [isAllModes], of the active one
  /// otherwise.
  OcptConflictsState copyWithScope({required bool isAllModes}) => copyWith(isAllModes: isAllModes);

  /// Get this state recording that the `Conflicts` tab was asked for once more.
  OcptConflictsState copyWithTabRequested() => copyWith(tabRequestEpoch: tabRequestEpoch + 1);

  /// Get this state recording that this replica wrote a decision.
  OcptConflictsState copyWithLocalDecision() =>
      copyWith(localDecisionEpoch: localDecisionEpoch + 1);

  /// Get this state with its notice told.
  OcptConflictsState copyWithNoticeConsumed() => copyWith(forceNoticeValue: true);

  /// Get this state with the confirmation taken in hand.
  OcptConflictsState copyWithConfirmationConsumed() => copyWith(forceConfirmationValue: true);

  /// Get this state asking the page to confirm [confirmation].
  OcptConflictsState copyWithConfirmation(OcptConflictsConfirmation confirmation) =>
      copyWith(confirmation: confirmation, confirmationEpoch: confirmationEpoch + 1);

  /// Get this state with [notice], a new one.
  OcptConflictsState copyWithNotice(OcptConflictsNotice notice) =>
      copyWith(notice: notice, noticeEpoch: noticeEpoch + 1);

  /// Get this state with what was just read of the project.
  OcptConflictsState copyWithRead({
    required List<OcptConflictGroup> groups,
    required List<OcptFieldConflictCard> fieldCards,
    required List<OcptFieldConflict> journal,
    required OcptFieldConflictContext fieldContext,
    required Map<String, String> deviceNames,
    required String ownDeviceId,
    required Map<String, String> latestForeignAuthorIds,
    required bool isReadOnly,
    required OcptConflictsNotice? notice,
    required String readFingerprint,
  }) => copyWith(
    groups: groups,
    fieldCards: fieldCards,
    journal: journal,
    fieldContext: fieldContext,
    deviceNames: deviceNames,
    ownDeviceId: ownDeviceId,
    latestForeignAuthorIds: latestForeignAuthorIds,
    isReadOnly: isReadOnly,
    notice: notice,
    noticeEpoch: notice == null ? null : noticeEpoch + 1,
    readFingerprint: readFingerprint,
  );

  /// Get the cards of [groups] that wait for a decision.
  static List<OcptConflictGroup> _openOf(List<OcptConflictGroup> groups) => [
    for (final group in groups)
      if (group.isOpen) group,
  ];

  /// Get the cards of [groups] that were decided, latest decision first.
  static List<OcptConflictGroup> _resolvedOf(List<OcptConflictGroup> groups) => [
    for (final group in groups)
      if (!group.isOpen && group.lastDecision != null) group,
  ]..sort((a, b) => b.lastDecision!.decidedAtMs.compareTo(a.lastDecision!.decidedAtMs));

  /// Get the open cards of [cards] by the key [keyOf] gives them.
  static Map<String, List<OcptFieldConflictCard>> _openIndex(
    List<OcptFieldConflictCard> cards,
    String Function(OcptFieldConflictCard card) keyOf,
  ) {
    final index = <String, List<OcptFieldConflictCard>>{};
    for (final card in cards) {
      if (card.isOpen) {
        index.putIfAbsent(keyOf(card), () => []).add(card);
      }
    }

    return index;
  }

  /// Get the cards of [cards] that were decided, latest decision first.
  static List<OcptFieldConflictCard> _resolvedFieldCardsOf(List<OcptFieldConflictCard> cards) => [
    for (final card in cards)
      if (!card.isOpen && card.lastDecision != null) card,
  ]..sort((a, b) => b.lastDecision!.decidedAtMs.compareTo(a.lastDecision!.decidedAtMs));

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    ...super.props,
    groups,
    fieldCards,
    journal,
    fieldContext,
    isJournalExpanded,
    readFingerprint,
    deviceNames,
    ownDeviceId,
    isReadOnly,
    isAllModes,
    latestForeignAuthorIds,
    notice,
    noticeEpoch,
    tabRequestEpoch,
    localDecisionEpoch,
    confirmation,
    confirmationEpoch,
  ];
}
