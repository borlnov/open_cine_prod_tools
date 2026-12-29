// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_entry.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_file_compatibility.dart';
import 'package:open_cine_prod_tools/models/ocpt_skipped_asset.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_export_entry.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict_card.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_resource_group_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_tax_basis.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_file_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_export_pdf_options_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_help_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_page_setup_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_title_page_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/home/widgets/ocpt_home_import_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/home/widgets/ocpt_new_project_name_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/home/widgets/ocpt_project_file_newer_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/home/widgets/ocpt_project_package_skipped_files_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/widgets/ocpt_project_dictionary_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_help_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_sheets_export_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_allowance_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_commitment_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_entry_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_financial_report_export_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_financing_plan_export_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_mode_help_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_new_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_quote_export_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_resource_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_revenue_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_share_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_help_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_script_report_export_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_skip_take_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_mode_help_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_contact_list_export_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_help_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_call_sheets_export_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_day_out_of_days_export_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_help_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_named_call_sheets_export_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_one_line_schedule_export_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_shooting_plan_export_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_shooting_plan_xlsx_export_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_sides_export_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_scenario_coverage_export_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_help_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_export_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_edit_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_edit_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_name_prompt_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_project_version_create_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_export_dialog.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_popup_dialog.dart';

import '../pages/workspace/widgets/ocpt_conflicts_test_doubles.dart';
import 'ocpt_dialogs_phone_width_test_doubles.dart';
import 'ocpt_popup_dialog_test_doubles.dart';

/// A sentence long enough to wrap several times at 390 px.
const _long =
    'Every set of this location, its scenes and its availabilities go with it, on every device '
    'of the team, and nothing brings them back but a saved version of the project.';

/// A project file made by a newer build.
const _newer = OcptProjectFileCompatibility(
  filePath: '/home/someone/films/a-rather-long-project-name.ocpt',
  fileSchemaVersion: 12,
  appSchemaVersion: 9,
  verdict: OcptProjectFileVerdict.newer,
  isRunningBuildPreRelease: false,
  runningAppVersion: '1.0.0',
);

/// Files a package left out.
const _skipped = [
  OcptSkippedAsset(
    assetId: 'a1',
    label: 'Location photo of the old mill',
    originalPath: '/home/someone/pictures/a-very-long-folder/mill.jpg',
  ),
];

/// A cash journal entry to edit.
final _entry = OcptBudgetEntry(
  id: 'e1',
  date: DateTime(2026, 1, 15),
  label: 'Camera rental',
  accountId: null,
  debitCents: 12000,
  creditCents: 0,
  isTaxInclusive: true,
  vatRateBasisPoints: 2000,
  voucherNumber: 'J-007',
  sortKey: 'a0',
  resourceId: null,
  revenueId: null,
  shareId: null,
  commitmentId: null,
  personId: null,
);

/// Get a card of a field written on two devices.
OcptFieldConflictCard _fieldCard() {
  final row = testFieldRow();

  return OcptFieldConflictCard(conflicts: [row], others: const []);
}

