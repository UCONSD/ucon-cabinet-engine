# `claude/` — the working notes

**What this is.** The reasoning behind the code. Recon of catalog chapters
before they were extracted, architecture decisions and the arguments for them,
findings that corrected something already committed, and the open questions for
Elda. Written during Cowork sessions, kept because the *why* of a registry file
is not in the registry file.

**Moved here on 2026-08-24** from the claude.ai Project that had held them since
2026-08-18, in commit `a775846`; **a second batch — the appliance notes — followed
on 2026-08-25**, listed under "Appliances" below. The move does three things: the knowledge travels with the code, the
history of a note lands in git beside the history of the corrections it
explains, and a future move between tools becomes a `cd` rather than a
migration. **Nothing was deleted from the Project until the first push of this
directory succeeded.** It did, and twenty of the twenty-one originals are gone;
`elda-mini-order-2026-08-20.md` was kept there on purpose, because a scheduled
task writes into it from a session that cannot reach this repository. See
`repo-state.md`.

**After the 2026-08-25 housekeeping the Project holds exactly two files:** the
current `handoff-<date>-<machine>.md` and `elda-mini-order-2026-08-20.md`.
Anything else appearing there is a note that has not been moved yet.

**Faithfully copied.** Every file is the Project text. Where a document said
something that later reading falsified, a **dated correction block was ADDED at
the top or beside the claim — never an edit that erases the mistake** (rule 9,
the same rule the commit log follows). Six documents carry such a block; each
one names the date and what superseded it.

---

## Where to start

| read this | when |
|---|---|
| **`rules.md`** | before writing `rule N` anywhere. FOUR numbering schemes, three of them starting at 1 — this says which is which, and a check fails on a bare citation in `src/`, `tools/` or `registry/`. |
| **`repo-state.md`** | first, always. HEAD, version, check count, registry size, what is uncommitted, what is next. The only file allowed to carry volatile numbers. |
| **`ucon-cabinet-engine-status.md`** | the long-form status: the rules, the environment, the architecture, the NEXT list. Points at `repo-state.md` for numbers and does not repeat them. |
| **`debt-2026-08-24.md`** | how much of the catalog is held, measured rather than remembered. Superseded by a newer dated note, never edited. |
| **`commit-chronicle-2026-08.md`** | only when you need the history. The day-by-day commit tables for 22-24 August, moved out of `repo-state.md` on 2026-08-27 so that the first-read file stays short. |
| **`extraction-plan-2026-08-23.md`** | the groups and the reasoning for their order. Its §1-2 numbers are stale by design; §4-7 are the useful part. |

## The rest, by kind

**Findings — a page, a model or a check said something we had assumed.** In
date order; a finding is never edited to hide what it corrected.

- 08-23: `findings-2026-08-23.md` (H.96, H.120, base p.37-38, p.48),
  `findings-2026-08-23-tall.md` (the five plain tall families).
- 08-24: `findings-2026-08-24-base-column.md` (the base prefix),
  `findings-2026-08-24-h58_5.md` (H.58.5 whole),
  `findings-2026-08-24-pictogram-sweep.md` (the glyph debt, closed),
  `findings-2026-08-24-filler-note.md`.
- 08-25: `findings-2026-08-25-first-run.md` (both extensions running, in
  SketchUp, for the first time),
  `findings-2026-08-25-appliance-seam.md` (four things the seam found in what
  the engine draws), `findings-2026-08-25-tall-h210-appliance-columns.md`,
  `findings-2026-08-25-top-elements-and-the-ceiling.md`.
