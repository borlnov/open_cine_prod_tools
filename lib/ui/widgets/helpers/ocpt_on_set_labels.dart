// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
import 'package:open_cine_prod_tools/types/ocpt_mic_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// Get the word of the verdict [verdict] of a take: `Good`, `Partly`, `No good`, or
/// `No verdict`.
String ocptTakeVerdictLabel(Tr tr, OcptTakeVerdict verdict) => switch (verdict) {
  OcptTakeVerdict.good => tr.onSetVerdictGood,
  OcptTakeVerdict.partial => tr.onSetVerdictPartial,
  OcptTakeVerdict.noGood => tr.onSetVerdictNoGood,
  OcptTakeVerdict.undecided => tr.onSetVerdictUndecided,
};

/// Get the name of the role [role], in full, as the day sheet lists it.
String ocptOnSetRoleLabel(Tr tr, OcptOnSetRole role) => switch (role) {
  OcptOnSetRole.scriptSupervisor => tr.onSetRoleScriptSupervisor,
  OcptOnSetRole.cinematographer => tr.onSetRoleCinematographer,
  OcptOnSetRole.director => tr.onSetRoleDirector,
  OcptOnSetRole.sound => tr.onSetRoleSound,
  OcptOnSetRole.production => tr.onSetRoleProduction,
  OcptOnSetRole.hairMakeUpCostume => tr.onSetRoleHairMakeUpCostume,
  OcptOnSetRole.setAndProps => tr.onSetRoleSetAndProps,
};

/// Get the short name of the role [role], as the toolbar chip shows it.
String ocptOnSetRoleChipLabel(Tr tr, OcptOnSetRole role) => switch (role) {
  OcptOnSetRole.scriptSupervisor => tr.onSetRoleChipScriptSupervisor,
  OcptOnSetRole.cinematographer => tr.onSetRoleChipCinematographer,
  OcptOnSetRole.director => tr.onSetRoleChipDirector,
  OcptOnSetRole.sound => tr.onSetRoleChipSound,
  OcptOnSetRole.production => tr.onSetRoleChipProduction,
  OcptOnSetRole.hairMakeUpCostume => tr.onSetRoleChipHairMakeUpCostume,
  OcptOnSetRole.setAndProps => tr.onSetRoleChipSetAndProps,
};

/// Get the word of the way a device numbers its files: `In sequence`, or `By the slate`.
String ocptFileNumberingLabel(Tr tr, OcptFileNumbering numbering) => switch (numbering) {
  OcptFileNumbering.sequential => tr.onSetNumberingSequential,
  OcptFileNumbering.slate => tr.onSetNumberingSlate,
};

/// Get the word of a kind of microphone: `Boom`, `Lavalier (radio)`, `Plant` or `Other`.
String ocptMicKindLabel(Tr tr, OcptMicKind kind) => switch (kind) {
  OcptMicKind.boom => tr.onSetMicKindBoom,
  OcptMicKind.lavalier => tr.onSetMicKindLavalier,
  OcptMicKind.plant => tr.onSetMicKindPlant,
  OcptMicKind.other => tr.onSetMicKindOther,
};

/// Get the title of the sound-only take [takeNumber] improvised on set: `Sound only 3`, or
/// `J2 · Sound only 3` when [dayTag] names the day (everywhere but in the take's own sheet).
String ocptImprovisedSoundOnlyTitle(Tr tr, int takeNumber, {String? dayTag}) => dayTag == null
    ? tr.onSetSoundOnlyTitle(takeNumber)
    : tr.onSetSoundOnlyDayTitle(dayTag, takeNumber);

/// Get the word of the topic [topic] of a continuity note, in full: `Continuity`, `Costume`,
/// `Hair and make-up`, `Props`, `Set dressing`, `Axis and eyelines`, `Text` or `For the edit`.
String ocptOnSetTopicLabel(Tr tr, OcptOnSetTopic topic) => switch (topic) {
  OcptOnSetTopic.continuity => tr.onSetTopicContinuity,
  OcptOnSetTopic.costume => tr.onSetTopicCostume,
  OcptOnSetTopic.hairMakeUp => tr.onSetTopicHairMakeUp,
  OcptOnSetTopic.props => tr.onSetTopicProps,
  OcptOnSetTopic.setDressing => tr.onSetTopicSetDressing,
  OcptOnSetTopic.axis => tr.onSetTopicAxis,
  OcptOnSetTopic.dialogue => tr.onSetTopicDialogue,
  OcptOnSetTopic.editing => tr.onSetTopicEditing,
};
