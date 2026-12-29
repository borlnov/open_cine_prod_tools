// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_photo_files_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_photo_files_state.dart';

/// The link between the [OcptPhotoFilesBloc] of a mode and a widget drawing a photo: it hands
/// [builder] where the files of the photos stand, and rebuilds it when that moves. Where no such
/// bloc is provided, nothing ever moves.
class OcptPhotoFilesBuilder extends StatelessWidget {
  /// Build the widget drawing the photo.
  final Widget Function(BuildContext context, OcptPhotoFilesState files) builder;

  /// Class constructor
  const OcptPhotoFilesBuilder({super.key, required this.builder});

  /// Build the photo files builder as a [BlocBuilder].
  @override
  Widget build(BuildContext context) {
    final bloc = context.read<OcptPhotoFilesBloc?>();
    if (bloc == null) {
      return builder(context, const OcptPhotoFilesState.init());
    }

    return BlocBuilder<OcptPhotoFilesBloc, OcptPhotoFilesState>(bloc: bloc, builder: builder);
  }
}
