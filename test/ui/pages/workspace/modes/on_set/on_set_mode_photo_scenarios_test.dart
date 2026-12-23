// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_photo_pick.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_photo_pick_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_photo_source.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_photo_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_photo_viewer.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_frame.dart';
import 'package:path/path.dart' as p;

import '../../../../../on_set_photo_test_doubles.dart';
import 'on_set_scenarios_test_doubles.dart';

/// The day the mode opens on.
final _day = DateTime(2099, 3);

/// Run the scenarios of the continuity photos, which drive the on-set mode from outside through a
/// real project, a stubbed picker and a real folder beside the project file.
void main() {
  final harness = OnSetScenarioHarness();
  late FakeOnSetPhotoPicker picker;

  setUpAll(harness.setUpAll);
  setUp(() async {
    await harness.setUp();
    picker = FakeOnSetPhotoPicker(
      answer: OcptOnSetPhotoPick(
        status: OcptOnSetPhotoPickStatus.picked,
        bytes: testJpegBytes(),
        isAlreadyReduced: true,
      ),
    );
  });
  tearDown(harness.tearDown);

  File fileOf(OcptAssetRow row) => File(p.joinAll([harness.tempDir.path, ...row.path.split('/')]));

  Future<List<OcptAssetRow>> photoRows() =>
      harness.database.select(harness.database.ocptAssetsTable).get();

  /// Open the continuity view on the first shot of a two-shot day.
  Future<void> openContinuity(WidgetTester tester, {bool isMobile = true}) async {
    final shotIds = await harness.seedShots(2);
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
    await harness.mount(tester, photoPicker: picker, isMobile: isMobile);
    await harness.tap(tester, find.text(harness.trOf(tester).onSetContinuityAccess));
  }

  /// Take a photo through the camera and save it with its defaults.
  Future<void> takeAndSave(WidgetTester tester) async {
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetContinuityPhoto));
    await harness.tap(tester, find.text(tr.onSetPhotoSourceCamera));
    await harness.pumpUntil(tester, () => find.byType(OcptOnSetPhotoSheet).evaluate().isNotEmpty);
    await harness.tap(tester, find.text(tr.onSetPhotoSave));
    await harness.pumpUntil(tester, () => find.byType(OcptOnSetPhotoSheet).evaluate().isEmpty);
  }

  testWidgets('an empty continuity view invites to take a photo', (tester) async {
    await openContinuity(tester);

    expect(find.text(harness.trOf(tester).onSetContinuityEmpty), findsOneWidget);
  });

  testWidgets('a phone asks camera or gallery, then saves the photo about this shot', (
    tester,
  ) async {
    await openContinuity(tester);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.text(tr.onSetContinuityPhoto));
    expect(find.text(tr.onSetPhotoSourceGallery), findsOneWidget);
    await harness.tap(tester, find.text(tr.onSetPhotoSourceCamera));
    await harness.pumpUntil(tester, () => find.byType(OcptOnSetPhotoSheet).evaluate().isNotEmpty);

    expect(picker.asked, [OcptOnSetPhotoSource.camera]);
    expect(find.text(tr.onSetPhotoSheetTitle), findsOneWidget);
    final segments = tester.widget<SegmentedButton<bool>>(find.byType(SegmentedButton<bool>));
    expect(segments.selected, {false});

    await tester.scrollUntilVisible(
      find.byType(TextField),
      100,
      scrollable: find
          .descendant(of: find.byType(OcptOnSetSheetFrame), matching: find.byType(Scrollable))
          .first,
    );
    await tester.enterText(find.byType(TextField), "Scarf");
    await tester.pump();
    await harness.tap(tester, find.text(tr.onSetPhotoSave));
    await harness.pumpUntil(tester, () => find.byType(OcptOnSetPhotoSheet).evaluate().isEmpty);

    final row = (await photoRows()).single;
    expect(row.shotId, isNotNull);
    expect(row.label, "Scarf");
    final image = fileOf(row);
    expect(image.existsSync(), isTrue);
    expect(find.byType(OcptOnSetPhotoSheet), findsNothing);
  });

  testWidgets('a photo not saved yet is dropped only after the confirm dialog', (tester) async {
    await openContinuity(tester);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetContinuityPhoto));
    await harness.tap(tester, find.text(tr.onSetPhotoSourceCamera));
    await harness.pumpUntil(tester, () => find.text(tr.onSetPhotoSave).evaluate().isNotEmpty);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(tr.onSetDiscardDraftTitle), findsOneWidget);
    await harness.tap(tester, find.text(tr.onSetCancelAction));
    expect(find.byType(OcptOnSetPhotoSheet), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await harness.tap(tester, find.text(tr.onSetDiscardDraftAction));
    expect(find.byType(OcptOnSetPhotoSheet), findsNothing);
    expect(await photoRows(), isEmpty);
  });

  testWidgets('a desktop opens the file chooser at once', (tester) async {
    picker.answer = const OcptOnSetPhotoPick.cancelled();
    await openContinuity(tester, isMobile: false);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.text(tr.onSetContinuityPhoto));

    expect(picker.asked, [OcptOnSetPhotoSource.file]);
    expect(find.text(tr.onSetPhotoSourceCamera), findsNothing);
    expect(await photoRows(), isEmpty);
  });

  testWidgets('a cancelled capture writes nothing', (tester) async {
    picker.answer = const OcptOnSetPhotoPick.cancelled();
    await openContinuity(tester);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.text(tr.onSetContinuityPhoto));
    await harness.tap(tester, find.text(tr.onSetPhotoSourceGallery));

    expect(find.byType(OcptOnSetPhotoSheet), findsNothing);
    expect(await photoRows(), isEmpty);
  });

  testWidgets('a file that is not a picture is refused with a notice', (tester) async {
    picker.answer = OcptOnSetPhotoPick(
      status: OcptOnSetPhotoPickStatus.picked,
      bytes: Uint8List.fromList([1, 2, 3, 4]),
    );
    await openContinuity(tester);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetContinuityPhoto));
    await harness.tap(tester, find.text(tr.onSetPhotoSourceGallery));
    await harness.pumpUntil(tester, () => find.byType(SnackBar).evaluate().isNotEmpty);

    expect(find.byType(OcptOnSetPhotoSheet), findsNothing);
    expect(await photoRows(), isEmpty);
  });

  testWidgets('a photo opens full screen and is deleted only after the confirm dialog', (
    tester,
  ) async {
    await openContinuity(tester);
    final tr = harness.trOf(tester);
    await takeAndSave(tester);
    expect(find.byType(Image), findsWidgets);

    await harness.tap(tester, find.byType(Image).first);

    expect(find.byType(OcptOnSetPhotoViewer), findsOneWidget);
    expect(tester.widget<InteractiveViewer>(find.byType(InteractiveViewer)).maxScale, 4);

    // Opened from the continuity view, the viewer goes back to it when closed.
    await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip).last);
    expect(find.byType(OcptOnSetPhotoViewer), findsNothing);
    expect(find.text(tr.onSetContinuityPhoto), findsWidgets);
    await harness.tap(tester, find.byType(Image).first);
    expect(find.byType(OcptOnSetPhotoViewer), findsOneWidget);

    // So it does by the system back and by Escape, neither of which leaves the continuity view.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(OcptOnSetPhotoViewer), findsNothing);
    expect(find.text(tr.onSetContinuityPhoto), findsWidgets);
    await harness.tap(tester, find.byType(Image).first);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(OcptOnSetPhotoViewer), findsNothing);
    expect(find.text(tr.onSetContinuityPhoto), findsWidgets);
    await harness.tap(tester, find.byType(Image).first);

    await harness.tap(tester, find.byTooltip(tr.onSetPhotoDeleteTooltip));
    expect(find.text(tr.onSetDeletePhotoTitle), findsOneWidget);
    await harness.tap(tester, find.text(tr.onSetCancelAction));
    expect((await photoRows()).single.isDeleted, isFalse);

    await harness.tap(tester, find.byTooltip(tr.onSetPhotoDeleteTooltip));
    await harness.tap(tester, find.text(tr.onSetDeleteNoteAction));
    await harness.pumpUntil(tester, () => find.byType(OcptOnSetPhotoViewer).evaluate().isEmpty);

    final row = (await photoRows()).single;
    expect(row.isDeleted, isTrue);
    expect(fileOf(row).existsSync(), isTrue);
  });
}
