# CLAUDE.md — UCON Cabinet Engine

Onboarding for any Claude surface (Claude Code, Cowork, chat) working in this
repo. Read this first; deeper context lives in `docs/`.

## What this is

Parametric SketchUp 2025 extension generating preliminary, catalog-coded
placeholder cabinetry from Cesar catalog data. The goal is presentation CAD
sheets in LayOut (wireframe, four views: front / plan / side / iso) — data
quality and correct run geometry over 3D richness.

The repo IS the installation — no .rbz, just symlinks into the SketchUp
Plugins folder. TWO of them are required: SketchUp discovers the registrar
`.rb` file at the top level, and that file points at the folder next to it.
Linking only the folder leaves the extension invisible with no error.

```
P="$HOME/Library/Application Support/SketchUp <VERSION>/SketchUp/Plugins"
ln -s ~/dev/ucon-cabinet-engine/src/ucon_cabinet_engine    "$P/ucon_cabinet_engine"
ln -s ~/dev/ucon-cabinet-engine/src/ucon_cabinet_engine.rb "$P/ucon_cabinet_engine.rb"
ln -s ~/dev/ucon-cabinet-engine/src/ucon_appliances          "$P/ucon_appliances"
ln -s ~/dev/ucon-cabinet-engine/src/ucon_appliances.rb       "$P/ucon_appliances.rb"
```

**The appliance extension is linked the same way — and until 2026-09-24 it was
not.** On the laptop it sat in Plugins as a COPY installed from an old .rbz, so
SketchUp kept running appliances 0.3.0 while the repository was at 0.4.0, and
nothing said so except the version in Extension Manager. Found by
`~/dev/_claude/plugins-check.sh` (prints LINK or COPY for every `ucon*` entry
in every Plugins folder) and fixed by `~/dev/_claude/appliances-link.sh`
(moves the copy aside, never deletes, refuses while SketchUp runs). **The office
Mac has not been checked.** After any appliance change, the check is the
version in Extension Manager, not the panel: the panel shows the engine's
version only.

`<VERSION>` is per machine, and they differ: the laptop runs SketchUp 2025,
the office Mac runs 2026 (each version has its own Plugins folder, so linking
into the wrong one silently does nothing). Nothing in the engine is pinned to
a SketchUp version; if one ever behaves differently, the Ruby Console at
startup is where it shows. If the extension still does not appear, check
Window -> Extension Manager -> Manage -> Loading Policy: ours is unsigned and
needs "Unrestricted".

Cloning onto a new machine gets you the code but NOT the catalog: `sources/`
is git-ignored (factory/ alone is ~400 MB). Copy the volumes into
`sources/factory/` before extracting any new section.

**THE TWO MACHINES CAN HOLD DIFFERENT CATALOGS AND NOTHING SAYS SO.**
`sources/factory/` is git-ignored, so the shelf does not travel with the code.
On 2026-08-26 the office Mac held ONE volume and three facts were recorded as
"Cesar does not print this" after grepping it; all three were wrong, and the
book that held them had been **on the laptop all along** — which is why an
extract from it had sat in `sources/raw_dump/` for nine days. So: **`ls -la
sources/factory/` at the start of every session**, and if the two machines
differ, say so rather than quietly copying.

**THERE ARE FIVE BOOKS, and until 2026-08-26 this repository had one of them.**
`docs/Cesar_Volumes_Index.md` says what is in each and what each plausibly
answers. Page offset is +2 in every volume (PDF = printed + 2); always cite
PRINTED pages. **Before recording that Cesar does not print something, name
which volume was searched** — three facts were called missing on 2026-08-26
that were simply in another book.

## How we work: demand-driven

Development is driven by building a REAL kitchen, not by completing the catalog
or the feature list up front. Andriy models an actual project; when he hits a
missing element, THAT becomes the next task — extract the catalog section,
add the module, or write the behaviour, verify it on the same kitchen that was
blocked, continue. The architecture is built for exactly this: catalog is
per-section JSON files (add one, the picker shows it, no code change), core
hot-reloads, picker and symbols derive from data.

Consequence for planning: the roadmap is a MENU of unlocks, not a fixed queue.
Pick the milestone the current kitchen needs (sink wall → M1.7; shared plinth
in a run → M2.1a; finishes → M1.8), not the next number.

