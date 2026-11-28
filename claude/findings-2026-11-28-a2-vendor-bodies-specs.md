# Findings — A2, vendor bodies, spec sheets, two hosts (2026-11-28, appliances 0.8.0)

Spec: `claude/spec-2026-11-28-appliances-a2-vendor-bodies-specs.md`. Core untouched (§11): the
niche, the column and the base unit are READ, never written; the body goes beside its host, in
the same entities. SketchUp was NOT started by this session — every SketchUp-side claim below is
for probe 1021 to confirm.

Every spec-sheet number below was read from the RENDERED PAGE IMAGE (PDFKit, 2.5x), not the
text layer. Spec sheets print "Page n of N" and no other page number: "p." for a sheet is that
number. Design-guide pages are printed pages of `thermador-design-guide-vol10.1.pdf`.

## What was done

- **Catalogue** (`data/brands/thermador.json`). Every body is now `host` / `envelope` / `anchor`
  (shared) + `planning` (the printed box, `parametric`) + `vendor` (`vendor_skp`: file, front,
  materials, `file_facts`) or `vendor: null` with `vendor_absent` giving the reason.
  - vendor added: PCG366W, DWHD660EPR, VCIN36GWS (MEDMC301WS, CIT36YWBB, VTI1FZ already had one).
  - vendor null, "DWG / RFA only": T24IR905SP, T24IF905SP, T24IW905SP, TCM24PS, UCVM36XS.
    T36IT100NP: no CAD archive downloaded at all.
  - New planning boxes where only a vendor body existed: MEDMC301WS (face 755 x 25 x 1244 + body
    722 x 597 x 1230, p.73; 25 DERIVED 622 - 597; centring a representation), CIT36YWBB (glass
    face 940 x 540 + body 883 x 505 x 79, p.100; 79 DERIVED 105 - 26 air gap), VTI1FZ (359 x 298
    x 340, p.115).
  - `documents` on all 12 models: `spec_sheet`, `cad_archive` (+ `other_cad_archives`),
    `design_guide` (file + pages), `model_page`. Each file names the BSH number its name starts
    with. `file_date` is the file's date ON DISK, not a printed date.
- **rules.json** `body_seating`: min carcass depth 610 (decision 5), backsplash 20, adhesive 5
  (decision 4), wall gap default 0 (not a decision — see finding 6).
- **lib/appliances.rb** (pure, headless): `body_mode_for`, `body_view`, `vendor_body?`,
  `body_anchor(..., mode:)`, `documents`, `document_problems`, `spec_sheet_path`, `unit_box`,
  `column_slots`, `column_apertures`, `pick_column_aperture`, `carcass_depth_words`, `wall_plane`,
  `overhang_words`, and `body_origin` MOVED here from bodies.rb (so the seating is tested
  headless). `body_fit` gained host kind `column_opening` (compares the published CUTOUT).
- **bodies.rb**: `put_body(host, model, body: :planning|:vendor, keep_vendor_materials:,
  countertop_mm:, worktop_front_mm:, wall_y_mm:, wall_gap_mm:, backsplash_mm:, adhesive_mm:,
  opening:)`; `swap_body` keeps mode, materials choice and stated numbers; `set_body_mode(mode,
  model = all)` redraws in one operation; `bodies` gives `mode` and `documents`. New host
  `measure_column`; `measure_worktop_host` rewritten. Vendor materials kept by default, remap
  only on `keep_vendor_materials: false`. Faces counted on load; > 50 000 reported, never
  simplified.
- **ui_panel.rb**: Body section on a model card — Planning / Manufacturer 3D / Spec sheet;
  answers land in the panel line `bodymsg`, never a dialog.
- Suite: 144 -> 170 checks.

## Findings

1. **Probe 1020, column refusal — the cause.** CR7744 / CR7757 are class `cabinet` with NO niche
   instance; the opening is the group `APPLIANCE_OPENING_<h>` inside the column's definition
   (60_generator `slabs_from_stack`). `measure_host` now looks for those groups BEFORE the
   base-unit branch.
