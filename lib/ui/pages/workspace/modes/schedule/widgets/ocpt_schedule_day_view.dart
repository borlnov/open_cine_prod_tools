// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_crew_position_ref.dart';
import 'package:open_cine_prod_tools/models/ocpt_location.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/ocpt_role.dart';
import 'package:open_cine_prod_tools/models/ocpt_role_candidate.dart';
import 'package:open_cine_prod_tools/models/ocpt_set.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day_block.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day_event.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_slot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_day_minute.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_schedule_alerts.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_shooting_day_timelines.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sun_times.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_block_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_slot_anchor_edge.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_day_alert_badge.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_day_events_list.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_slot_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_timetable.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_reveal_scroll_target.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_schedule_labels.dart';

/// The day view: the mode's real working surface — the day's own summary band, then one
/// [OcptScheduleSlotCard] per slot with its own `+ Slot` footer. Each card draws its own
/// [OcptScheduleTimetable], over that slot's own blocks alone, so [blocks] and [timeline] here only
/// ever feed the summary band's own totals and each card's own slice of them. Below the slot cards
/// sits [day]'s own events band, built exactly like the summary band's own container over
/// `OcptScheduleDayEventsList` — see that widget's own doc comment for why this band is the day
/// view's only representation of an event.
///
/// Every writing affordance every one of its children exposes is threaded through as a nullable
/// callback, withheld while a project version is being previewed — this widget itself withholds
/// none on its own account, since it draws nothing that writes by itself.
class OcptScheduleDayView extends StatelessWidget {
  /// The day this view shows.
  final OcptShootingDay day;

  /// [day]'s own live slots, in `sortKey` order.
  final List<OcptShootingSlot> slots;

  /// [day]'s own live blocks, across every slot, in `sortKey` order — read here for the summary
  /// band's own totals, and handed whole to every [OcptScheduleSlotCard], each of which filters
  /// them down to its own [OcptShootingSlot.id] before drawing its own [OcptScheduleTimetable].
  final List<OcptShootingDayBlock> blocks;

  /// [day]'s own computed timelines, one chain per slot, or null while it has no live slot to chain
  /// at all — read here only for the summary band's own [OcptShootingDayTimelines.dayEndMinute];
  /// each slot card reads its own [OcptShootingDayTimelines.bySlotId] entry instead.
  final OcptShootingDayTimelines? timeline;

  /// [day]'s own earliest arrival — the minimum **resolved** start over its live slots
  /// (`OcptScheduleState.dayArrivalMinute`) — or null while it has no live slot at all. Read here
  /// for the summary band's own arrival-to-end range and its own total duration.
  final int? dayArrivalMinute;

  /// [day]'s own computed sun times, or null while its first slot has no location with
  /// coordinates.
  final OcptSunTimes? sunTimes;

  /// The alerts the plan raises about [day] (`OcptScheduleState.alertsOfDay`), empty while it
  /// raises none — read out by the summary band's own [OcptScheduleDayAlertBadge], so the working
  /// surface says what the day cards and the agendas already say.
  final List<OcptScheduleAlert> alerts;

  /// The whole location catalogue, keyed by id.
  final Map<String, OcptLocation> locationById;

  /// The whole set catalogue, keyed by id.
  final Map<String, OcptSet> setById;

  /// The whole location catalogue, in display order — what a slot card's own location picker
  /// offers.
  final List<OcptLocation> locations;

  /// The whole address book, keyed by id.
  final Map<String, OcptPerson> personById;

  /// The whole cast, keyed by id.
  final Map<String, OcptRole> roleById;

  /// Every live candidacy of the project, keyed by id — handed straight to every
  /// [OcptScheduleSlotCard], which is where an audition row's own chips and picker read a person
  /// and a part off one.
  final Map<String, OcptRoleCandidate> roleCandidateById;

  /// The whole address book, in display order.
  final List<OcptPerson> people;