Discipline (Control-doc failure signal): when a real kitchen needs something,
ask "catalog fact or one-off?" — a catalog fact goes in the registry (verified
against the source), a one-off goes on that unit's attributes. Never let a
project-specific choice harden into a global standard.

## Non-negotiable domain rules

**Cite these as `domain rule N`.** There are four rule-numbering schemes in
this repository and three of them start at 1 — `claude/rules.md` is the index,
and a bare `rule N` anywhere in `src/`, `tools/` or `registry/` fails a check.

1. **The source PDF wins.** Catalog facts enter the registry only after
   verification against `sources/factory/CESAR - 2 Kitchen System.pdf`
   (has a text layer; page offset: PDF page = printed page + 2).
   NEVER invent a catalog fact. Unclear → Elda question, not a guess.
2. **Everything is PRELIMINARY** until Cesar/DzineElements (Elda/Giorgio)
   confirms in writing. Trust order: SOURCE < CONTROL < PLANNING < CONFIRMED.
3. **Object Contract is load-bearing** (`docs/UCON_Object_Contract_v1.md`,
   currently v1.4). Attribute dictionary `CabinetEngine`, closed key list,
   enforced by `core/20_contract.rb`. Changes only via versioned revision.
4. **Envelope-only geometry.** Carcass = one volume; front drawn flush
   (the 1.5 mm reveal is recorded data, deliberately not drawn); no interior
   modelled unless the source states it AND a drawing needs it.
5. **Code grammar is family-specific.** H.78: depth digit 7=d.35, 8=d.62,
   9=d.67; width field is a lookup (45→05, 105→10); config suffix is NOT
   globally unique — codes decode only via explicit registry rows.
6. **Per-order axes live outside the article code**: door version 78/75
   (gola = −30 mm, requires GOL profile order lines) and hinge_side (rh/lh,
   never guessed).
7. **A corner unit's hand is TWO things, not one.** The letter in the code
   (`AU110S` / `AU110D`) is the EXECUTION — which end carries the door and the
   8x8 filler; the carcass is not symmetric, so the mirror is a different
   article and a U-shaped kitchen needs both. The door's own hand (LH/RH) is
   the ordinary per-order `hinge_side` and changes no code. The printed W
   notation is the corner NODE, not the box: depth + 80 across, nominal length
   along the wall, and nominal minus carcass is WASTED SPACE — drawn as edges
   only on its own tag, because it must stay free.
8. **An appliance is two objects, not one.** The Cesar panel
   (`object_class=appliance_front`) is ordered and drawn; the machine's niche
   (`appliance`, `manufacturer=client`) is drawn and never ordered. Keep them
   separate — that separation is what lets the exporter emit one and skip the
   other.
9. **A choice can oblige or offer companion order lines** (Contract v2 §4.2,
   `companion_refs`): gola forces its `GOL` profile, a dishwasher door forces
   the filler profile and — at W75 — `GBBF01`. Companions are resolved from
   the registry, never typed by hand, and the exporter must emit them all.
   Being drawn is a separate question from being ordered. Since v2 a companion
   is a LINE, not a code in a string: it carries `qty`, `um`, and `origin`
   (`implied` — the article obliges it, recomputed on every rebuild — or
   `chosen` — a person asked for it, and it survives one), and it may carry
   `variants` of its own, because the catalog prices an uncoded finish on a
   companion. One level deep, never recursive.

## Layout

- `src/ucon_cabinet_engine/main.rb` — thin shell (menu). Registers UI once;
  effectively frozen. Changing it requires a SketchUp restart.
- `src/ucon_cabinet_engine/core/` — everything fluid, numbered load order
  (00 version, 10 standards, 20 contract, 30 geometry, 40 b80601 delegate,
  50 registry, 60 generator, 70 symbols, 80 panel, 90 palette).
  Hot-reloads in SketchUp via palette → Reload core. Only 30/60/70/80/90
  touch the SketchUp API; 00/10/20/50 must stay headless-loadable.
- `registry/cesar/` — the catalog AS DATA. `_manifest.json` (grammar,
  hardware, external specs) + one JSON file per catalog section
  (`base_h78.json`: 103 codes, 10 unit types; `sink_base_h78.json`: 20, 4;
  `appliance_h78.json`: 3, 1). One extracted catalog page =
  one section file = one commit. Loader merges + mtime-caches.
- `docs/` — Object Contract, Roadmap (see §7/§7.1 for current milestones),
  Elda open questions + email drafts, project notes.
