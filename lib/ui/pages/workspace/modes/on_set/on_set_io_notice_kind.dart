// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The outcomes of an export of the on-set mode the user is told about.
enum OcptOnSetIoNoticeKind {
  /// The script supervisor's report was written.
  scriptReportExportSucceeded,

  /// Exporting the script supervisor's report failed outright. A cancelled save dialog is a silent
  /// no-op instead.
  scriptReportExportFailed,
}

/// What a kind of notice says about the outcome.
extension OcptOnSetIoNoticeKindOutcome on OcptOnSetIoNoticeKind {
  /// Tell whether the notice reports a failure, which is shown as an error.
  bool get isFailure => switch (this) {
    OcptOnSetIoNoticeKind.scriptReportExportFailed => true,
    OcptOnSetIoNoticeKind.scriptReportExportSucceeded => false,
  };
}