/// Every form and export dialog, built as its caller builds it.
final Map<String, WidgetBuilder> _dialogs = {
  'confirm': (context) => const OcptConfirmDialog(
    title: 'Delete the location',
    message: _long,
    cancelLabel: 'Cancel',
    confirmLabel: 'Delete the location',
  ),
  'confirm with an alternative': (context) => const OcptConfirmDialog(
    title: 'Delete the location',
    message: _long,
    cancelLabel: 'Cancel',
    confirmLabel: 'Delete everything',
    alternativeLabel: 'Keep the sets',
  ),
  'import': (context) => const OcptHomeImportDialog(),
  'new project name': (context) => const OcptNewProjectNameDialog(),
  'newer project file': (context) => const OcptProjectFileNewerDialog(compatibility: _newer),
  'skipped files': (context) => const OcptProjectPackageSkippedFilesDialog(skippedAssets: _skipped),
  'dictionary': (context) => const OcptProjectDictionaryDialog(
    words: ['marie', 'Anticonstitutionnellement', 'Delacroix-Beaumont'],
  ),
  'page setup': (context) => const OcptEditorPageSetupDialog(current: OcptPageSetup.standard()),
  'pdf options': (context) =>
      const OcptEditorExportPdfOptionsDialog(current: OcptPageSetup.standard()),
  'title page': (context) => const OcptEditorTitlePageDialog(current: null),
  'conflict edit': (context) => OcptConflictEditDialog(
    group: testConflictGroup(),
    deviceLabel: (id) => 'The camera tablet',
    locationLabel: 'Sequence 4',
  ),
  'conflict field edit': (context) => OcptConflictFieldEditDialog(
    card: _fieldCard(),
    deviceLabel: (id) => 'The camera tablet',
    valueText: (value) => '$value',
    placeLabel: 'Sequence 12 › 12/1 › Framing',
  ),
  'name prompt': (context) => const OcptNamePromptDialog(),
  'version create': (context) => const OcptProjectVersionCreateDialog(),
  'workspace export': (context) => const OcptWorkspaceExportDialog<String>(
    title: 'Export',
    message: _long,
    isPreviewingVersion: true,
    entries: [
      OcptWorkspaceExportEntry(
        value: 'pdf',
        title: 'Screenplay',
        description: _long,
        formatLabel: '.pdf',
      ),
    ],
  ),
  'contact list export': (context) =>
      const OcptContactListExportDialog(current: OcptPageSetup.standard()),
  'day out of days export': (context) => OcptScheduleDayOutOfDaysExportDialog(
    current: const OcptPageSetup.standard(),
    days: phoneDays,
  ),
  'call sheets export': (context) => OcptScheduleCallSheetsExportDialog(
    current: const OcptPageSetup.standard(),
    days: phoneDays,
    selectedDayId: null,
  ),
  'shooting plan export': (context) => OcptScheduleShootingPlanExportDialog(
    current: const OcptPageSetup.standard(),
    days: phoneDays,
  ),
  'one line schedule export': (context) => OcptScheduleOneLineScheduleExportDialog(
    current: const OcptPageSetup.standard(),
    days: phoneDays,
  ),
  'shooting plan xlsx export': (context) =>
      OcptScheduleShootingPlanXlsxExportDialog(days: phoneDays),
  'named call sheets export': (context) => OcptScheduleNamedCallSheetsExportDialog(
    current: const OcptPageSetup.standard(),
    days: phoneDays,
    selectedDayId: 'day-1',
    recipientsOfDay: (_) => const [],
    personById: const {},
    roleById: const {},
  ),
  'sides export': (context) => OcptScheduleSidesExportDialog(
    current: const OcptPageSetup.standard(),
    days: phoneDays,
    selectedDayId: null,
  ),
  'budget new': (context) => const OcptBudgetNewDialog(
    accounts: [],
    resources: [],
    revenues: [],
    shares: [],
    people: [],
    unpricedElements: [],
    commitments: [],
    entries: [],
    allowances: [],
    mileageRates: [],
    receivedByResourceId: {},
    receivedByRevenueId: {},
    reimbursedByPersonId: {},
    currencyCode: 'EUR',
    defaultVatRateBasisPoints: 2000,
    isSimplified: false,
  ),
  'budget revenue': (context) => const OcptBudgetRevenueDialog(existing: null, currencyCode: 'EUR'),
  'budget resource': (context) => OcptBudgetResourceDialog(
    existing: null,
    groupKind: OcptBudgetResourceGroupKind.cash,
    people: phonePeople,
    currencyCode: 'EUR',
    accounts: const [],
    isSimplified: false,
    offerCashOrInKindChoice: true,
  ),
  'budget commitment': (context) => const OcptBudgetCommitmentDialog(
    existing: null,
    accounts: [],
    currencyCode: 'EUR',
    defaultVatRateBasisPoints: 2000,
    isSimplified: false,
  ),
  'budget financing plan export': (context) =>
      const OcptBudgetFinancingPlanExportDialog(current: OcptPageSetup.standard()),
  'budget financial report export': (context) =>
      const OcptBudgetFinancialReportExportDialog(current: OcptPageSetup.standard()),
  'budget share': (context) => OcptBudgetShareDialog(existing: null, people: phonePeople),
  'budget allowance': (context) => OcptBudgetAllowanceDialog(
    existing: null,
    people: phonePeople,
    mileageRates: const [],
    currencyCode: 'EUR',
  ),
  'budget quote export': (context) => const OcptBudgetQuoteExportDialog(
    current: OcptPageSetup.standard(),
    taxBasis: OcptBudgetTaxBasis.includingTax,
  ),
  'budget entry': (context) => OcptBudgetEntryDialog(
    existing: _entry,
    accounts: const [],
    resources: const [],
    currencyCode: 'EUR',
    defaultVatRateBasisPoints: 2000,
    isSimplified: false,
  ),
  'script report export': (context) => OcptOnSetScriptReportExportDialog(
    current: const OcptPageSetup.standard(),
    days: phoneDays,
    followedDay: phoneDays.first,
  ),
  'skip take': (context) => const OcptOnSetSkipTakeDialog(nextNumber: 3),
  'breakdown sheets export': (context) =>
      const OcptBreakdownSheetsExportDialog(current: OcptPageSetup.standard()),
  'storyboard export': (context) =>
      const OcptStoryboardExportDialog(current: OcptPageSetup.standard()),
  'scenario coverage export': (context) =>
      const OcptScenarioCoverageExportDialog(current: OcptPageSetup.standard()),
  'editor help': (context) => OcptModeHelpDialog(
    pages: ocptEditorHelpPagesOf(context),
    isAutomatic: true,
    onAutomaticChanged: (_) {},
  ),
  'resources help': (context) => OcptModeHelpDialog(
    pages: ocptResourcesHelpPagesOf(context),
    isAutomatic: true,
    onAutomaticChanged: (_) {},
  ),
  'schedule help': (context) => OcptModeHelpDialog(
    pages: ocptScheduleHelpPagesOf(context),
    isAutomatic: true,
    onAutomaticChanged: (_) {},
  ),
  'budget mode help': (context) => OcptModeHelpDialog(
    pages: ocptBudgetModeHelpPagesOf(context),
    isAutomatic: true,
    onAutomaticChanged: (_) {},
  ),
  'on set help': (context) => OcptModeHelpDialog(
    pages: ocptOnSetHelpPagesOf(
      context,
      metrics: OcptOnSetMetrics.touch,
      textSize: OcptOnSetTextSize.values.first,
      role: OcptOnSetRole.values.first,
      dayNumber: 1,
    ),
    isAutomatic: true,
    onAutomaticChanged: (_) {},
  ),
  'breakdown help': (context) => OcptModeHelpDialog(
    pages: ocptBreakdownHelpPagesOf(context),
    isAutomatic: true,
    onAutomaticChanged: (_) {},
  ),
  'shot list help': (context) => OcptModeHelpDialog(
    pages: ocptShotListHelpPagesOf(context),
    isAutomatic: true,
    onAutomaticChanged: (_) {},
  ),
  'production help': (context) => OcptModeHelpDialog(
    pages: ocptProductionHelpPagesOf(context),
    isAutomatic: true,
    onAutomaticChanged: (_) {},
  ),
};

