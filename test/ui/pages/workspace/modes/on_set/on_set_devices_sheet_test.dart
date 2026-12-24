// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_devices_line.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_devices_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_new_reel_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shift_sheet.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_file_number_mark.dart';

/// The cameras of the take: the camera A.
const _cameraDevices = [
  OcptRecordingDevice(
    id: 'd-a',
    kind: OcptRecordingDeviceKind.camera,
    label: 'A',
    numbering: OcptFileNumbering.sequential,
    sortKey: 'a0',
  ),
];

/// The media of a take with one verified camera A on the reel A003.
final _media = OcptOnSetMedia(
  devices: _cameraDevices,
  loads: [OcptMediaLoad(id: 'l1', deviceId: 'd-a', label: 'A003', mountedAt: DateTime.utc(2026))],
  lines: const [
    OcptTakeMedia(
      id: 'm1',
      takeId: 't1',
      deviceId: 'd-a',
      loadId: 'l1',
      fileNumber: 'C012',
      lens: '',
      elementId: null,
      isVerified: true,
      verdict: OcptTakeVerdict.good,
    ),
  ],
);

/// The media of a take with the camera A of [_media] and a recorder `Son`, each with a line.
final _mediaWithRecorder = OcptOnSetMedia(
  devices: const [
    ..._cameraDevices,
    OcptRecordingDevice(
      id: 'd-s',
      kind: OcptRecordingDeviceKind.soundRecorder,
      label: 'Son',
      numbering: OcptFileNumbering.sequential,
      sortKey: 'a1',
    ),
  ],
  loads: _media.loads,
  lines: [
    ..._media.lines,
    const OcptTakeMedia(
      id: 'm2',
      takeId: 't1',
      deviceId: 'd-s',
      loadId: null,
      fileNumber: '0042',
      lens: '',
      elementId: null,
      isVerified: false,
      verdict: OcptTakeVerdict.undecided,
    ),
  ],
);

/// Build the sheet of the take `t1` over [media], narrowed to [scope], with every gesture offered.
OcptOnSetDevicesSheet _sheet({
  required OcptOnSetMedia media,
  OcptRecordingDeviceKind? scope,
  bool hasSound = true,
  VoidCallback? onScopeWidened,
}) => OcptOnSetDevicesSheet(
  takeNumber: 4,
  takeId: 't1',
  media: media,
  hasSound: hasSound,
  isPlannedWithoutSound: false,
  verificationText: null,
  onNumberLowered: (_) {},
  onNumberRaised: (_) {},
  onNumberTyping: (_) {},
  onLockPressed: (_) {},
  onOpinionSelected: (_, _) {},
  onSoundChanged: (_) {},
  onNewReelRequested: (_) {},
  onNumberingRequested: (_) {},
  onMicrophonesRequested: (_) {},
  onLensRequested: (_) {},
  onRenameRequested: (_) {},
  onRemoveRequested: (_) {},
  onAddDeviceRequested: () {},
  onVerificationUndone: () {},
  onClosed: () {},
  scope: scope,
  onScopeWidened: onScopeWidened,
);

/// Mount [child] on a phone surface, in the on-set theme.
Future<void> _mount(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      locale: const Locale('en', 'GB'),
      theme: ocptOnSetThemeOf(ThemeData(), OcptOnSetMetrics.touch),
      home: Scaffold(body: child),
    ),
  );
  await tester.pumpAndSettle();
}

