// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_account.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_resource.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_resource_form_fields.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_resource_group_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_dialog_save.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_resource_form_body.dart';

/// The dialog that both **creates and edits** a financing resource — one shape for both, mirroring
/// `OcptBudgetCommitmentDialog`'s own structure exactly, [show] and all: a [Form], an `AlertDialog`
/// with `Cancel`/`Save` actions, dismissed through `OcptRouterManager.pop`, never `Navigator`.
///
/// **Reduced to a shell over [OcptBudgetResourceFormBody].** Every field, controller and validator
/// this dialog used to hold moved to that widget so the capture wizard can draw the very same form
/// under its own step counter and its own `Back`/`Save` buttons; this class keeps only the title
/// and the two actions.
///
/// **The title alone still depends on the kind being created**, and stays here rather than moving
/// to the body: `_titleOf` reads only [existing], [groupKind] and [offerCashOrInKindChoice], never
/// the body's own live `_groupKind` state — while creating without [offerCashOrInKindChoice], that
/// state starts at [groupKind] and can never change, its own picker being drawn only while editing
/// (see [OcptBudgetResourceFormBody]'s own class doc comment), and while editing the title is the
/// plain, kind-agnostic one regardless. Both readings this shell already has on its own `widget`.
class OcptBudgetResourceDialog extends StatefulWidget {
  /// The resource being edited, or null while creating a new one.
  final OcptBudgetResource? existing;

  /// The kind a fresh resource is created as, and the one `_OcptResourceGroupKindPicker` starts on
  /// while [offerCashOrInKindChoice] — ignored while [existing] is not null, whose own
  /// [OcptBudgetResource.groupKind] is read instead. See [OcptBudgetResourceFormBody]'s own class
  /// doc comment for why creation otherwise fixes the kind rather than asking again.
  final OcptBudgetResourceGroupKind groupKind;

  /// {@macro open_cine_prod_tools.budgetFormPeople}
  final List<OcptPerson> people;

  /// The project's currency, an ISO 4217 code, shown beside the `Amount` field.
  final String currencyCode;

  /// Every live account of the project, offered by the `Poste` picker while the resource being
  /// created or edited is an in-kind contribution — see [OcptBudgetResourceFormBody]'s own class
  /// doc comment.
  final List<OcptBudgetAccount> accounts;

  /// The account an existing in-kind contribution's counterpart line currently offsets, or null —
  /// seeds the `Poste` picker while editing. Read from the linked line rather than from a field of
  /// the resource itself, which stores no account of its own
  /// (`OcptBudgetResourceFormFields.accountId`'s own doc comment). Ignored while creating: a fresh
  /// resource has no counterpart line yet.
  final String? initialAccountId;

  /// Whether the mode's header currently reads simplified — switches an account's own displayed
  /// name exactly as every other picker of this mode does.
  final bool isSimplified;

  /// Forwarded to [OcptBudgetResourceFormBody] — see its own class doc comment. Defaults to false.
  final bool offerCashOrInKindChoice;

  /// Called with the fields once the form is valid, to write them: answers whether they were
  /// written. The dialog closes only once it answered true, and otherwise stays open on what was
  /// typed and tells the person. Null for a dialog that closes at once, returning its fields.
  final Future<bool> Function(OcptBudgetResourceFormFields fields)? onSave;

  /// Class constructor
  const OcptBudgetResourceDialog({
    super.key,
    this.onSave,
    required this.existing,
    required this.groupKind,
    required this.people,
    required this.currencyCode,
    required this.accounts,
    this.initialAccountId,
    required this.isSimplified,
    this.offerCashOrInKindChoice = false,
  });

  /// Create the [_OcptBudgetResourceDialogState] holding the state of the budget resource dialog.
  @override
  State<OcptBudgetResourceDialog> createState() => _OcptBudgetResourceDialogState();

