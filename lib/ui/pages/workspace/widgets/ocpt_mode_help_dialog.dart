// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_page.dart';

/// The widest the dialog gets, in logical pixels.
const double _maxWidth = 560;

/// The height the pages are given until the tallest of them is measured, in logical pixels.
const double _initialPagesHeight = 360;

/// How long a page takes to turn, in milliseconds.
const int _turnMilliseconds = 250;

/// The help of a production mode, as a few pages to swipe through: a drawing, a title and a
/// sentence or two each, position dots, `Previous`, `Next`, `Skip` and `Done` on the last page, and
/// a checkbox turning off the help that opens by itself.
///
/// It is common to every mode and knows nothing about any of them: the mode hands it its [pages].
/// The pages turn by the buttons, by a swipe and by the arrow keys (all at once, without the
/// animation, when the system asks for reduced motion); Escape, `Skip`, `Done`, a tap
/// outside and the back gesture all close it, through `OcptRouterManager`, and the caller learns
/// of any of them by the end of the future [show] answers.
///
/// The checkbox acts at once ([onAutomaticChanged]), not when the dialog closes, so that it holds
/// whichever way the dialog is closed. The dialog fits a phone held either way at the largest text
/// size: the dialog is as high as its tallest page needs at the current width and text size (the
/// same for every page, so that the buttons do not move when a page turns), up to what the window
/// allows, where a page scrolls; the position dots, the checkbox and the buttons stay in view.
class OcptModeHelpDialog extends StatefulWidget {
  /// The pages of the help.
  final List<OcptModeHelpPage> pages;

  /// Whether the help opens by itself the first time a mode opens, which the checkbox starts on
  /// (checked when it does not).
  final bool isAutomatic;

  /// Called with whether the help opens by itself, each time the checkbox is changed.
  final ValueChanged<bool> onAutomaticChanged;

  /// Class constructor
  const OcptModeHelpDialog({
    super.key,
    required this.pages,
    required this.isAutomatic,
    required this.onAutomaticChanged,
  }) : assert(pages.length > 0, "A help needs at least one page");

  /// Create the state holding the page shown.
  @override
  State<OcptModeHelpDialog> createState() => _OcptModeHelpDialogState();

  /// Open the dialog over the pages [pagesBuilder] makes and answer when it was closed, however it
  /// was.
  ///
  /// [pagesBuilder] is called in the context of the dialog and again when that context changes
  /// (a window turned, resized), so that the pages follow what the screen behind them shows.
  static Future<void> show(
    BuildContext context, {
    required List<OcptModeHelpPage> Function(BuildContext context) pagesBuilder,
    required bool isAutomatic,
    required ValueChanged<bool> onAutomaticChanged,
  }) => showDialog<void>(
    context: context,
    builder: (context) => OcptModeHelpDialog(
      pages: pagesBuilder(context),
      isAutomatic: isAutomatic,
      onAutomaticChanged: onAutomaticChanged,
    ),
  );
}

/// The state of [OcptModeHelpDialog]: the page shown, the page asked for and the checkbox.
class _OcptModeHelpDialogState extends State<OcptModeHelpDialog> {
  /// The controller of the pages.
  final PageController _controller = PageController();

  /// The keys of the invisible copies of the pages, which say how high the tallest of them is.
  late List<GlobalKey> _measureKeys = [for (final _ in widget.pages) GlobalKey()];

  /// The index of the page shown.
  int _index = 0;

  /// The index of the page the last press asked for: a press made while a page is still turning
  /// goes on from it, and not from the page shown, so that quick presses are not lost.
  int _target = 0;

  /// The number of turns made by a press that are still going on: while there is one, the page that
  /// comes on screen is on the way to the page asked for, not the page asked for.
  int _turns = 0;

  /// The height of the tallest page at the current width, or null before it was measured.
  double? _pagesHeight;

  /// Whether the help opens by itself, as the checkbox holds it.
  late bool _isAutomatic = widget.isAutomatic;

  /// Whether the page shown is the last one.
  bool get _isLast => _index == widget.pages.length - 1;

