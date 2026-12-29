// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_person_initials_avatar.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';

/// The initials of the people on a task, overlapping: three at most, a fourth round counting the
/// others.
class OcptProductionPeople extends StatelessWidget {
  /// How many people are drawn by their initials.
  static const int _shownCount = 3;

  /// The people.
  final List<OcptPerson> people;

  /// Class constructor
  const OcptProductionPeople({super.key, required this.people});

  /// Build the people as a [Tooltip] over a [Stack].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final shown = people.take(_shownCount).toList();
    final others = people.length - shown.length;
    final rounds = shown.length + (others > 0 ? 1 : 0);

    return Tooltip(
      message: people.map((person) => ocptProductionPersonLabel(tr, person)).join(", "),
      child: MediaQuery.withNoTextScaling(
        child: SizedBox(
          width: 20.0 + (rounds - 1) * 14,
          height: 20,
          child: Stack(
            children: [
              for (var index = 0; index < shown.length; index++)
                Positioned(
                  left: index * 14,
                  child: OcptPersonInitialsAvatar(person: shown[index], radius: 10),
                ),
              if (others > 0)
                Positioned(
                  left: shown.length * 14,
                  child: CircleAvatar(
                    radius: 10,
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                    child: Text(
                      "+$others",
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
