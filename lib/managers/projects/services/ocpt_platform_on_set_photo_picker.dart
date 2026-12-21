// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:image_picker/image_picker.dart';
import 'package:open_cine_prod_tools/managers/ocpt_file_selector_extension.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_photo_picker.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_photo_pick.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_photo_spec.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_photo_pick_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_photo_source.dart';

/// The extensions the file chooser of a desktop offers for the picture of a photo.
const _ocptPhotoExtensions = ['jpg', 'jpeg', 'png', 'webp', 'bmp', 'gif'];

/// The label of the kind of file the chooser of a desktop lists.
const _ocptPhotoChooserLabel = 'Images';

/// The [OcptOnSetPhotoPicker] the app runs with.
///
/// On Android and iOS it asks `image_picker`, reduced at capture (`maxWidth` and `maxHeight` of
/// [ocptOnSetPhotoLongSide], `imageQuality` of [ocptOnSetPhotoQuality]); on a desktop, which has no
/// camera and whose `image_picker` reduces nothing, it opens a file chooser through the ACT
/// [FileSelectorManager], and the picture is reduced afterwards. No ACT package picks images from a
/// camera or a gallery, which is why `image_picker` is a direct dependency.
class OcptPlatformOnSetPhotoPicker extends OcptOnSetPhotoPicker {
  /// The picker of the phone's camera and gallery.
  final ImagePicker _imagePicker;

  /// The file chooser of a desktop.
  final FileSelectorManager? _fileSelectorManager;

  /// Class constructor, each collaborator defaulting to the real one.
  OcptPlatformOnSetPhotoPicker({ImagePicker? imagePicker, this._fileSelectorManager})
    : _imagePicker = imagePicker ?? ImagePicker();

  /// Ask the platform for a picture from [source].
  @override
  Future<OcptOnSetPhotoPick> pick(OcptOnSetPhotoSource source) async {
    OcptOnSetPhotoPick pick;
    try {
      pick = switch (source) {
        OcptOnSetPhotoSource.camera => await _pickFromImagePicker(ImageSource.camera),
        OcptOnSetPhotoSource.gallery => await _pickFromImagePicker(ImageSource.gallery),
        OcptOnSetPhotoSource.file => await _pickFile(),
      };
    } catch (error) {
      appLogger().e("The picture of an on-set photo could not be picked: $error");
      pick = const OcptOnSetPhotoPick.failed();
    }

    return pick;
  }

  /// Ask `image_picker` for a picture from [source], reduced at capture.
  Future<OcptOnSetPhotoPick> _pickFromImagePicker(ImageSource source) async {
    final file = await _imagePicker.pickImage(
      source: source,
      maxWidth: ocptOnSetPhotoLongSide.toDouble(),
      maxHeight: ocptOnSetPhotoLongSide.toDouble(),
      imageQuality: ocptOnSetPhotoQuality,
    );
    if (file == null) {
      return const OcptOnSetPhotoPick.cancelled();
    }

    return OcptOnSetPhotoPick(
      status: OcptOnSetPhotoPickStatus.picked,
      bytes: await file.readAsBytes(),
      isAlreadyReduced: true,
    );
  }

  /// Open the file chooser and read the file picked.
  Future<OcptOnSetPhotoPick> _pickFile() async {
    final manager = _fileSelectorManager ?? globalGetIt().get<FileSelectorManager>();
    final result = await manager.openSelectorAndGetBytesIgnoringCase(
      allowedExtensions: _ocptPhotoExtensions,
      label: _ocptPhotoChooserLabel,
    );
    if (!result.status.isSuccess) {
      return const OcptOnSetPhotoPick.failed();
    }

    final bytes = result.value;

    return bytes == null
        ? const OcptOnSetPhotoPick.cancelled()
        : OcptOnSetPhotoPick(status: OcptOnSetPhotoPickStatus.picked, bytes: bytes);
  }
}
