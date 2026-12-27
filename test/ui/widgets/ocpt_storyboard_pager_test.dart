// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_annotation.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_page.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_storyboard_annotation_kind.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_annotation_painter.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_pager.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_picture.dart';

/// Build the page [index], with one mark when [isMarked].
OcptStoryboardPage _page(int index, {bool isMarked = false}) => OcptStoryboardPage(
  shotId: "shot",
  shotCode: "1/1",
  rank: index + 1,
  total: 3,
  aspectRatio: 16 / 9,
  panel: OcptStoryboardPanel(
    id: "panel-$index",
    shotId: "shot",
    sortKey: "$index",
    imageAssetId: null,
    imageFiles: null,
    comment: "comment $index",
    annotations: [
      if (isMarked)
        OcptStoryboardAnnotation(
          id: "mark-$index",
          panelId: "panel-$index",
          kind: OcptStoryboardAnnotationKind.movementArrow,
          sortKey: "a",
          x1: 0.1,
          y1: 0.1,
          x2: 0.5,
          y2: 0.5,
          text: "",
        ),
    ],
  ),
);

/// Mount the pager over [pages] on a phone surface, the pages reported going to [log].
Future<void> _mount(
  WidgetTester tester,
  List<OcptStoryboardPage> pages,
  List<int> log, {
  int initialIndex = 0,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      locale: const Locale('en', 'GB'),
      home: Scaffold(
        body: OcptStoryboardPager(pages: pages, initialIndex: initialIndex, onPageChanged: log.add),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Find the chevron going to the page before.
final Finder _previous = find.byIcon(Icons.chevron_left);

/// Find the chevron going to the page after.
final Finder _next = find.byIcon(Icons.chevron_right);

/// Get the transformation of the page shown.
Matrix4 _transform(WidgetTester tester) => tester
    .widget<InteractiveViewer>(find.byType(InteractiveViewer))
    .transformationController!
    .value;

/// Zoom the page shown by spreading two fingers.
Future<void> _zoom(WidgetTester tester) async {
  final centre = tester.getCenter(find.byType(InteractiveViewer));
  final left = await tester.startGesture(centre - const Offset(20, 0), pointer: 1);
  final right = await tester.startGesture(centre + const Offset(20, 0), pointer: 2);
  await tester.pump();
  for (var step = 0; step < 5; step++) {
    await left.moveBy(const Offset(-20, 0));
    await right.moveBy(const Offset(20, 0));
    await tester.pump();
  }
  await left.up();
  await right.up();
  await tester.pumpAndSettle();
}

/// Expect the picture and the comment shown to be those of the page [index].
void _expectShown(WidgetTester tester, int index) {
  final picture = tester.widget<OcptStoryboardPicture>(find.byType(OcptStoryboardPicture));
  expect(picture.panel.id, "panel-$index");
  expect(find.text("comment $index"), findsOneWidget);
}

/// Swipe to the next page.
Future<void> _swipe(WidgetTester tester) async {
  await tester.drag(find.byType(PageView), const Offset(-300, 0));
  await tester.pumpAndSettle();
}

/// Run the widget tests of the pager of a storyboard.
void main() {
  final pages = [_page(0), _page(1), _page(2)];

  testWidgets("a swipe goes to the next page", (tester) async {
    final log = <int>[];
    await _mount(tester, pages, log);

    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();

    expect(log, [1]);
    expect(find.text("comment 1"), findsOneWidget);
  });

  testWidgets("once zoomed, the same drag moves the picture and keeps the page", (tester) async {
    final log = <int>[];
    await _mount(tester, pages, log);
    await _zoom(tester);
    expect(_transform(tester).getMaxScaleOnAxis(), greaterThan(1.5));
    final before = _transform(tester).getTranslation().x;

    await tester.drag(find.byType(InteractiveViewer), const Offset(-300, 0));
    await tester.pumpAndSettle();

    expect(log, isEmpty);
    expect(find.text("comment 0"), findsOneWidget);
    expect(_transform(tester).getTranslation().x, lessThan(before));
  });

  testWidgets("a chevron leaves a zoomed page, and the next one swipes again", (tester) async {
    final log = <int>[];
    await _mount(tester, pages, log);
    await _zoom(tester);

    await tester.tap(_next);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();

    expect(log, [1, 2]);
  });

  testWidgets("each chevron exists only while there is a page on its side", (tester) async {
    final log = <int>[];
    await _mount(tester, pages, log);
    expect(_previous, findsNothing);
    expect(_next, findsOneWidget);

    await tester.tap(_next);
    await tester.pumpAndSettle();
    expect(_previous, findsOneWidget);
    expect(_next, findsOneWidget);

    await tester.tap(_next);
    await tester.pumpAndSettle();
    expect(_previous, findsOneWidget);
    expect(_next, findsNothing);

    await tester.tap(_previous);
    await tester.pumpAndSettle();
    expect(log, [1, 2, 1]);
  });

  testWidgets("a list cut short under the page shown goes to its last page", (tester) async {
    final log = <int>[];
    await _mount(tester, pages, log, initialIndex: 2);

    await _mount(tester, [_page(0)], log, initialIndex: 2);

    expect(tester.takeException(), isNull);
    expect(log, [0]);
    expect(find.text("comment 0"), findsOneWidget);
    expect(_previous, findsNothing);
    expect(_next, findsNothing);
  });

  testWidgets("no page draws nothing", (tester) async {
    await _mount(tester, const [], <int>[]);

    expect(find.byType(PageView), findsNothing);
    expect(_previous, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets("a marked page is drawn in its frame with its marks", (tester) async {
    await _mount(tester, [_page(0, isMarked: true)], <int>[]);

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint && widget.painter is OcptStoryboardAnnotationOverlayPainter,
      ),
      findsOneWidget,
    );
    expect(tester.widget<AspectRatio>(find.byType(AspectRatio)).aspectRatio, 16 / 9);
  });

  testWidgets("a zoomed panel taken away leaves the pages swiping", (tester) async {
    final log = <int>[];
    await _mount(tester, pages, log);
    await _zoom(tester);

    await _mount(tester, [_page(1), _page(2)], log);
    _expectShown(tester, 1);
    await _swipe(tester);

    expect(log, [1]);
    _expectShown(tester, 2);
  });

  testWidgets("a rebuild leaving the panel where it was keeps its zoom", (tester) async {
    final log = <int>[];
    await _mount(tester, pages, log);
    await _zoom(tester);

    await _mount(tester, [...pages], log);

    expect(_transform(tester).getMaxScaleOnAxis(), greaterThan(1.5));
    await _swipe(tester);
    expect(log, isEmpty);
  });

  testWidgets("the panel shown is followed when one before it goes", (tester) async {
    final log = <int>[];
    await _mount(tester, pages, log, initialIndex: 1);

    await _mount(tester, [_page(1), _page(2)], log, initialIndex: 1);

    _expectShown(tester, 1);
    expect(log, [0]);
    expect(_previous, findsNothing);
  });

  testWidgets("the panel shown is followed when one is put before it", (tester) async {
    final log = <int>[];
    await _mount(tester, pages, log, initialIndex: 1);
    await _zoom(tester);

    await _mount(tester, [_page(7), ...pages], log, initialIndex: 1);

    _expectShown(tester, 1);
    expect(log, [2]);
    await _swipe(tester);
    expect(log, [2, 3]);
    _expectShown(tester, 2);
  });

  testWidgets("a panel shown that goes gives its place to the next one", (tester) async {
    final log = <int>[];
    await _mount(tester, pages, log, initialIndex: 1);

    await _mount(tester, [_page(0), _page(2)], log, initialIndex: 1);

    _expectShown(tester, 2);
    expect(log, isEmpty);
  });

  testWidgets("a list emptied then filled again shows one page all over", (tester) async {
    final log = <int>[];
    await _mount(tester, pages, log, initialIndex: 2);

    await _mount(tester, const [], log, initialIndex: 2);
    await _mount(tester, pages, log, initialIndex: 2);

    _expectShown(tester, 2);
    expect(log, isEmpty);
    expect(_previous, findsOneWidget);
    expect(_next, findsNothing);
  });

  testWidgets("a marked panel whose image is missing draws an empty frame", (tester) async {
    await _mount(tester, [_page(0, isMarked: true)], <int>[]);

    expect(
      find.descendant(
        of: find.byType(AspectRatio),
        matching: find.byIcon(Icons.image_not_supported_outlined),
      ),
      findsOneWidget,
    );
  });

  testWidgets("a picture whose file is not there says so", (tester) async {
    await _mount(tester, [_page(0)], <int>[]);

    expect(find.byIcon(Icons.image_not_supported_outlined), findsOneWidget);
    expect(find.text("Image not on this device"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