/// Run the tests keeping every dialog inside a phone window, at both text scales and languages,
/// with and without a keyboard.
void main() {
  late PoppingRouterManager router;

  setUpAll(() async {
    OcptGlobalManager.instance;
    await loadUiFont();
  });

  setUp(() async => router = await registerPoppingRouter());

  for (final MapEntry(key: name, value: builder) in _dialogs.entries) {
    for (final locale in const [Locale('en', 'GB'), Locale('fr')]) {
      testWidgets('the $name dialog fits a phone in $locale', (tester) async {
        setWindow(tester, phoneSize);
        final problems = <String>[];
        for (final scale in const [1.0, 1.3]) {
          for (final keyboard in const [0.0, 336.0]) {
            tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
            await tester.pumpWidget(const SizedBox());
            await tester.pumpWidget(
              MaterialApp(
                navigatorKey: router.navigator,
                theme: ocptTheme.lightThemeData,
                locale: locale,
                localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
                supportedLocales: Tr.delegate.supportedLocales,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: Builder(
                  builder: (context) => Scaffold(
                    body: TextButton(
                      onPressed: () async => ocptShowPopupDialog<Object>(context, builder: builder),
                      child: const Text('open'),
                    ),
                  ),
                ),
              ),
            );
            await tester.tap(find.text('open'));
            await tester.pumpAndSettle();

            final what = 'scale $scale, keyboard $keyboard';
            final Object? error = tester.takeException();
            if (error != null) {
              problems.add('$what: ${'$error'.split('\n').first}');
            }
            final bars = find.byType(OverflowBar);
            if (bars.evaluate().isNotEmpty) {
              final buttons = tester.getRect(bars.last);
              if (buttons.bottom > phoneSize.height - keyboard ||
                  buttons.left < 0 ||
                  buttons.right > phoneSize.width) {
                problems.add('$what: buttons at $buttons');
              }
            }
          }
        }

        expect(problems, isEmpty);
      });
    }
  }
}
