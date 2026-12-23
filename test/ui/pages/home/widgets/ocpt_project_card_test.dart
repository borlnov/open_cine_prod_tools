// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_recent_project_model.dart';
import 'package:open_cine_prod_tools/models/ocpt_specific_colors.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_file_verdict.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_sharing.dart';
import 'package:open_cine_prod_tools/ui/pages/home/home_recent_project_entry.dart';
import 'package:open_cine_prod_tools/ui/pages/home/widgets/ocpt_project_card.dart';

/// Builds an [OcptProjectCard] for a project at [path], themed and localized as the app does,
/// holding [episodeCount] episodes (null, as [OcptRecentProjectModel.episodeCount] itself
/// defaults to, for an entry that never recorded one), whose file [exists] (true by default), and
/// whose format probe found [verdict] (null, as an entry whose file doesn't exist or was never
/// probed, by default).
Widget _buildCard(
  String path, {
  int? episodeCount,
  bool exists = true,
  OcptProjectFileVerdict? verdict,
  OcptProjectSharing sharing = OcptProjectSharing.none,
  bool isRelayOnline = false,
  double? width,
  VoidCallback? onTap,
  VoidCallback? onExport,
  VoidCallback? onShare,
  VoidCallback? onProjectSettings,
}) => MaterialApp(
  theme: ocpt_theme.ocptTheme.lightThemeData,
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  home: Align(
    alignment: Alignment.topLeft,
    child: SizedBox(
      width: width,
      height: width == null ? null : 200,
      child: OcptProjectCard(
        isRelayOnline: isRelayOnline,
        entry: OcptHomeRecentProjectEntry(
          project: OcptRecentProjectModel(
            path: path,
            name: 'Project',
            lastOpenedAt: DateTime(2026),
            episodeCount: episodeCount,
          ),
          exists: exists,
          verdict: verdict,
          sharing: sharing,
          relayProjectId: sharing == OcptProjectSharing.none ? null : 'relay-project',
        ),
        onTap: onTap ?? () {},
        onExport: onExport ?? () {},
        onShare: onShare ?? () {},
        onProjectSettings: onProjectSettings ?? () {},
        onRemove: () {},
      ),
    ),
  ),
);

/// Reads the poster's tint from a pumped [_buildCard] tree: the fully opaque [ColoredBox], as
/// opposed to the transparent ones Material widgets paint internally.
Color _posterTintOf(WidgetTester tester) => tester
    .widgetList<ColoredBox>(find.byType(ColoredBox))
    .singleWhere((box) => box.color.a == 1.0)
    .color;