  /// The whole cast, in display order.
  final List<OcptRole> roles;

  /// Resolves a shot id to the shot it names.
  final OcptShot? Function(String shotId) shotOf;

  /// The id of the currently selected block, or null while none is.
  final String? selectedBlockId;

  /// Every real scene of the screenplay's shot list — what a **hold** row's own timetable sequence
  /// picker offers, handed straight to every [OcptScheduleSlotCard]. See
  /// `OcptScheduleTimetable.sequences`.
  final List<OcptSceneShotSequence> sequences;

  /// Resolves a slot's id to its own label, as currently held (a pending edit, or its stored
  /// value).
  final String Function(String slotId) slotLabelValueOf;

  /// Resolves a slot's id to its own notes, as currently held (a pending edit, or its stored
  /// value).
  final String Function(String slotId) slotNotesValueOf;

  /// Called when the `+ Slot` control is clicked, or null while withheld.
  final VoidCallback? onSlotAdded;

  /// Called with a slot's id and its raw label text on every keystroke, or null while withheld.
  final void Function(String slotId, String rawValue)? onSlotLabelChanged;

  /// Called with a slot's id and its raw note text on every keystroke, or null while withheld.
  final void Function(String slotId, String rawValue)? onSlotNotesChanged;

  /// Called with a slot's id and the location/set just picked, or null while withheld.
  final void Function(String slotId, String? locationId, String? setId)? onSlotPlaceChanged;

  /// Called with a slot's id and its own new anchor once picked or committed, or null while
  /// withheld: which edge is pinned, then **exactly one** of the typed hour and the slot whose
  /// opposite edge it reads — see `OcptScheduleSlotCard.onAnchorChanged`.
  final void Function(
    String slotId,
    OcptShootingSlotAnchorEdge edge,
    int? minute,
    String? sourceSlotId,
  )?
  onSlotAnchorChanged;

  /// Called with a slot's id and its 0-based new position within [slots] once one of its card's own
  /// `▲`/`▼` controls is clicked, or null while withheld — this view hands each card only the
  /// arrows that lead anywhere, the first and last ones losing theirs.
  final void Function(String slotId, int newPosition)? onSlotMoved;

  /// Called with a slot's id when its own `Delete this slot…` action is picked, or null while
  /// withheld.
  final ValueChanged<String>? onSlotDeletionRequested;

  /// Called with a slot's id and the id of the person picked by its own `+ Crew member` footer, or
  /// null while withheld.
  final void Function(String slotId, String personId)? onSlotCrewMemberAdded;

  /// Called with a crew assignment's id and the position just picked, or null while withheld.
  final void Function(String crewMemberId, OcptCrewPositionRef position)?
  onSlotCrewMemberPositionChanged;

  /// Called with a crew assignment's id when its row's remove control is clicked, or null while
  /// withheld.
  final ValueChanged<String>? onSlotCrewMemberRemoved;

  /// Called with a slot's id and the id of the role picked by its own `+ Cast` footer, or null
  /// while withheld.
  final void Function(String slotId, String roleId)? onSlotCastRoleAdded;

  /// Called with a cast convocation's id when its row's remove control is clicked, or null while
  /// withheld.
  final ValueChanged<String>? onSlotCastRoleRemoved;

  /// Called with a slot's id and the id of the person picked by its own guest band's `+ Guest`
  /// footer, or null while withheld.
  final void Function(String slotId, String personId)? onSlotGuestAdded;

  /// Called with a guest attendance's id when its row's remove control is clicked, or null while
  /// withheld.
  final ValueChanged<String>? onSlotGuestRemoved;

  /// Resolves a guest attendance's id to its own reason, as currently held (a pending edit, or its
  /// stored value).
  final String Function(String guestId) slotGuestReasonValueOf;

  /// Called with a guest attendance's id and its raw reason text on every keystroke, or null while
  /// withheld.
  final void Function(String guestId, String rawValue)? onSlotGuestReasonChanged;

