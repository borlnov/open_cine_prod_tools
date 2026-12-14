// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_report_export_options.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day.dart';
import 'package:open_cine_prod_tools/types/ocpt_page_format.dart';
import 'package:open_cine_prod_tools/types/ocpt_report_days_choice.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_report_days_choice.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_schedule_labels.dart';

/// The options dialog of the script supervisor's report: which days, in which order, on which
/// page, with or without a title page.
class OcptOnSetScriptReportExportDialog extends StatefulWidget {
  /// The page setup the report is typeset with, which pre-fills the format and supplies the
  /// margins.
  final OcptPageSetup current;

  /// The live days that hold a take, in day order: the only ones worth printing.
  final List<OcptShootingDay> days;

  /// The day the mode follows, or null when none.
  final OcptShootingDay? followedDay;

  /// Class constructor
  const OcptOnSetScriptReportExportDialog({
    required this.current,
    required this.days,
    required this.followedDay,
    super.key,
  });

  /// Create the [_OcptOnSetScriptReportExportDialogState] holding the choices.
  @override
  State<OcptOnSetScriptReportExportDialog> createState() =>
      _OcptOnSetScriptReportExportDialogState();

  /// Show the dialog and return the options the user applied, or null if they cancelled it.
  static Future<OcptScriptReportExportOptions?> show(
    BuildContext context, {
    required OcptPageSetup current,
    required List<OcptShootingDay> days,
    required OcptShootingDay? followedDay,
  }) => showDialog<OcptScriptReportExportOptions>(
    context: context,
    builder: (context) =>
        OcptOnSetScriptReportExportDialog(current: current, days: days, followedDay: followedDay),
  );
}

/// The state of [OcptOnSetScriptReportExportDialog]: the choices made so far.
class _OcptOnSetScriptReportExportDialogState extends State<OcptOnSetScriptReportExportDialog> {
  /// The way the days are chosen.
  late OcptReportDaysChoice _daysChoice;

  /// The page format selected.
  late OcptPageFormat _format;

  /// The ids of the days ticked when the choice is to pick them.
  Set<String> _pickedDayIds = {};

  /// Whether the report is printed in shooting order.
  bool _isShootingOrder = true;

  /// Whether the report is printed in script order.
  bool _isScriptOrder = false;

  /// Whether the user touched the title page box, which stops it following the days.
  bool _isTitlePageTouched = false;

  /// The title page box once the user touched it.
  bool _includeTitlePage = false;

  /// Tell whether the day the mode follows can be offered: it has to hold a take.
  bool get _isFollowedOffered =>
      widget.followedDay != null && widget.days.any((day) => day.id == widget.followedDay!.id);

  /// Tell whether the dialog has several days to choose between.
  bool get _hasSeveralDays => widget.days.length > 1;

  /// Get the ids of the days the current choice prints.
  List<String> get _dayIds => switch (_daysChoice) {
    OcptReportDaysChoice.followed => [widget.followedDay!.id],
    OcptReportDaysChoice.all => [for (final day in widget.days) day.id],
    OcptReportDaysChoice.picked => [
      for (final day in widget.days)
        if (_pickedDayIds.contains(day.id)) day.id,
    ],
  };

  /// Tell whether the title page is on: what the user chose, else on for several days.
  bool get _isTitlePageOn => _isTitlePageTouched ? _includeTitlePage : _dayIds.length > 1;

  /// Tell whether the export button is enabled: a day and an order are needed.
  bool get _canExport => _dayIds.isNotEmpty && (_isShootingOrder || _isScriptOrder);

  /// Seed the choices from the settings the dialog was opened with.
  @override
  void initState() {
    super.initState();
    _format = widget.current.format;
    _daysChoice = _isFollowedOffered ? OcptReportDaysChoice.followed : OcptReportDaysChoice.all;
  }

  /// Build the dialog as an [AlertDialog].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return AlertDialog(
      title: Text(tr.scriptReportDocumentTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_hasSeveralDays)
              OcptOnSetReportDaysChoice(
                choice: _daysChoice,
                followedDay: _isFollowedOffered ? widget.followedDay : null,
                days: widget.days,
                pickedDayIds: _pickedDayIds,
                onChoiceChanged: (choice) => setState(() => _daysChoice = choice),
                onPickedChanged: (next) => setState(() => _pickedDayIds = next),
              )
            else if (widget.days.singleOrNull case final day?)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(tr.scriptReportDaysDay(ocptScheduleDayTagLabel(tr, day.dayNumber))),
              ),
            Text(tr.scriptReportOrderLabel, style: Theme.of(context).textTheme.labelLarge),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              mouseCursor: ocpt_theme.ocptClickableCursor,
              value: _isShootingOrder,
              title: Text(tr.scriptReportOrderShooting),
              onChanged: (value) => setState(() => _isShootingOrder = value ?? false),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              mouseCursor: ocpt_theme.ocptClickableCursor,
              value: _isScriptOrder,
              title: Text(tr.scriptReportOrderScript),
              onChanged: (value) => setState(() => _isScriptOrder = value ?? false),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<OcptPageFormat>(
              initialValue: _format,
              decoration: InputDecoration(labelText: tr.editorPageSetupPageSizeLabel),
              mouseCursor: ocpt_theme.ocptClickableCursor,
              items: [
                for (final format in OcptPageFormat.values)
                  DropdownMenuItem(value: format, child: Text(_formatLabel(tr, format))),
              ],
              onChanged: (format) {
                if (format != null) {
                  setState(() => _format = format);
                }
              },
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              mouseCursor: ocpt_theme.ocptClickableCursor,
              value: _isTitlePageOn,
              title: Text(tr.editorExportPdfTitlePageLabel),
              onChanged: (value) => setState(() {
                _isTitlePageTouched = true;
                _includeTitlePage = value ?? false;
              }),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => globalGetIt().get<OcptRouterManager>().pop(),
          child: Text(tr.editorPageSetupCancelAction),
        ),
        FilledButton(
          onPressed: _canExport ? _submit : null,
          child: Text(tr.editorExportPdfExportAction),
        ),
      ],
    );
  }

  /// Get the localized label of [format].
  String _formatLabel(Tr tr, OcptPageFormat format) => switch (format) {
    OcptPageFormat.usLetter => tr.editorPageSetupUsLetterOption,
    OcptPageFormat.a4 => tr.editorPageSetupA4Option,
  };

  /// Pop the dialog returning the options the user applied.
  void _submit() {
    globalGetIt().get<OcptRouterManager>().pop<OcptScriptReportExportOptions>(
      OcptScriptReportExportOptions(
        format: _format,
        margins: widget.current.margins,
        dayIds: _dayIds,
        isShootingOrder: _isShootingOrder,
        isScriptOrder: _isScriptOrder,
        includeTitlePage: _isTitlePageOn,
      ),
    );
  }
}
