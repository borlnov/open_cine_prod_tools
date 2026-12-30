# On set

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

## What this mode is for

The On set mode follows the shoot **from the set itself**: which shot is being shot today, how
each take went, and what the next shot will need. It sits between the schedule and the budget in
the mode switcher, because it reads the schedule (what is planned for the day) and the shot list
(what each shot is) and writes back what really happened.

It is built for a **phone or a tablet held in one hand**, in a crew where each person looks at the
same shoot from their own trade. Everything is reachable with large touch targets, and every
gesture is pushed to the other devices of the crew within about a second when the project is
[shared](../collaboration/sharing-a-project.md).

![The script supervisor's take screen on a phone](/img/screenshots/on-set-phone-take.png)

Like the schedule, the mode reads **every episode at once**: a shooting day belongs to no
episode, so there is no episode selector here.

## The day and your role

The mode follows **one shooting day at a time**. On opening, it picks today's day; failing that
the next one to come, failing that the last one shot. A project with no shooting day shows **No
shooting day planned** and an **Open the Schedule** button, since no shot can be designated
without a day.

The chip in the toolbar (for example `D2 · Script`) opens the **Day** sheet, where you choose:

- **The day** you follow. It is only a view: changing it moves nothing for the others.
- **Your role.** There are seven, and the choice is stored on your device only.
- **The text size** (Normal, Large, Extra large), also yours alone.
- The **Card tracking** option, described [below](#tracking-the-cards).

A role is **a view, not a permission**. Choosing another one loses nothing, and the same data
shows differently: the script supervisor sees the verdicts, the DoP sees the cameras, the sound
mixer sees the recorders (see [The seven roles](#the-seven-roles)).

## Next up and the shot being shot

**Next up** lists the day's blocks in the schedule's own order and hours. A shot is a row you
can tap; a planned [sound-only take](#sound-only-takes-wild-tracks) shows a microphone; a meal or
a move is a grey line that only gives its hour.

Tapping a shot **shows** it: a header banner always shows the shot's code and its description, and
the current shot of the day does not change. The script supervisor and the director then press
**Make it the current shot** to make it the shot being shot, and every device of the crew follows;
the other roles are not offered it and never change the current shot. A shot you look at reads
**Viewed**, and **Live ▸** takes you back to the current one.

For the current shot:

- **Validate shot** says it is done. The shot's status in the shot list becomes *shot*, and the
  schedule shows it too. **Undo validation** takes it back, and **To redo** marks the shot to be
  shot again.
- A shot with no take yet shows **No take for this shot**.
- The bottom bar's central button is the next useful gesture: **Take n** to start the next
  take, **Live ▸** while you look at another shot, or `3/8 ▸` — shots done out of shots planned
  — once the current shot is validated and another one follows.

The status bar counts the validated shots of the day.

## The take

A **take** is one attempt at a shot. Each has a number, the day it was made on, a timer and the
script supervisor's verdict.

- **Start / Stop** runs the take's timer. The timer keeps running if you leave the mode and come
  back. The duration is written when you stop.
- **Good**, **Partly** and **No good** are the verdicts: **Partly** is for the take with good
  things and weaker ones. Pressing the verdict a take already has clears it
  (**No verdict**).
- **Circled** marks *the take the director keeps for the edit*. Its number is ringed in the log
  and on the report. A shot that has takes, none of them circled, and is not validated yet shows
  a hint, **No circled take**, so that the choice is not forgotten.
- **‹ and ›** review the earlier takes of the shot. A past take shows no timer.
- The **⋯** menu offers **Skip to number…** (when the slate is ahead of the app, you can only
  skip upward), the **Marks legend** and **Delete take**, which asks for confirmation: every other
  gesture on a take is undone by the next one. Deleting the last take of a shot gives its number
  back to the next one.

Under a [read-only preview](../concepts/read-only-preview.md) the marks show and every button
that writes is withheld.

### Notes on a take

**Add a note** opens a sheet of ready-made phrases, written as **chips**: *Blur*, *Boom in
frame*, *Flubbed line*, *Eyeline*, *False start*, *Incomplete*, *Preferred*… They are grouped by
family (Image, Sound, Acting, Text, Continuity, Form, Direction, Other); the most used ones come
first under **Most used**, and you can search, or type your own with **Create**. A chip you
tapped by mistake is removed by its cross.

The app asks **one question at most**, and only when there is something to hesitate about:
**Who?** for a text note on a shot with several characters, **Which camera?** for an image note
on a take with two cameras or more, **Which microphone?** for a sound note when the recorders
carry several. Each question has a way out (**Not specified**, **All**).

The notes appear on the take screen and in the log, and are printed on the
[script supervisor's report](#the-script-supervisors-report).

### The log of takes

**Takes**, in the bottom bar, opens the log, in three segments: **This shot** (its takes, most
recent first, with the circled number, the verdict and the duration), **The sequence** (the other
shots of the sequence that have takes; tap one to look at it) and **Sound only**.

## Cameras, recorders and reels

Under the verdict row, the **devices line** summarises the take's recording devices (a square per
camera, then **N numbers to check** or **Numbers verified**). It opens **Devices · take N**,
which holds one card per **camera** and per **recorder**.

- A device is declared the first time you need it: **Add a device** asks for **Camera** or
  **Recorder**, and proposes the next free letter. The first camera, `A`, and the first recorder,
  `Son`, are born with the first take.
- A **reel** is the number a device writes into its file names (`A003`; for a recorder, a day
  **Folder** such as `261209`). It is never reused. **New reel** (or **New folder**) starts the
  next one, and the file number restarts at the first clip.
- Each take carries the **file number** of every device. A device that numbers **In sequence**
  is proposed the number that follows the last one (`C012`, then `C013`); one that numbers **By
  the slate** follows the shot and take. Use − and + or type the number.
- A number is **to check** (dashed frame, open lock) until you **verify** it with the crew
  (solid frame, closed lock). Verifying a number also verifies the earlier unchecked numbers of
  the same device and reel, and says how many (**Verified, along with N earlier takes**, with an
  **Undo**).
- If you correct a number, the app asks **Shift the N following takes too?** so that the later
  files follow: **Shift**, or **This one only**.
- Each device also has its own opinion, **Good**, **Partly** or **No good**. It never changes the script
  supervisor's verdict on the take.
- **Mounted lens** records the lens of a camera: touch it to type it, or pick one of the lenses
  already typed on the project, or planned in the shot list. When the shot list plans a lens, it is
  proposed there and nothing is written until you save. **Microphones…** lists those of a recorder
  by kind (**Boom**, **Lavalier (radio)**, **Plant**, **Other**), a lavalier naming the character
  who wears it.
- **Body** says which camera body a camera is, among the **Camera** elements of the Resources that
  are not returned: those already used on a take come first, each with its code and, if it has one,
  its return. Pick **No body**, or type a **New body** to add it to the Resources as an owned one;
  a name that already exists mounts that element. The choice applies to this take and carries on to
  the next ones, while earlier takes keep theirs, and it changes no file number.
- **With sound** / **MOS (no sound)**: a take can be set without sound for that take alone. A
  shot planned without sound in the shot list starts there, and what you set on set holds for the
  takes that follow while the shot list stays as planned.

The **director of photography** and the **sound** do not need the devices line: under each of their
devices, **an equipment line** says what is mounted on it. On a camera it reads the body
(**Body…**, dashed, while none is mounted), followed by **return 18:00** or **return today** when
a rented or borrowed one goes back today, **return overdue** once that has passed, or **returned**
when it is marked returned while the camera still carries it; then the lens (**Lens…**,
dashed, while none is mounted, or **50 mm planned** when the shot list planned one; **planned 50
mm** in grey beside a different mounted lens, when the take has a single camera), then the card
(only with card tracking on), the reel and the file number with its lock; on a recorder, the day
folder, the file number, its lock and the number of microphones. Touch the body or the lens to
change it, or the rest to open the devices sheet. The sheet opened from there holds only the cameras
for the director of photography, and only the sound control and the recorders for the sound; a last
row (**Sound · N recorders**, **Picture · N cameras**) shows the other trade's devices when you want
them.

A device that holds takes cannot be deleted; **Remove from this take** only removes its line from
one take, and asks first.

### Tracking the cards

Camera and sound departments often change cards between takes. If they use the app to note their
offloads, turn on **Card tracking** in the **Day** sheet: it applies to **the whole crew**, and is
off by default. While it is off, only the director of photography and the sound find a dashed row
**Card tracking · off**, in the place of the cards row of their screen, which opens the option;
the option also sits under the roles of the **Day** sheet for them.

When it is on, the cards row of the director of photography and of the sound says what the cards
of their trade ask, with a red triangle for cards **to offload** (**1 card from yesterday to
offload**) and an amber one for cards on a **single copy**; it never turns green. It opens
**Cards**, which lists the physical cards (**Picture** and **Sound**), each with its
state: *to offload*, *single copy*, *in camera A*, *reusable*. **Offloaded** marks a card's reel
as copied, **+ 1 copy** adds a copy, and **Change card…** says which card is now in a device; the
app then offers to carry on the reel if the card was not formatted. The script supervisor and the
director get an alert at the top of their screen: **N cards from yesterday are not offloaded**,
or **N cards to offload before leaving** once the last shot of the day is validated.

## Sound-only takes (wild tracks)

A sound-only take has **no picture**: ambience, room tone, an effect, or lines recorded without a
camera. There are two kinds.

- **Planned** in the shot list (a shot of nature *Lines*, *Ambience*, *Room tone* or *Effect*):
  it shows in **Next up** with a microphone, is shot like any other shot (**Sound only** replaces
  the Take button) and is validated with **Validate sound only**.
- **Improvised** on set: **New sound only** in the log offers **Lines**, **Ambience**, **Room
  tone** and **Effect**. It starts its timer at once. It has an optional label and **Attached
  to** — sequences, a shot (and one of its takes), a location or a set — or **Attached to
  nothing**.

Only lines carry a verdict and a circle. A sound-only take has recorder lines and no camera
lines, and consumes the next number of each recorder.

## A shot added on set

When the director adds a shot the screenplay never planned, **New shot**, at the foot of **Next
up**, announces the code it will get (for example `2/5`) and asks for its sequence. **Take over the
current shot** copies its characters, shot size and lens. **For later** places the new shot right
after the current one; **Shoot now**, which only the script supervisor and the director have, does
so and makes it the current shot. The shot is marked as **added on set**, and its sheet opens at
once so you can fill in its size, framing, camera move, characters and note. **Mark as complete**
clears the flag. The shot list then carries a normal shot that needs checking.

If two devices add a shot to the same sequence at nearly the same moment, the app **never merges
them**: an amber banner says **Name also added a shot to sequence N** and offers **Keep both** or
**Delete mine**.

## Text, continuity, photos and all shots

The bottom bar also reaches:

- **Text** — the whole episode, names, parentheticals and speeches indented, with the shot's
  passage marked and the view opened on it. **Note a text change** opens the notes on the take,
  ready for a dialogue note.
- **Continuity** — what must match from one shot to the next, grouped by **topic**: Continuity,
  Costume, Hair and make-up, Props, Set dressing, Axis and eyelines, Text, For the edit. A note
  belongs to the shot or to the whole sequence, and may name a character.
- **Photo** — in the continuity view, **Photo** takes a picture (or chooses one from the gallery;
  a computer opens a file chooser). The sheet **What does the photo show?** asks for its scope
  (this shot or the whole sequence), its topic, a character and an optional caption. The photo is
  reduced to a size fit for the set, and it is **shared through the relay** with the crew: a tile
  that has not arrived yet says **On its way**, **Waiting to be sent** or **On another device**.
- **All shots** — a search over every shot of the episode, with **Shot only** to keep the
  shots already shot, and a sequence filter.

## The seven roles

Each role has its own body under the shot banner, driven by the same takes:

- **Script supervisor** — the take, its verdict, **Circled**, notes, devices and **Validate
  shot**. The default.
- **Director of photography (DoP)** — one row per camera with its opinion, a note button on
  the image family, the body, lens, card, reel and file number of each camera, the state of the cards,
  the shot's **storyboard** panels and a read-only **floor plan** of the set. A take set without
  sound says so in its title.
- **Director / 1st AD** — the verdict and the circle, the notes with their crosses, **Validate
  shot** and **New shot**, then the shot's [storyboard panels and floor
  plan](#the-pictures-of-the-shot).
- **Sound** — the **With sound** / **MOS (no sound)** control, one row per recorder, the sound
  notes, the state of the cards, **Sound only of the day**, with the folder, the file number and the
  microphones of each recorder under its row.
- **Production / unit** — the next meal, the next move and where it leads, the expected wrap,
  **N shots shot out of M** and the shots **to complete**, **To return** (the rented or
  borrowed gear that goes back today or is overdue, with the day it was due when that was before
  today, when there is some), then what the following
  sequences ask of production, catering and vehicles.
- **Costume, hair and make-up (HMC)** and **Set, props and effects** — two segments, **To
  prepare** and **Continuity**: the elements of the breakdown for the sequence being shot (listed
  first, marked **Now**) and the **next two sequences** (costumes and make-up per character, with
  that character's latest photo; or props, set dressing, vehicles, animals and special equipment),
  and the continuity view narrowed to the role's topics. **Set, props and effects** also finds the
  shot's [storyboard panels and floor plan](#the-pictures-of-the-shot) at the top of **To
  prepare**.

Before the first take the verdict rows give way to **No take for this shot**; what depends on no
take (the storyboard, the notes about the sequence, the preparation) stays. The roles that
prepare the next shots do not need a current shot.

### The pictures of the shot

The director of photography, the director and the set, props and effects role find the shot's
**storyboard** panels, side by side, and its **floor plan**, when it has some. The arrows and labels
of the panels are drawn on the thumbnails, in full screen and on the shot's sheet. In a shared
project the images are downloaded in advance, so they show offline: see [the images of the
project](shot-list.md#the-images-of-the-project).

Tap a thumbnail to read the panels full screen: swipe from one to the next, or use the **Previous
image** and **Next image** arrows, and pinch to zoom (a zoomed image moves with your finger instead
of turning the page). The top line gives the shot and the rank of the panel among those of the shot.
Tap the floor plan to open it full screen.

![The director's screen on a phone, with the panels and the floor plan of the shot](/img/screenshots/on-set-phone-director.png)

## Three layouts, by width

The mode measures **the area it is drawn in**, not the screen, and picks a layout. The data and
the gestures are the same in all three.

- **Phone** (under 720 px): one column, centred, with a bottom bar. Sheets cover the shot area.
- **Upright tablet** (720 to 1099 px): the same bottom bar, but a sheet opens as a **drawer over the
  right 60 %** of the area, so the shot stays visible beside the text or the continuity.
- **Wide** (1100 px and more): **three columns**, with no bottom bar. **Next up** on the left,
  the shot in the centre with its takes below it, and on the right a column with **Text ·
  Continuity · Takes**, whose left edge you can drag. The role's central gesture becomes a large
  button beside the banner.

![The script supervisor's three-column layout on a wide window](/img/screenshots/on-set-wide.png)

In the wide layout, the centre of the DoP, the director and the set, props and effects role shows a
larger floor plan. When the shot has one and the window is large enough (about 1380 px with the
columns at their default width), the centre splits in two halves: the rest of the role's screen on
one side, the storyboard panels and the floor plan on the other. Otherwise, as on a tablet,
everything follows in one column over the whole width of the centre.

![The director of photography's layout on a wide window](/img/screenshots/on-set-dop.png)

The compact breakpoint described in [Working on a tablet or
phone](../collaboration/tablet-and-phone.md) belongs to the workspace shell; this mode then
chooses among its own three layouts.

## The help

The first time you open the On set mode on a device, a short help opens by itself: four pages
you swipe through (or step with **Previous** / **Next**, or the arrow keys), showing the shot being
shot and **Next up**, how to note a take, the bottom bar (or the three columns on a wide window),
and the day, your role and the text size. The second and third pages follow your role: the script
supervisor sees the timer and the verdicts, the director the verdicts as marks, the camera and
sound the opinion of their own device, and the other roles the one gesture their big button offers.
**Skip** or **Done**, or Escape, closes it, and the mode is then not shown the help again by itself.

- Tick **Don't show the help when a mode opens** to turn the automatic help off for every mode.
- **Help for this mode**, in the **⋮** menu of the toolbar, opens it again at any time.
- In the app settings, the **Help** switch turns the automatic help back on: each mode then shows
  its help again the next time you open it.
- It does not open by itself while you look at an old version, while a sheet is open, or when the
  project has no shooting day; it waits for the next opening.

This is kept on the device, never in the project.

## The script supervisor's report

The mode's **Export** control offers **Export the shoot**, with one document: the **script
supervisor's report**, a landscape PDF, one part per shooting day, listing every take of every
shot in the order it was shot. Its card stays grey, with its reason, while no take has been
recorded. A read-only preview may export it.

Its options dialog asks for:

- **The days**: the day you follow, **All days**, or **Choose days**.
- **The order of the shots**: **Shooting order** (a retaken shot appears where it was retaken),
  **Script order** (the screenplay's order, a shot's takes gathered over every day), or both.
- The page format and the title page.

Each take shows its circle, verdict, time, length, notes and, for every recording device, the
reel and file with the device's opinion, and a mark when the number is not verified. Continuity
notes print next to their shot. Each day ends with a summary: shots shot, retaken and to redo,
the useful time against the planned time, false starts and incomplete takes, sound-only takes,
and the reels still to offload.