  /// Measure the pages once the first frame is laid out.
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  /// Follow a change of the number of pages (a window resized shows more or fewer of them): make
  /// the keys of the copies match and keep the page shown, and the page asked for, which are looked
  /// for by their title among the new pages, and failing that by their position.
  @override
  void didUpdateWidget(OcptModeHelpDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    final count = widget.pages.length;
    if (count == _measureKeys.length) {
      return;
    }

    _measureKeys = [
      for (var page = 0; page < count; page++)
        if (page < _measureKeys.length) _measureKeys[page] else GlobalKey(),
    ];
    final shown = _index;
    _index = _positionOfPage(oldWidget.pages, _index);
    _target = _positionOfPage(oldWidget.pages, _target);
    if (_controller.hasClients && (_index != shown || (_controller.page?.round() ?? 0) >= count)) {
      _controller.jumpToPage(_index);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  /// Get the position in the current pages of the page [oldPosition] named in [oldPages]: the one
  /// with the same title, or failing that the position itself, kept among the pages.
  int _positionOfPage(List<OcptModeHelpPage> oldPages, int oldPosition) {
    final last = widget.pages.length - 1;
    if (oldPosition < oldPages.length) {
      final title = oldPages[oldPosition].title;
      final found = widget.pages.indexWhere((page) => page.title == title);
      if (found >= 0) {
        return found;
      }
    }

    return oldPosition.clamp(0, last);
  }

  /// Build the dialog as a [Dialog] over the pages and their footer.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final isReducedMotion = MediaQuery.disableAnimationsOf(context);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      clipBehavior: Clip.antiAlias,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _close,
          const SingleActivator(LogicalKeyboardKey.arrowRight, includeRepeats: false): _next,
          const SingleActivator(LogicalKeyboardKey.arrowLeft, includeRepeats: false): _previous,
        },
        child: Focus(
          autofocus: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxWidth),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The copies of the pages, laid out but neither drawn, heard nor reached: their
                // height is what every page is given.
                Offstage(
                  child: NotificationListener<SizeChangedLayoutNotification>(
                    onNotification: (_) {
                      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());

                      return true;
                    },
                    child: SizeChangedLayoutNotifier(
                      child: ExcludeSemantics(
                        child: ExcludeFocus(
                          child: TickerMode(
                            enabled: false,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (var page = 0; page < widget.pages.length; page++)
                                  KeyedSubtree(
                                    key: _measureKeys[page],
                                    child: _OcptModeHelpPageView(page: widget.pages[page]),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Flexible(
                  child: SizedBox(
                    height: _pagesHeight ?? _initialPagesHeight,
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context).copyWith(
                        dragDevices: {...PointerDeviceKind.values}
                          ..remove(PointerDeviceKind.unknown),
                      ),
                      child: NotificationListener<ScrollEndNotification>(
                        onNotification: _onTurnEnded,
                        child: PageView(
                          controller: _controller,
                          onPageChanged: _onPageChanged,
                          children: [
                            for (final page in widget.pages) _OcptModeHelpPageView(page: page),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                _OcptModeHelpDots(
                  count: widget.pages.length,
                  index: _index,
                  label: tr.modeHelpPagePosition(_index + 1, widget.pages.length),
                  isAnimated: !isReducedMotion,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(tr.modeHelpDontShowAgain),
                    value: !_isAutomatic,
                    onChanged: (isChecked) => _setAutomatic(isAutomatic: isChecked != true),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: _OcptModeHelpButtons(
                    isFirst: _index == 0,
                    isLast: _isLast,
                    onSkip: _close,
                    onPrevious: _previous,
                    onNext: _next,
                    onDone: _close,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Keep the page that came on screen, and, when a swipe brought it and not a press, ask for it as
  /// well, so that the next press goes on from it.
  void _onPageChanged(int index) {
    if (_turns == 0) {
      _target = index;
    }
    setState(() => _index = index);
  }

  /// Ask for the page the turn ended on: a touch may have held it back before the page asked for,
  /// and the next press then goes on from what is on screen. The scroll of a page is left alone.
  bool _onTurnEnded(ScrollEndNotification notification) {
    final page = _controller.page;
    if (notification.depth == 0 && page != null) {
      _target = page.round();
    }

    return false;
  }

  /// Go to the page before the one asked for last, when there is one.
  void _previous() => _turnTo(_target - 1);

  /// Go to the page after the one asked for last, when there is one.
  void _next() => _turnTo(_target + 1);

  /// Turn to the page [index], when it exists: at once when the system asks for reduced motion.
  void _turnTo(int index) {
    if (index < 0 || index >= widget.pages.length) {
      return;
    }

    _target = index;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(index);

      return;
    }

    _turns++;
    unawaited(
      _controller
          .animateToPage(
            index,
            duration: const Duration(milliseconds: _turnMilliseconds),
            curve: Curves.easeInOut,
          )
          .whenComplete(() => _turns--),
    );
  }

  /// Read the height of the tallest page from its invisible copy, and keep it.
  void _measure() {
    if (!mounted) {
      return;
    }

    var tallest = 0.0;
    for (final key in _measureKeys) {
      final size = key.currentContext?.size;
      if (size != null && size.height > tallest) {
        tallest = size.height;
      }
    }
    if (tallest > 0 && tallest != _pagesHeight) {
      setState(() => _pagesHeight = tallest);
    }
  }

  /// Hold and tell whether the help opens by itself.
  void _setAutomatic({required bool isAutomatic}) {
    setState(() => _isAutomatic = isAutomatic);
    widget.onAutomaticChanged(isAutomatic);
  }

  /// Close the dialog.
  void _close() => globalGetIt().get<OcptRouterManager>().pop();

  /// Release the controller.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

/// One page of the dialog: its drawing in a frame, then its title and its words, scrolling when
/// they do not fit.
class _OcptModeHelpPageView extends StatelessWidget {
  /// The page.
  final OcptModeHelpPage page;

  /// Class constructor
  const _OcptModeHelpPageView({required this.page});

  /// Build the page as a [SingleChildScrollView].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          // A picture: no gesture reaches it, it takes no focus, and the words below say it all.
          ExcludeSemantics(
            child: ExcludeFocus(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    border: Border.all(color: scheme.outlineVariant),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: ClipRRect(borderRadius: BorderRadius.circular(11), child: page.drawing),
                ),
              ),
            ),
          ),
          Semantics(
            header: true,
            child: Text(
              page.title,
              style: theme.textTheme.titleMedium,
              textScaler: page.textScaler,
            ),
          ),
          Text(page.body, style: theme.textTheme.bodyMedium, textScaler: page.textScaler),
        ],
      ),
    );
  }
}

/// The position dots of the dialog, named for a screen reader as one thing, which it says again
/// when the page turns.
class _OcptModeHelpDots extends StatelessWidget {
  /// The number of pages.
  final int count;

  /// The index of the page shown.
  final int index;

  /// The words a screen reader says of the position.
  final String label;

  /// Whether a dot grows and shrinks as the page turns, which the system's reduced motion turns
  /// off.
  final bool isAnimated;

  /// Class constructor
  const _OcptModeHelpDots({
    required this.count,
    required this.index,
    required this.label,
    required this.isAnimated,
  });

  /// Build the dots as a [Row].
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Semantics(
      container: true,
      liveRegion: true,
      label: label,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 6,
            children: [
              for (var dot = 0; dot < count; dot++)
                AnimatedContainer(
                  duration: isAnimated
                      ? const Duration(milliseconds: _turnMilliseconds)
                      : Duration.zero,
                  width: dot == index ? 20 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: dot == index
                        ? scheme.primary
                        : scheme.onSurfaceVariant.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The buttons of the dialog: `Skip` apart on the left, then `Previous` and `Next`, which gives
/// way to `Done` on the last page. They wrap rather than overflow at the largest text size.
class _OcptModeHelpButtons extends StatelessWidget {
  /// Whether the page shown is the first one, which has no `Previous`.
  final bool isFirst;

  /// Whether the page shown is the last one, which has `Done` in place of `Next` and `Skip`.
  final bool isLast;

  /// Called by `Skip`.
  final VoidCallback onSkip;

  /// Called by `Previous`.
  final VoidCallback onPrevious;

  /// Called by `Next`.
  final VoidCallback onNext;

  /// Called by `Done`.
  final VoidCallback onDone;

  /// Class constructor
  const _OcptModeHelpButtons({
    required this.isFirst,
    required this.isLast,
    required this.onSkip,
    required this.onPrevious,
    required this.onNext,
    required this.onDone,
  });

  /// Build the buttons as a [Wrap].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 4,
        children: [
          if (isLast)
            const SizedBox.shrink()
          else
            TextButton(onPressed: onSkip, child: Text(tr.modeHelpSkipAction)),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!isFirst)
                OutlinedButton(onPressed: onPrevious, child: Text(tr.modeHelpPreviousAction)),
              if (isLast)
                FilledButton(onPressed: onDone, child: Text(tr.modeHelpDoneAction))
              else
                FilledButton(onPressed: onNext, child: Text(tr.modeHelpNextAction)),
            ],
          ),
        ],
      ),
    );
  }
}