  /// Resolves a guest attendance's id to its own notes, as currently held (a pending edit, or its
  /// stored value).
  final String Function(String guestId) slotGuestNotesValueOf;

  /// Called with a guest attendance's id and its raw note text on every keystroke, or null while
  /// withheld.
  final void Function(String guestId, String rawValue)? onSlotGuestNotesChanged;

  /// Called with a block's id when its row is clicked.
  final ValueChanged<String> onBlockSelected;

  /// Called with a block's id and its 0-based new position once a drag-to-reorder gesture ends
  /// within its own slot, or null while withheld.
  final void Function(String blockId, int newPosition)? onBlockReordered;

  /// Called with a block's id and its own new duration once a `±` control is tapped, or null while
  /// withheld.
  final void Function(String blockId, int durationMinutes)? onBlockDurationChanged;

  /// Called with a block's id and its own new anchor once the pin is toggled or the pinned minute
  /// is retyped, or null while withheld.
  final void Function(String blockId, int? anchorMinute)? onBlockAnchorChanged;

  /// Called with a shot block's own shot id and the status just picked, or null while withheld.
  final void Function(String shotId, OcptShotStatus status)? onShotStatusChanged;

  /// Called with a **hold** block's id and the scene just picked from its own timetable row's
  /// sequence picker, or null while withheld — see `OcptScheduleTimetable.onHoldSequenceChanged`.
  final void Function(String blockId, String? sceneId)? onBlockSequenceChanged;

  /// Called with an **audition** block's id and the id of the candidacy just picked from its own
  /// row's `+` picker, or null while withheld — see [OcptScheduleSlotCard.onBlockCandidateAdded].
  final void Function(String blockId, String roleCandidateId)? onBlockCandidateAdded;

  /// Called with a candidacy convocation's own id when its chip's remove control is clicked, or
  /// null while withheld — see [OcptScheduleSlotCard.onBlockCandidateRemoved].
  final ValueChanged<String>? onBlockCandidateRemoved;

  /// Called with a block's id when its own remove control is clicked, or null while withheld.
  final ValueChanged<String>? onBlockDeletionRequested;

  /// Called with a slot's id and the kind just picked from that slot card's own `+ Block` menu —
  /// the new block lands in **that** slot — or null while withheld.
  final void Function(String slotId, OcptShootingBlockKind kind)? onBlockAdded;

  /// Called with a slot's id when that slot card's own `+ Block` menu's `Shot` entry is picked, or
  /// null while withheld — see [OcptScheduleSlotCard.onShotBlockRequested].
  final void Function(String slotId)? onShotBlockRequested;

  /// Called with a block's id and the id of the slot it is moved to, dispatched by a cross-slot
  /// drag or by a row's own `Move to…` menu, or null while withheld — see
  /// [OcptScheduleTimetable.onBlockMovedToSlot].
  final void Function(String blockId, String targetSlotId)? onBlockMovedToSlot;

  /// Called when the summary band's own [OcptScheduleDayAlertBadge] is clicked, opening the
  /// `Alerts` dock tab — the one surface of the mode where that badge takes a callback at all (see
  /// its own doc comment). It writes nothing, so it is **not** withheld under a version preview.
  final VoidCallback? onAlertsOpenRequested;

  /// [day]'s own live events, already ordered by hour — what the events band, under the slot cards
  /// and their `+ Slot` footer, hands to [OcptScheduleDayEventsList].
  final List<OcptShootingDayEvent> events;

  /// Resolves an event's id to its own label, as currently held (a pending edit, or its stored
  /// value).
  final String Function(String eventId) eventLabelValueOf;

  /// Resolves an event's id to its own notes, as currently held (a pending edit, or its stored
  /// value).
  final String Function(String eventId) eventNotesValueOf;

  /// Called when the events band's own `+ Event` footer is clicked, or null while withheld.
  final VoidCallback? onEventAdded;

