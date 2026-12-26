// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_popup_dialog.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_popup_sheet.dart';

import 'ocpt_popup_dialog_test_doubles.dart';

/// Run the tests of [OcptPopupDialog].
void main() {
  late PoppingRouterManager router;
  late List<String?> answers;

  setUpAll(() => OcptGlobalManager.instance);

  setUp(() async {
    router = await registerPoppingRouter();
    answers = [];
  });

  Future<void> open(WidgetTester tester, Size size) => openFromButton(
    tester,
    size: size,
    router: router,
    onPressed: (context) async => answers.add(
      await ocptShowPopupDialog<String>(context, builder: (context) => const _Picker()),
    ),
  );

  for (final (name, keyboard, bottom) in const [
    ('closed', 0.0, 844.0 - 48),
    ('open', 336.0, 844.0 - 336),
  ]) {
    testWidgets('an overlay sheet counts the system bar once, keyboard $name', (tester) async {
      setWindow(tester, phoneSize);
      tester.view.viewPadding = const FakeViewPadding(bottom: 48);
      tester.view.padding = FakeViewPadding(bottom: keyboard == 0 ? 48 : 0);
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      final portal = OverlayPortalController();
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => SafeArea(child: child!),
          home: Scaffold(
            body: OverlayPortal(
              controller: portal,
              overlayChildBuilder: (context) => OcptPopupSheet(
                isOverlay: true,
                onClose: () {},
                child: const SizedBox(key: ValueKey('content'), height: 100),
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      portal.show();
      await tester.pumpAndSettle();

      final sheet = tester.getRect(find.byKey(const ValueKey('popup-sheet')));
      expect(sheet.bottom, bottom);
      expect(tester.getRect(find.byKey(const ValueKey('content'))).bottom, bottom);
    });
  }

  testWidgets('is an alert dialog on a wide window', (tester) async {
    await open(tester, desktopSize);

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.byType(OcptPopupSheet), findsNothing);
    expect(find.text('Title'), findsOneWidget);
  });

  testWidgets('is a sheet at the bottom of a phone, with the same content', (tester) async {
    await open(tester, phoneSize);

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Title'), findsOneWidget);
    expect(find.text('row'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    final sheet = tester.getRect(find.byKey(const ValueKey('popup-sheet')));
    expect(sheet.bottom, phoneSize.height);
    expect(sheet.width, phoneSize.width);
    expect(sheet.height, lessThanOrEqualTo(phoneSize.height * 0.85));
  });

  testWidgets('answers what was picked', (tester) async {
    await open(tester, phoneSize);
    await tester.tap(find.text('row'));
    await tester.pumpAndSettle();

    expect(answers, ['row']);
  });

  testWidgets('answers null when the scrim is tapped', (tester) async {
    await open(tester, phoneSize);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    expect(answers, [null]);
  });

  testWidgets('answers null when dragged down by its title', (tester) async {
    await open(tester, phoneSize);
    await tester.drag(find.text('Title'), const Offset(0, 120));
    await tester.pumpAndSettle();

    expect(answers, [null]);
  });

  testWidgets('answers null on the system back', (tester) async {
    await open(tester, phoneSize);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(answers, [null]);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('rises above the keyboard, counted once', (tester) async {
    await open(tester, phoneSize);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();

    final sheet = tester.getRect(find.byKey(const ValueKey('popup-sheet')));
    expect(sheet.bottom, phoneSize.height - 300);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps the text typed across the phone width', (tester) async {
    await open(tester, phoneSize);
    await tester.enterText(find.byType(TextField), 'typed');

    setWindow(tester, const Size(844, 390));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('typed'), findsOneWidget);

    setWindow(tester, phoneSize);
    await tester.pumpAndSettle();
    expect(find.byType(OcptPopupSheet), findsOneWidget);
    expect(find.text('typed'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

/// A picker holding a field and one row.
class _Picker extends StatefulWidget {
  /// Class constructor
  const _Picker();

  /// Create the state holding the field.
  @override
  State<_Picker> createState() => _PickerState();
}

/// The state of [_Picker].
class _PickerState extends State<_Picker> {
  /// The controller of the field.
  final _controller = TextEditingController();

  /// Build the picker.
  @override
  Widget build(BuildContext context) => OcptPopupDialog(
    title: const Text('Title'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(controller: _controller),
        ListTile(title: const Text('row'), onTap: () => Navigator.of(context).pop('row')),
      ],
    ),
    actions: [TextButton(onPressed: () {}, child: const Text('Cancel'))],
  );

  /// Release the controller.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