- 08-26: `findings-2026-08-26-seam-findings-closed.md` (three of the four
  decided), `findings-2026-08-26-east-fridge.md` (the fridge bay built by
  probe, and the engine unable to rebuild it),
  `findings-2026-08-26-gap-audit.md` (56 joints at 0,0 and one deliberate gap),
  `findings-2026-08-26-filler-rounding.md` (a filler rounds UP),
  `findings-2026-08-26-custom-fronts.md` (a model is not recomputed when the
  engine changes), `findings-2026-08-26-glass-row.md` (the west wall's glass,
  and a frame the catalog does not print),
  **`findings-2026-08-26-panels-recon.md`** (the panel chapter, the first object
  with no ground of its own, and the third volume),
  **`findings-2026-08-27-vol3-panels-read.md`** (Volume 3 printed p.214-220 read
  from the renders: 44 panel codes priced per m2, the fixing kits and the foot,
  three corrections to the note above, and — section 6 — the extraction that
  followed the same day, source_pdf becoming a per-section fact, and the loader
  bug three new checks caught on their first run),
  **`findings-2026-08-27-island-back-built.md`** (the six panels measured in the
  model, the breakfast top at exactly 30 inches that explains the slot, the
  material fork still open, and a lacquer refusal that would have been wrong),
  **`findings-2026-08-27-c92640-the-door-nobody-printed.md`** (the custom-sized
  door the page declines to dimension, derived as the remainder and confirmed
  against the render, and the census check that went red first),
  **`findings-2026-08-27-horizontal-thin-is-not-a-box.md`** (why the open module
  came out a solid, the first time domain rule 4's exception fires, the p.458
  dimensions already read, and the two ways forward),
  **`findings-2026-08-27-shelves-38-44-search.md`** (all five volumes searched
  for a 38-44 mm horizontal shelf: the Shelves chapter prints 2,2 and 6,0 only,
  and the 40 mm board is a breakfast bar / Living top with concealed wall
  supports that name the thickness — **corrected the same hour, see the next
  note**),
  **`findings-2026-08-27-shelf-fixings-rules.md`** (printed p.223 carries a 4 cm
  block the search note missed, the MNS code grammar, the fixings as order-only
  lines, and the three spacing rules with their table),
  **`findings-2026-08-27-lit-shelves.md`** (three shapes a lit shelf takes, the
  power adapter never included, the luminous glass shelf's 110V exclusion, and -
  appended the same day - the FOURTH instance of learned rule 11: the light was
  written onto the object and `Generator.effective` never handed it to the
  drawing, plus why reloading the core cannot fix an open HtmlDialog, plus the
  third round where it was drawn correctly and was five pixels tall),
  **`findings-2026-08-27-colour-temperature.md`** (the whole Lighting chapter
  read: every Cesar lamp is dual-colour and adjusted on site, so no order states
  a temperature and none can arrive wrong - the real risk is ordering a lamp with
  nothing to adjust it with; the lamp and transformer codes; and the catalog's own
  cross-reference to p.526, which is a page about waste bins),
  **`findings-2026-08-27-facing.md`** (the label was inside the wall: a shelf
  inherits the facing of whatever it was built off, there was NO WAY AT ALL to
  turn an object round, and a shelf should never have been placed beside
  anything - Andriy's wall rule, and the turn buttons; **superseded in part
  2026-08-28**, when the facing question was deleted instead of answered),
  **`findings-2026-08-28-a-copy-is-not-a-copy.md`** (a hand-copied shelf shared
  its definition, so taking the light off one took it off the other - the order
  was never wrong, only the editing; and the guard already existed in the
  generator and had never been generalised to the panel),
  **`findings-2026-08-28-appliance-placement.md`** (48_Core read against the
  model: the dishwasher was drawn before anybody named its machine, the datum
  that looks like a missed call site is a decision in one file and a defect in
  the other, and the gola rule substituted three machines that had a PRICE and
  no OPENING - so the geometry review silently stopped at the moment the front
  system changed the machine; then the three manufacturer guides were found in
  ~/Downloads, the three ADA openings and the hood's envelope and mounting range
  were read off their pages, and the appliance package went 0.2.0 -> 0.3.0; and the hood turned out to be
  BUILT IN, which made the cabinets over the range the hood rather than an
  obstruction to it),
  **`findings-2026-08-28-panels-the-letter-is-a-lookup.md`** (every panel code
  carried a price-group letter and nothing said what the letter meant, so the
  held island probe was ordering an unnamed species list - and on the two-sided
  veneer pages the same letter B is Trama at 1,8 and Prime at 2,2),
  **`findings-2026-08-28-the-first-worktop.md`** (Linear Elements printed p.110,
  the ceramic tops: the first `object_class: worktop`, the first section where
  THE CODE DOES NOT DETERMINE THE PRICE - five finish groups x eight depth bands
  under one code - and the first dimension that comes from the order as a CLOSED
  LIST rather than a range, so 660 is refused instead of rounded to 650; and the
  seven suite checks that failed the moment it loaded, all seven correctly).

  **`findings-2026-08-29-layout-prep.md`** (the drawing side asked its first
  question: eight scenes over a model whose 56 of 59 bodies were on Layer0, all
  eight cameras a perspective and seven of them the SAME perspective, zero
  section planes - and the symbols themselves drawn correctly all along and
  simply switched off; plus core/66_retag.rb and why the generator does not tag).

  **`findings-2026-08-29-the-filler-has-a-front.md`** (the Door height control on
  B70151 was shown and could not act: attributes_patch returned early on anything
  that does not OPEN, and a filler has a front and does not open - found in the
  model, where the base run stood at front 750 and both H.78 fillers at 780; one
  predicate split into two, a contract key written and taken back, and the
  mounting block guarded so the mirror-image bug did not ship with the fix).

  **`findings-2026-08-29-the-first-stone.md`** (the first three countertops, and the
  day Elda Q28 got a price: the bounding-rectangle order costs nothing on a straight
  run - measured, twice, to three decimals - and 4,195 m2, 58%% of the sheet, on an L;
  plus the band with nothing between 650 and 700, and the covering pass that read
  four covered units as 53%% because an instance box carries the drawer symbols).

  **`decisions-2026-08-29-finishes.md`** (thirteen finish decisions taken in one
  sitting off the order form itself: Maxima 2.2 at band 6, RR09 Rovere Nordico with
  LX19 Nero, one black metal through recess, plinth, wall edging and glass frames,
  Dekton Marmorio at 650 with no edge profile - plus the four printed routes out of
  band 6, the contract having no finish key at all, and the morning claim about zero
  GOL lines corrected from the estimate teardown).

  **`findings-2026-08-30-the-oak-black-split.md`** (the last of the thirteen finish
  questions, and the catalog had already answered half of it: six panels are price
  group A, First wood veneers, which printed p.218 and p.220 print as exactly seven
  Rovere with no lacquer in it at all - so both island ends, the island's whole back
  and the tall run's end were oak before the question was asked, and the split was
  only ever which of those two masses also gets oak fronts; the answer is both,
  43 fronts assigned with none left over, and the three shared definitions all want
  one finish each so it can be painted; plus the order form carrying the finish
  FAMILY and never the colour, which is what makes the drawing the only record).

  **`findings-2026-08-30-the-stone-stamped.md`** (six pieces of stone carry an
  article at last, and the sink mark came with them because it refuses over an
  unstamped top; the cut of the west run was chosen at option A because it was
  already drawn and the three schemes are one per cent apart; the island pays
  band 700 knowingly; and FOUR PIECES CARRY A VISIBLE SIDE EDGE THE RULE SAYS
  THEY SHOULD NOT - parked rather than fixed, because the stamp asks one edge
  count of a whole selection while an edge belongs to one end of one piece).

  **`findings-2026-08-31-the-plinth-nobody-owned.md`** (whether the worktop is
  ordered on this project AT ALL is undecided, which two documents said
  otherwise until this date; the edge procedure designed and agreed but not
  built, and the live defect it uncovered - the stone stamp rebuilds `variants`
  from scratch and would delete the sink bowl on a second stamp, where the sink
  itself merges; the fridge plinth that was never missing, only unpainted and
  untagged, because a body with NO CONTRACT is invisible to every pass that
  walks the model; and the eight scenes that remembered a tag created after they
  were saved - learned rule 19 wearing different clothes, and a candidate rule
  21 that has not been added).

