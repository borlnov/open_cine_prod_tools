// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:ui';

import 'package:open_cine_prod_tools/models/ocpt_production_export_options.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_timeline_labels.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_xlsx_labels.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/events/production_base_event.dart';

/// The events about exports.
sealed class OcptProductionExportEvent extends OcptProductionEvent {
  /// Class constructor
  const OcptProductionExportEvent();
}

/// Request exporting the timeline to a PDF, once its options were picked.
class OcptProductionTimelineExportRequestedEvent extends OcptProductionExportEvent {
  /// What the export is limited to.
  final OcptProductionExportOptions options;

  /// Every word the document holds.
  final OcptProductionTimelineLabels labels;

  /// The label of the file type, shown by the native save dialog.
  final String fileTypeLabel;

  /// {@macro open_cine_prod_tools.exportShareAnchor}
  final Rect? shareAnchor;

  /// Class constructor
  const OcptProductionTimelineExportRequestedEvent({
    required this.options,
    required this.labels,
    required this.fileTypeLabel,
    this.shareAnchor,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, options, labels, fileTypeLabel, shareAnchor];
}

/// Request exporting the tasks to a workbook, once its options were picked.
class OcptProductionWorkbookExportRequestedEvent extends OcptProductionExportEvent {
  /// What the export is limited to.
  final OcptProductionExportOptions options;

  /// Every word the workbook holds.
  final OcptProductionXlsxLabels labels;

  /// The label of the file type, shown by the native save dialog.
  final String fileTypeLabel;

  /// {@macro open_cine_prod_tools.exportShareAnchor}
  final Rect? shareAnchor;

  /// Class constructor
  const OcptProductionWorkbookExportRequestedEvent({
    required this.options,
    required this.labels,
    required this.fileTypeLabel,
    this.shareAnchor,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, options, labels, fileTypeLabel, shareAnchor];
}

/// Dismiss the export notice currently shown, if any.
class OcptProductionIoNoticeDismissedEvent extends OcptProductionExportEvent {
  /// Class constructor
  const OcptProductionIoNoticeDismissedEvent();
}