/// Run the widget tests of the sheet of the devices of a take.
void main() {
  testWidgets('a verified line shows its closed lock, and a read-only sheet withholds everything', (
    tester,
  ) async {
    await _mount(
      tester,
      OcptOnSetDevicesSheet(
        takeNumber: 4,
        takeId: 't1',
        media: _media,
        hasSound: true,
        isPlannedWithoutSound: false,
        verificationText: null,
        onNumberLowered: null,
        onNumberRaised: null,
        onNumberTyping: null,
        onLockPressed: null,
        onOpinionSelected: null,
        onSoundChanged: null,
        onNewReelRequested: null,
        onNumberingRequested: null,
        onMicrophonesRequested: null,
        onLensRequested: null,
        onRenameRequested: null,
        onRemoveRequested: null,
        onAddDeviceRequested: null,
        onVerificationUndone: null,
        onClosed: () {},
      ),
    );
    final tr = Tr.of(tester.element(find.byType(OcptOnSetDevicesSheet)));

    expect(find.text(tr.onSetDevicesTitle(4)), findsOneWidget);
    expect(find.text(tr.onSetCameraName('A')), findsOneWidget);
    expect(find.text(tr.onSetReelName('A003')), findsOneWidget);
    expect(find.text('C012'), findsOneWidget);
    expect(find.byIcon(Icons.lock), findsOneWidget);
    // Nothing writes: no lock button, no menu, no step, no add button, and the opinions are inert.
    expect(find.byTooltip(tr.onSetFileNumberUnlockTooltip), findsNothing);
    expect(find.byTooltip(tr.onSetDeviceMenuTooltip), findsNothing);
    expect(find.byTooltip(tr.onSetFileNumberMoreTooltip), findsNothing);
    expect(find.text(tr.onSetDevicesAddDevice), findsNothing);
    final good = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, tr.onSetVerdictGood),
    );
    expect(good.onPressed, isNull);
  });

  testWidgets('an unverified line shows its dashed number and keeps every target at 48 to 64', (
    tester,
  ) async {
    final unverified = OcptOnSetMedia(
      devices: _media.devices,
      loads: _media.loads,
      lines: const [
        OcptTakeMedia(
          id: 'm1',
          takeId: 't1',
          deviceId: 'd-a',
          loadId: 'l1',
          fileNumber: 'C012',
          lens: '',
          elementId: null,
          isVerified: false,
          verdict: OcptTakeVerdict.undecided,
        ),
      ],
    );
    await _mount(
      tester,
      OcptOnSetDevicesSheet(
        takeNumber: 4,
        takeId: 't1',
        media: unverified,
        hasSound: true,
        isPlannedWithoutSound: false,
        verificationText: 'Verified',
        onNumberLowered: (_) {},
        onNumberRaised: (_) {},
        onNumberTyping: (_) {},
        onLockPressed: (_) {},
        onOpinionSelected: (_, _) {},
        onSoundChanged: (_) {},
        onNewReelRequested: (_) {},
        onNumberingRequested: (_) {},
        onMicrophonesRequested: (_) {},
        onLensRequested: (_) {},
        onRenameRequested: (_) {},
        onRemoveRequested: (_) {},
        onAddDeviceRequested: () {},
        onVerificationUndone: () {},
        onClosed: () {},
      ),
    );
    final tr = Tr.of(tester.element(find.byType(OcptOnSetDevicesSheet)));

    expect(find.text('C012 ?'), findsOneWidget);
    expect(find.byIcon(Icons.lock_open), findsOneWidget);
    expect(find.text(tr.onSetVerificationUndo), findsOneWidget);
    for (final finder in [
      find.byType(FilledButton),
      find.byType(OutlinedButton),
      find.byType(OcptFileNumberMark),
    ]) {
      for (final element in finder.evaluate()) {
        final height = element.size!.height;
        expect(height, anyOf(48, 56, 64), reason: '$height for ${element.widget}');
      }
    }
  });

  group('a sheet narrowed to one trade', () {
    testWidgets('holds the cameras alone, adds one straight away and ends on the sound row', (
      tester,
    ) async {
      var widened = 0;
      await _mount(
        tester,
        _sheet(
          media: _mediaWithRecorder,
          scope: OcptRecordingDeviceKind.camera,
          onScopeWidened: () => widened++,
        ),
      );
      final tr = Tr.of(tester.element(find.byType(OcptOnSetDevicesSheet)));

      expect(find.text(tr.onSetCameraName('A')), findsOneWidget);
      expect(find.text('Son'), findsNothing);
      expect(find.text(tr.onSetSoundWith), findsNothing);
      expect(find.text(tr.onSetDevicesAddCamera), findsOneWidget);
      expect(find.text(tr.onSetDevicesAddDevice), findsNothing);
      await tester.tap(find.text(tr.onSetDevicesOtherSound(1)));
      expect(widened, 1);
    });

    testWidgets('holds the sound control and the recorders alone, and ends on the picture row', (
      tester,
    ) async {
      await _mount(
        tester,
        _sheet(
          media: _mediaWithRecorder,
          scope: OcptRecordingDeviceKind.soundRecorder,
          onScopeWidened: () {},
        ),
      );
      final tr = Tr.of(tester.element(find.byType(OcptOnSetDevicesSheet)));

      expect(find.text(tr.onSetSoundWith), findsOneWidget);
      expect(find.text('Son'), findsWidgets);
      expect(find.text(tr.onSetCameraName('A')), findsNothing);
      expect(find.text(tr.onSetAddRecorderTitle), findsOneWidget);
      expect(find.text(tr.onSetDevicesOtherPicture(1)), findsOneWidget);
    });

    testWidgets('has no row for a trade with nothing to show, unless the take has no sound', (
      tester,
    ) async {
      await _mount(
        tester,
        _sheet(media: _media, scope: OcptRecordingDeviceKind.camera, onScopeWidened: () {}),
      );
      final tr = Tr.of(tester.element(find.byType(OcptOnSetDevicesSheet)));

      expect(find.text(tr.onSetDevicesOtherSound(0)), findsNothing);

      await _mount(
        tester,
        _sheet(
          media: _media,
          scope: OcptRecordingDeviceKind.camera,
          hasSound: false,
          onScopeWidened: () {},
        ),
      );
      expect(find.text(tr.onSetDevicesOtherSound(0)), findsOneWidget);

      await _mount(
        tester,
        _sheet(
          media: _mediaWithRecorder,
          scope: OcptRecordingDeviceKind.soundRecorder,
          onScopeWidened: () {},
        ),
      );
      expect(find.text(tr.onSetDevicesOtherPicture(1)), findsOneWidget);
    });

    testWidgets('is the whole sheet, with no row, when no scope is given', (tester) async {
      await _mount(tester, _sheet(media: _mediaWithRecorder));
      final tr = Tr.of(tester.element(find.byType(OcptOnSetDevicesSheet)));

      expect(find.text(tr.onSetCameraName('A')), findsOneWidget);
      expect(find.text('Son'), findsWidgets);
      expect(find.text(tr.onSetSoundWith), findsOneWidget);
      expect(find.text(tr.onSetDevicesAddDevice), findsOneWidget);
      expect(find.text(tr.onSetDevicesOtherSound(1)), findsNothing);
    });
  });

  testWidgets('the new reel sheet steps the label and hands it over', (tester) async {
    String? opened;
    await _mount(
      tester,
      OcptOnSetNewReelSheet(
        cameraLabel: 'A',
        proposedReelLabel: 'A004',
        firstClipNumber: 'C001',
        onConfirmed: (label) => opened = label,
        onClosed: () {},
      ),
    );
    final tr = Tr.of(tester.element(find.byType(OcptOnSetNewReelSheet)));

    expect(find.text(tr.onSetNewReelQuestion('A')), findsOneWidget);
    expect(find.text(tr.onSetNewReelFirstClip('C001')), findsOneWidget);
    await tester.tap(find.byTooltip(tr.onSetNewReelMoreTooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, tr.onSetNewReelAction));

    expect(opened, 'A005');
  });

  testWidgets('the shift sheet asks with the count and answers both ways', (tester) async {
    final answers = <bool>[];
    await _mount(tester, OcptOnSetShiftSheet(laterCount: 3, onAnswered: answers.add));
    final tr = Tr.of(tester.element(find.byType(OcptOnSetShiftSheet)));

    expect(find.text(tr.onSetShiftQuestion(3)), findsOneWidget);
    await tester.tap(find.text(tr.onSetShiftAction));
    await tester.tap(find.text(tr.onSetShiftOnlyThisAction));

    expect(answers, [true, false]);
  });

  testWidgets('the devices line says what is left to verify', (tester) async {
    await _mount(
      tester,
      OcptOnSetDevicesLine(
        deviceLabels: const ['A', 'B'],
        deviceKinds: const [OcptRecordingDeviceKind.camera, OcptRecordingDeviceKind.camera],
        opinions: const [OcptTakeVerdict.good, OcptTakeVerdict.noGood],
        isWithoutSound: false,
        toVerifyCount: 2,
        onPressed: () {},
      ),
    );
    final tr = Tr.of(tester.element(find.byType(OcptOnSetDevicesLine)));

    expect(find.text(tr.onSetDevicesLineToVerify(2)), findsOneWidget);
    expect(tester.getSize(find.byType(OutlinedButton)).height, 64);
  });
}