**Handoffs:** `handoff-2026-08-28-appliances.md`,
**`handoff-2026-08-28-worktops.md`** (the evening one, and the one to read first
after this date: the engine stopped DRAWING worktops and started STAMPING them,
what that keeps, what it costs, and the covering report it owes).

  **`order-form-maxima22-recon-2026-08-31.md`** (the Maxima 2.2 order form read
  field by field off the RENDER - printed p.65-66, and the text layer says 64
  because that is the previous page's footer; it cannot be filled
  programmatically, it is one of the four documents Cesar says a new order is,
  and every field is marked engine-knows / engine-could-know / ask-a-person. It
  confirms Elda Q11 from a second direction and raises four questions nobody
  knew they had, the sharpest being that one Depth field cannot hold three
  worktop depths).

  **`decisions-2026-08-31-elevation-naming.md`** (the compass loses because
  nobody in the room carries one: a bearing is a fact about the BUILDING and a
  letter is a fact about the DRAWING SET, and there is nothing in the model to
  rename anyway - `Group#1` is one shell of 41 faces, and the name has always
  lived on the section plane and the scene. Three layers: the LETTER, clockwise
  A B C D, which never changes; the DESCRIPTION, generated from the landmarks
  standing on that elevation, left to right, and deliberately kept OUT of the
  name because LayOut references a scene by name and a name that moved with the
  range would break sheets already laid out; and the COMPASS demoted to one
  project fact that a site plan reads and nothing else. Nothing is renamed - the
  mapping table for west run, south base run and east wall floor to 3040 cannot
  be filled until section planes exist, and there are none. One thing is left
  open and marked as such: which wall is A, because clockwise fixes the order
  and not the start).

  **`spec-2026-08-31-declaring-a-body.md`** (the second action on the orphan
  report, specified before any of it is built - and specifying it changed the
  stakes, because a declaration carries through to LayOut as BY OTHERS, which is
  a statement about SCOPE on a sheet a GC reads rather than housekeeping on a
  list nobody opens. Two buttons, show and assign, and one window asking what is
  not ready to print in three sections, because unowned, unnamed and undecided
  are three different defects. Five reasons, and a second axis - `installed_by`,
  ucon / not_ucon / undecided, written from day one, because adding the field
  later means migrating attributes across bodies in a live model. THE WORDS WERE
  SETTLED THE SAME DAY against real drawing sets, in sections 3a and 3b: the
  party is the OWNER and never the client, BY OWNER alone is as ambiguous as BY
  OTHERS, and we name no company at all - a contract document describes scope
  relative to THIS CONTRACT, which is why N.I.C. exists and why unmarked work
  needs no note. Plus the legend, whose one load-bearing sentence is that
  unmarked work is ours - safe only because an undecided body blocks the sheet. UNDECIDED IS NOT BY OTHERS, learned
  rule 7 verbatim. The declaration is a fact on the BODY and not a tag: a tag
  move changes which sheet a body prints on and eight scenes hold saved opinions
  about those tags, and the tag branch has never once fired - measured on probe
  54, so removing it changes the list by zero rows).

  **`findings-2026-09-01-a-dialog-outlives-a-reload.md`** (the declare button was
  pressed for the first time and nothing happened, and nothing failed either -
  `Report.show` reused a window that had been open since the previous day, so the
  page was redrawn with a button calling into a dialog that had never heard of
  the callback, and JavaScript calling into nothing is silent. THE FACT WAS
  ALREADY RECORDED four days earlier in the lit-shelves note - a dialog bakes its
  HTML and its callbacks at open - and still cost an hour, because it was written
  as a description of one incident rather than as something a check could hold.
  The window is now dropped at LOAD time and the callbacks are registered every
  time; a memo that survives the thing it memoises is not a cache. And the second
  fix matters more: a press that changes something now says so on the page.
  Candidate learned rule named and not added).