  /// Called with an event's id and its own new minute once its hour field commits, or null while
  /// withheld.
  final void Function(String eventId, int minute)? onEventMinuteChanged;

  /// Called with an event's id and its raw label text on every keystroke, or null while withheld.
  final void Function(String eventId, String rawValue)? onEventLabelChanged;

  /// Called with an event's id and its raw note text on every keystroke, or null while withheld.
  final void Function(String eventId, String rawValue)? onEventNotesChanged;

  /// Called with an event's id when its own remove control is clicked, or null while withheld —
  /// only ever asks, the mode owning the confirmation.
  final ValueChanged<String>? onEventDeletionRequested;

  /// Class constructor
  const OcptScheduleDayView({
    super.key,
    required this.day,
    required this.slots,
    required this.blocks,
    required this.timeline,
    required this.dayArrivalMinute,
    required this.sunTimes,
    required this.alerts,
    required this.locationById,
    required this.setById,
    required this.locations,
    required this.personById,
    required this.roleById,
    required this.roleCandidateById,
    required this.people,
    required this.roles,
    required this.shotOf,
    required this.selectedBlockId,
    required this.sequences,
    required this.slotLabelValueOf,
    required this.slotNotesValueOf,
    required this.onSlotAdded,
    required this.onSlotLabelChanged,
    required this.onSlotNotesChanged,
    required this.onSlotPlaceChanged,
    required this.onSlotAnchorChanged,
    required this.onSlotMoved,
    required this.onSlotDeletionRequested,
    required this.onSlotCrewMemberAdded,
    required this.onSlotCrewMemberPositionChanged,
    required this.onSlotCrewMemberRemoved,
    required this.onSlotCastRoleAdded,
    required this.onSlotCastRoleRemoved,
    required this.onSlotGuestAdded,
    required this.onSlotGuestRemoved,
    required this.slotGuestReasonValueOf,
    required this.onSlotGuestReasonChanged,
    required this.slotGuestNotesValueOf,
    required this.onSlotGuestNotesChanged,
    required this.onBlockSelected,
    required this.onBlockReordered,
    required this.onBlockDurationChanged,
    required this.onBlockAnchorChanged,
    required this.onShotStatusChanged,
    required this.onBlockSequenceChanged,
    required this.onBlockCandidateAdded,
    required this.onBlockCandidateRemoved,
    required this.onBlockDeletionRequested,
    required this.onBlockAdded,
    required this.onShotBlockRequested,
    required this.onBlockMovedToSlot,
    required this.onAlertsOpenRequested,
    required this.events,
    required this.eventLabelValueOf,
    required this.eventNotesValueOf,
    required this.onEventAdded,
    required this.onEventMinuteChanged,
    required this.onEventLabelChanged,
    required this.onEventNotesChanged,
    required this.onEventDeletionRequested,
  });

  /// Build the schedule day view as a [ListView].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    final anchorSourceBySlotId = {for (final other in slots) other.id: other.anchorSlotId};
    final leading = <Widget>[
      _OcptScheduleDaySummaryBand(
        day: day,
        blocks: blocks,
        timeline: timeline,
        dayArrivalMinute: dayArrivalMinute,
        sunTimes: sunTimes,
        alerts: alerts,
        onAlertsOpenRequested: onAlertsOpenRequested,
      ),
      const SizedBox(height: 16),
    ];
    final trailing = <Widget>[
      if (onSlotAdded != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: OutlinedButton.icon(
            onPressed: onSlotAdded,
            icon: const Icon(Icons.add, size: 16),
            label: Text(tr.scheduleAddSlotAction),
          ),
        ),
      if (events.isNotEmpty || onEventAdded != null) ...[
        _OcptScheduleDayEventsBand(
          events: events,
          eventLabelValueOf: eventLabelValueOf,
          eventNotesValueOf: eventNotesValueOf,
          onEventAdded: onEventAdded,
          onEventMinuteChanged: onEventMinuteChanged,
          onEventLabelChanged: onEventLabelChanged,
          onEventNotesChanged: onEventNotesChanged,
          onEventDeletionRequested: onEventDeletionRequested,
        ),
        const SizedBox(height: 16),
      ],
      if (day.crewNote.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(day.crewNote, style: Theme.of(context).textTheme.bodySmall),
      ],
      const SizedBox(height: 24),
    ];

