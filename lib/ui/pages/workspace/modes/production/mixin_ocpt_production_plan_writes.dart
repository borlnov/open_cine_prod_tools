// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_edit_bases.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_right_dock_tab.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_project_versions_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';

/// What a write of the plan came to: whether it landed, and whether the plan was read again.
typedef OcptProductionPlanWrite = ({bool isWritten, bool isRead});

/// The writes of the plan a production view makes at once: the sheets' picks and the timeline's
/// gestures.
mixin MixinOcptProductionPlanWrites<S extends BlocStateForMixin<S>>
    on AbsOcptViewBloc<S, OcptProductionState, OcptProductionBloc> {
  /// Get the manager used to access the project currently open.
  OcptProjectsManager get projectsManager;

  /// Write a change of the plan through [action] at once, each value it replaces chosen from
  /// [editBases], then have the mode read the plan again. A failure raises the mode's write error.
  Future<OcptProductionPlanWrite> writePlan({
    required Future<OcptDatabaseOutcome> Function(OcptProjectDatabase database) action,
    OcptEditBases editBases = const {},
  }) async {
    final project = projectsManager.currentProject;
    if (project == null) {
      return (isWritten: false, isRead: false);
    }

    final written = await writeImmediately(
      () => ocptRunWithEditBases(editBases, () => action(project.database)),
    );
    if (written.isError) {
      addToMode(const OcptProductionWriteFailedEvent());
      return (isWritten: false, isRead: false);
    }

    final isRead = await modeBloc.reload({OcptProductionReloadScope.plan});
    refreshWorkingCopy();

    return (isWritten: true, isRead: isRead);
  }

  /// Ask for the working copy's card to be read again while the tab showing it is open.
  void refreshWorkingCopy() {
    if (modeBloc.state.rightDockTab == OcptProductionRightDockTab.versions) {
      addToMode(const OcptProjectWorkingCopyRefreshRequestedEvent());
    }
  }
}
