// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_readable_file_name.dart';

/// Run the tests of [ocptReadableFileName].
void main() {
  String? nameOf(String label, [String path = 'assets/a/0123456789abcdef.pdf']) =>
      ocptReadableFileName(label: label, localPath: path);

  test('keeps a plain name, with the extension of the file and never of the label', () {
    expect(nameOf('Signed release.pdf'), 'Signed release.pdf');
    expect(nameOf('Signed release.PDF'), 'Signed release.pdf');
    expect(nameOf('Signed release'), 'Signed release.pdf');
    expect(nameOf('release.jpg'), 'release.pdf');
    expect(nameOf('invoice.exe'), 'invoice.exe.pdf');
    expect(nameOf('Décharge de Clara'), 'Décharge de Clara.pdf');
  });

  test('takes out what leads elsewhere or cannot be written', () {
    expect(nameOf('../../etc/passwd'), '_.._etc_passwd.pdf');
    expect(nameOf(r'C:\Windows\system32'), 'C__Windows_system32.pdf');
    expect(nameOf('a<b>c"d|e?f*g'), 'a_b_c_d_e_f_g.pdf');
    expect(nameOf('tab\there\nand\u0000nul'), 'tab_here_and_nul.pdf');
    expect(nameOf('evil\u202Efdp.exe'), 'evil_fdp.exe.pdf');
    expect(nameOf('.hidden'), 'hidden.pdf');
    expect(nameOf('  spaced  . . '), 'spaced.pdf');
  });

  test('never opens a device of Windows', () {
    for (final name in ['CON', 'nul', 'Aux.old', 'com1', 'LPT9 .txt']) {
      expect(nameOf(name), startsWith('_'), reason: name);
    }
    expect(nameOf('console'), 'console.pdf');
  });

  test('keeps a long name short enough for every file system', () {
    final name = nameOf('é' * 500)!;

    expect(utf8.encode(name).length, lessThanOrEqualTo(ocptReadableFileNameMaxBytes));
    expect(name, endsWith('é.pdf'));
  });

  test('answers nothing when no name is left, or the file is of no admitted type', () {
    expect(nameOf(''), isNull);
    expect(nameOf('...'), isNull);
    expect(nameOf('.pdf'), isNull);
    expect(nameOf('release', '/tmp/release.sh'), isNull);
    expect(nameOf('release', ''), isNull);
  });

  test('answers at once for a hostile label', () {
    final label = 'a${' ' * 40000}b';
    final watch = Stopwatch()..start();

    final name = nameOf(label);

    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    expect(name, 'a.pdf');
  });

  test('takes out the characters nobody sees', () {
    for (final code in [
      0x061C,
      0x00AD,
      0x2060,
      0x2064,
      0x206A,
      0x206F,
      0xE0000,
      0xE0041,
      0xE007F,
    ]) {
      expect(nameOf('a${String.fromCharCode(code)}b'), 'a_b.pdf', reason: code.toRadixString(16));
    }
  });
}