/// Run the tests of [OcptProjectCard].
void main() {
  testWidgets('the same project path always yields the same tint', (tester) async {
    const path = '/home/user/projects/glass-paths.ocpt';

    await tester.pumpWidget(_buildCard(path));
    final firstTint = _posterTintOf(tester);

    await tester.pumpWidget(_buildCard(path));
    final secondTint = _posterTintOf(tester);

    expect(firstTint, secondTint);
  });

  testWidgets('the card shows the hand cursor over its clickable surface', (tester) async {
    // The card is a custom InkWell rather than a button, so it only shows a click affordance on
    // Linux and Windows if it asks for [ocpt_theme.ocptClickableCursor] itself.
    await tester.pumpWidget(_buildCard('/home/user/projects/glass-paths.ocpt'));

    final inkWell = tester.widget<InkWell>(find.byType(InkWell).first);
    expect(inkWell.mouseCursor, ocpt_theme.ocptClickableCursor);
  });

  testWidgets('different project paths spread across the tint palette', (tester) async {
    final paths = List.generate(8, (index) => '/home/user/projects/project-$index.ocpt');
    final tints = <Color>{};

    for (final path in paths) {
      await tester.pumpWidget(_buildCard(path));
      tints.add(_posterTintOf(tester));
    }

    expect(tints.length, greaterThan(1));
  });

  testWidgets('a project holding several episodes draws the badge with its count', (tester) async {
    await tester.pumpWidget(_buildCard('/home/user/projects/glass-paths.ocpt', episodeCount: 3));

    final tr = Tr.of(tester.element(find.byType(OcptProjectCard)));
    expect(find.text(tr.homeProjectEpisodeCount(3)), findsOneWidget);
  });

  testWidgets('a single-episode project draws no badge', (tester) async {
    await tester.pumpWidget(_buildCard('/home/user/projects/glass-paths.ocpt', episodeCount: 1));

    final tr = Tr.of(tester.element(find.byType(OcptProjectCard)));
    expect(find.text(tr.homeProjectEpisodeCount(1)), findsNothing);
  });

  testWidgets('an entry with no recorded episode count draws no badge', (tester) async {
    // An entry parsed from JSON written by an older version of the app, which never recorded
    // one — null means "unknown", not "one episode".
    await tester.pumpWidget(_buildCard('/home/user/projects/glass-paths.ocpt'));

    final tr = Tr.of(tester.element(find.byType(OcptProjectCard)));
    expect(find.text(tr.homeProjectEpisodeCount(1)), findsNothing);
    expect(find.text(tr.homeProjectEpisodeCount(2)), findsNothing);
  });

  testWidgets("the overflow menu offers Export… and Partager…, above Remove from list", (
    tester,
  ) async {
    await tester.pumpWidget(_buildCard('/home/user/projects/glass-paths.ocpt'));

    await tester.tap(find.byType(PopupMenuButton<void>));
    await tester.pumpAndSettle();

    final tr = Tr.of(tester.element(find.byType(OcptProjectCard)));
    expect(find.text(tr.homeExportProjectAction), findsOneWidget);
    expect(find.text(tr.homeShareProjectAction), findsOneWidget);
    expect(find.text(tr.homeRemoveFromListAction), findsOneWidget);

    final exportItem = tester.widget<PopupMenuItem<void>>(
      find.ancestor(
        of: find.text(tr.homeExportProjectAction),
        matching: find.byType(PopupMenuItem<void>),
      ),
    );
    expect(exportItem.enabled, isTrue);

    final shareItem = tester.widget<PopupMenuItem<void>>(
      find.ancestor(
        of: find.text(tr.homeShareProjectAction),
        matching: find.byType(PopupMenuItem<void>),
      ),
    );
    expect(shareItem.enabled, isTrue);

    await tester.tap(find.text(tr.homeExportProjectAction));
    await tester.pumpAndSettle();
  });

  testWidgets("tapping Partager / Synchroniser… calls back for a project whose file exists", (
    tester,
  ) async {
    var shared = false;
    await tester.pumpWidget(
      _buildCard('/home/user/projects/glass-paths.ocpt', onShare: () => shared = true),
    );

    await tester.tap(find.byType(PopupMenuButton<void>));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final tr = Tr.of(tester.element(find.byType(OcptProjectCard)));
    await tester.tap(find.text(tr.homeShareProjectAction));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(shared, isTrue);
  });

  testWidgets("Partager / Synchroniser… is inert for a project whose file is gone", (tester) async {
    var shared = false;
    await tester.pumpWidget(
      _buildCard(
        '/home/user/projects/glass-paths.ocpt',
        exists: false,
        onShare: () => shared = true,
      ),
    );

    await tester.tap(find.byType(PopupMenuButton<void>));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final tr = Tr.of(tester.element(find.byType(OcptProjectCard)));
    final shareItem = tester.widget<PopupMenuItem<void>>(
      find.ancestor(
        of: find.text(tr.homeShareProjectAction),
        matching: find.byType(PopupMenuItem<void>),
      ),
    );
    expect(shareItem.enabled, isFalse);

    await tester.tap(find.text(tr.homeShareProjectAction), warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(shared, isFalse);
  });

  for (final exists in [true, false]) {
    testWidgets(
      "Project settings, above Export…, ${exists ? "calls back" : "is inert"} for a project whose "
      "file ${exists ? "exists" : "is gone"}",
      (tester) async {
        var asked = false;
        await tester.pumpWidget(
          _buildCard(
            '/home/user/projects/glass-paths.ocpt',
            exists: exists,
            onProjectSettings: () => asked = true,
          ),
        );

        await tester.tap(find.byType(PopupMenuButton<void>));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final tr = Tr.of(tester.element(find.byType(OcptProjectCard)));
        final item = find.text(tr.homeProjectSettingsAction);
        expect(
          tester.getTopLeft(item).dy,
          lessThan(tester.getTopLeft(find.text(tr.homeExportProjectAction)).dy),
        );

        await tester.tap(item, warnIfMissed: false);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(asked, exists);
      },
    );
  }

  testWidgets("tapping Export… calls back for a project whose file exists", (tester) async {
    var exported = false;
    await tester.pumpWidget(
      _buildCard('/home/user/projects/glass-paths.ocpt', onExport: () => exported = true),
    );

    await tester.tap(find.byType(PopupMenuButton<void>));
    await tester.pumpAndSettle();

    final tr = Tr.of(tester.element(find.byType(OcptProjectCard)));
    await tester.tap(find.text(tr.homeExportProjectAction));
    await tester.pumpAndSettle();

    expect(exported, isTrue);
  });

  testWidgets("Export… is inert for a project whose file is gone", (tester) async {
    var exported = false;
    await tester.pumpWidget(
      _buildCard(
        '/home/user/projects/glass-paths.ocpt',
        exists: false,
        onExport: () => exported = true,
      ),
    );

    await tester.tap(find.byType(PopupMenuButton<void>));
    await tester.pumpAndSettle();

    final tr = Tr.of(tester.element(find.byType(OcptProjectCard)));
    final exportItem = tester.widget<PopupMenuItem<void>>(
      find.ancestor(
        of: find.text(tr.homeExportProjectAction),
        matching: find.byType(PopupMenuItem<void>),
      ),
    );
    expect(exportItem.enabled, isFalse);

    await tester.tap(find.text(tr.homeExportProjectAction));
    await tester.pumpAndSettle();

    expect(exported, isFalse);
  });

  group("the incompatible-format warning badge", () {
    for (final verdict in [OcptProjectFileVerdict.newer, OcptProjectFileVerdict.foreignDevBuild]) {
      testWidgets("is drawn for a $verdict entry", (tester) async {
        await tester.pumpWidget(
          _buildCard('/home/user/projects/glass-paths.ocpt', verdict: verdict),
        );

        expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
      });
    }

    for (final verdict in [
      null,
      OcptProjectFileVerdict.current,
      OcptProjectFileVerdict.older,
      OcptProjectFileVerdict.unreadable,
    ]) {
      testWidgets("is not drawn for a $verdict entry", (tester) async {
        await tester.pumpWidget(
          _buildCard('/home/user/projects/glass-paths.ocpt', verdict: verdict),
        );

        expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
      });
    }

    testWidgets("the card stays tappable when it is drawn", (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _buildCard(
          '/home/user/projects/glass-paths.ocpt',
          verdict: OcptProjectFileVerdict.newer,
          onTap: () => tapped = true,
        ),
      );

      await tester.tap(find.byType(InkWell).first);

      expect(tapped, isTrue);
    });
  });

  group('sharing badge', () {
    const path = '/home/user/projects/glass-paths.ocpt';
    final dot = find.byKey(const ValueKey('sharing-badge-dot'));

    Color dotColor(WidgetTester tester) =>
        (tester.widget<Container>(dot).decoration! as BoxDecoration).color!;

    testWidgets('an unshared project draws no badge', (tester) async {
      await tester.pumpWidget(_buildCard(path));

      final tr = Tr.of(tester.element(find.byType(OcptProjectCard)));
      expect(find.text(tr.homeSharingHostedLabel), findsNothing);
      expect(find.text(tr.homeSharingSyncedLabel), findsNothing);
      expect(dot, findsNothing);
    });

    testWidgets('a hosted project draws a green dot while its relay runs', (tester) async {
      await tester.pumpWidget(
        _buildCard(path, sharing: OcptProjectSharing.hosted, isRelayOnline: true),
      );

      final tr = Tr.of(tester.element(find.byType(OcptProjectCard)));
      expect(find.text(tr.homeSharingHostedLabel), findsOneWidget);
      expect(find.byIcon(Icons.dns_outlined), findsOneWidget);
      expect(
        dotColor(tester),
        ocpt_theme.ocptTheme.lightThemeData!.extension<OcptSpecificColors>()!.shotStatusShot,
      );
      expect(find.byTooltip(tr.homeSharingHostedOnlineTooltip), findsOneWidget);
    });

    testWidgets('the hosted dot wears a white ring', (tester) async {
      await tester.pumpWidget(
        _buildCard(path, sharing: OcptProjectSharing.hosted, isRelayOnline: true),
      );

      final decoration = tester.widget<Container>(dot).decoration! as BoxDecoration;
      expect(decoration.border, Border.all(color: Colors.white, width: 1.5));
    });

    testWidgets('a hosted project draws a grey dot while its relay is stopped', (tester) async {
      await tester.pumpWidget(_buildCard(path, sharing: OcptProjectSharing.hosted));

      final tr = Tr.of(tester.element(find.byType(OcptProjectCard)));
      expect(dotColor(tester), ocpt_theme.ocptTheme.lightThemeData!.colorScheme.outline);
      expect(find.byTooltip(tr.homeSharingHostedOfflineTooltip), findsOneWidget);
    });

    testWidgets('a synced project draws the word and no dot', (tester) async {
      await tester.pumpWidget(_buildCard(path, sharing: OcptProjectSharing.synced));

      final tr = Tr.of(tester.element(find.byType(OcptProjectCard)));
      expect(find.text(tr.homeSharingSyncedLabel), findsOneWidget);
      expect(find.byIcon(Icons.sync), findsOneWidget);
      expect(dot, findsNothing);
      expect(find.byTooltip(tr.homeSharingSyncedTooltip), findsOneWidget);
    });

    testWidgets('on a narrow card it overlaps neither the other badges nor the menu', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildCard(
          path,
          episodeCount: 3,
          verdict: OcptProjectFileVerdict.newer,
          sharing: OcptProjectSharing.hosted,
          isRelayOnline: true,
          width: 150,
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      final tr = Tr.of(tester.element(find.byType(OcptProjectCard)));
      final sharingRect = tester.getRect(find.text(tr.homeSharingHostedLabel));
      final warningRect = tester.getRect(find.byIcon(Icons.warning_amber_rounded));
      final episodeRect = tester.getRect(find.text(tr.homeProjectEpisodeCount(3)));
      final menuRect = tester.getRect(find.byType(PopupMenuButton<void>));
      expect(sharingRect.overlaps(warningRect), isFalse);
      expect(sharingRect.overlaps(episodeRect), isFalse);
      expect(sharingRect.overlaps(menuRect), isFalse);
    });
  });
}
