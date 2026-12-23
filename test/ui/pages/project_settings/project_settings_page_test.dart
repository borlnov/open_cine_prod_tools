// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_save_location_service.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_minimum_rest.dart';
import 'package:open_cine_prod_tools/types/ocpt_page_format.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_settings_reveal.dart';
import 'package:open_cine_prod_tools/types/ocpt_screenplay_language.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/project_settings_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/project_settings_page.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/project_settings_view.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/widgets/ocpt_project_dictionary_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/widgets/ocpt_project_settings_budget_section.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/widgets/ocpt_project_settings_currency_section.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/widgets/ocpt_project_settings_episodes_section.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/widgets/ocpt_project_settings_minimum_rest_section.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/widgets/ocpt_project_settings_page_format_section.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/widgets/ocpt_project_settings_screenplay_language_section.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_workspace_episode_label.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../ocpt_result_expectations.dart';

/// The navigator [_wrapWithLocalization] mounts, so [_RecordingRouterManager.pop] can close a
/// dialog opened through `showDialog` (the episodes card's own `OcptConfirmDialog`) exactly as the
/// real `GoRouter.pop` would — both push onto the very same root `Navigator`. See
/// `test/ui/pages/workspace/modes/breakdown/breakdown_mode_test.dart`'s own instance of the same
/// pattern.
final _navigatorKey = GlobalKey<NavigatorState>();

/// A router manager whose [pop] records the call — the back button test reads it directly, since
/// this page test pumps [OcptProjectSettingsView] directly, without a real GoRouter for it to
/// operate on — and also pops [_navigatorKey]'s own navigator when it can, so a dialog opened
/// through `showDialog` genuinely closes.
class _RecordingRouterManager extends OcptRouterManager {
  /// Whether [pop] was called at all.
  bool wasPopped = false;

  /// The value [pop] was last called with.
  Object? poppedResult;

  /// Record the pop and its result, then pop the route of the test's own navigator, when it can
  /// pop.
  @override
  void pop<Y extends Object?>([Y? result]) {
    wasPopped = true;
    poppedResult = result;

    final navigator = _navigatorKey.currentState;
    if (navigator != null && navigator.canPop()) {
      navigator.pop(result);
    }
  }
}

/// A [PlatformManager] whose [isMobile] is stubbed, so a test can exercise either of the `Project
/// file` card's own branches without a real platform underneath it — the same double
/// `ocpt_export_manager_documents_and_write_funnel_test.dart`'s own `_StubPlatformManager` already
/// is.
class _StubPlatformManager extends PlatformManager {
  /// Whether this double stands for a mobile platform.
  @override
  final bool isMobile;

  /// Class constructor
  _StubPlatformManager({required this.isMobile});
}

/// A save location service answering [saveLocationAnswer] without ever showing a native dialog,
/// and recording that it was asked — a null answer is the user cancelling the dialog.
class _RecordingSaveLocationService extends OcptSaveLocationService {
  /// The path [pickSaveLocation] hands back, or null to answer as a cancelled dialog.
  final String? saveLocationAnswer;

  /// How many times a save location was asked for.
  int askCount = 0;

  /// The suggested file name of the last [pickSaveLocation] call, or null if it was never called.
  String? lastSuggestedFileName;

  /// The `initialDirectory` of the last [pickSaveLocation] call, or null if it was never called or
  /// none was passed.
  String? lastInitialDirectory;

  /// Class constructor
  _RecordingSaveLocationService({this.saveLocationAnswer}) : super(logger: const SilentLogger());

  /// Count the question, remember the suggested name and the initial directory, and answer with the
  /// canned location.
  @override
  Future<String?> pickSaveLocation({
    required String suggestedFileName,
    required String fileTypeLabel,
    required List<String> extensions,
    String? initialDirectory,
  }) async {
    askCount++;
    lastSuggestedFileName = suggestedFileName;
    lastInitialDirectory = initialDirectory;
    return saveLocationAnswer;
  }
}

/// Wraps [child] with the localization delegates so [Tr.of] lookups resolve in tests, and
/// [_navigatorKey] so [_RecordingRouterManager.pop] can close a dialog opened through
/// `showDialog`.
Widget _wrapWithLocalization(Widget child) => MaterialApp(
  navigatorKey: _navigatorKey,
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  home: child,
);

