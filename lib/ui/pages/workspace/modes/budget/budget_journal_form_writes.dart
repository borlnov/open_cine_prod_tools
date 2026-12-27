// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:meta/meta.dart' show useResult;
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_budget_journal_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_entry_form_fields.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';

/// Write a form's fields through the cash journal service, for every view bloc that creates or
/// writes a journal entry: the cash journal's own, and the expenses view's `Pay` action.
///
/// These writes are shared, not owned: a journal entry, a financing resource, a taking and a share
/// can each be born in a view that is not theirs (an entry dialog offers to create the resource,
/// the taking or the share it names), and the row must be indistinguishable from one born in its
/// own view. They hold no state and emit nothing; the bloc that calls them reads the snapshot
/// again afterwards.
extension OcptBudgetJournalFormWrites on OcptBudgetJournalService {
  /// Write whatever [fields] collected about a journal entry's own voucher, once the entry itself
  /// exists: a fresh pick ([OcptBudgetEntryFormFields.pickedReceipt]) is copied into the project
  /// whose file is [projectFilePath], replacing whatever the entry already carried; the dialog's
  /// own `Detach` action ([OcptBudgetEntryFormFields.isReceiptDetached]) drops it instead — never
  /// both at once, see that field's own doc comment. A no-op when the dialog asked for neither.
  /// Answers the id of the `assets` row added, if one was, or what the write answered.
  @useResult
  Future<OcptDatabaseResult<String>> writeEntryReceiptChange({
    required OcptProjectDatabase database,
    required String projectFilePath,
    required String entryId,
    required OcptBudgetEntryFormFields fields,
  }) async {
    final pickedReceipt = fields.pickedReceipt;
    if (pickedReceipt != null) {
      return setEntryReceipt(
        database: database,
        entryId: entryId,
        projectFilePath: projectFilePath,
        document: pickedReceipt,
      );
    }

    if (fields.isReceiptDetached) {
      final cleared = await clearEntryReceipt(database: database, entryId: entryId);

      return OcptDatabaseResult(status: cleared.status, extraInfo: cleared.extraInfo);
    }

    return const OcptDatabaseResult(status: OcptDatabaseStatus.ok);
  }
}
