// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_elements_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_elements_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_export_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_export_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_locations_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_locations_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_people_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_people_state.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_owned_file_import_error_message.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_show_notice.dart';

/// What the resources mode's view blocs ask the screen for, wrapped around the mode: the outcome
/// of an export and the reason a picked file was not added, as SnackBars.
///
/// It is dismissed by dispatching the bloc's own dismissal event as soon as it has been shown, so a
/// later emission never raises it twice. The mode bloc's own effects (the transient write error,
/// the dock fractions, the cross-mode reveal, the version and package notices) stay with the mode,
/// which owns the dock layout controller and the workspace bloc they feed.
class OcptResourcesViewEffects extends StatelessWidget {
  /// The mode, which the listener wraps.
  final Widget child;

  /// Class constructor
  const OcptResourcesViewEffects({super.key, required this.child});

  /// Build the resources view effects as a [BlocListener].
  @override
  Widget build(BuildContext context) =>
      BlocListener<OcptResourcesExportBloc, OcptResourcesExportState>(
        listener: _onExportStateChanged,
        child: BlocListener<OcptResourcesPeopleBloc, OcptResourcesPeopleState>(
          listenWhen: (previous, current) => previous.importError != current.importError,
          listener: _onPeopleStateChanged,
          child: BlocListener<OcptResourcesLocationsBloc, OcptResourcesLocationsState>(
            listenWhen: (previous, current) => previous.importError != current.importError,
            listener: _onLocationsStateChanged,
            child: BlocListener<OcptResourcesElementsBloc, OcptResourcesElementsState>(
              listenWhen: (previous, current) => previous.importError != current.importError,
              listener: _onElementsStateChanged,
              child: child,
            ),
          ),
        ),
      );

  /// Tell why a file picked for a person was not added, then dismiss it.
  void _onPeopleStateChanged(BuildContext context, OcptResourcesPeopleState state) {
    final error = state.importError;
    if (error == null) {
      return;
    }

    ocptShowNotice(context, ocptOwnedFileImportErrorMessage(Tr.of(context), error), isError: true);
    context.read<OcptResourcesPeopleBloc>().add(
      const OcptResourcesPersonFileImportErrorDismissedEvent(),
    );
  }

  /// Tell why a file picked for an element was not added.
  void _onElementsStateChanged(BuildContext context, OcptResourcesElementsState state) {
    final error = state.importError;
    if (error == null) {
      return;
    }

    ocptShowNotice(context, ocptOwnedFileImportErrorMessage(Tr.of(context), error), isError: true);
    context.read<OcptResourcesElementsBloc>().add(
      const OcptResourcesElementFileImportErrorDismissedEvent(),
    );
  }

  /// Tell why a file picked for a location was not added.
  void _onLocationsStateChanged(BuildContext context, OcptResourcesLocationsState state) {
    final error = state.importError;
    if (error == null) {
      return;
    }

    ocptShowNotice(context, ocptOwnedFileImportErrorMessage(Tr.of(context), error), isError: true);
    context.read<OcptResourcesLocationsBloc>().add(
      const OcptResourcesLocationFileImportErrorDismissedEvent(),
    );
  }

  /// Show the outcome of an export as a SnackBar, then dismiss it.
  void _onExportStateChanged(BuildContext context, OcptResourcesExportState state) {
    final ioNotice = state.ioNotice;
    if (ioNotice == null) {
      return;
    }

    ocptShowNotice(context, _ioNoticeMessage(context, ioNotice), isError: ioNotice.kind.isFailure);
    context.read<OcptResourcesExportBloc>().add(const OcptResourcesIoNoticeDismissedEvent());
  }

  /// Map [notice] to its localized, user-facing message, mirroring
  /// `OcptShotListViewEffects._ioNoticeMessage`, [OcptResourcesIoNotice.wasShared] included.
  String _ioNoticeMessage(BuildContext context, OcptResourcesIoNotice notice) {
    final tr = Tr.of(context);

    return switch (notice.kind) {
      OcptResourcesIoNoticeKind.xlsxExportSucceeded =>
        notice.wasSavedOnDevice
            ? tr.exportSavedOnDeviceMessage
            : notice.wasShared
            ? tr.exportSharedMessage
            : tr.resourcesExportXlsxSuccessMessage(notice.path ?? ""),
      OcptResourcesIoNoticeKind.xlsxExportFailed => tr.resourcesExportXlsxError,
      OcptResourcesIoNoticeKind.contactListExportSucceeded =>
        notice.wasSavedOnDevice
            ? tr.exportSavedOnDeviceMessage
            : notice.wasShared
            ? tr.exportSharedMessage
            : tr.resourcesExportContactListSuccessMessage(notice.path ?? ""),
      OcptResourcesIoNoticeKind.contactListExportFailed => tr.resourcesExportContactListError,
    };
  }
}
