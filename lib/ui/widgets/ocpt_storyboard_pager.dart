// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_page.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_picture.dart';

/// How long a chevron takes to bring the neighbouring page.
const Duration _turnDuration = Duration(milliseconds: 250);

/// The room a chevron takes beside the comment, kept when the chevron is absent.
const double _chevronExtent = 48;

/// The pages of a storyboard, one image at a time, which swipe or step from one to the next and
/// zoom. A zoomed page does not turn: the drag moves the image instead. Nor does a page with two
/// fingers on it, so that a pinch is not taken for a swipe.
///
/// When [pages] change, the panel shown stays shown wherever it now is. Once it is gone, the page
/// at its index takes its place.
///
/// It only reads. No page draws nothing.
class OcptStoryboardPager extends StatefulWidget {
  /// The pages shown.
  final List<OcptStoryboardPage> pages;

  /// The index of the page shown first.
  final int initialIndex;

  /// Called with the index of the page now shown, when it changes, whether the pages turned or
  /// their list did.
  final ValueChanged<int> onPageChanged;

  /// Class constructor
  const OcptStoryboardPager({
    super.key,
    required this.pages,
    required this.initialIndex,
    required this.onPageChanged,
  });

  /// Create the state of the pager, which holds the page controller.
  @override
  State<OcptStoryboardPager> createState() => _OcptStoryboardPagerState();
}

/// The state of [OcptStoryboardPager]: the page shown, whether it is zoomed and the fingers on it.
class _OcptStoryboardPagerState extends State<OcptStoryboardPager> {
  /// The index of the page shown.
  late int _page;

  /// The id of the panel shown, followed when the pages change, or null while none was.
  String? _shownId;

  /// The index the caller was last told, or started from.
  late int _reported;

  /// Whether the page shown is zoomed, which holds the turning of pages.
  bool _isZoomed = false;

  /// The pointers down on the pages.
  final Set<int> _pointers = {};

  /// The controller of the pages.
  late PageController _controller;

  /// How many times the pages were started again, which keys them.
  int _generation = 0;

  /// Start on the initial page, brought back among those there are.
  @override
  void initState() {
    super.initState();
    _page = _clamped(widget.initialIndex);
    _reported = widget.initialIndex;
    _shownId = widget.pages.isEmpty ? null : widget.pages[_page].panel.id;
    _controller = PageController(initialPage: _page, keepPage: false);
    _reportAfterFrame();
  }

  /// Stay on the panel shown when the pages change, or take the page at its index once it is gone.
  @override
  void didUpdateWidget(covariant OcptStoryboardPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    final pages = widget.pages;
    if (pages.isEmpty) {
      _isZoomed = false;
      _pointers.clear();
      return;
    }

    final found = pages.indexWhere((page) => page.panel.id == _shownId);
    final page = found < 0 ? _clamped(_page) : found;
    // A viewer survives only where its panel already was: any other one starts unzoomed.
    final isRestarted = page != _page || oldWidget.pages.isEmpty;
    if (isRestarted) {
      _restartAt(page);
    }
    if (isRestarted || found < 0) {
      _isZoomed = false;
    }

    _page = page;
    _shownId = pages[page].panel.id;
    _reportAfterFrame();
  }

