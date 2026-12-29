// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_production_person_filter.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_zoom.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/events/production_base_event.dart';

/// The events of the production mode about the workspace shell, the dock and the header.
sealed class OcptProductionWorkspaceEvent extends OcptProductionEvent {
  /// Class constructor
  const OcptProductionWorkspaceEvent();
}

/// Request leaving the workspace: closes the current project and navigates back to the home page.
class OcptProductionBackRequestedEvent extends OcptProductionWorkspaceEvent {
  /// Class constructor
  const OcptProductionBackRequestedEvent();
}

/// Select a tab of the right dock: the dock opens (or switches) to it.
class OcptProductionRightDockTabSelectedEvent extends OcptProductionWorkspaceEvent {
  /// The tab to select.
  final OcptProductionRightDockTab tab;

  /// Class constructor
  const OcptProductionRightDockTabSelectedEvent({required this.tab});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, tab];
}

/// Toggle the right dock from the toolbar: an open dock closes, a closed one reopens on its last
/// tab.
class OcptProductionRightDockToggledEvent extends OcptProductionWorkspaceEvent {
  /// Class constructor
  const OcptProductionRightDockToggledEvent();
}

/// Close the right dock via its own close button.
class OcptProductionRightDockClosedEvent extends OcptProductionWorkspaceEvent {
  /// Class constructor
  const OcptProductionRightDockClosedEvent();
}

/// Apply and persist the right dock's new width once a divider drag ends.
class OcptProductionRightDockFractionChangedEvent extends OcptProductionWorkspaceEvent {
  /// The right dock's new fraction of the mode's content row width.
  final double fraction;

  /// Class constructor
  const OcptProductionRightDockFractionChangedEvent({required this.fraction});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, fraction];
}

/// Select which central view is shown, and remember it.
class OcptProductionViewSelectedEvent extends OcptProductionWorkspaceEvent {
  /// The view to show.
  final OcptProductionView view;

  /// Class constructor
  const OcptProductionViewSelectedEvent({required this.view});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, view];
}

/// Select how wide a day of the timeline is, and remember it.
class OcptProductionZoomSelectedEvent extends OcptProductionWorkspaceEvent {
  /// The zoom to apply.
  final OcptProductionZoom zoom;

  /// Class constructor
  const OcptProductionZoomSelectedEvent({required this.zoom});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, zoom];
}

/// Select whose tasks are shown.
class OcptProductionFilterSelectedEvent extends OcptProductionWorkspaceEvent {
  /// The filter to apply.
  final OcptProductionPersonFilter filter;

  /// Class constructor
  const OcptProductionFilterSelectedEvent({required this.filter});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, filter];
}

/// Request bringing the timeline back to today.
class OcptProductionTodayRequestedEvent extends OcptProductionWorkspaceEvent {
  /// Class constructor
  const OcptProductionTodayRequestedEvent();
}

/// Tell the mode that midnight passed: today is read again.
class OcptProductionDayChangedEvent extends OcptProductionWorkspaceEvent {
  /// Class constructor
  const OcptProductionDayChangedEvent();
}

/// Tell the mode that a view could not write a change.
class OcptProductionWriteFailedEvent extends OcptProductionWorkspaceEvent {
  /// Class constructor
  const OcptProductionWriteFailedEvent();
}

/// Forget the write error, once it was shown.
class OcptProductionWriteErrorDismissedEvent extends OcptProductionWorkspaceEvent {
  /// Class constructor
  const OcptProductionWriteErrorDismissedEvent();
}
