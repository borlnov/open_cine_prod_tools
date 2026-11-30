// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_share.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_share_form_fields.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_dialog_save.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_share_form_body.dart';

/// The dialog that both **creates and edits** a revenue sharing share — one shape for both,
/// mirroring `OcptBudgetResourceDialog`'s own structure exactly: a [Form], an `AlertDialog` with
/// `Cancel`/`Save` actions, dismissed through `OcptRouterManager.pop`, never `Navigator`.
///
/// **Reduced to a shell over [OcptBudgetShareFormBody].** Every field, controller and validator
/// this dialog used to hold moved to that widget so the capture wizard can draw the very same form
/// under its own step counter and its own `Back`/`Save` buttons; this class keeps only the title
/// and the two actions — see [OcptBudgetShareFormBody]'s own class doc comment for the rest of the
/// argument this doc comment used to carry.
class OcptBudgetShareDialog extends StatefulWidget {
  /// The share being edited, or null while creating a new one.
  final OcptBudgetShare? existing;

  /// {@macro open_cine_prod_tools.budgetFormPeople}
  final List<OcptPerson> people;

  /// Called with the fields once the form is valid, to write them: answers whether they were
  /// written. The dialog closes only once it answered true, and otherwise stays open on what was
  /// typed and tells the person. Null for a dialog that closes at once, returning its fields.
  final Future<bool> Function(OcptBudgetShareFormFields fields)? onSave;

  /// Class constructor
  const OcptBudgetShareDialog({
    super.key,
    this.onSave,
    required this.existing,
    required this.people,
  });

  /// Create the [_OcptBudgetShareDialogState] holding the state of the budget share dialog.
  @override
  State<OcptBudgetShareDialog> createState() => _OcptBudgetShareDialogState();

  /// Show the dialog and return the fields the user confirmed, or null if they cancelled it.
  static Future<OcptBudgetShareFormFields?> show(
    BuildContext context, {
    required OcptBudgetShare? existing,
    required List<OcptPerson> people,
    Future<bool> Function(OcptBudgetShareFormFields fields)? onSave,
  }) => showDialog<OcptBudgetShareFormFields>(
    context: context,
    builder: (context) => OcptBudgetShareDialog(onSave: onSave, existing: existing, people: people),
  );
}

/// The state of [OcptBudgetShareDialog]: the form key it hands to [OcptBudgetShareFormBody] and the
/// last draft that body reported.
class _OcptBudgetShareDialogState extends State<OcptBudgetShareDialog> {
  /// Whether the fields are being written: the dialog waits for the answer.
  bool _isSaving = false;

  /// The form [OcptBudgetShareFormBody] validates against, owned here since this shell is the one
  /// that decides when to validate it.
  final _formKey = GlobalKey<FormState>();

  /// The fields [OcptBudgetShareFormBody] would submit right now, or null while it cannot be read
  /// at all — see [OcptBudgetShareFormBody.onDraftChanged]'s own doc comment.
  OcptBudgetShareFormFields? _draft;

  /// Build the budget share dialog as an [AlertDialog].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final isEditing = widget.existing != null;

    return AlertDialog(
      title: Text(isEditing ? tr.budgetShareDialogEditTitle : tr.budgetShareDialogCreateTitle),
      content: OcptBudgetShareFormBody(
        existing: widget.existing,
        people: widget.people,
        formKey: _formKey,
        onDraftChanged: (draft) => setState(() => _draft = draft),
      ),
      actions: [
        TextButton(
          onPressed: () => globalGetIt().get<OcptRouterManager>().pop(),
          child: Text(tr.budgetEntryDialogCancelAction),
        ),
        FilledButton(
          onPressed: _isSaving ? null : _submit,
          child: Text(tr.budgetEntryDialogConfirmAction),
        ),
      ],
    );
  }

  /// Validate the form and, if it passes, pop the dialog returning the last draft
  /// [OcptBudgetShareFormBody] reported — mirrors what this dialog's own `_submit` did before it
  /// was split.
  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final draft = _draft;
    if (draft == null) {
      return;
    }

    await _save(draft);
  }

  /// Hand [draft] to the dialog's save and close once it was written, or stay open on what was
  /// typed.
  Future<void> _save(OcptBudgetShareFormFields draft) async {
    if (_isSaving) {
      return;
    }

    setState(() => _isSaving = true);
    final isSaved = await ocptBudgetDialogSave(
      context: context,
      draft: draft,
      onSave: widget.onSave,
    );
    if (!mounted) {
      return;
    }

    if (isSaved) {
      globalGetIt().get<OcptRouterManager>().pop<OcptBudgetShareFormFields>(draft);
    } else {
      setState(() => _isSaving = false);
    }
  }
}
