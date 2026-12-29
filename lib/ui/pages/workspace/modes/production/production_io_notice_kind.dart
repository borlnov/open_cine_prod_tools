// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The kind of transient notice `OcptProductionIoNotice` carries, one per export outcome.
enum OcptProductionIoNoticeKind {
  /// The timeline was exported.
  timelineExportSucceeded,

  /// Exporting the timeline failed.
  timelineExportFailed,

  /// The tasks workbook was exported.
  workbookExportSucceeded,

  /// Exporting the tasks workbook failed.
  workbookExportFailed,
}

/// What the kind of a notice says about its outcome.
extension OcptProductionIoNoticeKindOutcome on OcptProductionIoNoticeKind {
  /// Tell whether the notice reports a failure, which is shown as an error.
  bool get isFailure => switch (this) {
    OcptProductionIoNoticeKind.timelineExportFailed ||
    OcptProductionIoNoticeKind.workbookExportFailed => true,
    OcptProductionIoNoticeKind.timelineExportSucceeded ||
    OcptProductionIoNoticeKind.workbookExportSucceeded => false,
  };
}