2. **MEDMC301WS does not go into CR7744, and that is a real refusal.** The two 600 openings
   (no front between them) make ONE aperture of 1200; the standard cutout is 1232 (guide p.73,
   spec sheet MCDOC02802888 p.1–3 agree) — **+32**. Flush is 1248, worse. `force: true` draws
   it and writes the mismatch on the body. Either the column stack changes (a core question) or
   the oven is another model. NOT decided here.
3. **TCM24PS with TCMTK30RS fits CR7757's 600 opening**: cutout 724 x 488 (p.229) against
   762 x 600 → gaps -38 / -112, reported.
4. **BL2150 rangetop 521 mm forward — the cause and the fix.** The box was `definition.bounds`,
   which holds the SYM_* swing symbols. Now: union of CARCASS / FRONT* / PLINTH; the difference
   is printed in findings with the ignored group names.
5. **The worktop in LA is drawn by hand inside a group.** The search now goes two levels into
   top-level groups, matching CabinetEngine `worktop` or a name / tag / definition name
   containing worktop / countertop / benchtop. Whether "LA KITCHEN (drawn)" names its top that
   way is UNKNOWN — if not, `countertop_mm:` and `worktop_front_mm:` must be stated. A stated
   number wins over a found one and the disagreement is printed.
6. **The wall is not measured.** Default: wall = carcass back + 0, and the body says "no wall
   measured, gap defaulted". `wall_y_mm:` / `wall_gap_mm:` state it. All `*_mm` positions are in
   the UNIT'S frame (y = 0 carcass front, + toward the wall), not world coordinates.
7. **Rangetop seating (decision 4).** PCG366W anchor `wall_backsplash`: back at wall − 20 − 5.
   On the stand (carcass 620, worktop edge at −40) the body front is at −61: **21 in front of the
   edge**, printed as normal. A1's "front flush with the worktop edge" (p.43) is marked
   SUPERSEDED in the body notes.
8. **PCG366W spec sheet (MCDOC02690628) vs guide.** Overall and cutout MATCH (913 x 206 x 656;
   892 x 579, 195 below). The side view (p.2) splits the height 7 5/8 (194) chassis + 1/2 (13)
   flange; A1 used 195 + 11 (11 DERIVED). Not changed — the guide's 195 below the top stands.
   The sheet prints nothing about the backsplash or the countertop edge: rear wall to back of
   chassis 7/8 (22), rear wall to the front of the knobs 26 3/4 (680), "6 in min to combustible
   surface" without a low back (p.1, p.5). **22 to the chassis vs our 25 to the top — the two
   do not measure the same edge; for Andriy.**
9. **TCM24PS sheet (28311963) contradicts itself**: the p.1 table H x W x D 17 7/8 x 23 3/8 x 14
   against its own drawing 22 (558) wide, 23 3/8 (594) deep; p.3 17 11/16 vs p.2 17 5/8 for the
   same 449; 23 1/2 printed as 596 (it is 597). Catalogue numbers match the drawings and the
   guide. Neither FLUSH installation (p.3 with kit 762 / 511; p.4 without kit 610 x 457 x 622) is
   in the catalogue — not added (no demand yet).
10. **Columns T24IR / T24IW**: table 83 3/4 in, drawing 84 (2134); catalogue keeps 2127 (table,
    guide p.155 / p.158). All three column sheets print 85 1/16 in as 2164 mm (it is 2161).
11. **VCIN36GWS**: all printed numbers MATCH (body 822 x 524 x 325, transition 213, duct
    349 x 242 at 187 from the wall, cutout 836 x 540). The sheet's overall height EXCLUDES the
    transition; our 538 is a derivation. "without liner accessory" in the catalogue is from the
    guide, not this sheet. **The vendor file has no transition at all** (OBJ 314 high).
