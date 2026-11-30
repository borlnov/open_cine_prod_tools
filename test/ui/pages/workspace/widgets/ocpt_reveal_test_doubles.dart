// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_object_reveal_host.dart';

/// Build the request revealing the object [rowId] of [tableName].
OcptObjectRevealRequest revealRequestFor(String tableName, String rowId) => OcptObjectRevealRequest(
  request: OcptConflictGoToRequest(tableName: tableName, rowId: rowId, conflictId: 'conflict'),
);

/// Wrap [child] in an app, [width] by [height] logical pixels, under a reveal host handing over
/// [request].
Widget wrapInRevealHost(
  OcptObjectRevealRequest? request,
  Widget child, {
  double width = 300,
  double height = 500,
}) => MaterialApp(
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  home: Scaffold(
    body: SizedBox(
      width: width,
      height: height,
      child: OcptObjectRevealHost(request: request, isReady: true, onReveal: (_) {}, child: child),
    ),
  ),
);

/// Get the innermost vertical scrollable showing [row], or the first vertical one of the tree when
/// [row] is null or not built.
ScrollableState verticalScrollableOf(WidgetTester tester, Finder? row) {
  final Finder candidates;
  if (row != null && row.evaluate().isNotEmpty) {
    candidates = find.ancestor(of: row.first, matching: find.byType(Scrollable));
  } else {
    candidates = find.byType(Scrollable);
  }

  return tester
      .stateList<ScrollableState>(candidates)
      .firstWhere((state) => state.widget.axis == Axis.vertical);
}

/// Get the scroll offset of the vertical scrollable showing [row] (see [verticalScrollableOf]).
double revealOffsetOf(WidgetTester tester, [Finder? row]) =>
    verticalScrollableOf(tester, row).position.pixels;

/// Tell whether [finder] is built and wholly inside the vertical scrollable showing it.
bool isRevealedInView(WidgetTester tester, Finder finder) {
  if (finder.evaluate().isEmpty) {
    return false;
  }
  final rect = tester.getRect(finder.first);
  final viewport = tester.getRect(find.byWidget(verticalScrollableOf(tester, finder).widget));

  return rect.top >= viewport.top - 0.5 && rect.bottom <= viewport.bottom + 0.5;
}

/// Check that the row [rowId] of [tableName] is brought into view by a request, found through
/// [rowFinder], and that the request is not honoured again once the user scrolled and the list was
/// built again. [isLazy] says whether the row is not built before the request (a list that builds
/// everything has it built, but out of view). [pump] mounts the list under a host handing over the
/// request it is given, or none.
Future<void> expectRevealsFarRow(
  WidgetTester tester, {
  required Future<void> Function(OcptObjectRevealRequest? request) pump,
  required String tableName,
  required String rowId,
  required Finder Function() rowFinder,
  bool isLazy = true,
}) async {
  await pump(null);
  if (isLazy) {
    expect(rowFinder(), findsNothing);
  }

  final request = revealRequestFor(tableName, rowId);
  await pump(request);
  await tester.pumpAndSettle();
  expect(isRevealedInView(tester, rowFinder()), isTrue);

  await tester.drag(
    find.byWidget(verticalScrollableOf(tester, rowFinder()).widget),
    const Offset(0, 150),
  );
  await tester.pumpAndSettle();
  final moved = revealOffsetOf(tester, rowFinder());
  await pump(request);
  await tester.pumpAndSettle();
  expect(revealOffsetOf(tester, rowFinder()), moved);
  await tester.pump(OcptObjectRevealHost.ticketLifetime);
}

/// Check that a request for the row [rowId] of [tableName], already in view, leaves the list where
/// it is; [pump] is the one of [expectRevealsFarRow].
Future<void> expectKeepsVisibleRow(
  WidgetTester tester, {
  required Future<void> Function(OcptObjectRevealRequest? request) pump,
  required String tableName,
  required String rowId,
}) async {
  await pump(null);
  await pump(revealRequestFor(tableName, rowId));
  await tester.pumpAndSettle();
  expect(revealOffsetOf(tester), 0);
  await tester.pump(OcptObjectRevealHost.ticketLifetime);
}
