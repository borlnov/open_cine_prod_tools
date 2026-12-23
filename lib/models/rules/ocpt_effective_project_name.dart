// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';

/// Get the name a project goes by: the name a person gave it after creating it ([renamed], the
/// `project_names` row) when that row is live and not blank, and [creationName] (the
/// `project_info.name` the project was created with) otherwise.
///
/// The one place this is decided: opening a project, renaming it and receiving a rename from
/// another replica all read the name through it.
String ocptEffectiveProjectName({
  required String creationName,
  required OcptProjectNameRow? renamed,
}) {
  if (renamed == null || renamed.isDeleted || renamed.name.trim().isEmpty) {
    return creationName;
  }

  return renamed.name;
}
