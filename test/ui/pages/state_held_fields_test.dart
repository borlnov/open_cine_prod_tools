// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_notice.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_target.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_relay_invite.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_package_notice_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/editor_state.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/joining_state.dart';

/// The data a bloc used to keep in a field of its own now sits in its state: each of these moves
/// the way the field did, and enters the state's equality.
void main() {
  group("OcptEditorState", () {
    test("each scene jump request takes the next id, even for the same offset", () {
      final first = const OcptEditorState.init().copyWithSceneJumpRequested(charOffset: 12);
      final second = first.copyWithSceneJumpRequested(charOffset: 12);

      expect(first.jumpRequest?.id, 0);
      expect(second.jumpRequest?.id, 1);
      expect(second.jumpRequest?.charOffset, 12);
      expect(second, isNot(first));
      expect(second.selectionEpoch, first.selectionEpoch + 1);
    });
  });

  group("OcptJoiningState", () {
    test("a cancelled join differs from an idle one, and a new join clears the flag", () {
      const started = OcptJoiningState.init();
      final invite = OcptRelayInvite(
        relayBaseUri: Uri.parse("https://relay.example.org/"),
        projectId: "project-abc",
        token: "token-1",
      );
      final cancelled = started.copyWithJoinStarted(invite).copyToCancelled();

      expect(cancelled.isCancelled, isTrue);
      expect(cancelled.isJoining, isFalse);
      expect(cancelled, isNot(started.copyWithJoinStarted(invite).copyToIdle()));
      expect(cancelled.copyWithJoinStarted(invite).isCancelled, isFalse);
    });
  });

  group("the pending project package export target", () {
    const target = OcptProjectPackageTarget(filePath: "/tmp/a.ocpt", name: "A");

    test("is consumed by the confirmation and by a notice, but not by a dismissal", () {
      final asked = const OcptEditorState.init().copyProjectPackageState(
        projectPackagePendingExportTarget: target,
      );

      expect(asked.projectPackagePendingExportTarget, target);
      expect(asked.copyWithPackagePreflightDismissed().projectPackagePendingExportTarget, target);
      expect(asked.copyWithPackageExportTargetConsumed().projectPackagePendingExportTarget, isNull);
      expect(
        asked
            .copyWithPackageNoticed(
              notice: const OcptProjectPackageNotice(
                kind: OcptProjectPackageNoticeKind.exportFailed,
              ),
            )
            .projectPackagePendingExportTarget,
        isNull,
      );
      expect(asked, isNot(asked.copyWithPackageExportTargetConsumed()));
    });
  });
}
