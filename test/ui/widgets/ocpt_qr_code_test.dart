// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_qr_code.dart';

/// Run the tests of [OcptQrCode].
void main() {
  testWidgets("a capture of the code, as saved to a file, holds its modules", (tester) async {
    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: RepaintBoundary(
            key: boundaryKey,
            child: const OcptQrCode(data: "ocpt://join?r=relay&p=project&t=token", size: 140),
          ),
        ),
      ),
    );

    // The picture of the code is decoded asynchronously
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }

    final boundary = boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final pixels = await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData();
      return data!.buffer.asUint32List();
    });

    // Opaque black and opaque white, whatever the byte order of the channels
    expect(pixels, contains(0xFF000000));
    expect(pixels, contains(0xFFFFFFFF));
    expect(boundary.size, const Size.square(156));
  });
}