12. **Probe 1020, the hood clash (spec §6) — not a convention.** The parametric transition is
    printed geometry (p.136; sheet p.2); the duct continues up from it. The box horizontal at
    Z 2387..2405 lies 347..365 above the insert bottom, inside the transition's 325..538. So the
    horizontal over the insert needs a duct cut-out (≥ 349 x 242, axis 187 from the wall) — a
    task for the CORE (UCON-CUSTOM-HOOD), not done here. In vendor mode the clash is not drawn
    (no transition in the file) but still exists.
13. **DWHD660EPR, MEDMC301WS sheets**: MATCH the catalogue. Sheets carry their own extras
    (DW panel 700–765 x 588–594 x 16–22; MEDMC cut-out bottom 121–457) — not added.
14. **Documents**: no sheet prints its BSH document number or a model-page URL (only
    "THERMADOR.COM"); every footer reads "9 / 26". `model_page.url` is null with that reason.
    No spec sheet on disk for CIT36YWBB, UCVM36XS, VTI1FZ, T36IT100NP (`status: not downloaded
    yet`). File dates: T24IF/IR, MEDMC301WS (29272966) are dated 2026-09-30 on disk though the
    spec says all were downloaded 2026-11-28.
15. **Vendor files, read headless from the OBJ beside each SKP** (Y-up, mm):
    PCG366W 913.8 x 685.3 d x 221.8 h, 41 518 faces; DWHD660EPR 597.7 x 586.4 x 857.0, 282;
    VCIN36GWS 857.3 x 559.5 x 314.4, 2 197; MEDMC301WS 755.0 x 674.5 x 1244.0, 6 676.
    Fronts: PCG366W and MEDMC301WS INFERRED −y (knobs / handles at one end); DWHD660EPR and
    VCIN36GWS ASSUMED −y. PCG366W.skp is 5.8 MB / ~41k triangles in the OBJ: under the 50k
    threshold, but the SKP count is unknown until it is loaded. **No simplification proposed
    yet; the probe prints the count.**
16. **SKP versions**: PCG366W.skp and MEDMC301WS.skp were written by SketchUp 26.2; the laptop
    runs SketchUp 2025. Whether 2025 opens them is for probe 1021 (`definitions.load` will raise
    if not, and put_body falls back to the planning box with a line).
17. **LIST OF APPLIANCES (A1 finding 8) — proposal, not done.** The schedule is the engine's; a
    body carries MODEL / BRAND / HOST_NAME in `UCON_APPLIANCE`. Reading that dictionary is
    observation, which §11 allows in both directions, so the engine's list could add one row per
    body ("by client, not ordered from Cesar") beside the housings. Needs Andriy's yes and a core
    story.

## Not done

- Nothing in SketchUp. Unverified: front direction of all four vendor SKPs, their origins,
  sizes against the page, face count, `keep_vendor_materials` both ways, the column host on the
  real CR7744 / CR7757 groups (names and CabinetEngine width/height), the nested worktop search
  in LA, the panel buttons, `set_body_mode` round trip, the PCG366W seat against a real wall.
- DWG / RFA import (out of scope); the TCM24PS flush installations; spec-sheet-only numbers.
- The hood-box duct cut-out (core) and the LIST OF APPLIANCES rows (core, after Andriy).
- `claude/repo-state.md` not updated (owns the numbers; for the planning session).

## Probe 1021 — what to look at

1. `put_body(CR7744, 'MEDMC301WS')` → refused, "opening height … +32 … p.73";
   `opening: 2` → refused +632; with `force: true` drawn, CHECK forced.
2. `put_body(CR7757, 'TCM24PS', installation: 'trim_kit_30')` → fits, face on the fronts plane.
3. `put_body(BL2150, 'PCG366W', countertop_mm: 930)` → findings show the SYM_* exclusion, the
   worktop (found or stated), the wall line, the overhang number; body back 25 from the wall.
4. `set_body_mode(:planning)` / `(:vendor)` and back; `bodies` shows mode and documents.
5. For each vendor body: face count line, any "vendor file is … along …" line, front visually.
