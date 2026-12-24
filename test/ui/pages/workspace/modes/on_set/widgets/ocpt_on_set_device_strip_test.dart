// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_control.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_strip.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_file_number_mark.dart';

/// Mount [child] on a surface of [size], in the on-set theme with [metrics], at [textScale].
Future<void> _mount(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(390, 844),
  OcptOnSetMetrics metrics = OcptOnSetMetrics.touch,
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      locale: const Locale('en', 'GB'),
      theme: ocptOnSetThemeOf(ThemeData(), metrics.scaledBy(textScale)),
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: app!,
      ),
      home: Scaffold(
        body: Padding(padding: const EdgeInsets.all(12), child: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Build a camera strip, every field defaulting to a lens mounted and a verified number.
OcptOnSetDeviceStrip _strip({
  OcptRecordingDeviceKind kind = OcptRecordingDeviceKind.camera,
  OcptElement? cameraBody,
  DateTime Function() clock = DateTime.now,
  VoidCallback? onCameraBodyRequested,
  String lens = '35 mm',
  String plannedLens = '',
  bool isLensGapShown = true,
  String? cardLabel,
  String? reelLabel = 'A003',
  String fileNumber = 'C012',
  bool isVerified = true,
  int microphoneCount = 0,
  VoidCallback? onLensRequested,
  VoidCallback? onNumbersRequested,
}) => OcptOnSetDeviceStrip(
  kind: kind,
  cameraBody: cameraBody,
  clock: clock,
  onCameraBodyRequested: onCameraBodyRequested,
  lens: lens,
  plannedLens: plannedLens,
  isLensGapShown: isLensGapShown,
  cardLabel: cardLabel,
  reelLabel: reelLabel,
  fileNumber: fileNumber,
  isVerified: isVerified,
  microphoneCount: microphoneCount,
  onLensRequested: onLensRequested,
  onNumbersRequested: onNumbersRequested,
);

/// Build a camera element going back at [returnDate].
OcptElement _body({
  String name = 'Alexa Mini',
  DateTime? returnDate,
  int? returnMinute,
  bool isReturned = false,
}) => OcptElement(
  id: 'body',
  category: OcptElementCategory.camera,
  subCategory: '',
  name: name,
  code: 'CAM-1',
  quantity: '',
  sourceKind: OcptElementSourceKind.rented,
  status: OcptElementStatus.toFind,
  ownerPersonId: null,
  ownerNotes: '',
  broughtByPersonId: null,
  storageNotes: '',
  isSecured: false,
  isReadyForShoot: false,
  isReturned: isReturned,
  returnDate: returnDate,
  returnMinute: returnMinute,
  cost: null,
  purposeNotes: '',
  notes: '',
  photoAssetId: null,
  photo: null,
  sceneLinks: const [],
  roleLinks: const [],
);

/// Get the colour the text [words] is painted in.
Color? _colorOf(WidgetTester tester, String words) =>
    tester.widget<Text>(find.text(words)).style?.color;

/// Run the widget tests of the line saying what is mounted on a device.
void main() {
  group('the lens', () {
    testWidgets('is the mounted lens, and is touched to be changed', (tester) async {
      var taps = 0;
      await _mount(tester, _strip(onLensRequested: () => taps++, onNumbersRequested: () {}));

      expect(find.text('35 mm'), findsOneWidget);
      await tester.tap(find.text('35 mm'));
      expect(taps, 1);
    });

    testWidgets('is offered dashed when empty, naming the planned one when there is one', (
      tester,
    ) async {
      await _mount(tester, _strip(lens: '', onLensRequested: () {}, onNumbersRequested: () {}));
      final tr = Tr.current;

      expect(find.text(tr.onSetStripLensEmpty), findsOneWidget);

      await _mount(
        tester,
        _strip(lens: '', plannedLens: '50 mm', onLensRequested: () {}, onNumbersRequested: () {}),
      );

      expect(find.text(tr.onSetStripLensPlanned('50 mm')), findsOneWidget);
      expect(find.text('35 mm'), findsNothing);
    });

    testWidgets('tells the planned lens when a different one is mounted, never when equal', (
      tester,
    ) async {
      await _mount(
        tester,
        _strip(plannedLens: '50 mm', onLensRequested: () {}, onNumbersRequested: () {}),
      );
      final tr = Tr.current;

      expect(find.textContaining(tr.onSetStripLensGap('50 mm')), findsOneWidget);

      await _mount(
        tester,
        _strip(plannedLens: '35MM', onLensRequested: () {}, onNumbersRequested: () {}),
      );
      expect(find.textContaining(tr.onSetStripLensGap('35MM')), findsNothing);

      await _mount(
        tester,
        _strip(
          plannedLens: '50 mm',
          isLensGapShown: false,
          onLensRequested: () {},
          onNumbersRequested: () {},
        ),
      );
      expect(find.textContaining(tr.onSetStripLensGap('50 mm')), findsNothing);
    });
  });

  group('the support', () {
    testWidgets('reads the card, the reel and the number, and opens the sheet when touched', (
      tester,
    ) async {
      var taps = 0;
      await _mount(
        tester,
        _strip(cardLabel: 'Card 2', onLensRequested: () {}, onNumbersRequested: () => taps++),
        size: const Size(600, 800),
      );

      expect(find.textContaining('Card 2 · A003 ·'), findsOneWidget);
      expect(find.byType(OcptFileNumberMark), findsOneWidget);
      expect(find.text('C012'), findsOneWidget);
      await tester.tap(find.text('C012'));
      expect(taps, 1);
    });

    testWidgets('says a number to check by a dashed frame, a question mark and an open lock', (
      tester,
    ) async {
      await _mount(
        tester,
        _strip(isVerified: false, onLensRequested: () {}, onNumbersRequested: () {}),
      );
      final tr = Tr.current;

      expect(find.text('C012 ?'), findsOneWidget);
      expect(find.byIcon(Icons.lock_open), findsOneWidget);
      expect(find.byIcon(Icons.lock), findsNothing);
      expect(find.byTooltip('A003, ${tr.onSetStripNumberToVerify('C012')}'), findsOneWidget);
    });

    testWidgets('says a verified number by a solid frame and a closed lock', (tester) async {
      await _mount(tester, _strip(onLensRequested: () {}, onNumbersRequested: () {}));
      final tr = Tr.current;

      expect(find.text('C012'), findsOneWidget);
      expect(find.byIcon(Icons.lock), findsOneWidget);
      expect(find.byIcon(Icons.lock_open), findsNothing);
      expect(find.byTooltip('A003, ${tr.onSetStripNumberVerified('C012')}'), findsOneWidget);
    });

    testWidgets('names the folder of a recorder and counts its microphones, with no lens', (
      tester,
    ) async {
      await _mount(
        tester,
        _strip(
          kind: OcptRecordingDeviceKind.soundRecorder,
          lens: '',
          reelLabel: '261209',
          fileNumber: '0042',
          isVerified: false,
          microphoneCount: 3,
          onNumbersRequested: () {},
        ),
      );
      final tr = Tr.current;

      expect(find.textContaining(tr.onSetRecorderFolder('261209')), findsOneWidget);
      expect(find.text(tr.onSetMicrophoneCount(3)), findsOneWidget);
      expect(find.byIcon(Icons.camera_outlined), findsNothing);
    });
  });

  group('what is drawn is whole', () {
    /// Tell whether the paragraph drawing [text] was cut to fit.
    bool isCut(WidgetTester tester, String text) {
      final finder = find.byWidgetPredicate(
        (widget) => widget is RichText && widget.text.toPlainText().contains(text),
      );
      expect(finder, findsOneWidget);

      return tester.renderObject<RenderParagraph>(finder).didExceedMaxLines;
    }

    testWidgets('the planned lens of an empty lens', (tester) async {
      await _mount(
        tester,
        _strip(lens: '', plannedLens: '50 mm', onLensRequested: () {}, onNumbersRequested: () {}),
        size: const Size(600, 800),
      );

      expect(isCut(tester, Tr.current.onSetStripLensPlanned('50 mm')), isFalse);
    });

    testWidgets('a mounted lens and the planned one beside it', (tester) async {
      await _mount(
        tester,
        _strip(plannedLens: '50 mm', onLensRequested: () {}, onNumbersRequested: () {}),
        size: const Size(600, 800),
      );

      expect(isCut(tester, '35 mm'), isFalse);
      expect(
        find.textContaining(Tr.current.onSetStripLensGap('50 mm'), findRichText: true),
        findsOneWidget,
      );
    });

    for (final width in [360.0, 390.0, 412.0]) {
      testWidgets('the planned lens words on a $width px phone, with room for the support', (
        tester,
      ) async {
        await _mount(
          tester,
          _strip(
            lens: '',
            plannedLens: '24-70 mm',
            reelLabel: null,
            onLensRequested: () {},
            onNumbersRequested: () {},
          ),
          size: Size(width, 800),
        );

        expect(tester.takeException(), isNull);
        expect(isCut(tester, Tr.current.onSetStripLensPlanned('24-70 mm')), isFalse);
      });

      testWidgets('a mounted lens and its planned one on a $width px phone', (tester) async {
        await _mount(
          tester,
          _strip(
            lens: '24-70 mm',
            plannedLens: '35 mm',
            reelLabel: null,
            onLensRequested: () {},
            onNumbersRequested: () {},
          ),
          size: Size(width, 800),
        );

        expect(tester.takeException(), isNull);
        expect(isCut(tester, '24-70 mm'), isFalse);
      });
    }

    testWidgets('a long mounted lens at a wide width', (tester) async {
      await _mount(
        tester,
        _strip(
          lens: 'Zeiss Master Prime 35 mm T1.3',
          onLensRequested: () {},
          onNumbersRequested: () {},
        ),
        size: const Size(900, 800),
      );

      expect(isCut(tester, 'Zeiss Master Prime 35 mm T1.3'), isFalse);
    });
  });

  group('on a narrow phone', () {
    Future<void> narrow(
      WidgetTester tester, {
      bool isVerified = true,
      double width = 360,
      double textScale = 1.3,
    }) => _mount(
      tester,
      _strip(
        plannedLens: '50 mm',
        cardLabel: 'Card 12',
        isVerified: isVerified,
        onLensRequested: () {},
        onNumbersRequested: () {},
      ),
      size: Size(width, 800),
      textScale: textScale,
    );

    testWidgets('the reel is kept by stacking the lens above, never cut', (tester) async {
      await narrow(tester);

      expect(tester.takeException(), isNull);
      final reel = find.textContaining('A003 ·');
      expect(reel, findsOneWidget);
      expect(tester.renderObject<RenderParagraph>(reel).didExceedMaxLines, isFalse);
    });

    testWidgets('the line does not change shape when the number is verified', (tester) async {
      await narrow(tester, isVerified: false);
      final before = tester.getSize(find.byType(OcptOnSetDeviceStrip));
      final lensBefore = tester.getTopLeft(find.byIcon(Icons.camera_outlined));
      final reelBefore = find.textContaining('A003 ·').evaluate().length;

      await narrow(tester);

      expect(tester.getSize(find.byType(OcptOnSetDeviceStrip)), before);
      expect(tester.getTopLeft(find.byIcon(Icons.camera_outlined)), lensBefore);
      expect(find.textContaining('A003 ·').evaluate().length, reelBefore);
    });

    testWidgets('the tooltip names the card and the reel even when they are not drawn', (
      tester,
    ) async {
      await narrow(tester, width: 140, textScale: 1);
      final tr = Tr.current;

      expect(
        find.byTooltip('Card 12, A003, ${tr.onSetStripNumberVerified('C012')}'),
        findsOneWidget,
      );
    });
  });

  testWidgets('is plain text, with nothing to touch, when its callbacks are withheld', (
    tester,
  ) async {
    await _mount(tester, _strip(cardLabel: 'Card 2'));

    expect(find.text('35 mm'), findsOneWidget);
    expect(find.byType(OcptOnSetControl), findsNothing);
    expect(find.byType(InkWell), findsNothing);
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('holds on a 360 px phone at the text scale $scale with no overflow', (
      tester,
    ) async {
      await _mount(
        tester,
        _strip(
          plannedLens: '50 mm',
          cardLabel: 'Card 12',
          isVerified: false,
          onLensRequested: () {},
          onNumbersRequested: () {},
        ),
        size: const Size(360, 800),
        textScale: scale,
      );

      expect(tester.takeException(), isNull);
      expect(find.byIcon(Icons.lock_open), findsOneWidget);
      expect(find.text('C012 ?'), findsOneWidget);
    });
  }

  testWidgets('holds in a column too narrow for the number beside the lens', (tester) async {
    await _mount(
      tester,
      SizedBox(
        width: 140,
        child: _strip(
          cardLabel: 'Card 12',
          isVerified: false,
          onLensRequested: () {},
          onNumbersRequested: () {},
        ),
      ),
      size: const Size(360, 800),
    );

    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.lock_open), findsOneWidget);
  });

  testWidgets('uses the pointer heights under the pointer metrics', (tester) async {
    await _mount(
      tester,
      _strip(onLensRequested: () {}, onNumbersRequested: () {}),
      metrics: OcptOnSetMetrics.pointer,
      size: const Size(900, 700),
    );

    expect(tester.getSize(find.byType(OcptOnSetDeviceStrip)).height, 28);
  });

  group('the body', () {
    final now = DateTime(2026, 3, 12, 14);

    Future<void> mountBody(
      WidgetTester tester,
      OcptElement? body, {
      DateTime? at,
      Size size = const Size(390, 844),
      VoidCallback? onCameraBodyRequested,
    }) => _mount(
      tester,
      _strip(
        cameraBody: body,
        clock: () => at ?? now,
        onCameraBodyRequested: onCameraBodyRequested ?? () {},
        onLensRequested: () {},
        onNumbersRequested: () {},
      ),
      size: size,
    );

    testWidgets('is offered dashed while none is mounted, and is touched to choose one', (
      tester,
    ) async {
      var taps = 0;
      await mountBody(tester, null, onCameraBodyRequested: () => taps++);

      final control = tester.widget<OcptOnSetControl>(
        find.ancestor(of: find.text('Body…'), matching: find.byType(OcptOnSetControl)),
      );
      expect(control.look, OcptOnSetControlLook.dashed);
      await tester.tap(find.text('Body…'));
      expect(taps, 1);
    });

    testWidgets('reads its name alone while nothing has to go back today', (tester) async {
      await mountBody(tester, _body(returnDate: DateTime(2026, 3, 13)));

      expect(find.text('Alexa Mini'), findsOneWidget);
      expect(find.textContaining('return'), findsNothing);
    });

    testWidgets('is amber before the hour it goes back, red after it', (tester) async {
      final body = _body(returnDate: DateTime(2026, 3, 12), returnMinute: 18 * 60);
      await mountBody(tester, body);

      final context = tester.element(find.byType(OcptOnSetDeviceStrip));
      expect(_colorOf(tester, ' · return 18:00'), ocptWarningColor(context));

      await mountBody(tester, body, at: DateTime(2026, 3, 12, 18, 1));
      expect(find.text(' · return 18:00'), findsNothing);
      expect(_colorOf(tester, ' · return overdue'), Theme.of(context).colorScheme.error);
    });

    testWidgets('says today with no hour, and returned once marked so', (tester) async {
      await mountBody(tester, _body(returnDate: DateTime(2026, 3, 12)));
      expect(find.text(' · return today'), findsOneWidget);

      await mountBody(tester, _body(returnDate: DateTime(2026, 3, 12), isReturned: true));
      final context = tester.element(find.byType(OcptOnSetDeviceStrip));
      expect(_colorOf(tester, ' · returned'), ocptWarningColor(context));
    });

    testWidgets('cuts a long name on a narrow line, and never the reel nor the number', (
      tester,
    ) async {
      await mountBody(
        tester,
        _body(
          name: 'ARRI Alexa Mini LF with the whole shoulder kit',
          returnDate: DateTime(2026, 3, 11),
        ),
        size: const Size(320, 700),
      );

      expect(tester.takeException(), isNull);
      expect(find.text(' · return overdue'), findsOneWidget);
      expect(find.textContaining('A003 ·'), findsOneWidget);
      expect(find.text('C012'), findsOneWidget);
    });

    testWidgets('sits on one line with the rest when the three fit', (tester) async {
      await mountBody(tester, _body(), size: const Size(900, 700));

      expect(tester.getCenter(find.text('Alexa Mini')).dy, tester.getCenter(find.text('C012')).dy);

      await mountBody(tester, _body(), size: const Size(390, 700));
      expect(
        tester.getCenter(find.text('Alexa Mini')).dy,
        lessThan(tester.getCenter(find.text('C012')).dy),
      );
    });

    testWidgets('is shown as plain words when it cannot be chosen', (tester) async {
      await _mount(tester, _strip(cameraBody: _body()));

      expect(find.text('Alexa Mini'), findsOneWidget);
      expect(find.byType(OcptOnSetControl), findsNothing);
    });

    testWidgets('has no control on a sound recorder', (tester) async {
      await _mount(
        tester,
        _strip(kind: OcptRecordingDeviceKind.soundRecorder, onNumbersRequested: () {}),
      );

      expect(find.byIcon(Icons.videocam_outlined), findsNothing);
      expect(find.text('Body…'), findsNothing);
    });
  });
}
