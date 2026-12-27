// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_image_format.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_photo_caption.dart';
import 'package:path/path.dart' as p;

/// Run the tests of the rules that resolve and name a file the app owns.
void main() {
  group('ocptAssetLocalPathOf', () {
    test('an absolute path is a reference and comes back as it is', () {
      final absolute = p.join(p.separator, 'photos', 'marc.png');

      expect(ocptAssetLocalPathOf(p.join(p.separator, 'work', 'movie.ocpt'), absolute), absolute);
    });

    test('a relative path is resolved beside the project file', () {
      final project = p.join(p.separator, 'work', 'movie.ocpt');

      expect(
        ocptAssetLocalPathOf(project, 'assets/abc/0123.jpg'),
        p.join(p.separator, 'work', 'assets', 'abc', '0123.jpg'),
      );
    });

    test('an empty path stays empty', () {
      expect(ocptAssetLocalPathOf(p.join(p.separator, 'work', 'movie.ocpt'), ''), '');
    });

    test('a windows absolute path is a reference', () {
      expect(ocptIsOwnedAssetPath(r'C:\photos\marc.png'), isFalse);
      expect(ocptIsOwnedAssetPath('assets/abc/0123.jpg'), isTrue);
      expect(ocptIsOwnedAssetPath(''), isFalse);
    });
  });

  group('what names a file the app owns', () {
    final project = p.join(p.separator, 'work', 'movie.ocpt');
    final valid = [
      'assets/abc/0123456789abcdef.jpg',
      r'assets\abc\0123456789abcdef.jpg',
      'assets/abc/0123456789abcdef.thumb.jpg',
      'assets/5f0c6a0e-9b1d-4c3a-8f57-0d2a1b3c4d5e/0123456789abcdef.jpg',
      'assets/console/nulle.jpg',
      for (final extension in ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'bmp', 'gif'])
        'assets/abc/0123456789abcdef.$extension',
    ];
    const hostile = [
      '',
      '.',
      '..',
      'x.jpg',
      'assets/x.jpg',
      '../secret.txt',
      '../other/x.jpg',
      '../.config/autostart/evil.desktop',
      'assets/../x.jpg',
      r'assets\..\x.jpg',
      'assets/./x.jpg',
      'assets/abc/../x.jpg',
      'assets/abc/def/x.jpg',
      'assets//x.jpg',
      'assets/abc/',
      'assets/abc/.jpg',
      'assets/abc/x.txt',
      'assets/abc/x.jpg.',
      'assets/abc/x.jpg ',
      'assets/abc./x.jpg',
      'assets/abc /x.jpg',
      'assets/a:b/x.jpg',
      'assets/abc/x:y.jpg',
      'assets/a*b/x.jpg',
      'assets/a\nb/x.jpg',
      'assets/a\u0000b/x.jpg',
      'assets/CON/x.jpg',
      'assets/abc/nul.jpg',
      'Assets/abc/x.jpg',
      'other/abc/x.jpg',
      './assets/abc/x.jpg',
      'C:assets/abc/x.jpg',
      'assets/abc/x.exe',
      'assets/abc/x.desktop',
      'assets/abc/x.bat',
      'assets/abc/x',
      'assets/abc/pdf',
      'assets/abc/.pdf',
      'assets/abc/x.PDF',
      'assets/abc/x.Jpg',
      'assets/abc/x.pdf.exe',
    ];

    for (final path in valid) {
      test('${Uri.encodeFull(path)} is owned and resolves beside the project', () {
        expect(ocptIsOwnedAssetPath(path), isTrue);
        expect(
          p.isWithin(p.join(p.separator, 'work', 'assets'), ocptAssetLocalPathOf(project, path)),
          isTrue,
        );
      });
    }

    for (final path in hostile) {
      test('"${Uri.encodeFull(path)}" is not owned and resolves to no file', () {
        expect(ocptIsOwnedAssetPath(path), isFalse);
        expect(ocptAssetLocalPathOf(project, path), '');
        expect(ocptOwnedAssetFolderOfPath(path), isNull);
      });
    }

    test('only a plain id names a folder', () {
      expect(ocptOwnedAssetFolderOfId('asset-1'), 'assets/asset-1');
      for (final id in ['', '.', '..', '../../../out', 'a/b', r'a\b', 'a:b', 'a.', 'a ', 'com1']) {
        expect(ocptOwnedAssetFolderOfId(id), isNull, reason: id);
      }
    });

    test('only a folder of the assets one is resolved for a deletion', () {
      expect(
        ocptOwnedAssetFolderLocalPathOf(project, 'assets/abc'),
        p.join(p.separator, 'work', 'assets', 'abc'),
      );
      for (final folder in ['.', '..', 'assets', 'assets/..', 'assets/a/b', '../other']) {
        expect(ocptOwnedAssetFolderLocalPathOf(project, folder), isNull, reason: folder);
      }
    });
  });

  group('ocptOwnedImageRelativePath', () {
    test('names the file after the asset and the short digest', () {
      final digest = 'a' * 64;

      final path = ocptOwnedImageRelativePath(assetId: 'id-1', contentDigest: digest);

      expect(path, 'assets/id-1/${'a' * ocptOwnedImageShortDigestLength}.jpg');
      expect(
        ocptOwnedImageThumbnailPathOf(path),
        'assets/id-1/${'a' * ocptOwnedImageShortDigestLength}.thumb.jpg',
      );
    });
  });

  group('ocptOwnedDocumentRelativePath', () {
    test('names the file after the asset, the short digest and the extension', () {
      final digest = 'b' * 64;

      final path = ocptOwnedDocumentRelativePath(
        assetId: 'id-1',
        contentDigest: digest,
        extension: 'pdf',
      );

      expect(path, 'assets/id-1/${'b' * ocptOwnedImageShortDigestLength}.pdf');
      expect(ocptIsOwnedAssetPath(path), isTrue);
    });
  });

  group('ocptIsJpeg', () {
    test('reads the first bytes', () {
      expect(ocptIsJpeg(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0])), isTrue);
      expect(ocptIsJpeg(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47])), isFalse);
      expect(ocptIsJpeg(Uint8List(0)), isFalse);
    });
  });

  group('ocptOnSetPhotoCaption', () {
    test('joins the character, the subject and the typed label', () {
      expect(
        ocptOnSetPhotoCaption(characterName: 'Marc', subject: '2B', label: ' left hand '),
        'Marc · 2B · left hand',
      );
    });

    test('leaves out what is empty', () {
      expect(ocptOnSetPhotoCaption(subject: '2B'), '2B');
      expect(ocptOnSetPhotoCaption(characterName: ' '), '');
    });
  });
}
