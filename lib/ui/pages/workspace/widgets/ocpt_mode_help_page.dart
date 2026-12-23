// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// One page of the help of a production mode: a drawing, a title and a sentence or two.
///
/// This is all a mode has to write to have a help: a list of these. The dialog that shows them
/// (`OcptModeHelpDialog`) knows nothing of the mode, so every word is resolved by the mode and
/// handed in as plain strings.
class OcptModeHelpPage {
  /// The drawing of the page, made of the widgets of the mode itself.
  ///
  /// The dialog draws it as a picture: no gesture reaches it, it takes no focus and it is left out
  /// of the semantics, the [title] and the [body] saying it all.
  final Widget drawing;

  /// The title of the page.
  final String title;

  /// The one or two sentences of the page.
  final String body;

  /// How large the [title] and the [body] are drawn in a mode that has a text size of its own, or
  /// null to follow the system.
  final TextScaler? textScaler;

  /// Class constructor
  const OcptModeHelpPage({
    required this.drawing,
    required this.title,
    required this.body,
    this.textScaler,
  });
}
