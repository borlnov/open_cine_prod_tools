// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_object_reveal_host.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_reveal_anchor.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_reveal_scroll_target.dart';

/// The number of rows of the list under test.
const _rowCount = 500;

/// Build the request revealing row [index].
OcptObjectRevealRequest _requestFor(int index) => OcptObjectRevealRequest(
  request: OcptConflictGoToRequest(tableName: 'shots', rowId: 'r$index', conflictId: 'c$index'),
);

/// The height of row [index]: rows of three sizes, so no estimate is exact.
double _heightOf(int index) => switch (index % 3) {
  0 => 40,
  1 => 64,
  _ => 90,
};

/// Mount a lazy list of [_rowCount] rows under a host handing over [request].
Widget _wrap({OcptObjectRevealRequest? request, int rowCount = _rowCount}) => MaterialApp(
  home: Scaffold(
    body: OcptObjectRevealHost(
      request: request,
      isReady: true,
      onReveal: (_) {},
      child: OcptRevealScrollTarget(
        indexOf: (table, id) =>
            table == 'shots' && id.startsWith('r') ? int.tryParse(id.substring(1)) : null,
        builder: (context, controller) => ListView.builder(
          controller: controller,
          itemCount: rowCount,
          itemBuilder: (context, index) => SizedBox(
            key: ValueKey('row$index'),
            height: _heightOf(index),
            child: Text('row $index'),
          ),
        ),
      ),
    ),
  ),
);

/// Get the scroll offset of the list.
double _offset(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;

/// Tell whether row [index] is wholly inside the viewport.
bool _isInView(WidgetTester tester, int index) {
  final finder = find.byKey(ValueKey('row$index'));
  if (finder.evaluate().isEmpty) {
    return false;
  }
  final rect = tester.getRect(finder);
  final viewport = tester.getRect(find.byType(Scrollable).first);

  return rect.top >= viewport.top - 0.5 && rect.bottom <= viewport.bottom + 0.5;
}

/// Run the tests of the scroll to a revealed object.
void main() {
  testWidgets('scrolls to the 400th of 500 rows although it is not built', (tester) async {
    await tester.pumpWidget(_wrap());
    expect(find.byKey(const ValueKey('row399')), findsNothing);

    await tester.pumpWidget(_wrap(request: _requestFor(399)));
    await tester.pumpAndSettle();

    expect(_isInView(tester, 399), isTrue);
    await tester.pump(OcptObjectRevealHost.ticketLifetime);
  });

  testWidgets('does not move a list whose row is already in view', (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pumpWidget(_wrap(request: _requestFor(2)));
    await tester.pumpAndSettle();

    expect(_offset(tester), 0);
    await tester.pump(OcptObjectRevealHost.ticketLifetime);
  });

  testWidgets('reaches the last row and a row above the current offset', (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pumpWidget(_wrap(request: _requestFor(_rowCount - 1)));
    await tester.pumpAndSettle();
    expect(_isInView(tester, _rowCount - 1), isTrue);
    await tester.pump(OcptObjectRevealHost.ticketLifetime);

    await tester.pumpWidget(_wrap(request: _requestFor(120)));
    await tester.pumpAndSettle();
    expect(_isInView(tester, 120), isTrue);
    await tester.pump(OcptObjectRevealHost.ticketLifetime);
  });

  testWidgets('takes a request once and leaves the user scrolling alone', (tester) async {
    final request = _requestFor(399);
    await tester.pumpWidget(_wrap());
    await tester.pumpWidget(_wrap(request: request));
    await tester.pumpAndSettle();
    expect(_isInView(tester, 399), isTrue);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, 300));
    await tester.pumpAndSettle();
    final scrolled = _offset(tester);

    // A peer's write reloads the list: the same rows, rebuilt.
    await tester.pumpWidget(_wrap(request: request));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_wrap(request: request, rowCount: _rowCount + 1));
    await tester.pumpAndSettle();

    expect(_offset(tester), scrolled);
    await tester.pump(OcptObjectRevealHost.ticketLifetime);
  });

  testWidgets('does not scroll once the ticket expired', (tester) async {
    final request = _requestFor(10);
    await tester.pumpWidget(_wrap());
    await tester.pumpWidget(_wrap(request: request));
    await tester.pumpAndSettle();
    await tester.pump(OcptObjectRevealHost.ticketLifetime + const Duration(seconds: 1));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
    await tester.pumpAndSettle();
    final scrolled = _offset(tester);
    await tester.pumpWidget(_wrap(request: request, rowCount: _rowCount + 1));
    await tester.pumpAndSettle();

    expect(_offset(tester), scrolled);
  });

  testWidgets('falls back to the nearest container the list shows', (tester) async {
    await tester.pumpWidget(_wrap());
    const request = OcptObjectRevealRequest(
      request: OcptConflictGoToRequest(
        tableName: 'storyboard_panels',
        rowId: 'p1',
        conflictId: 'c',
        steps: [
          OcptPlaceStep(tableName: 'shots', rowId: 'r300'),
          OcptPlaceStep(tableName: 'storyboard_panels', rowId: 'p1'),
        ],
      ),
    );
    await tester.pumpWidget(_wrap(request: request));
    await tester.pumpAndSettle();

    expect(_isInView(tester, 300), isTrue);
    await tester.pump(OcptObjectRevealHost.ticketLifetime);
  });

  testWidgets('scrolls to an anchor of a list that builds everything', (tester) async {
    Widget wrap(OcptObjectRevealRequest? request) => MaterialApp(
      home: Scaffold(
        body: OcptObjectRevealHost(
          request: request,
          isReady: true,
          onReveal: (_) {},
          child: OcptRevealScrollTarget(
            builder: (context, controller) => SingleChildScrollView(
              controller: controller,
              child: Column(
                children: [
                  for (var index = 0; index < 100; index++)
                    OcptRevealAnchor(
                      tableName: 'shots',
                      rowId: 'r$index',
                      child: SizedBox(
                        key: ValueKey('row$index'),
                        height: 50,
                        child: Text('$index'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(wrap(null));
    await tester.pumpWidget(wrap(_requestFor(90)));
    await tester.pumpAndSettle();

    expect(_isInView(tester, 90), isTrue);
    await tester.pump(OcptObjectRevealHost.ticketLifetime);
  });
}