  /// Show the dialog and return the fields the user confirmed, or null if they cancelled it.
  static Future<OcptBudgetResourceFormFields?> show(
    BuildContext context, {
    required OcptBudgetResource? existing,
    required OcptBudgetResourceGroupKind groupKind,
    required List<OcptPerson> people,
    required String currencyCode,
    required List<OcptBudgetAccount> accounts,
    String? initialAccountId,
    required bool isSimplified,
    bool offerCashOrInKindChoice = false,
    Future<bool> Function(OcptBudgetResourceFormFields fields)? onSave,
  }) => showDialog<OcptBudgetResourceFormFields>(
    context: context,
    builder: (context) => OcptBudgetResourceDialog(
      onSave: onSave,
      existing: existing,
      groupKind: groupKind,
      people: people,
      currencyCode: currencyCode,
      accounts: accounts,
      initialAccountId: initialAccountId,
      isSimplified: isSimplified,
      offerCashOrInKindChoice: offerCashOrInKindChoice,
    ),
  );
}

/// The state of [OcptBudgetResourceDialog]: the form key it hands to [OcptBudgetResourceFormBody]
/// and the last draft that body reported.
class _OcptBudgetResourceDialogState extends State<OcptBudgetResourceDialog> {
  /// Whether the fields are being written: the dialog waits for the answer.
  bool _isSaving = false;

  /// The form [OcptBudgetResourceFormBody] validates against, owned here since this shell is the
  /// one that decides when to validate it.
  final _formKey = GlobalKey<FormState>();

  /// The fields [OcptBudgetResourceFormBody] would submit right now, or null while it cannot be
  /// read at all — see [OcptBudgetResourceFormBody.onDraftChanged]'s own doc comment.
  OcptBudgetResourceFormFields? _draft;

  /// Build the budget resource dialog as an [AlertDialog].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final isEditing = widget.existing != null;

    return AlertDialog(
      title: Text(_titleOf(tr, isEditing: isEditing)),
      content: OcptBudgetResourceFormBody(
        existing: widget.existing,
        groupKind: widget.groupKind,
        people: widget.people,
        currencyCode: widget.currencyCode,
        accounts: widget.accounts,
        initialAccountId: widget.initialAccountId,
        isSimplified: widget.isSimplified,
        formKey: _formKey,
        onDraftChanged: (draft) => setState(() => _draft = draft),
        offerCashOrInKindChoice: widget.offerCashOrInKindChoice,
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

  /// Get this dialog's own title: the kind-specific creation title while creating a fixed kind
  /// (`New subsidy`,
  /// subsidy`, `New cash contribution`, `New in-kind contribution`), the kind-agnostic
  /// `New contribution` while creating with [OcptBudgetResourceDialog.offerCashOrInKindChoice] —
  /// [OcptBudgetResourceDialog.groupKind] only seeds which of the two the picker starts on, so no
  /// one kind's name belongs in the title there either — and the plain, kind-agnostic edit title
  /// otherwise, for the very same reason. See the class doc comment for why this never needs the
  /// body's own live `_groupKind`.
  String _titleOf(Tr tr, {required bool isEditing}) {
    if (isEditing) {
      return tr.budgetResourceDialogEditTitle;
    }
    if (widget.offerCashOrInKindChoice) {
      return tr.budgetResourceDialogCreateContributionTitle;
    }

    return switch (widget.groupKind) {
      OcptBudgetResourceGroupKind.subsidy => tr.budgetResourceDialogCreateSubsidyTitle,
      OcptBudgetResourceGroupKind.cash => tr.budgetResourceDialogCreateCashTitle,
      OcptBudgetResourceGroupKind.inKind => tr.budgetResourceDialogCreateInKindTitle,
    };
  }

  /// Validate the form and, if it passes, pop the dialog returning the last draft
  /// [OcptBudgetResourceFormBody] reported — mirrors what this dialog's own `_submit` did before it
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
  Future<void> _save(OcptBudgetResourceFormFields draft) async {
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
      globalGetIt().get<OcptRouterManager>().pop<OcptBudgetResourceFormFields>(draft);
    } else {
      setState(() => _isSaving = false);
    }
  }
}