    return OcptRevealScrollTarget(
      indexOf: (tableName, rowId) {
        if (tableName != 'shooting_slots') {
          return null;
        }
        final slotIndex = slots.indexWhere((slot) => slot.id == rowId);

        return slotIndex < 0 ? null : leading.length + slotIndex;
      },
      builder: (context, controller) => ListView.builder(
        controller: controller,
        itemCount: leading.length + slots.length + trailing.length,
        itemBuilder: (context, index) {
          if (index < leading.length) {
            return leading[index];
          }

          final slotIndex = index - leading.length;
          if (slotIndex >= slots.length) {
            return trailing[slotIndex - slots.length];
          }

          return _OcptScheduleDaySlotEntry(
            view: this,
            index: slotIndex,
            anchorSourceBySlotId: anchorSourceBySlotId,
          );
        },
      ),
    );
  }
}

/// One slot of the day, its card padded away from the next: the part of [OcptScheduleDayView] that
/// is rebuilt per slot, so the list builds only the slots that are on screen.
class _OcptScheduleDaySlotEntry extends StatelessWidget {
  /// The day view whose callbacks and lookups the card is wired to.
  final OcptScheduleDayView view;

  /// The position of the slot within [OcptScheduleDayView.slots].
  final int index;

  /// `{slot id: id of the slot it is anchored to}`, across every slot of the day.
  final Map<String, String?> anchorSourceBySlotId;

  /// Class constructor
  const _OcptScheduleDaySlotEntry({
    required this.view,
    required this.index,
    required this.anchorSourceBySlotId,
  });

