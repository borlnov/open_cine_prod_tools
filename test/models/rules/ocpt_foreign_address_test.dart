// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_foreign_address.dart';
import 'package:path/path.dart' as p;

/// The folder of a project on a disk of a Windows computer.
const _disk = r'C:\Users\ana\Films';

/// The folder of a project on a share of a Windows network.
const _share = r'\\nas\films\ana';

/// Run the tests of [ocptForeignAddressWithin].
void main() {
  group('on Windows', () {
    // A Windows computer has a current folder on a disk, which a path with no drive is read from.
    final windows = p.Context(style: p.Style.windows, current: r'C:\Work');
    const cases = <(String, String, String?)>[
      (_disk, r'C:\Users\ana\Films\x.pdf', r'C:\Users\ana\Films\x.pdf'),
      (_disk, 'C:/Users/ana/Films/sub/../x.pdf', r'C:\Users\ana\Films\x.pdf'),
      (_disk, r'c:\users\ANA\films\x.pdf', r'c:\users\ANA\films\x.pdf'),
      (_disk, '//Users/ana/Films/x.pdf', null),
      (_disk, r'/\Users\ana\Films\x.pdf', null),
      (_disk, r'\/Users\ana\Films\x.pdf', null),
      (_disk, r'\\Users\ana\Films\x.pdf', null),
      (_disk, r'\Users\ana\Films\x.pdf', null),
      (_disk, '/Users/ana/Films/x.pdf', null),
      (_disk, 'C:x.pdf', null),
      (_disk, r'Users\ana\Films\x.pdf', null),
      (_disk, r'\\?\C:\Users\ana\Films\x.pdf', null),
      (_disk, r'\\.\C:\Users\ana\Films\x.pdf', null),
      (_disk, r'C:\Users\ana\Films\..\x.pdf', null),
      (_disk, r'D:\Users\ana\Films\x.pdf', null),
      (_share, r'\\nas\films\ana\x.pdf', r'\\nas\films\ana\x.pdf'),
      (_share, '//nas/films/ana/x.pdf', r'\\nas\films\ana\x.pdf'),
      (_share, r'\\evil\films\ana\x.pdf', null),
      (_share, r'\\nas\other\ana\x.pdf', null),
      (_share, r'\\?\UNC\nas\films\ana\x.pdf', null),
      (_share, r'\nas\films\ana\x.pdf', null),
      (r'\\?\C:\Users\ana', r'\\?\C:\Users\ana\x.pdf', null),
    ];

    for (final (folder, address, expected) in cases) {
      test('$address in $folder gives $expected', () {
        expect(
          ocptForeignAddressWithin(address: address, folders: [folder], context: windows),
          expected,
        );
      });
    }
  });

  group('elsewhere', () {
    String? within(String address) =>
        ocptForeignAddressWithin(address: address, folders: ['/home/ana/films'], context: p.posix);

    test('an address inside the folder is given in its normalized form', () {
      expect(within('/home/ana/films/sub/../x.pdf'), '/home/ana/films/x.pdf');
    });

    test('an address outside it or not absolute is refused', () {
      expect(within('/home/ana/films/../x.pdf'), isNull);
      expect(within('films/x.pdf'), isNull);
    });
  });
}
