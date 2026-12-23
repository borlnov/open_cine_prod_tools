// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_preview_layout.dart';

/// A few lines of screenplay on a white sheet, as the drawings of the help of the screenplay mode
/// show the text: Courier Prime in black on white paper, whatever the theme, like the page the
/// editor writes on.
///
/// Each line is a [OcptEditorHelpLine], which may carry the name of its type in the margin and a
/// widget at its end.
class OcptEditorHelpSheet extends StatelessWidget {
  /// The widest the margin naming the types may grow, in logical pixels.
  static const double _marginMaxWidth = 84;

  /// The lines of the sheet.
  final List<OcptEditorHelpLine> lines;

  /// Class constructor
  const OcptEditorHelpSheet({super.key, required this.lines});

  /// Build the sheet as a white box over the margin column naming the types.
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        if (lines.any((line) => line.typeLabel != null))
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _marginMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final line in lines)
                  SizedBox(
                    height: OcptEditorHelpLine.height,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: line.typeLabel == null
                          ? null
                          : Text(
                              line.typeLabel!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              child: Column(children: lines),
            ),
          ),
        ),
      ],
    );
  }
}

/// One line of an [OcptEditorHelpSheet]: its words in Courier Prime, indented, with an optional
/// widget at the far end and the name of its type for the margin.
class OcptEditorHelpLine extends StatelessWidget {
  /// The height of a line, in logical pixels, which the margin column repeats.
  static const double height = 24;

  /// The size of the Courier Prime text, in logical pixels.
  static const double _fontSize = 12;

  /// The name of the type of the line, written in the margin, or null for none.
  final String? typeLabel;

  /// The words of the line.
  final String text;

  /// The indent of the line from the left of the sheet, in logical pixels.
  final double indent;

  /// The widget closing the line, or null for none.
  final Widget? trailing;

  /// Whether [trailing] sits at the far end of the sheet rather than right after the words.
  final bool isTrailingAtEnd;

  /// Class constructor
  const OcptEditorHelpLine({
    super.key,
    this.typeLabel,
    required this.text,
    this.indent = 0,
    this.trailing,
    this.isTrailingAtEnd = true,
  });

  /// Build the line as a [Row].
  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Row(
      children: [
        SizedBox(width: indent),
        Flexible(
          fit: isTrailingAtEnd ? FlexFit.tight : FlexFit.loose,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              text,
              maxLines: 1,
              textScaler: TextScaler.noScaling,
              style: const TextStyle(
                inherit: false,
                fontFamily: OcptEditorPreviewLayout.fontFamily,
                fontSize: _fontSize,
                color: Colors.black,
              ),
            ),
          ),
        ),
        if (trailing != null) ...[if (!isTrailingAtEnd) const SizedBox(width: 4), trailing!],
      ],
    ),
  );
}
