// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_export_options.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';

/// The dialog asking whose tasks a production export holds, and whether the finished ones are
/// among them. Use [show] to display it and get back the resulting [OcptProductionExportOptions],
/// or null if the person cancelled.
class OcptProductionExportOptionsDialog extends StatefulWidget {
  /// The title of the dialog, naming the document being exported.
  final String title;

  /// The people who take a task on, the ones an export can be limited to.
  final List<OcptPerson> people;

  /// Class constructor
  const OcptProductionExportOptionsDialog({required this.title, required this.people, super.key});

  /// Create the [_OcptProductionExportOptionsDialogState] holding the state of the dialog.
  @override
  State<OcptProductionExportOptionsDialog> createState() =>
      _OcptProductionExportOptionsDialogState();

  /// Show the dialog and return the options the person applied, or null if they cancelled it.
  static Future<OcptProductionExportOptions?> show(
    BuildContext context, {
    required String title,
    required List<OcptPerson> people,
  }) => showDialog<OcptProductionExportOptions>(
    context: context,
    builder: (context) => OcptProductionExportOptionsDialog(title: title, people: people),
  );
}

/// The state of [OcptProductionExportOptionsDialog].
class _OcptProductionExportOptionsDialogState extends State<OcptProductionExportOptionsDialog> {
  /// The id of the person the export is limited to, or null for everyone.
  String? _personId;

  /// Whether the finished tasks are exported.
  bool _includeDone;

  /// Class constructor
  _OcptProductionExportOptionsDialogState() : _includeDone = true;

  /// Build the dialog as an [AlertDialog].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String?>(
                initialValue: _personId,
                isExpanded: true,
                decoration: InputDecoration(labelText: tr.productionExportPersonLabel),
                mouseCursor: ocpt_theme.ocptClickableCursor,
                items: [
                  DropdownMenuItem<String?>(child: Text(tr.productionFilterEveryone)),
                  for (final person in widget.people)
                    DropdownMenuItem<String?>(
                      value: person.id,
                      child: Text(
                        ocptProductionPersonLabel(tr, person),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (personId) => setState(() => _personId = personId),
              ),
              CheckboxListTile(
                value: _includeDone,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(tr.productionExportIncludeDone),
                onChanged: (value) => setState(() => _includeDone = value ?? _includeDone),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => globalGetIt().get<OcptRouterManager>().pop(),
          child: Text(tr.editorPageSetupCancelAction),
        ),
        FilledButton(onPressed: _submit, child: Text(tr.editorExportPdfExportAction)),
      ],
    );
  }

  /// Close the dialog, handing the options back to the caller of
  /// [OcptProductionExportOptionsDialog.show].
  void _submit() => globalGetIt().get<OcptRouterManager>().pop<OcptProductionExportOptions>(
    OcptProductionExportOptions(personId: _personId, includeDone: _includeDone),
  );
}
