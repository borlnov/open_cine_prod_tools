// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The fixed-pitch font family bundled with the app (see `pubspec.yaml`), used everywhere the
/// screenplay itself is typeset — the raw source, the preview, the styled editor, the PDF — and
/// for the shot codes the shot list derives from it, so a code reads as belonging to the
/// screenplay rather than to the surrounding UI.
const String ocptMonospaceFontFamily = "CourierPrime";

/// The family of the app's interface text, bundled with it (see `pubspec.yaml`).
const String ocptUiFontFamily = "Roboto";

/// The monospaced family bundled with the app (see `pubspec.yaml`) for the codes and figures of the
/// interface that must line up, as the on-set mode sets them: a shot code, a take number, a time.
/// It is never used for the screenplay, which is [ocptMonospaceFontFamily]'s.
const String ocptRobotoMonoFontFamily = "RobotoMono";
