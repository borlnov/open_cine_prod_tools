// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_allowed_file_extension.dart';

/// Run the tests of [ocptHasAllowedFileExtension].
void main() {
  const allowed = ['jpg', 'jpeg', 'png'];

  group('ocptHasAllowedFileExtension', () {
    test('accepts an extension in the allowed case', () {
      expect(ocptHasAllowedFileExtension('photo.jpg', allowed), isTrue);
    });

    test('accepts an upper-case extension', () {
      expect(ocptHasAllowedFileExtension('P1050262.JPG', allowed), isTrue);
    });

    test('accepts a mixed-case extension', () {
      expect(ocptHasAllowedFileExtension('photo.Jpeg', allowed), isTrue);
      expect(ocptHasAllowedFileExtension('photo.png', ['PNG']), isTrue);
    });

    test('refuses an extension that is not allowed', () {
      expect(ocptHasAllowedFileExtension('photo.tiff', allowed), isFalse);
    });

    test('refuses a name with no extension', () {
      expect(ocptHasAllowedFileExtension('photo', allowed), isFalse);
    });

    test('reads the last extension of a dotted name', () {
      expect(ocptHasAllowedFileExtension('a.b.JPG', allowed), isTrue);
      expect(ocptHasAllowedFileExtension('a.JPG.txt', allowed), isFalse);
    });
  });
}