  /// Build the schedule day slot entry as a [Padding].
  @override
  Widget build(BuildContext context) {
    final slot = view.slots[index];

    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: OcptScheduleSlotCard(
        slot: slot,
        location: slot.locationId == null ? null : view.locationById[slot.locationId],
        set: slot.setId == null ? null : view.setById[slot.setId],
        locations: view.locations,
        personById: view.personById,
        roleById: view.roleById,
        roleCandidateById: view.roleCandidateById,
        people: view.people,
        roles: view.roles,
        labelValue: view.slotLabelValueOf(slot.id),
        onLabelChanged: view.onSlotLabelChanged == null
            ? null
            : (value) => view.onSlotLabelChanged!(slot.id, value),
        notesValue: view.slotNotesValueOf(slot.id),
        onNotesChanged: view.onSlotNotesChanged == null
            ? null
            : (value) => view.onSlotNotesChanged!(slot.id, value),
        onPlaceChanged: view.onSlotPlaceChanged == null
            ? null
            : (locationId, setId) => view.onSlotPlaceChanged!(slot.id, locationId, setId),
        onAnchorChanged: view.onSlotAnchorChanged == null
            ? null
            : (edge, minute, sourceSlotId) =>
                  view.onSlotAnchorChanged!(slot.id, edge, minute, sourceSlotId),
        anchorSourceBySlotId: anchorSourceBySlotId,
        onMovedUp: view.onSlotMoved == null || index == 0
            ? null
            : () => view.onSlotMoved!(slot.id, index - 1),
        onMovedDown: view.onSlotMoved == null || index == view.slots.length - 1
            ? null
            : () => view.onSlotMoved!(slot.id, index + 1),
        onDeletionRequested: view.onSlotDeletionRequested == null
            ? null
            : () => view.onSlotDeletionRequested!(slot.id),
        onCrewMemberAdded: view.onSlotCrewMemberAdded == null
            ? null
            : (personId) => view.onSlotCrewMemberAdded!(slot.id, personId),
        onCrewMemberPositionChanged: view.onSlotCrewMemberPositionChanged,
        onCrewMemberRemoved: view.onSlotCrewMemberRemoved,
        onCastRoleAdded: view.onSlotCastRoleAdded == null
            ? null
            : (roleId) => view.onSlotCastRoleAdded!(slot.id, roleId),
        onCastRoleRemoved: view.onSlotCastRoleRemoved,
        onGuestAdded: view.onSlotGuestAdded == null
            ? null
            : (personId) => view.onSlotGuestAdded!(slot.id, personId),
        onGuestRemoved: view.onSlotGuestRemoved,
        guestReasonValueOf: view.slotGuestReasonValueOf,
        onGuestReasonChanged: view.onSlotGuestReasonChanged,
        guestNotesValueOf: view.slotGuestNotesValueOf,
        onGuestNotesChanged: view.onSlotGuestNotesChanged,
        blocks: view.blocks,
        timeline: view.timeline?.bySlotId[slot.id],
        shotOf: view.shotOf,
        selectedBlockId: view.selectedBlockId,
        sequences: view.sequences,
        otherSlots: [
          for (final other in view.slots)
            if (other.id != slot.id) (other.id, view.slotLabelValueOf(other.id)),
        ],
        onBlockSelected: view.onBlockSelected,
        onBlockReordered: view.onBlockReordered,
        onBlockDurationChanged: view.onBlockDurationChanged,
        onBlockAnchorChanged: view.onBlockAnchorChanged,
        onShotStatusChanged: view.onShotStatusChanged,
        onBlockSequenceChanged: view.onBlockSequenceChanged,
        onBlockCandidateAdded: view.onBlockCandidateAdded,
        onBlockCandidateRemoved: view.onBlockCandidateRemoved,
        onBlockDeletionRequested: view.onBlockDeletionRequested,
        onBlockAdded: view.onBlockAdded == null
            ? null
            : (kind) => view.onBlockAdded!(slot.id, kind),
        onShotBlockRequested: view.onShotBlockRequested == null
            ? null
            : () => view.onShotBlockRequested!(slot.id),
        onBlockMovedToSlot: view.onBlockMovedToSlot,
      ),
    );
  }
}

/// The day's own summary band: arrival → estimated end, sun times, weather and the total (shot
/// count and duration of presence).
class _OcptScheduleDaySummaryBand extends StatelessWidget {
  /// The day the band sums up.
  final OcptShootingDay day;

  /// The day's live blocks, across every slot, counted for the shot total.
  final List<OcptShootingDayBlock> blocks;

  /// The day's computed timelines, read for its end minute, or null while it has no live slot.
  final OcptShootingDayTimelines? timeline;

  /// The day's earliest arrival, or null while it has no live slot.
  final int? dayArrivalMinute;

  /// The day's computed sun times, or null while unknown.
  final OcptSunTimes? sunTimes;

  /// The alerts the plan raises about the day.
  final List<OcptScheduleAlert> alerts;

  /// Called when the alert badge is clicked.
  final VoidCallback? onAlertsOpenRequested;

  /// Class constructor
  const _OcptScheduleDaySummaryBand({
    required this.day,
    required this.blocks,
    required this.timeline,
    required this.dayArrivalMinute,
    required this.sunTimes,
    required this.alerts,
    required this.onAlertsOpenRequested,
  });

