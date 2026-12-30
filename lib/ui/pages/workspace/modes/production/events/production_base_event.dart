// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';

/// The events of the production mode, the common base of its per-domain sealed hierarchies.
abstract class OcptProductionEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptProductionEvent();
}