- `claude/` — the working notes: chapter recon, architecture decisions,
  findings that corrected something already committed. **Read
  `claude/repo-state.md` first** — it owns every volatile number (HEAD,
  version, check count, registry size, what is next) and no other document
  repeats them. `claude/README.md` is the index. Moved out of the claude.ai
  Project on 2026-08-24; corrections in these notes are DATED AND ADDED,
  never edits that erase the mistake.
- `sources/` — git-ignored PDFs (factory/) and the raw extract registers
  (raw_dump/, .md tracked / .xlsx ignored).
- `tools/test_contract.rb` — headless test suite.

## Workflow

- **Tests:** `ruby tools/test_contract.rb` — plain Ruby, no SketchUp.
  The count lives in `claude/repo-state.md`, not here — a number in two
  files goes stale in one. Run after every change; keep it green. New pure
  logic gets a check here. If a rule needs SketchUp to test, split the
  pure part out first.
- **Versioning:** bump `CORE_VERSION` in `core/00_version.rb` on meaningful
  change (plain assignment — no `defined?` guard, it would pin stale values
  across reloads). Deploy stamp is automatic from mtimes.
- **Commits:** small, one concern each; imperative subject with scope
  prefix (`feat(gola): …`, `fix(symbols): …`). Trailer:
  `Co-Authored-By: Claude <model> <noreply@anthropic.com>`.
- **In Cowork sessions the split is by WHAT TAKES THE LOCK** (narrowed
  2026-08-26; it used to say "git runs in Andriy's terminal", full stop).
  `git add`, `git commit` and `git status` take `.git/index.lock`, and the
  device bridge cannot delete a lock it leaves behind — so those stay in
  Andriy's terminal. **`git push` does not touch the index and MAY go through
  the bridge**, as may every read-only command already in use: `git show`,
  `git log`, `git diff`, `cat .git/refs/…`. If a lock ever does get stuck,
  `device_request_delete_permission` is the way out — one prompt to Andriy, and
  `rm` works in that folder for the rest of the session. In Claude Code, run
  git directly.
- **ONE COMMAND, ALWAYS THE SAME ONE: `sh build/go.sh`.** Andriy is not a
  developer and every extra line he has to copy is a place the evening goes
  wrong — on 2026-08-26 a push went to the wrong repository, and then a pasted
  terminal transcript was executed as commands, twice. So a Cowork session does
  not hand him a new command per step: it REWRITES `build/go.sh` and he runs
  that. The script must always (1) run all three suites under `/usr/bin/ruby`,
  which is macOS's 2.6 and the ONLY place that version is exercised — the
  bridge's shell is a Linux VM on ruby 3.0 and cannot stand in for it — (2) stop
  without committing if any suite fails, (3) commit, (4) push. `build/` is
  git-ignored, so the script itself is never committed.
- **Never format a listing as a fenced code block.** A fenced block reads as
  "run this". Three separate incidents, the last two on 2026-08-26: a file
  listing, then a two-line ref report, both pasted straight into zsh.
- **UI change rules:** menu items are permanent for a SketchUp session
  (no remove API) — shell stays minimal. HtmlDialogs bake their HTML and
  callbacks at open; close/reopen after changing them. Core logic reloads
  live.
- Session rituals: start by reading `docs/UCON_Cabinet_Engine_Roadmap_v1.md`
  §7 (status + next milestones); end by updating it if milestones moved.

## Current state (2026-08-17)

Core v0.23.0. Working: registry-driven generator (build by code, floor
snap, build-next-to-selected continues a run), cascading catalog picker
with search, unit properties panel (78/75, gola profile lines, handles,
hinge side), dashed opening symbols on two hideable tags, 136 green checks.

Registry: 126 codes in three sections of family H.78 — base units (103, printed
p.36, p.39, p.40 complete and the corner units of p.42), sink bases (20,
printed p.44) and the fully-integrated dishwasher door (3, printed p.47).
A unit type may be `buildable: false` — in the registry, findable and orderable,
but not drawn, because its geometry is not implemented honestly yet. Nothing is
in that state right now. M1.7 proved the
intent: a new section file unfolded new picker levels with zero changes in
core/. What the catalog contains but we have not extracted is recorded in
`_manifest.json` → `catalog_map` and shown as grey rows in the picker, so a
gap is never mistaken for an oversight.

