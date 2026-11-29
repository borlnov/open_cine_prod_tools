// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_decisions.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';

/// An [OcptConflictsBloc] that reads no project and handles no event: a test seeds its state with
/// [seed] and reads the events the widgets sent from [events].
class StubConflictsBloc extends OcptConflictsBloc {
  /// The events the widgets sent, oldest first.
  final List<BlocEventForMixin> events = [];

  /// Class constructor
  StubConflictsBloc();

  /// Show [next] to the widgets.
  void seed(OcptConflictsState next) => emit(next);

  /// Record [event] instead of handling it.
  @override
  void add(BlocEventForMixin event) {
    if (event is OcptConflictsEvent) {
      events.add(event);
    } else {
      super.add(event);
    }
  }
}

/// Build the open conflict card [id] about a passage of the screenplay.
OcptConflictGroup testConflictGroup({
  String id = 'conflict-1',
  OcptSyncConflictKind kind = OcptSyncConflictKind.screenplayHunk,
  String winnerText = 'Marc enters without a word.',
  String loserText = 'Marc hesitates, then enters.',
  String contextBefore = 'before',
  String contextAfter = 'after',
  String winnerDeviceId = 'device-julie',
  String loserDeviceId = 'device-own',
  bool canTakeOther = true,
  List<OcptConflictDecision> decisions = const [],
  OcptWorkspaceMode? mode = OcptWorkspaceMode.screenplay,
  int sceneNumber = 4,
  String? gapText,
}) => OcptConflictGroup(
  rowIds: [id],
  kind: kind,
  targetTableName: 'screenplays',
  rowId: 'screenplay-1',
  columnName: '',
  screenplayId: 'screenplay-1',
  startLine: 3,
  baseText: 'Marc.',
  winnerText: winnerText,
  loserText: loserText,
  contextBefore: contextBefore,
  contextAfter: contextAfter,
  winnerDeviceId: winnerDeviceId,
  loserDeviceId: loserDeviceId,
  detectedAt: DateTime.now().subtract(const Duration(minutes: 12)),
  decisions: decisions,
  verdict: ocptConflictVerdict(decisions),
  canTakeOther: canTakeOther,
  gapText: gapText,
  mode: mode,
  sceneNumber: sceneNumber,
  sceneHeading: 'INT. GARAGE - NIGHT',
);

/// Build the decision [choice] of [deviceId], made [minutesAgo] minutes ago, knowing [known].
OcptConflictDecision testDecision({
  OcptConflictChoice choice = OcptConflictChoice.keep,
  String deviceId = 'device-julie',
  int minutesAgo = 3,
  String outcomeText = 'Marc enters without a word.',
  String discardedText = 'Marc hesitates, then enters.',
  Iterable<OcptConflictDecision> known = const [],
}) => OcptConflictDecision(
  id: 'decision-$deviceId-$outcomeText',
  conflictId: 'conflict-1',
  choice: choice,
  outcomeText: outcomeText,
  outcomeDigest: outcomeText,
  discardedText: discardedText,
  deviceId: deviceId,
  decidedAtMs: DateTime.now()
      .subtract(Duration(minutes: minutesAgo))
      .toUtc()
      .millisecondsSinceEpoch,
  revisionId: '',
  replacedIds: ocptReplacedIdsFor(known),
);

/// Build the state of a project holding [groups], this device being `device-own`.
OcptConflictsState testConflictsState({
  List<OcptConflictGroup> groups = const [],
  Map<String, String> names = const {'device-julie': 'Julie'},
  bool isReadOnly = false,
  bool isAllModes = false,
}) => OcptConflictsState(
  groups: groups,
  deviceNames: names,
  ownDeviceId: 'device-own',
  isReadOnly: isReadOnly,
  isAllModes: isAllModes,
  latestForeignAuthorIds: const {},
  notice: null,
  noticeEpoch: 0,
  tabRequestEpoch: 0,
  localDecisionEpoch: 0,
);

/// Mount [child] in a localized app, under [bloc] when there is one.
Widget wrapWithConflicts(Widget child, {StubConflictsBloc? bloc, double width = 420}) {
  final app = MaterialApp(
    localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
    supportedLocales: Tr.delegate.supportedLocales,
    home: Scaffold(
      body: SizedBox(width: width, height: 700, child: child),
    ),
  );

  return bloc == null ? app : BlocProvider<OcptConflictsBloc>.value(value: bloc, child: app);
}