**Chapter recon — read before extracting:**
`wall-units-recon-2026-08-18.md`, `tall-units-recon-2026-08-22.md`,
`fillers-recon-2026-08-23.md`, `usa-elements-recon-2026-08-20.md`,
`corner-units-m22-brief-2026-08-20.md`, `wine-cooler-aperture-2026-08-22.md`,
`kits-availability-p568-2026-08-25.md`.

**Appliances** — a SEPARATE extension (`UCON::Appliances`, own namespace, own
dictionary, own JSON files, own suite); `core/88_appliance_check.rb` is the only
seam and it only asks questions. **The package moved into this repository on
2026-08-25** — `src/ucon_appliances/`, its own extension target beside
`src/ucon_cabinet_engine/`, its own version, its own suite
(`tools/test_appliances.rb`). `appliance-rules-decided.md` is the prose behind
its `data/rules.json`:
`appliance-rules-decided.md`, `findings-2026-08-25-appliance-seam.md`,
`appliance-housing-datum-2026-08-25.md`, `appliance-filler-plane-2026-08-25.md`,
`appliance-flush-vs-standard-2026-08-25.md`,
`appliance-openings-recon-2026-08-25.md` with its raw table
`appliance-openings-106-configs-2026-08-25.csv`.

**Architecture and decisions:**
`warehouse-architecture-2026-08-22.md`, `options-architecture-2026-08-20.md`,
`placement-tool-design-2026-08-19.md`, `plinth-and-wall-hung-2026-08-22.md`,
`finishes-and-price-bands-2026-08-22.md`, `contract-v16-companions-2026-08-22.md`,
`picker-ui-backlog-2026-08-20.md`, `price-trust-2026-08-25.md` (what a fetched
number is worth), `plan-2026-08-25-b6-run-gap.md` (the alternatives that were
rejected before the run gap was built),
`three-level-validation-2026-09-02.md` (NKBA / factory / installer, what can and
cannot be auto-filled, and the band-6 result that closed the p.13 question),
`spec-2026-09-02-model-vs-order-reconciliation.md` (how the model is brought into
agreement with order 30833 — the geometric join, the SD-to-PD mapping, and all 69
rows as the fixture; also the proof that neither her DXF nor her SKP carries a
single article code),
`recon-2026-09-02-model-vs-30833.md` (**the filled table** — 69 rows, one verdict
each, the apply list, and why the 1 mm triple join had to become a face join),
`divergence-register-2026-09-02.md` (what we keep, what she got wrong, and what
nobody has decided — so the next comparison can tell a decision from a defect;
**carries a dated addition of 2026-09-03** giving section C its explanation —
1200 is the metric W.120 slot and 1219,2 is a 48-inch appliance — and opening
D7, her `L` column on a made-to-drawing position),
`decisions-2026-09-03-factory-assigned-codes.md` (**the round trip for an element
the catalog does not print**: we draw it our way, Elda answers with a real order,
we compare her geometry with ours and only then assign her code to our object.
Her code, our dimension — and why that breaks neither domain rule 5 nor
Contract v2 §4.2 rule 2).

**And one finding that is about the TOOLING rather than the kitchen:**
`findings-2026-09-02-active-model-is-not-the-front-window.md` — `Sketchup.active_model`
answered with a document whose window was closed for twenty minutes while another
was in front, and `tools/probe_bridge.rb` opens its rollback on whatever that
call returns. **It blocks the apply step**; the probes are fixed and the bridge is
not. **THE LAST SENTENCE IS OUT OF DATE AS OF 2026-09-03 and is corrected here
rather than erased (learned rule 9): the bridge is fixed too.** `run_one` now
resolves the model once, before the operation opens, and refuses unless exactly
one answers; the note carries the account under *DONE 2026-09-02, night*.