/// Run the tests of [OcptProjectSettingsPage].
void main() {
  late OcptPropertiesManager propertiesManager;
  late Directory tempDir;
  late OcptProjectsManager projectsManager;
  late _RecordingRouterManager routerManager;

  setUpAll(() async {
    // OcptProjectsManager logs through appLogger(), which requires a global manager instance to
    // be set; merely accessing it creates the (otherwise unused) singleton.
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  setUp(() async {
    await propertiesManager.deleteAll();
    tempDir = await Directory.systemTemp.createTemp("ocpt_project_settings_page_test_");
    projectsManager = OcptProjectsManager(
      propertiesManager: propertiesManager,
      appLanguageCode: () => "en",
    );
    await projectsManager.initLifeCycle();
    await projectsManager.createProject(
      name: "My Movie",
      filePath: p.join(tempDir.path, "movie.ocpt"),
    );

    final managers = globalGetIt();
    if (managers.isRegistered<OcptRouterManager>()) {
      await managers.unregister<OcptRouterManager>();
    }
    routerManager = _RecordingRouterManager();
    managers.registerSingleton<OcptRouterManager>(routerManager);
  });

  tearDown(() async {
    await projectsManager.disposeLifeCycle();
    await tempDir.delete(recursive: true);
  });

  /// Pumps [OcptProjectSettingsView] backed by a fresh [OcptProjectSettingsBloc] reading/writing
  /// through [projectsManager], returning the bloc so tests can inspect its state.
  ///
  /// The surface is made tall enough for the episodes card's own rows to sit fully on screen
  /// (the default 800×600 clips them below the fold, `OcptPersonSheet`'s own test fixture facing
  /// the same thing): every affordance below has to actually be tappable, not merely present in
  /// the tree.
  Future<OcptProjectSettingsBloc> pumpView(
    WidgetTester tester, {
    OcptExportManager? exportManager,
    OcptFolderLauncher? launchFolder,
  }) async {
    // Tall enough for the episodes card's own rows to sit fully on screen, even with the budget
    // defaults card and the project file card now sharing the page above it.
    await tester.binding.setSurfaceSize(const Size(800, 2300));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final bloc = OcptProjectSettingsBloc(
      projectsManager: projectsManager,
      exportManager: exportManager,
      launchFolder: launchFolder,
    );
    addTearDown(bloc.close);

    await tester.pumpWidget(
      _wrapWithLocalization(
        BlocProvider<OcptProjectSettingsBloc>.value(
          value: bloc,
          child: const OcptProjectSettingsView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    return bloc;
  }

  /// Pumps [OcptProjectSettingsView] on a surface deliberately too short for its four cards, so
  /// the episodes card starts below the fold and a reveal has somewhere to scroll to.
  Future<void> pumpShortView(WidgetTester tester, {OcptProjectSettingsReveal? reveal}) async {
    await tester.binding.setSurfaceSize(const Size(800, 500));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final bloc = OcptProjectSettingsBloc(projectsManager: projectsManager);
    addTearDown(bloc.close);

    await tester.pumpWidget(
      _wrapWithLocalization(
        BlocProvider<OcptProjectSettingsBloc>.value(
          value: bloc,
          child: OcptProjectSettingsView(reveal: reveal),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// A finder scoped to the minimum rest section's own field, so it can't collide with the
  /// episodes card's own number and title fields — all three being plain `TextField`s on this
  /// page.
  Finder minimumRestField() => find.descendant(
    of: find.byType(OcptProjectSettingsMinimumRestSection),
    matching: find.byType(TextField),
  );

  /// A finder scoped to the budget defaults section's own VAT rate field — the first of its three
  /// `TextField`s, so it can't collide with the meal and snack price fields sharing the same card.
  Finder budgetVatRateField() => find
      .descendant(
        of: find.byType(OcptProjectSettingsBudgetSection),
        matching: find.byType(TextField),
      )
      .first;

  /// A finder scoped to the episodes card, matching [inner] inside it alone.
  Finder inEpisodesSection(Finder inner) =>
      find.descendant(of: find.byType(OcptProjectSettingsEpisodesSection), matching: inner);

  /// Creates a second episode directly through the very service the bloc itself reaches for,
  /// returning its freshly minted id — the multi-episode fixture every reorder/delete test below
  /// builds on, extending [projectsManager]'s own single-screenplay project rather than a parallel
  /// one.
  Future<String> addEpisode({String title = "", int? number}) async {
    final id = await projectsManager.screenplayService
        .createEpisode(
          database: projectsManager.currentProject!.database,
          title: title,
          number: number,
        )
        .maybeValueOrFail;
    return id!;
  }

  testWidgets("renders both sections with the project's current settings", (tester) async {
    await pumpView(tester);

    expect(find.byType(OcptProjectSettingsCurrencySection), findsOneWidget);
    expect(find.byType(OcptProjectSettingsBudgetSection), findsOneWidget);
    expect(find.byType(OcptProjectSettingsPageFormatSection), findsOneWidget);
    expect(find.byType(OcptProjectSettingsScreenplayLanguageSection), findsOneWidget);
    expect(find.byType(OcptProjectSettingsMinimumRestSection), findsOneWidget);
    expect(find.byType(OcptProjectSettingsEpisodesSection), findsOneWidget);

    final context = tester.element(find.byType(OcptProjectSettingsView));
    final tr = Tr.of(context);
    expect(find.text(tr.projectSettingsPageTitle), findsOneWidget);

    // Asserts against whatever the manager actually seeded, not a hardcoded EUR: the device
    // locale running the test may suggest a different one.
    final currencyCode = await projectsManager.loadCurrentProjectCurrencyCode().maybeValueOrFail;
    final currencySymbol = NumberFormat.simpleCurrency(name: currencyCode).currencySymbol;
    expect(find.text("$currencyCode — $currencySymbol"), findsOneWidget);
  });

  testWidgets("picking a currency writes it to the project and marks the state changed", (
    tester,
  ) async {
    final bloc = await pumpView(tester);
    final initialCode = await projectsManager.loadCurrentProjectCurrencyCode().maybeValueOrFail;
    final otherCode = initialCode == "USD" ? "GBP" : "USD";
    final otherSymbol = NumberFormat.simpleCurrency(name: otherCode).currencySymbol;

    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text("$otherCode — $otherSymbol").last);
    await tester.pumpAndSettle();

    expect(bloc.state.currencyCode, otherCode);
    expect(bloc.state.hasChanged, isTrue);
    expect(await projectsManager.loadCurrentProjectCurrencyCode().maybeValueOrFail, otherCode);
  });

  testWidgets("picking a page format writes it to the project and marks the state changed", (
    tester,
  ) async {
    final bloc = await pumpView(tester);
    final initialFormat = await projectsManager.loadCurrentProjectPageFormat().maybeValueOrFail;
    final otherFormat = initialFormat == OcptPageFormat.usLetter
        ? OcptPageFormat.a4
        : OcptPageFormat.usLetter;

    await tester.tap(find.byType(DropdownButton<OcptPageFormat>));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(OcptProjectSettingsView));
    final tr = Tr.of(context);
    final otherLabel = otherFormat == OcptPageFormat.a4
        ? tr.editorPageSetupA4Option
        : tr.editorPageSetupUsLetterOption;
    await tester.tap(find.text(otherLabel).last);
    await tester.pumpAndSettle();

    expect(bloc.state.pageFormat, otherFormat);
    expect(bloc.state.hasChanged, isTrue);
    expect(await projectsManager.loadCurrentProjectPageFormat().maybeValueOrFail, otherFormat);
  });

  testWidgets("shows the project's currently seeded screenplay language", (tester) async {
    await pumpView(tester);

    final language = await projectsManager.loadCurrentProjectScreenplayLanguage().maybeValueOrFail;
    final context = tester.element(find.byType(OcptProjectSettingsView));
    final tr = Tr.of(context);
    final label = switch (language) {
      OcptScreenplayLanguage.fr => tr.projectSettingsScreenplayLanguageFrenchOption,
      OcptScreenplayLanguage.enGb => tr.projectSettingsScreenplayLanguageEnglishOption,
      null => tr.projectSettingsScreenplayLanguageNoneOption,
    };
    expect(find.text(label), findsOneWidget);
  });

  testWidgets(
    "picking a screenplay language writes it to the project and marks the state changed",
    (tester) async {
      final bloc = await pumpView(tester);
      final initialLanguage = await projectsManager
          .loadCurrentProjectScreenplayLanguage()
          .maybeValueOrFail;
      final otherLanguage = initialLanguage == OcptScreenplayLanguage.fr
          ? OcptScreenplayLanguage.enGb
          : OcptScreenplayLanguage.fr;

      await tester.tap(find.byType(DropdownButton<OcptScreenplayLanguage?>));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(OcptProjectSettingsView));
      final tr = Tr.of(context);
      final otherLabel = otherLanguage == OcptScreenplayLanguage.fr
          ? tr.projectSettingsScreenplayLanguageFrenchOption
          : tr.projectSettingsScreenplayLanguageEnglishOption;
      await tester.tap(find.text(otherLabel).last);
      await tester.pumpAndSettle();

      expect(bloc.state.screenplayLanguage, otherLanguage);
      expect(bloc.state.hasChanged, isTrue);
      expect(
        await projectsManager.loadCurrentProjectScreenplayLanguage().maybeValueOrFail,
        otherLanguage,
      );
    },
  );

  testWidgets("picking None writes null to the project", (tester) async {
    final bloc = await pumpView(tester);

    await tester.tap(find.byType(DropdownButton<OcptScreenplayLanguage?>));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(OcptProjectSettingsView));
    final tr = Tr.of(context);
    await tester.tap(find.text(tr.projectSettingsScreenplayLanguageNoneOption).last);
    await tester.pumpAndSettle();

    expect(bloc.state.screenplayLanguage, isNull);
    expect(bloc.state.hasChanged, isTrue);
    expect(await projectsManager.loadCurrentProjectScreenplayLanguage().maybeValueOrFail, isNull);
  });

  testWidgets("the dictionary section shows the empty state for a project with no learned word", (
    tester,
  ) async {
    await pumpView(tester);

    final context = tester.element(find.byType(OcptProjectSettingsView));
    final tr = Tr.of(context);
    expect(find.text(tr.projectSettingsDictionaryEmpty), findsOneWidget);
  });

  testWidgets("the dictionary section shows the count line for a project with learned words", (
    tester,
  ) async {
    final database = projectsManager.currentProject!.database;
    await projectsManager.projectDictionaryService
        .learnWord(database: database, word: "Marie")
        .okOrFail;
    await projectsManager.projectDictionaryService
        .learnWord(database: database, word: "Zorglurbe")
        .okOrFail;

    await pumpView(tester);

    final context = tester.element(find.byType(OcptProjectSettingsView));
    final tr = Tr.of(context);
    expect(find.text(tr.projectSettingsDictionaryWordCount(2)), findsOneWidget);
    expect(find.text(tr.projectSettingsDictionaryEmpty), findsNothing);
  });

  testWidgets("the dictionary dialog's report reaches the service, and the section reflects it", (
    tester,
  ) async {
    final database = projectsManager.currentProject!.database;
    await projectsManager.projectDictionaryService
        .learnWord(database: database, word: "Marie")
        .okOrFail;

    final bloc = await pumpView(tester);
    final tr = Tr.of(tester.element(find.byType(OcptProjectSettingsView)));

    await tester.tap(find.widgetWithText(OutlinedButton, tr.projectSettingsDictionaryEditAction));
    await tester.pumpAndSettle();

    expect(find.byType(OcptProjectDictionaryDialog), findsOneWidget);

    // Remove the seeded "Marie".
    await tester.tap(find.byTooltip(tr.projectDictionaryRemoveTooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr.projectDictionaryRemoveConfirmYesAction));
    await tester.pumpAndSettle();

    // Add a fresh word.
    final addField = find
        .descendant(of: find.byType(OcptProjectDictionaryDialog), matching: find.byType(TextField))
        .last;
    await tester.enterText(addField, "Zorglurbe");
    await tester.tap(find.widgetWithText(FilledButton, tr.projectDictionaryAddAction));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, tr.projectDictionaryCloseAction));
    await tester.pumpAndSettle();

    expect(bloc.state.hasChanged, isTrue);
    expect(bloc.state.dictionaryWords, ["Zorglurbe"]);

    final persisted = await projectsManager.projectDictionaryService
        .loadWords(database: database)
        .valueOrFail;
    expect(persisted, ["Zorglurbe"]);

    // The section, back on screen once the dialog closed, reflects the very same word list.
    expect(find.text(tr.projectSettingsDictionaryWordCount(1)), findsOneWidget);
  });

  testWidgets("closing the dictionary dialog with nothing touched leaves the state unchanged", (
    tester,
  ) async {
    final database = projectsManager.currentProject!.database;
    await projectsManager.projectDictionaryService
        .learnWord(database: database, word: "Marie")
        .okOrFail;

    final bloc = await pumpView(tester);
    final tr = Tr.of(tester.element(find.byType(OcptProjectSettingsView)));

    await tester.tap(find.widgetWithText(OutlinedButton, tr.projectSettingsDictionaryEditAction));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, tr.projectDictionaryCloseAction));
    await tester.pumpAndSettle();

    expect(bloc.state.hasChanged, isFalse);
    expect(bloc.state.dictionaryWords, ["Marie"]);
  });

  testWidgets("shows the project's currently recorded minimum rest, in hours", (tester) async {
    await projectsManager.saveCurrentProjectMinimumRestMinutes(90).okOrFail;

    await pumpView(tester);

    expect(find.text(ocptMinimumRestHoursTextOf(90)), findsOneWidget);
  });

  testWidgets("typing a minimum rest in hours writes the minutes it makes to the project", (
    tester,
  ) async {
    final bloc = await pumpView(tester);

    await tester.enterText(minimumRestField(), "11");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(bloc.state.minimumRestMinutes, 660);
    expect(bloc.state.hasChanged, isTrue);
    expect(await projectsManager.loadCurrentProjectMinimumRestMinutes().maybeValueOrFail, 660);
  });

  testWidgets("a committed minimum rest can be typed over again", (tester) async {
    await projectsManager.saveCurrentProjectMinimumRestMinutes(660).okOrFail;
    final bloc = await pumpView(tester);

    // What the field shows after a commit is what it accepts back: the digits alone, the unit
    // being the field's own suffix.
    expect(find.text("11"), findsOneWidget);

    await tester.enterText(minimumRestField(), "12,5");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(bloc.state.minimumRestMinutes, 750);
    expect(await projectsManager.loadCurrentProjectMinimumRestMinutes().maybeValueOrFail, 750);
    expect(find.text("12.5"), findsOneWidget);
  });

  testWidgets("clearing the minimum rest writes null to the project", (tester) async {
    await projectsManager.saveCurrentProjectMinimumRestMinutes(660).okOrFail;
    final bloc = await pumpView(tester);

    await tester.enterText(minimumRestField(), "");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(bloc.state.minimumRestMinutes, isNull);
    expect(bloc.state.hasChanged, isTrue);
    expect(await projectsManager.loadCurrentProjectMinimumRestMinutes().maybeValueOrFail, isNull);
  });

  testWidgets("a zero or negative minimum rest is rejected and nothing is written", (tester) async {
    await projectsManager.saveCurrentProjectMinimumRestMinutes(90).okOrFail;
    final bloc = await pumpView(tester);

    await tester.enterText(minimumRestField(), "-5");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(bloc.state.minimumRestMinutes, 90);
    expect(bloc.state.hasChanged, isFalse);
    expect(await projectsManager.loadCurrentProjectMinimumRestMinutes().maybeValueOrFail, 90);
    // The field reverts to the last committed value's own reading.
    expect(find.text(ocptMinimumRestHoursTextOf(90)), findsOneWidget);
  });

  testWidgets("typing a default VAT rate in per cent writes the basis points it makes", (
    tester,
  ) async {
    final bloc = await pumpView(tester);

    await tester.enterText(budgetVatRateField(), "20");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(bloc.state.defaultVatRateBasisPoints, 2000);
    expect(bloc.state.hasChanged, isTrue);
    expect(
      await projectsManager.loadCurrentProjectDefaultVatRateBasisPoints().maybeValueOrFail,
      2000,
    );
  });

  testWidgets("the No rate button clears a recorded default VAT rate", (tester) async {
    await projectsManager.saveCurrentProjectDefaultVatRateBasisPoints(2000).okOrFail;
    final bloc = await pumpView(tester);
    final tr = Tr.of(tester.element(find.byType(OcptProjectSettingsView)));

    await tester.tap(find.widgetWithText(TextButton, tr.projectSettingsBudgetVatRateNoRateAction));
    await tester.pumpAndSettle();

    expect(bloc.state.defaultVatRateBasisPoints, isNull);
    expect(bloc.state.hasChanged, isTrue);
    expect(
      await projectsManager.loadCurrentProjectDefaultVatRateBasisPoints().maybeValueOrFail,
      isNull,
    );
  });

  testWidgets("tapping the back arrow pops with whether anything changed", (tester) async {
    final bloc = await pumpView(tester);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(routerManager.wasPopped, isTrue);
    expect(routerManager.poppedResult, bloc.state.hasChanged);
    expect(routerManager.poppedResult, isFalse);
  });

  testWidgets("popping after a change hands back true", (tester) async {
    await pumpView(tester);
    final initialFormat = await projectsManager.loadCurrentProjectPageFormat().maybeValueOrFail;
    final otherFormat = initialFormat == OcptPageFormat.usLetter
        ? OcptPageFormat.a4
        : OcptPageFormat.usLetter;

    await tester.tap(find.byType(DropdownButton<OcptPageFormat>));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(OcptProjectSettingsView));
    final tr = Tr.of(context);
    final otherLabel = otherFormat == OcptPageFormat.a4
        ? tr.editorPageSetupA4Option
        : tr.editorPageSetupUsLetterOption;
    await tester.tap(find.text(otherLabel).last);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(routerManager.poppedResult, isTrue);
  });

  testWidgets("the episodes card lists the project's episodes in order", (tester) async {
    final secondId = await addEpisode(title: "Les falaises");

    final bloc = await pumpView(tester);

    expect(bloc.state.episodes.map((episode) => episode.id).toList(), [
      bloc.state.episodes.first.id,
      secondId,
    ]);
    final fields = tester.widgetList<TextField>(inEpisodesSection(find.byType(TextField))).toList();
    // Two rows, number field then title field each: the seeded episode ("My Movie", numbered 1 by
    // `OcptProjectsManager.createProject`) first, the freshly added one second.
    expect(fields[0].controller!.text, "1");
    expect(fields[1].controller!.text, "My Movie");
    expect(fields[2].controller!.text, "2");
    expect(fields[3].controller!.text, "Les falaises");
  });

  testWidgets("tapping + Add appends a new episode", (tester) async {
    final bloc = await pumpView(tester);
    final tr = Tr.of(tester.element(find.byType(OcptProjectSettingsView)));

    await tester.tap(find.widgetWithText(OutlinedButton, tr.projectSettingsEpisodeAddAction));
    await tester.pumpAndSettle();

    expect(bloc.state.episodes.length, 2);
    expect(bloc.state.episodes.last.number, 2);
    expect(bloc.state.hasChanged, isTrue);
    final episodesInDatabase = await projectsManager.screenplayService
        .loadEpisodes(database: projectsManager.currentProject!.database)
        .valueOrFail;
    expect(episodesInDatabase.length, 2);

    // The home card's badge learns about it without waiting for the project to be closed: an app
    // quit from here would never reach that close.
    final recents = await propertiesManager.recentProjects.loadOrNull();
    expect(recents?.first.episodeCount, 2);
  });

  testWidgets("renaming and renumbering an episode writes it to the project", (tester) async {
    final bloc = await pumpView(tester);
    final rowFields = inEpisodesSection(find.byType(TextField));

    await tester.enterText(rowFields.at(1), "Le départ");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    await tester.enterText(rowFields.at(0), "5");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(bloc.state.episodes.single.title, "Le départ");
    expect(bloc.state.episodes.single.number, 5);
    expect(bloc.state.hasChanged, isTrue);
    final episodesInDatabase = await projectsManager.screenplayService
        .loadEpisodes(database: projectsManager.currentProject!.database)
        .valueOrFail;
    expect(episodesInDatabase.single.title, "Le départ");
    expect(episodesInDatabase.single.number, 5);
  });

  testWidgets("the up and down controls reorder episodes without renumbering them", (tester) async {
    final secondId = await addEpisode(title: "Les falaises");
    final bloc = await pumpView(tester);
    final firstId = bloc.state.episodes.first.id;
    expect(bloc.state.episodes.map((episode) => episode.id).toList(), [firstId, secondId]);

    final tr = Tr.of(tester.element(find.byType(OcptProjectSettingsView)));
    await tester.tap(find.byTooltip(tr.projectSettingsEpisodeMoveDownTooltip).first);
    await tester.pumpAndSettle();

    expect(bloc.state.episodes.map((episode) => episode.id).toList(), [secondId, firstId]);
    expect(bloc.state.hasChanged, isTrue);
    // `sortKey` alone changed — the printed numbers are untouched by a reorder.
    expect(bloc.state.episodes.firstWhere((episode) => episode.id == firstId).number, 1);
    expect(bloc.state.episodes.firstWhere((episode) => episode.id == secondId).number, 2);
  });

  testWidgets("the up control is withheld on the first row and the down control on the last", (
    tester,
  ) async {
    await addEpisode(title: "Les falaises");
    await pumpView(tester);
    final tr = Tr.of(tester.element(find.byType(OcptProjectSettingsView)));

    // `find.byTooltip` matches the `Tooltip` wrapping an `IconButton`, not the button itself, so
    // its own `onPressed` (null being exactly what "withheld" means here) is read off a widget
    // predicate instead.
    final upButtons = tester
        .widgetList<IconButton>(
          find.byWidgetPredicate(
            (widget) =>
                widget is IconButton && widget.tooltip == tr.projectSettingsEpisodeMoveUpTooltip,
          ),
        )
        .toList();
    final downButtons = tester
        .widgetList<IconButton>(
          find.byWidgetPredicate(
            (widget) =>
                widget is IconButton && widget.tooltip == tr.projectSettingsEpisodeMoveDownTooltip,
          ),
        )
        .toList();

    expect(upButtons[0].onPressed, isNull);
    expect(upButtons[1].onPressed, isNotNull);
    expect(downButtons[0].onPressed, isNotNull);
    expect(downButtons[1].onPressed, isNull);
  });

  testWidgets("the delete action is withheld on a project holding a single episode", (
    tester,
  ) async {
    await pumpView(tester);
    final tr = Tr.of(tester.element(find.byType(OcptProjectSettingsView)));

    expect(find.byTooltip(tr.projectSettingsEpisodeDeleteTooltip), findsNothing);
  });

  testWidgets("deleting an episode asks for confirmation, then removes it", (tester) async {
    final secondId = await addEpisode(title: "Les falaises");
    // The fixture stands for an episode the user added, so the recent-projects entry counts it
    // too — which is what makes the assertion on that count below say something.
    await projectsManager.recordCurrentProjectEpisodeCount().okOrFail;
    final bloc = await pumpView(tester);
    final tr = Tr.of(tester.element(find.byType(OcptProjectSettingsView)));
    final firstEpisode = bloc.state.episodes.first;

    await tester.tap(find.byTooltip(tr.projectSettingsEpisodeDeleteTooltip).first);
    await tester.pumpAndSettle();

    expect(find.byType(OcptConfirmDialog), findsOneWidget);
    expect(
      find.text(
        tr.projectSettingsDeleteEpisodeConfirmTitle(ocptWorkspaceEpisodeLabelOf(tr, firstEpisode)),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text(tr.projectSettingsDeleteEpisodeConfirmDeleteAction));
    await tester.pumpAndSettle();

    expect(bloc.state.episodes.single.id, secondId);
    expect(bloc.state.hasChanged, isTrue);
    final episodesInDatabase = await projectsManager.screenplayService
        .loadEpisodes(database: projectsManager.currentProject!.database)
        .valueOrFail;
    expect(episodesInDatabase.single.id, secondId);

    // The home card's badge is brought back down to one episode straight away, exactly as adding
    // one raises it.
    final recents = await propertiesManager.recentProjects.loadOrNull();
    expect(recents?.first.episodeCount, 1);
  });

  testWidgets("an episode that has takes is not deleted: a notice says why, and nothing is asked", (
    tester,
  ) async {
    final secondId = await addEpisode(title: "Les falaises");
    final database = projectsManager.currentProject!.database;
    await projectsManager.screenplayService
        .saveScreenplayText(
          database: database,
          screenplayId: secondId,
          fountainText: "INT. HOUSE - DAY\n\nAction.\n",
          snapshotReason: OcptSnapshotReason.manual,
        )
        .okOrFail;
    final scenes = await (database.select(
      database.ocptScenesTable,
    )..where((table) => table.screenplayId.equals(secondId))).get();
    final shotId = await projectsManager.shotListService
        .createShot(database: database, screenplayId: secondId, sceneId: scenes.single.id)
        .valueOrFail;
    final dayId = await projectsManager.scheduleService
        .createDay(database: database, date: DateTime(2026, 8, 10))
        .valueOrFail;
    final bloc = await pumpView(tester);
    // Made once the page is open, as another device shooting would: the count is read at the click.
    await projectsManager.onSetService
        .createTake(database: database, shotId: shotId, shootingDayId: dayId)
        .valueOrFail;
    final tr = Tr.of(tester.element(find.byType(OcptProjectSettingsView)));
    final second = bloc.state.episodes.last;

    for (var click = 0; click < 2; click++) {
      await tester.tap(find.byTooltip(tr.projectSettingsEpisodeDeleteTooltip).last);
      await tester.pumpAndSettle();

      expect(find.byType(OcptConfirmDialog), findsNothing);
      expect(
        find.text(
          tr.projectSettingsDeleteEpisodeRefusedNotice(1, ocptWorkspaceEpisodeLabelOf(tr, second)),
        ),
        findsOneWidget,
      );
    }
    expect(bloc.state.episodes.length, 2);
    expect(bloc.state.episodeDeletionPrompt, isNull);
    expect(bloc.state.hasChanged, isFalse);
  });

  testWidgets("cancelling the delete confirmation leaves the episode in place", (tester) async {
    await addEpisode(title: "Les falaises");
    final bloc = await pumpView(tester);
    final tr = Tr.of(tester.element(find.byType(OcptProjectSettingsView)));

    await tester.tap(find.byTooltip(tr.projectSettingsEpisodeDeleteTooltip).first);
    await tester.pumpAndSettle();

    await tester.tap(find.text(tr.projectSettingsDeleteEpisodeConfirmCancelAction));
    await tester.pumpAndSettle();

    expect(bloc.state.episodes.length, 2);
    expect(bloc.state.hasChanged, isFalse);
  });

  testWidgets("opened for the episodes card, the page scrolls it into view", (tester) async {
    await pumpShortView(tester, reveal: OcptProjectSettingsReveal.episodes);

    final card = find.byType(OcptProjectSettingsEpisodesSection);
    expect(tester.getTopLeft(card).dy, lessThan(500));
    expect(tester.getBottomLeft(card).dy, greaterThan(0));
  });

  testWidgets("opened plainly, the page stays at the top", (tester) async {
    await pumpShortView(tester);

    // The very same card the reveal brings up, left below the fold of the same short surface.
    expect(tester.getTopLeft(find.byType(OcptProjectSettingsEpisodesSection)).dy, greaterThan(500));
  });

  group("the Project file card", () {
    testWidgets("shows the currently open project's own file path", (tester) async {
      await pumpView(tester);

      expect(find.text(projectsManager.currentProject!.path), findsOneWidget);
    });

    testWidgets("Move… shows the save dialog and moves the project's file there", (tester) async {
      final oldPath = projectsManager.currentProject!.path;
      final newPath = p.join(tempDir.path, "moved.ocpt");
      final saveLocationService = _RecordingSaveLocationService(saveLocationAnswer: newPath);
      final exportManager = OcptExportManager(
        fileSelectorManager: FileSelectorManager(),
        platformManager: _StubPlatformManager(isMobile: false),
        saveLocationService: saveLocationService,
      );

      final bloc = await pumpView(tester, exportManager: exportManager);
      final tr = Tr.of(tester.element(find.byType(OcptProjectSettingsView)));

      await tester.tap(find.text(tr.projectSettingsMoveAction));
      await tester.pumpAndSettle();

      // The move itself is real file/database I/O (`VACUUM INTO`, opening the copy), which only
      // progresses while `runAsync` hands control back to the real event loop — the faked clock
      // `pumpAndSettle` otherwise drives never advances it (`AGENTS.md`'s own "real I/O and
      // runAsync" pitfall), exactly what `home_page_test.dart`'s own `importTheProject` works
      // around the same way.
      for (var round = 0; round < 4; round++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
        await tester.pumpAndSettle();
      }

      expect(saveLocationService.askCount, 1);
      expect(saveLocationService.lastSuggestedFileName, p.basename(oldPath));
      expect(saveLocationService.lastInitialDirectory, p.dirname(oldPath));
      expect(bloc.state.projectFilePath, newPath);
      expect(find.text(newPath), findsOneWidget);
      expect(File(oldPath).existsSync(), isFalse);
      expect(File(newPath).existsSync(), isTrue);
      expect(projectsManager.currentProject?.path, newPath);
    });

    testWidgets("cancelling the save dialog leaves the project exactly where it was", (
      tester,
    ) async {
      final oldPath = projectsManager.currentProject!.path;
      final saveLocationService = _RecordingSaveLocationService();
      final exportManager = OcptExportManager(
        fileSelectorManager: FileSelectorManager(),
        platformManager: _StubPlatformManager(isMobile: false),
        saveLocationService: saveLocationService,
      );

      final bloc = await pumpView(tester, exportManager: exportManager);
      final tr = Tr.of(tester.element(find.byType(OcptProjectSettingsView)));

      await tester.tap(find.text(tr.projectSettingsMoveAction));
      await tester.pumpAndSettle();

      expect(saveLocationService.askCount, 1);
      expect(bloc.state.projectFilePath, oldPath);
      expect(File(oldPath).existsSync(), isTrue);
    });

    testWidgets("moving onto an existing file shows the existing error and touches nothing", (
      tester,
    ) async {
      final oldPath = projectsManager.currentProject!.path;
      final existingPath = p.join(tempDir.path, "existing.ocpt");
      File(existingPath).writeAsStringSync("not a project");
      final saveLocationService = _RecordingSaveLocationService(saveLocationAnswer: existingPath);
      final exportManager = OcptExportManager(
        fileSelectorManager: FileSelectorManager(),
        platformManager: _StubPlatformManager(isMobile: false),
        saveLocationService: saveLocationService,
      );

      final bloc = await pumpView(tester, exportManager: exportManager);
      final tr = Tr.of(tester.element(find.byType(OcptProjectSettingsView)));

      await tester.tap(find.text(tr.projectSettingsMoveAction));
      await tester.pumpAndSettle();

      expect(find.text(tr.homeErrorFileAlreadyExists), findsOneWidget);
      expect(bloc.state.projectFilePath, oldPath);
      expect(File(oldPath).existsSync(), isTrue);
      expect(File(existingPath).readAsStringSync(), "not a project");
    });

    testWidgets("Show in folder says so when no application can open the folder", (tester) async {
      final exportManager = OcptExportManager(
        fileSelectorManager: FileSelectorManager(),
        platformManager: _StubPlatformManager(isMobile: false),
      );

      Uri? launchedFolder;
      await pumpView(
        tester,
        exportManager: exportManager,
        // What a desktop with no file manager installed answers.
        launchFolder: (folder) async {
          launchedFolder = folder;
          return false;
        },
      );
      final tr = Tr.of(tester.element(find.byType(OcptProjectSettingsView)));

      await tester.tap(find.text(tr.projectSettingsShowInFolderAction));
      await tester.pumpAndSettle();

      expect(launchedFolder, Uri.directory(p.dirname(projectsManager.currentProject!.path)));
      expect(find.text(tr.projectSettingsShowInFolderFailedMessage), findsOneWidget);
    });

    testWidgets("on mobile, Move… and Show in folder are both withheld", (tester) async {
      final exportManager = OcptExportManager(
        fileSelectorManager: FileSelectorManager(),
        platformManager: _StubPlatformManager(isMobile: true),
      );

      await pumpView(tester, exportManager: exportManager);
      final tr = Tr.of(tester.element(find.byType(OcptProjectSettingsView)));

      expect(find.text(tr.projectSettingsMoveAction), findsNothing);
      expect(find.text(tr.projectSettingsShowInFolderAction), findsNothing);
      // The path itself is still shown.
      expect(find.text(projectsManager.currentProject!.path), findsOneWidget);
    });
  });
}
