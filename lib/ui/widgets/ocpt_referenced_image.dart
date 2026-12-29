// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

/// Draw the file at [path], or else the one at [otherPath], or whatever [fallbackBuilder] returns
/// when this device has neither.
///
/// **The single place the app decides what a photo of a record looks like.** A missing file is a
/// **normal state** rather than an error: a photo added on another device whose files have not
/// arrived, or an address another machine holds. The caller gives first what it wants drawn first,
/// the thumbnail wherever the picture is small.
///
/// A [StatefulWidget] (the documented exception): whether a file is there is asked when the widget
/// is built, given other paths or another [revision], never from `build`, which would run it on
/// every frame an unrelated rebuild produces. [revision] is what says a file may have arrived at a
/// path already given. [Image.file]'s own `errorBuilder` is the second guard, for the file that
/// *is* there and still cannot be decoded.
class OcptReferencedImage extends StatefulWidget {
  /// The path of the file to draw, or null or the empty string while there is none to look for.
  final String? path;

  /// The path of the file to draw when [path] names none, or null.
  final String? otherPath;

  /// A number that moves when files may have arrived on this device: the paths are asked about
  /// again.
  final int revision;

  /// How the image fills the space it is given.
  final BoxFit fit;

  /// What to draw instead when no path names a file.
  final WidgetBuilder fallbackBuilder;

  /// What to draw around the picture when there is one, or null to draw it alone.
  final Widget Function(BuildContext context, Widget picture)? pictureBuilder;

  /// Class constructor
  const OcptReferencedImage({
    super.key,
    required this.path,
    this.otherPath,
    required this.fallbackBuilder,
    this.pictureBuilder,
    this.revision = 0,
    this.fit = BoxFit.cover,
  });

  /// Create the [_OcptReferencedImageState] holding the state of the referenced image.
  @override
  State<OcptReferencedImage> createState() => _OcptReferencedImageState();
}

/// The state of [OcptReferencedImage]: which file was found, once asked.
class _OcptReferencedImageState extends State<OcptReferencedImage> {
  /// The first path naming a file when it was last asked about, or null when none did.
  late String? _path = _firstFile(widget);

  /// Whether the file at [_path] could not be drawn.
  bool _hasFailed = false;

  /// How many times a file that could not be drawn was given another try, which is what has
  /// [Image.file] read it again.
  int _attempt = 0;

  /// Ask again which file is there when the paths or the revision change.
  @override
  void didUpdateWidget(covariant OcptReferencedImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revision == oldWidget.revision &&
        widget.path == oldWidget.path &&
        widget.otherPath == oldWidget.otherPath) {
      return;
    }

    final failedPath = _hasFailed ? _path : null;
    if (failedPath != null) {
      // The image cache holds on to the failure of a path: what is there now is read afresh.
      unawaited(FileImage(File(failedPath)).evict());
      _attempt++;
      _hasFailed = false;
    }
    _path = _firstFile(widget);
  }

  /// Build the file found as an [Image], or the fallback.
  @override
  Widget build(BuildContext context) {
    final path = _path;
    if (path == null) {
      return widget.fallbackBuilder(context);
    }

    final picture = Image.file(
      File(path),
      key: ValueKey((path, _attempt)),
      fit: widget.fit,
      errorBuilder: (context, error, stackTrace) {
        _hasFailed = true;
        return widget.fallbackBuilder(context);
      },
    );

    return widget.pictureBuilder?.call(context, picture) ?? picture;
  }

  /// Get the first path of [widget] that names a file right now, or null.
  static String? _firstFile(OcptReferencedImage widget) {
    for (final path in [widget.path, widget.otherPath]) {
      if (path != null && path.isNotEmpty && File(path).existsSync()) {
        return path;
      }
    }

    return null;
  }
}
