// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_loopback_host.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_relay_invite.dart';

/// Run the tests of the loopback host rule.
void main() {
  test("every name of this machine is a loopback address", () {
    for (final address in [
      "http://localhost:47600",
      "http://127.0.0.1:47600",
      "http://[::1]:47600",
    ]) {
      expect(ocptIsLoopbackUri(Uri.parse(address)), isTrue, reason: address);
    }
  });

  test("an address on the network or on the internet is not", () {
    for (final address in ["http://192.168.77.70:47600", "https://relay.example.org", ""]) {
      expect(ocptIsLoopbackUri(Uri.parse(address)), isFalse, reason: address);
    }
  });

  test("an invite tells whether it points at this machine", () {
    const projectId = "project";
    const token = "token";

    expect(
      OcptRelayInvite(
        relayBaseUri: Uri.parse("http://localhost:47600"),
        projectId: projectId,
        token: token,
      ).pointsAtThisMachine,
      isTrue,
    );
    expect(
      OcptRelayInvite(
        relayBaseUri: Uri.parse("http://192.168.77.70:47600"),
        projectId: projectId,
        token: token,
      ).pointsAtThisMachine,
      isFalse,
    );
  });
}
