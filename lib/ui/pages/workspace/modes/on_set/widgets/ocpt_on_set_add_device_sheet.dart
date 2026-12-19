// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_list_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';

/// The short sheet asking what kind of device to add to a take: a camera or a sound recorder, as
/// two list rows.
class OcptOnSetAddDeviceSheet extends StatelessWidget {
  /// Called with the kind chosen.
  final ValueChanged<OcptRecordingDeviceKind> onKindChosen;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetAddDeviceSheet({super.key, required this.onKindChosen, required this.onClosed});

  /// Build the sheet as a [Column]: the header, then the two kinds.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);

    return Column(
      children: [
        OcptOnSetSheetHeader(title: tr.onSetDevicesAddDevice, onClosed: onClosed),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(12, 0, 12, metrics.large),
            children: [
              OcptOnSetListRow(
                sideMargin: 0,
                leading: const Icon(Icons.videocam_outlined),
                title: Text(tr.onSetAddDeviceCamera),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => onKindChosen(OcptRecordingDeviceKind.camera),
              ),
              OcptOnSetListRow(
                sideMargin: 0,
                leading: const Icon(Icons.mic_none),
                title: Text(tr.onSetAddDeviceRecorder),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => onKindChosen(OcptRecordingDeviceKind.soundRecorder),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
