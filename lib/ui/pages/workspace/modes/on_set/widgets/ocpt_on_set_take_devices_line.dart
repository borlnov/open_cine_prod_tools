// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_devices_line.dart';

/// The line of the recording devices of a take, wired to the devices bloc: pressing it opens their
/// sheet.
class OcptOnSetTakeDevicesLine extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// The take the line is about.
  final OcptTake take;

  /// Class constructor
  const OcptOnSetTakeDevicesLine({super.key, required this.state, required this.take});

  /// Build the line of the devices of [take].
  @override
  Widget build(BuildContext context) {
    final media = state.mediaForTake(take.id);
    final lines = media.linesOf(take.id);

    return OcptOnSetDevicesLine(
      deviceLabels: [for (final line in lines) media.deviceOf(line.deviceId)?.label ?? ''],
      deviceKinds: [
        for (final line in lines)
          media.deviceOf(line.deviceId)?.kind ?? OcptRecordingDeviceKind.camera,
      ],
      opinions: [for (final line in lines) line.verdict],
      isWithoutSound: take.isMos,
      toVerifyCount: lines.where((line) => !line.isVerified).length,
      onPressed: () =>
          context.read<OcptOnSetMediaBloc>().add(OcptOnSetMediaSheetOpenedEvent(takeId: take.id)),
    );
  }
}