Next milestones (roadmap §7): M1.6 project defaults → M1.8 appearance layer
→ M1.9 Elda round one → M1.10 exporter.
Auto-arrangement track (§7.1): M2.1a batch row builder → M2.1b worktop →
M2.2 corner-as-hinge → M2.3 interactive tool.

Open questions pending Elda (docs/Elda_Open_Questions_v0.1.md): Q1 door
version order notation; Q2 fitted LEGRABOX runner lengths (interim Blum
table in registry external_specs, clearly marked non-Cesar); Q3 modification
minimum width/height + the 989346 ambiguity; Q4 sink bases printed p.45 —
codes 90 vs 91 (and corner AU925/945) are identical in dimensions and price
and differ only in the gola front split (165+555 vs 195+555); the source
never names the distinction.

Q5 which side GBBF01 stands on for a 75 cm dishwasher door; Q6 whether an
appliance panel in a gola kitchen orders its own GOL profile; Q7 whether
"1 rh or lh door" on the corner base names the door's hinge or the cabinet's
execution, given that the code already carries D/S and the drawings contradict
each other (p.10/p.11 draw RH, p.42 draws LH).

Clearances the catalog requires between a unit and its neighbour (5 cm closing
strips, corner filler minimums, modification limits) are quoted with sources in
`docs/Clearance_Rules_H78_v0.1.md`. None of it is implemented: it is written
down so placement (M2.1a / M2.2) starts from the source instead of memory.

Page numbers: always cite PRINTED pages (PDF = printed + 2, verified against
the page footers). Notes written before 2026-08-17 sometimes cited PDF
numbers as if printed — if a page reference does not match its content,
suspect that slip.

## Session context and discipline

**Spec.** A coding session does not start without a filled-in spec based on
`docs/spec-template.md`. No spec, no session. The template itself explains the
structure and the size limit.

**Usable context is ~100k tokens**, regardless of the advertised window size.
Watch the counter on every turn.

**At ~100k the session ends.** Not "carry on carefully" — close it and open a new
one with a new spec. Work produced past that line costs more to verify than to
redo.

**Auto-compact is a red flag.** On compaction the model drops whatever it judged
unimportant, and does not report what. If compaction fired during coding, the
session's output is treated as suspect and re-verified in full, and the session
is not continued.

**Code review is always a separate session**, never the one that wrote the code.
Tests written by the same model in the same line of reasoning turn CI green on
wrong code: a misreading of the task lands in the code and in the test
identically.

**The planning session does not make decisions the coding session will make on
its own from its own context.** A spec says WHICH files change and what the
result must be. It does not say HOW to write the code.

**Progressive disclosure.** This file holds pointers, not architecture: "need the
architecture — read that file". CLAUDE.md is always in context, so it carries
only what is always needed.

**Code comments explain "why this way and not otherwise"**, not what the line
does. They are the project's main long-lived context: specs are archived once
executed, the code stays.

## Feature workflow

**Uncertainty goes left.** The first one or two stories of an epic are done with
the owner in the loop, turn by turn — that is where every design decision gets
made. The rest run as a loop with review at the end.

**Tracer bullet.** A new feature starts as one thin scenario driven all the way
through every layer (Postgres → API → UI → report). Everything else is grown on
top of that once it runs end to end.

**Epic stories are written immediately before work on the epic starts**, not in
advance. After the first story the remaining ones change.

**No parallelism inside an epic.** Between epics, parallelise along the
dependency graph.

**When the result is wrong, first locate the error.**
- Error in the spec → fix the spec and regenerate the code in full. Do not patch
  code against a spec that is wrong.
- Error in the coding → do not touch the spec.

**Blast radius = 0** (a couple of lines in one file): no spec needed. Review by a
separate session is still mandatory.

**Do not give screenshots to the coding agent** — they are expensive in tokens.
Hand it the structure instead.

## Выбор модели

Перед началом работы оцени, подходит ли текущая модель задаче. Если нет — скажи об этом одной строкой до начала работы и предложи `/model`. Ориентир: Fable — спека, архитектура, длинные автономные прогоны; Opus — решения и ревью; Sonnet — кодинг по готовой спеке и рутина; Haiku — быстрые справки. Не повторяй совет, если Андрей решил остаться. Если дважды ошибся на одном и том же — предложи новую сессию на модели выше.