**THE APPLY, 2026-09-05:** `findings-2026-09-05-the-ten-codes-applied.md` —
ten bodies take their codes off estimate 2026/30833 and the `NO ARTICLE` block
goes 4 -> 2. Carries the check that made it safe (which definition each target
sits on, and how many instances that definition has) and the defect that check
did not prevent: **a shared definition cannot carry a per-instance fact**, so one
`source_ref` named row 13 for a pair covering rows 11 and 13. Corrected, dated,
and the structural fix left to Andriy.

**And a second tooling one, about the one command:**
`findings-2026-09-05-a-push-that-asks.md` — `build/go.sh` stopped dead at its
push step twice on 2026-09-03 with no output and no exit code, because `git` was
prompting for a username behind `cl`'s transcript. **Step 4 reads the refs back
and would have caught a push that failed — it never got there**, because a
command that is still ASKING has not finished, and `set -e` acts only on one
that has. Carries the proposed `GIT_TERMINAL_PROMPT=0`, **not applied**: it is
the one command Andriy runs on both machines and the change is his to approve.

**For Elda:** `elda-mini-order-2026-08-20.md` — and the numbered questions
themselves live in `docs/Elda_Open_Questions_v0.1.md`.

**Appliance brands, 2026-09-24:** `decisions-2026-09-24-appliance-brands.md` —
four brands at the door (Thermador, Sub-Zero group, Gaggenau, Miele), the
choice is a filter not a lock, one data file per brand; the plan, code untouched.

**Thermador recon, 2026-09-24:** `thermador-recon-2026-09-24.md` — the
Design and Planning Guide Vol. 10.1 (spreads, printed_left = 2 x PDF - 4,
measured), the seven 7612 appliances found in it, and three findings: Emerald
exists panel-ready but without push-to-open, the downdraft blowers of 10.1,
and CIT36XWBB is not in the guide.

**Tangram, 2026-09-26:** `tangram-recon-2026-09-26.md` — printed p.57-62
read from renders; seven codes into the registry for lookup, six of them curved
and not buildable because the book prints the footprint and not the curve; the
questions for Elda.

**Tangram depths, 2026-09-27:** `tangram-recon-2026-09-27-depths.md` — the
Maxima modules beside Tangram come at 35 / 57 / 62 / 67 by the Project Guidelines
examples; D.57 is not a catalog base depth and reads as a D.62 reduced (989350).

**Collections, 2026-09-27:** `collections-recon-2026-09-27.md` — Maxima 2.2 and
Intarsio share one code table and differ only by the door (a finish axis: price
band 1-11 and allowed openings); Unit and N_Elle are separate catalogs with their
own codes and heights (geometry, picker chapters like Tangram). No "Elite" exists.

**H.84 recon, 2026-09-28:** `h84-recon-2026-09-28.md` — what H.84 still lacks, by
section: the island's pages (p.50, 56 induction protection, 415 USA 36" hob base
BL9150, 434 fillers), appliance doors p.55-56, tall for base H.84 (H.210/222/234,
USA p.422/427). Blocked on one decision: the perimeter is H.78 by 2026-09-25.

**Real projects — one card per job, the kitchen that drives the engine:**
- `project-7612-hillside-dr-2026-09-24.md` — 7612 Hillside Dr, Cesar kitchen,
  opened 2026-09-24: files, naming, what is not known yet. (545 Avenida
  Primavera predates cards; its state lives in `repo-state.md` and the handoffs.)
  - `spec-2026-10-02-tall-doors-to-floor.md` — 7612-S1: the DOOR TO FLOOR
    variant (core 1.9.18), the tall row's fronts lengthened to 10 mm above the
    floor on the 60 plinth; Elda Q40.
  - `spec-2026-10-02-modified-height-on-apply.md` — 7612-S2: a HEIGHT
    INCREASE / REDUCTION survives Apply (latent; found by the review of 1.9.19).
  - `spec-2026-10-02-front-below-carcass.md` — 7612-S3: FRONT BELOW, a door that
    projects below a hung carcass (handle-free uppers over the light shelf).
  - `spec-2026-10-03-open-end-units.md` - 7612-S4: open end units W.20,
    printed p.450-452, into the registry and the picker.
  - `spec-2026-10-03-shelves-back-panel.md` - 7612-S5: back panel MNSSCH018,
    shelf d.38 on concealed supports 990307 (Linear Elements p.225-228); Q51.
  - `spec-2026-10-03-vertical-thin.md` - 7612-S6: Vertical Thin and bottle
    racks, printed p.464-470.
  - `spec-2026-10-03-trilli.md` - 7612-S7: Trilli, printed p.471-484; the code
    depends on the finish band - owner decides the picker shape first.
  - `spec-2026-10-03-open-carcass-geometry.md` - 7612-S8: open units of
    printed p.455-456 drawn as boards (sides, top, bottom, back 22, fixed
    shelves), not a solid block (core 1.9.23).
  - `LayOut_Sheet_Template_Spec_v1.md` - 7612: the 11x17 LayOut sheet template
    for the writer (frame, title block A, scales, dimension rules D1, schedule);
    added 2026-10-03.
  - `handoff-2026-10-03-layout-template-7612.md` - 7612: decisions on the LayOut
    template and on the order content for the estimate request to Elda
    (FOR ESTIMATE ONLY); written in chat without the bridge, 2026-10-03 night.
  - `handoff-2026-10-04-7612-estimate-sent.md` - 7612: the estimate request sent
    to Elda on 2026-10-04 (drawings v1.6, order CSV v0.4), which questions went
    in it, and what is next.
  - `catalog-group1-2026-10-04.md` - catalog recon group 1: 230 codes generated
    with confidence (tall for base H.78, base H.48 p.29, top H.48, glass wall
    H.60/H.120, Hide & Seek 198/210/234, wall H.36 compounds), and what was read
    and deliberately not held (core 1.9.27).
