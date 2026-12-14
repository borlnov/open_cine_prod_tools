// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:ui';

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_report_export_options.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_report_labels.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_wording.dart';

/// The events of `OcptOnSetExportBloc`: the exports of the on-set mode.
sealed class OcptOnSetExportEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptOnSetExportEvent();
}

/// Export the script supervisor's report with [options].
///
/// The mode resolves every word the document carries, [labels] for what is printed and [wording]
/// for what the model builds it with, since no bloc sees a `Tr`.
class OcptOnSetScriptReportExportRequestedEvent extends OcptOnSetExportEvent {
  /// What the options dialog decided.
  final OcptScriptReportExportOptions options;

  /// Every localized string the document prints.
  final OcptScriptReportLabels labels;

  /// The words the report is built with.
  final OcptScriptReportWording wording;

  /// The localized label of the native save dialog's type filter.
  final String fileTypeLabel;

  /// The screen rectangle of the control that was tapped, which a share sheet is anchored on.
  final Rect? shareAnchor;

  /// Class constructor
  const OcptOnSetScriptReportExportRequestedEvent({
    required this.options,
    required this.labels,
    required this.wording,
    required this.fileTypeLabel,
    this.shareAnchor,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, options, labels, wording, fileTypeLabel, shareAnchor];
}

/// Drop the notice of the last export, once the mode has shown it.
class OcptOnSetIoNoticeDismissedEvent extends OcptOnSetExportEvent {
  /// Class constructor
  const OcptOnSetIoNoticeDismissedEvent();
}