  /// Build the pages over the line of the comment and its chevrons.
  @override
  Widget build(BuildContext context) {
    final pages = widget.pages;
    if (pages.isEmpty) {
      return const SizedBox.shrink();
    }

    final tr = Tr.of(context);

    return Column(
      children: [
        Expanded(
          child: Listener(
            onPointerDown: (event) => _onPointersChanged(() => _pointers.add(event.pointer)),
            onPointerUp: (event) => _onPointersChanged(() => _pointers.remove(event.pointer)),
            onPointerCancel: (event) => _onPointersChanged(() => _pointers.remove(event.pointer)),
            child: PageView.builder(
              key: ValueKey(_generation),
              controller: _controller,
              physics: _isZoomed || _pointers.length > 1
                  ? const NeverScrollableScrollPhysics()
                  : null,
              itemCount: pages.length,
              onPageChanged: _onPageChanged,
              itemBuilder: (context, index) => _OcptStoryboardPagerPage(
                key: ValueKey(pages[index].panel.id),
                page: pages[index],
                onZoomChanged: (isZoomed) {
                  if (index == _page && isZoomed != _isZoomed) {
                    setState(() => _isZoomed = isZoomed);
                  }
                },
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              SizedBox(
                width: _chevronExtent,
                height: _chevronExtent,
                child: _page == 0
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.chevron_left),
                        tooltip: tr.storyboardPagerPrevious,
                        onPressed: () => _turnTo(_page - 1),
                      ),
              ),
              Expanded(
                child: Text(
                  pages[_page].panel.comment,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(
                width: _chevronExtent,
                height: _chevronExtent,
                child: _page >= pages.length - 1
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.chevron_right),
                        tooltip: tr.storyboardPagerNext,
                        onPressed: () => _turnTo(_page + 1),
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Get [index] brought back among the pages, or 0 while there is none.
  int _clamped(int index) => math.max(0, math.min(index, widget.pages.length - 1));

  /// Apply [change] to the pointers down, rebuilding when it takes or gives back the second one.
  void _onPointersChanged(VoidCallback change) {
    final wasPinching = _pointers.length > 1;
    change();
    if (mounted && wasPinching != _pointers.length > 1) {
      setState(() {});
    }
  }

  /// Follow the pages to [page], which starts unzoomed.
  void _onPageChanged(int page) {
    setState(() {
      _page = page;
      _shownId = widget.pages[page].panel.id;
      _isZoomed = false;
    });
    _reported = page;
    widget.onPageChanged(page);
  }

  /// Turn to the page [page], zoomed or not.
  void _turnTo(int page) =>
      unawaited(_controller.animateToPage(page, duration: _turnDuration, curve: Curves.easeInOut));

  /// Replace the pages by new ones opening on [page], which no frame shows at the old index.
  void _restartAt(int page) {
    final previous = _controller;
    _controller = PageController(initialPage: page, keepPage: false);
    _generation++;
    // The old pages still hold their controller until the frame being built is over.
    WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
  }

  /// Tell the caller the page shown when it does not know it, once the frame being built is over.
  void _reportAfterFrame() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || widget.pages.isEmpty || _page == _reported) {
      return;
    }

    _reported = _page;
    widget.onPageChanged(_page);
  });

  /// Dispose the controller.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

/// One page of [OcptStoryboardPager]: its picture, zoomable, which says when it is zoomed.
class _OcptStoryboardPagerPage extends StatefulWidget {
  /// The page shown.
  final OcptStoryboardPage page;

  /// Called when the picture is zoomed or back to its size.
  final ValueChanged<bool> onZoomChanged;

  /// Class constructor
  const _OcptStoryboardPagerPage({super.key, required this.page, required this.onZoomChanged});

  /// Create the state of the page, which holds the transformation of the picture.
  @override
  State<_OcptStoryboardPagerPage> createState() => _OcptStoryboardPagerPageState();
}

/// The state of [_OcptStoryboardPagerPage]: the transformation of its picture.
class _OcptStoryboardPagerPageState extends State<_OcptStoryboardPagerPage> {
  /// The transformation of the picture.
  final TransformationController _transformation = TransformationController();

  /// Listen to the transformation.
  @override
  void initState() {
    super.initState();
    _transformation.addListener(_onTransformed);
  }

  /// Build the picture in an [InteractiveViewer].
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: InteractiveViewer(
      maxScale: 6,
      transformationController: _transformation,
      child: OcptStoryboardPicture(
        panel: widget.page.panel,
        aspectRatio: widget.page.aspectRatio,
        isWhole: true,
        fallbackBuilder: (context) => const _OcptStoryboardPagerMissingImage(),
      ),
    ),
  );

  /// Say whether the picture is now zoomed.
  void _onTransformed() => widget.onZoomChanged(_transformation.value.getMaxScaleOnAxis() > 1.001);

  /// Dispose the transformation controller.
  @override
  void dispose() {
    _transformation.dispose();
    super.dispose();
  }
}

/// The filled frame standing for an image whose file is missing, so that its marks keep a ground.
class _OcptStoryboardPagerMissingImage extends StatelessWidget {
  /// Class constructor
  const _OcptStoryboardPagerMissingImage();

  /// Build the frame as a filled [Container] around an icon.
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      color: colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(Icons.image_not_supported_outlined, color: colorScheme.onSurfaceVariant),
    );
  }
}