- AP Capital, 29 Waves End - wall panels, backing frames, clips, concealed doors (TM Italia):
  - `spec-2026-10-08-wallpanels-generators.md` - the REC -> LAU wall tools made general:
    `tools/wallpanels/` (generators + one JSON per wall), `tools/layout/wall_drawing_set.rb`;
    proof by `tools/test_wallpanels.rb` and probes 599c / 600; the A-702 sheet-pattern finding.
  - `handoff-2026-10-09-ap-main-kitchen-drawings.md` - AP Capital Main Kitchen + Breakfast
    LayOut set v1.0 (40 sheets, for review), multi-wall writer MKSet (commit 193a128, other machine).
- 7612 Hillside Dr - bathrooms and laundry (Cesar Bathroom Collection + Kitchen System):
  - `recon-2026-10-14-7612-baths-laundry.md` - Bathroom Collection recon, room codes
    (M-PWD, M-BA1, M-MST, L-BA2, L-BA3, L-LAU), and the L-LAU v0.1 build log (probes 618-634).
  - `recon-2026-10-14-7612-laundry-wall-units-to-ceiling.md` - L-LAU wall units H.72 -> H.96
    almost to the ceiling; HVAC register to the ceiling (mechanical plans).
  - `recon-2026-10-14-7612-baths-catalog-arrangements.md` - Bathroom Collection arrangements
    (p.187-197) read for rules, building blocks with points, options per bathroom.
  - `recon-2026-10-14-7612-mmst-bridge.md` - M-MST bridge / make-up table between the two vanities: catalogue check, options A/B/C
  - `recon-2026-10-14-mirrors-picker.md` - Bathroom Collection mirrors (p.181-185): sizes, versions, no printed codes; picker proposal
  - `recon-2026-10-16-sinks-integrated.md` - integrated sinks for 7612: bath p.132 LVBP04/LVBF05 (slot drain on p.193 = LVBF05), Dekton bowls p.110, workmanship table p.41 read; engine proposal
  - `spec-2026-10-17-drawing-standard.md` - wall-panel drawing sets: audit of REC-LAU / MK / Foyer and the one standard (RoomSet + drawing_style.json)
  - `handoff-2026-10-16-ap-ml-foyer-drawings.md` - AP Capital ML Foyer wall panels: walls B + A, TM numbering, band frames, door / liners / stone / closet cabinets, LayOut set FoyerSet
  - `handoff-2026-10-17-ap-mk-v1.1-standard.md` - AP Capital Main Kitchen on the generator (six wall JSONs, widened liners, S01-S61); MK v1.1 + ML v1.1 released from UCON::RoomSet; REC-LAU v1.2 into the standard
  - `handoff-2026-10-19-ap-dining-v1.0.md` - AP Capital Dining Area (TM 252234): four wall JSONs, inside corners, lower 2755 as TM, window as MK / opening as ML; DIN v1.0 FOR REVIEW released
  - `handoff-2026-10-19-ap-dining-v2.0.md` - AP Capital Dining Area (TM 252234) v2.0: liner slot strips, joint blocks, solid plywood pieces, B / C 4830; DIN v2.0 FOR REVIEW released beside v1.0
  - `handoff-2026-10-20-ap-bedroom3-v1.0.md` - AP Capital Bedroom 3 (TM 252258): one wall, TM layout 1-8 full height on a stone baseboard, safe two-door cabinet, door D01 as REC-LAU (U casing, hinge-side stop); BR3 v1.0 FOR REVIEW released
  - `handoff-2026-10-20-ap-master-bedroom-v1.0.md` - AP Capital Master Bedroom: 11 walls (stone bed wall, entrance piers on shims, window liner, doors to the ceiling); room set v1.0 FOR REVIEW released (c749153)
  - `handoff-2026-10-17-ap-safe-av-v1.0-draft.md` - AP Capital Garage wall to SAFE / AV rooms (SAFE-AV): wall JSON + room file, TM door profile, v1.0 DRAFT 2 (19 sheets) waits for Andriy's review, not released
  - `handoff-2026-10-16-sinks-for-tom.md` - core 1.9.31 sinks: what Tom does in the 7612 models (6 bath washbasins, kitchen / laundry after the client decides)
  - `spec-2026-11-27-engine-la-backlog.md` - LA Demo Kitchen engine backlog, stories S1-S6 (PJ0151 / PE1299, Cesar Swing, ..., S5 a-disegno factory codes, S6 Custom elements by UCON), one coding session each
  - `findings-2026-11-27-s1-pj0151-pe1299.md` - S1: PJ0151 in the registry (p.434) and a filler that follows a cut neighbour (core 1.9.35); PE1299 held - no printed page in any of the five books, Andriy to choose
  - `findings-2026-11-27-s5-factory-code-pe1299.md` - S5: a code from Elda's estimate ("a disegno", PE1299 / PJ1299) built by the engine with its estimate row as source, store `factory_codes/cesar.json` outside the registry (core 1.9.36)
  - `recon-2026-11-27-alta-vista-hood-box.md` - Alta Vista hood box (estimate 2026/30830): Elda built it from panels (DZAK22 sides, DZAC00 dividers and horizontals, 2 FRN doors), not from PB1299 - the old teardown reading corrected
  - `proposal-2026-11-27-cesar-usa-elements-hood-box.md` - DRAFT proposal to Cesar via DzineElements: the custom-insert hood box as a standard USA Element (not sent)
  - `findings-2026-11-27-s6-custom-hood.md` - S6: Custom elements by UCON - the hood box built from panels by the engine, pending-estimate mode, VCIN36GWS in the appliance catalog (core 1.9.37, appliances 0.6.4); the prototype's 324 was another model's number
  - `spec-2026-11-27-appliances-a1-bodies-swap.md` - A1: appliance bodies in the engine's niches and swap on the fly (UCON Appliances only, core untouched)
  - `findings-2026-11-27-a1-appliance-bodies.md` - A1: body blocks for every Thermador model (3 vendor SKP, 9 parametric), put_body / swap_body / bodies probe-safe, PCG366W + TCMTK30RS, swap candidates for Andriy (appliances 0.7.0)
  - `spec-2026-11-28-appliances-a2-vendor-bodies-specs.md` - A2: two bodies per model (planning box / manufacturer 3D), spec sheets in the catalogue, column-opening and base-unit hosts fixed after probe 1020
  - `spec-2026-11-28-engine-s7-column-door-hood-duct.md` - S7: the custom-sized door of CR7744 / CK7744 fitted to the appliance's cut-out; duct holes in the UCON-CUSTOM-HOOD horizontal and top
  - `findings-2026-11-28-s7-column-door-hood-duct.md` - S7: door = remainder - appliance opening (388 / 372 for MEDMC301WS in CR7744, 492 in CK7744), remembered through Apply; transition hole 354 x 262 and 10 in duct hole on the insert axis, clearance ASSUMED (core 1.9.38)
  - `findings-2026-11-28-a2-vendor-bodies-specs.md` - A2: 6 vendor SKP + planning boxes for all 12, documents blocks, CR7744/CR7757 hosts, rangetop on the backsplash plane, spec-sheet vs design-guide discrepancies (appliances 0.8.0)
  - `spec-2026-11-28-appliances-a3-light-vendor-bodies.md` - A3: light, smoothed copies of the manufacturer 3D (made once per model), bodies from RFA files converted through Revit, the TCM24PS 30 in trim frame inside the column opening
  - `findings-2026-11-28-a3-light-vendor-bodies.md` - A3: prepare_vendor (coplanar merge, edges < 20 deg smoothed, textures as colour, refused on bounds / area), detail light / original, purge of what the module brought, two RFA conversions already on disk, the frame on the cutout floor DERIVED (appliances 0.9.0)
  - `spec-2026-11-28-appliances-a4-core-s7b-fixes.md` - A4 + S7b after probe 1028: light copies refused by the area guard, community model for TCM24PS, RFA conversions off by default (A4, appliances); the hood box top hole crash and the range status (S7b, core) - S7b first, then A4
  - `findings-2026-11-28-s7b-hood-top-hole.md` - S7b: "reference to deleted Entities" with duct_exit top - holes now one ring extrusion (polygon, no curve, no second pushpull), instance placed before drawing, a guard that names the part; range = working limits approved by Andriy (core 1.9.39); what probe 1029 checks
  - `findings-2026-11-28-a4-light-copies-community.md` - A4: safe coplanar merge (only faces sharing just the edge ends, healed area checked, failed edge put back) and the smooth-only fallback, so a light copy saves for every model; TCM24PS as a community model (3D Warehouse); converted RFA shells off unless allow_converted; TCM24PS printed dims (front 594, depth 356) found wrong, not yet corrected (appliances 0.10.0)
  - `report-2026-11-28-la-kitchen-v039-light-bodies-a4.md` - LA v0.39 (probes 1030r-1032r): all five light copies saved but SMOOTH_ONLY (unsafe 0, broken 1714 / 157 / 60 / 14 / 11), the community coffee machine placed by the engine, 219 orphan definitions left by body swaps and cleaned by probe 1031 (wider than announced)
  - `spec-2026-11-28-appliances-a5-merge-orphans-tcm-dims.md` - A5 + S7c: TCM24PS dimensions corrected, the whole tree of a replaced body purged (only what the module brought), a diagnostic probe and failure counters for the coplanar merge, small items; the round duct-hole wall softened (core)
  - `findings-2026-11-28-a5-merge-orphans-tcm-dims.md` - A5 + S7c: TCM24PS 594 x 455 x 356 (body depth 337 DERIVED, frame x -80.5), purge_plan (reachability, foreign never touched, BROUGHT_BY mark), merge failure reasons + tools/probes/a5_merge_diagnose.rb, why TCM24PS shows erased 0 (a reading), round hole wall soft + smooth; nothing run in SketchUp (appliances 0.11.0, core 1.9.40)
  - `report-2026-11-28-la-kitchen-v040-a5-s7c-check.md` - LA v0.40 (probes 1033r, 1033): A5 and S7c work, the purge returns the model to its start, the merge breaks on faces SketchUp does not take as one plane (DWHD660EPR: healed <= 0.072 deg, broken >= 0.078 deg)
  - `spec-2026-11-28-appliances-a6-merge-erase-angle.md` - A6: probe 1034r on five files (1 955 broken merges, all no_face, none below 0.02 deg) - erase an edge only below erase_deg 0.02, hide up to coplanar_deg 0.5; probe_gone false refusal; erase_deg in the report and <MODEL>.json; the flat TCMTK30RS frame
  - `findings-2026-11-28-a6-merge-erase-angle.md` - A6: erase_deg 0.02 in rules.json (merge_decision :erase / :hide), probe_gone fixed by a fallback probe edge (collinear edges joined by SketchUp - a reading), kept_angle / rounds on the MODE line, erase_deg + rules revision in <MODEL>.json and the stale-copy line, the TCMTK30RS frame flat on purpose (thickness not printed, p.229); nothing run in SketchUp (appliances 0.12.0)
  - `report-2026-11-29-la-kitchen-v047-dacor-faucet-pricing.md` - LA v0.47 (probes 1046, 1046b, 1047r): Dacor DDW24G9000AP papers on disk, no 3D from Dacor; Elkay Avado faucet placed; prices by group blocked - the snapshot has no cabinet base prices (re-export with -IncludeComb)
  - `spec-2026-11-29-appliances-a7-dacor-body.md` - A7: the Dacor dishwasher gets a planning body (no vendor 3D) and its three papers, product depth re-read, ada_certified apart from ada_height, the VL0640 gola door question
  - `findings-2026-11-29-a7-dacor-body.md` - A7: body 594 x 816 x 578 (spec sheet p.1), depth 21 3/4 -> 22 3/4 corrected (two pages had been mixed), documents + optional manuals checked, ada_certified; VL0640 gola = version 81 of the same code, not declared for this section; Dacor panel height 730-760 against the Cesar door 810 / 840 - a question (appliances 0.13.0)
  - `findings-2026-11-02-7612-baths-r02-model.md` - R02: Powder / Guest / Bath 2 / Bath 3 brought to the designer's selection (ARMED 41, 44), exporter core 1.9.34 (LAVABO, finishes, fixed fronts, MAX2.2), the four exports; scenes hide per object
  - `findings-2026-10-23-cesar-db-vs-registry.md` - the registry against the Cesar database snapshot (read only, CONTROL): 129 codes not in the base, the bath line absent as a whole
  - `handoff-2026-10-14-7612-baths-drawings-v0.3.md` - client approval set v0.3, baths + laundry, 14 sheets;
    `tools/layout/bath_drawing_set.rb` (bath elevation / plan, two sheets per room).

---

## How to keep these honest

1. **Rule 9 — a correction is dated and ADDED.** Never rewrite a claim so the
   mistake disappears; the mistake is why the check exists.
2. **One document owns each volatile number.** `repo-state.md` owns the repo's;
   a dated debt note owns the catalog's. A number copied into two files goes
   stale in one of them.
3. **A reading that stays in a note is a reading the engine does not have.** If
   a note records a catalog fact, the same session should put it in
   `registry/cesar/` and pin it with a check in `tools/test_contract.rb`.
4. **Page numbers here are always PRINTED page numbers.** PDF page = printed
   + 2, in **all five** factory books — `docs/Cesar_Volumes_Index.md` says which
   book holds what. **Before recording that Cesar does not print something, name
   which volume was searched**; on 2026-08-26 three facts were called missing
   that were simply in another one.
5. **This index is checked.** A file in `claude/` that is not named here fails
   the suite. An index nobody maintains is worse than none, because it reads as
   a complete list.