  /// Build the schedule day summary band as a [Container].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final shotBlocks = blocks.where((block) => block.kind == OcptShootingBlockKind.shot).length;
    final dayEndMinute = timeline?.dayEndMinute;
    final totalLabel = dayEndMinute == null || dayArrivalMinute == null
        ? tr.scheduleDayNoShotsPlaced
        : tr.scheduleDaySummaryTotal(
            shotBlocks,
            ocptFormatMinuteDuration(dayEndMinute - dayArrivalMinute!),
          );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusMedium),
      ),
      child: Wrap(
        spacing: 26,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // First of the band, ahead of the day's own hours: a plan that is about to break is the
          // one thing worth reading before anything else about the day — and here, unlike on every
          // other surface it sits on, the badge takes the user to where it is read in full.
          if (alerts.isNotEmpty)
            OcptScheduleDayAlertBadge(alerts: alerts, onTap: onAlertsOpenRequested),
          _OcptScheduleSummaryField(
            label: tr.scheduleInspectorArrivalToEndLabel,
            value: ocptScheduleDayMinuteRangeLabel(dayArrivalMinute, dayEndMinute),
          ),
          _OcptScheduleSummaryField(
            label: tr.scheduleInspectorSunLabel,
            value: ocptScheduleSunTimesLine(tr, sunTimes),
          ),
          _OcptScheduleSummaryField(
            label: tr.scheduleInspectorWeatherLabel,
            value: day.weatherNote.isEmpty ? "—" : day.weatherNote,
          ),
          _OcptScheduleSummaryField(label: tr.scheduleDaySummaryTotalLabel, value: totalLabel),
        ],
      ),
    );
  }
}

/// The day's own events band, under the slot cards and their `+ Slot` footer, above the day's
/// own crew note — built exactly like the summary band's own container.
/// `OcptScheduleDayEventsList`'s own doc comment explains why this band is the day view's only
/// representation of an event.
class _OcptScheduleDayEventsBand extends StatelessWidget {
  /// The day's live events, ordered by hour.
  final List<OcptShootingDayEvent> events;

  /// Resolves an event's id to its label as currently held.
  final String Function(String eventId) eventLabelValueOf;

  /// Resolves an event's id to its notes as currently held.
  final String Function(String eventId) eventNotesValueOf;

  /// Called when the `+ Event` footer is clicked, or null while withheld.
  final VoidCallback? onEventAdded;

  /// Called with an event's id and its new minute, or null while withheld.
  final void Function(String eventId, int minute)? onEventMinuteChanged;

  /// Called with an event's id and its raw label text, or null while withheld.
  final void Function(String eventId, String rawValue)? onEventLabelChanged;

  /// Called with an event's id and its raw note text, or null while withheld.
  final void Function(String eventId, String rawValue)? onEventNotesChanged;

  /// Called with an event's id when its remove control is clicked, or null while withheld.
  final ValueChanged<String>? onEventDeletionRequested;

  /// Class constructor
  const _OcptScheduleDayEventsBand({
    required this.events,
    required this.eventLabelValueOf,
    required this.eventNotesValueOf,
    required this.onEventAdded,
    required this.onEventMinuteChanged,
    required this.onEventLabelChanged,
    required this.onEventNotesChanged,
    required this.onEventDeletionRequested,
  });

  /// Build the schedule day events band as a [Container].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusMedium),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr.scheduleDayEventsSectionTitle.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 7),
          OcptScheduleDayEventsList(
            events: events,
            eventLabelValueOf: eventLabelValueOf,
            eventNotesValueOf: eventNotesValueOf,
            onEventAdded: onEventAdded,
            onEventMinuteChanged: onEventMinuteChanged,
            onEventLabelChanged: onEventLabelChanged,
            onEventNotesChanged: onEventNotesChanged,
            onEventDeletionRequested: onEventDeletionRequested,
          ),
        ],
      ),
    );
  }
}

/// One labelled field of the summary band.
class _OcptScheduleSummaryField extends StatelessWidget {
  /// The field's caption, drawn in capitals.
  final String label;

  /// The field's value.
  final String value;

  /// Class constructor
  const _OcptScheduleSummaryField({required this.label, required this.value});

  /// Build the schedule summary field as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 3),
        Text(value, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
