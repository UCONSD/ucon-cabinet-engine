# Findings — A5 (appliances 0.11.0) + S7c (core 1.9.40): TCM24PS dimensions, the whole tree purged, why the merge breaks (2026-11-28)

Spec: `claude/spec-2026-11-28-appliances-a5-merge-orphans-tcm-dims.md`. Inputs: `claude/report-2026-11-28-la-kitchen-v039-light-bodies-a4.md`
(probes 1030r, 1030, 1031r, 1031), `claude/findings-2026-11-28-a4-light-copies-community.md` §4.
**SketchUp was NOT started by this session.** Every SketchUp-side sentence below is a reading of code, not a run; probe 1033
confirms or breaks it. Suites under `/usr/bin/ruby` with `LANG=en_US.UTF-8`: appliances 206 → 224, seam 52, contract 754 → 756,
all green. Boundary §11 kept: the appliance module does not touch core; S7c is its own core commit.

## A5.1 — TCM24PS dimensions (decision 13: correct them)

Sources: thermador-design-guide-vol10.1.pdf printed p.227–229; spec sheet 28311963 p.1–3 — as read by session A4 (findings A4 §4,
from page images). This session did not re-open the PDFs (no text tool on this machine — no pdftotext / pypdf); the numbers are
A4's reading, cited to its page.

| what | was (0.10.0) | now (0.11.0) | source |
|---|---|---|---|
| envelope w × h × d | 558 × 455 × 613 | **594 × 455 × 356** | p.227 (front 23 3/8 × 17 7/8 in; overall depth 14 in); sheet p.1 "Overall 17 7/8 x 23 3/8 x 14*", footnote: without transformer |
| part `front` w | 558 | **594** | p.227; sheet p.2 |
| part `body` x / w / d / h | 0 / 558 / 594 / 449 | **18 / 558 / 337 / 449** | w, h: p.227 (22 × 17 5/8 in); **d 337 DERIVED** = 356 − 19, not printed; x 18 = (594 − 558) / 2, REPRESENTATION (centred, not printed) |
| frame TCMTK30RS x | −98.5 | **−80.5** | DERIVED: −(755 − 594) / 2; 755 = p.229 |
| frame hole x / w | 98.5 / 558 | **80.5 / 594** | the 594 × 455 front, drawn whole (rail widths not printed) |

- **Unresolved, written in `envelope.source_note`, not chosen silently:** depth 14 in (356) on p.227 and sheet p.1 against
  13 3/4 in (349) on the trim-kit drawing p.229 — 7 mm. 356 is kept because two documents print it as the machine's dimension.
  Body height 17 5/8 (p.227) against 17 11/16 (p.229) — both are 449.
- **The frame does not move in the column.** Its edges relative to the body centre were −98.5 − 279 = −377.5 and +377.5; now
  −80.5 − 297 = −377.5 and +377.5. `trim_frame_check` gives the same remainder (0 below, 102 above, 3.5 a side in CR7757).
- **Depth behind the fronts** (`body_depth_inside`): 594 → 337. Against CR7757's 620 it fitted before and fits now.
- **The community body is untouched**: `vendor.envelope` 756.4 × 501.0 × 396.8, anchor, `+x` — checked by a new A5 check.

**Checks changed, was → now:**

- `A2: a body in a column opening sits on the opening floor, its face on the fronts plane` (`tools/test_appliances.rb`):
  frame `{w 558, d 613}` → `{w 594, d 356}`; expected `ox == 102` → `ox == 84` (381 − 297); `oy −39`, `oz 580` unchanged.
  (The check passes the frame in by hand, so it was not failing — it was describing the wrong machine.)
- `A2: TCM24PS with the 30 in trim kit goes into CR7757's 600 opening, gaps reported` — **unchanged**: gaps −112 / −38 come
  from the installation cutout (724 × 488, p.229), not from the envelope.
- `A3: TCM24PS frame in CR7757's 600 opening stands on the opening floor - 0 below, 102 above, 3.5 a side` — **unchanged**,
  for the reason above (frame edges did not move).
- `A3: the frame part says its height is DERIVED ...`, `A3: a frame placed below an opening ...` — **unchanged**, still green.
- `A4: the version moved to 0.10.0` → `A5: the version moved to 0.11.0`.
- New: four A5.1 checks (envelope + source_note, parts with 337 DERIVED, frame −80.5 / hole 594 / edges ±377.5, community body
  untouched).

## A5.2 — a replaced body leaves nothing of its tree

**Why 0.10.0 left 219 definitions (reading).** `purge_brought!` removed a candidate only when `d.instances.empty?`, in a loop.
Two ways a tree survives that: (1) a definition the module never recorded is never a candidate — every body drawn before 0.9.0
(A2) loaded its file with no BROUGHT list; (2) `instances` counts an instance that sits inside another unused definition, so a
nested definition waits for its parent to be removed first, and if the parent was not a candidate (1) it never goes. Which of
the two produced probe 1030's 219 is NOT established — the model was cleaned by probe 1031 before anyone looked.

**What it does now.**

- The rule is pure: `purge_plan(tree, roots, owned)` in `lib/appliances.rb`. `tree` = every definition (foreign ones too) →
  names of the definitions instanced in it; `roots` = definitions instanced at the model's top level; `owned` = what the module
  brought. **Used = reachable from the roots** (a walk — what `count_used_instances` means, but the same headless and in the
  model). **Removed = owned AND unused AND not nested in any definition that stays.** So a foreign definition, used or not,
  never loses an instance; an owned definition shared with a used foreign component is reachable and stays. Order: parents first.
- **How the module knows its own** (the spec left it to the session): three ways, any one is enough —
  `UCON_BODY_*` name (module's own wrappers); the model's `UCON_APPLIANCE_MODEL / BROUGHT_DEFINITIONS` list (A3); and,
  new, a **mark on the definition itself**: `UCON_APPLIANCE / BROUGHT_BY = "ucon_appliances"`, written in `load_vendor_file`
  on every definition and material that was NOT in the model before the load (the diff), and in `remap_copy` on the copied tree.
  The mark travels with the definition when the list does not. A definition that existed before the load (SketchUp may reuse
  one the user already has) is not in the diff, never marked — never ours.
- **Not removed, by design:** definitions brought before 0.9.0 carry neither list nor mark — they are not guessed at.
- Materials: removed when listed or marked AND not used by anything left in the model — every remaining definition counts,
  an unused foreign one included (`purge_materials_plan`).
- Report line: `appliance bodies: N unused definitions (F faces) and M materials removed - only what the appliance module
  brought, unused, and held by nothing that stays`, plus how many unused definitions NOT brought by the module were left as
  they are (a count, nothing done to them). `purge_brought!` also returns `{definitions, faces, materials}`.
- New `UCON::Appliances.purge_bodies` — the same purge on its own, one operation, for a body erased by hand (nothing in the
  module runs after a person's Delete). Probe-safe.
- Headless checks: whole tree parents-first; foreign unused and anything nested in it untouched; used body and shared
  definition kept; probe 1030 in small (three mesh copies under replaced bodies go, the drawn one stays); materials; the
  SketchUp side read as source (`purge_plan(tree, roots, owned)`, no `instances.empty?`, `mark_brought!` in the load).
- **Not verified:** `DefinitionList#remove` returning true for each, the face count, that the file shrinks — probe 1033 item 2.

## A5.3 — why the merge breaks: counters and a probe, no rewrite

The algorithm (`merge_coplanar_safe!`, `restore_edge!` in `vendor_light.rb`) decides exactly as in A4. SMOOTH_ONLY untouched.
No decimation (decision 14). What is new:

- **Reasons for a merge that did not heal** (`merge_fail_reason`, pure): `probe_gone` (a probe edge was erased by a neighbour —
  A4 counted this as "no face"), `no_face` (no face bounded by both probe edges: SketchUp deleted the two faces), `two_faces`,
  `two_faces_one_matches` (see below), `area_lost`, `area_gained`. Counted in `merge['why_not_healed']`.
- **Reasons a restore failed** (`restore_fail_reason`, pure, the same test A4 made): `no_line`, `no_face_at_line`,
  `one_face_at_line`, `more_faces_at_line`, `areas_differ`, `raised` → `merge['why_not_put_back']`.
- For every merge: the angle between the normals and the plane gap (far vertices of face 2 from the plane of face 1, mm,
  `plane_gap_mm`); ranges kept for healed and for failed merges. `merge['rounds']` says which round stopped it.
- All of it on the MODE line and in `_ucon_light/<MODEL>.json` (`merge`).
- **Diagnostic probe** `tools/probes/a5_merge_diagnose.rb` (tracked; copy into `tools/probe_inbox/` to run): runs the same
  `merge_coplanar_safe!` with a `trace` on a working copy of DWHD660EPR (change `MODEL` for TCM24PS), prints per failed merge the
  two faces before (area, normal, vertices, loops), angle, gap, the faces after, what `add_line` returned; then ABORTS — the
  model's definition count is printed before / after.

**TCM24PS "erased 0, broken 157" — read as a possible accounting error. Result of the reading:**

1. **The counts are one round.** The loop returns after the first round that has a broken edge, so every smooth_only number is
   round 1 only. "erased 0" means no merge of round 1's batch healed — not that no edge in the model could merge.
2. **No double counting found.** A probe edge (`(f1.edges - [e]).first`) can never be a batch edge: a batch edge touching f1
   would have been refused by `used`. So "probe edge erased by a neighbour" cannot happen in this code (`probe_gone` is counted
   anyway, to prove it).
3. **One real false refusal found — but it does not make broken edges.** In a grid, two pairs merged side by side in the same
   batch (f1|f2 above f3|f4) can give probe edges p1 = f1/f3 and p2 = f2/f4. After the erase both border F12 AND F34, so
   `p1.faces & p2.faces` has two faces and the healed merge is refused. `restore_edge!` then splits F12 again and succeeds:
   this lands in `restored`, never in `broken`. Now counted as `two_faces_one_matches`. Not fixed (it is the check, and a fix
   wants SketchUp to confirm).
4. **What does make broken edges, consistent with every number (a reading, NOT verified):** `merge_edge?` calls two faces one
   plane under `coplanar_deg` 0.5°. SketchUp merges two faces on an erased edge only when they ARE coplanar by its own test,
   which is far tighter; otherwise erasing the edge deletes both faces. Then there is nothing for `add_line` to split (it does
   not find faces), the restore comes back with 0 faces → broken. A model built in SketchUp (the community TCM24PS) has its
   exactly-coplanar faces already merged, so the only "coplanar within 0.5°" pairs left are near-flat facets of curved surfaces
   — every one of them fails, hence erased 0. The TradeCAD meshes have flat fans (which heal) AND fine curved facets (which do
   not), hence broken > 0 alongside healed merges. Probe 1033 shows it if failed rows are `no_face` / `no_face_at_line` with
   angle > 0 and gap > 0, and healed rows have angle ≈ 0, gap ≈ 0. If so, the next session's fix is one line of rule — a much
   tighter coplanarity for ERASING (e.g. gap < 0.001 in) while hiding keeps 0.5° — decided on probe data, not here.

## A5.4 — small items

1. **Community NOTES.** The text "COMMUNITY MODEL, NOT THE MANUFACTURER'S FILE - 3D Warehouse: ..." was written only in the
   instance attribute `UCON_APPLIANCE / NOTES` (`draw_body`, `bodies.rb`), which Entity Info does not show. Now the same words
   (`community_description`, lib) are also set as the **definition description** in `draw_body` — on an existing definition too
   (probe 1030's `UCON_BODY_TCM24PS_trim_kit_30_vendor_light` gets it on the next draw / mode switch). Not verified in SketchUp.
2. **PCG366W is one mesh.** Catalogue fact: `body.vendor.mesh_parts` — 0 parts, 41 518 faces in one mesh, source probe 1030;
   decimation not done (decision 14). The A4 item "faces by part" is closed: not possible.
3. **File vs page, printed at every insertion.** `body.vendor.file_vs_print` per model; `vendor_dims_words` prints the cause
   with its source where one is recorded, the A2 warning ("check its orientation in the probe") where none is. Never silenced.

| model | axis | file / page | cause | status |
|---|---|---|---|---|
| PCG366W | d | 685.3 / 656 | knobs ~29 in front of the top — the OBJ beside the SKP (A1 reading of the file) | explained |
| PCG366W | h | 221.8 / 206 | — | **warning stays**: 15.8 not explained |
| MEDMC301WS | d | 674.5 / 622 | Masterpiece handle, 61 printed beyond the 622 (p.73) | 8.5 mm (52.5 vs 61) NOT explained |
| VCIN36GWS | h | 314.4 / 538 | no duct transition in the file: 538 = 325 + 213 (p.136) | 10.6 mm (314.4 vs body 325) NOT explained |
| DWHD660EPR | d | 586.4 / 603 | — | **warning stays**: 16.6 not explained (door / panel not checked against p.220) |

## S7c — core 1.9.40: the round hole's wall

`Geometry.slab_with_holes` → after the one pushpull, `soften_hole_walls!`: vertical edges standing on a vertex of a hole that is
a polygon for a curve (`CustomUcon.soft_hole_wall?` — more than four sides; the duct hole is a 48-gon) are `soft + smooth`.
Rectangular holes keep their corners; top / bottom outlines and the slab's own edges stay drawn; nothing is erased, so the panel
stays one solid. `CustomUcon.visible_slab_edges(holes)`: the hood top with one round hole keeps **12 + 96 = 108** edges drawn
(was 156 = 108 + 48). Contract: `S7b: core version 1.9.39` → `S7c: core version 1.9.40`; two new S7c checks. Not run in SketchUp.

## Not done / not verified

- Everything SketchUp-side: the purge on a real model, the mark, `definitions.remove`, the reasons and the trace, the
  description in Entity Info, the soft wall edges. → probe 1033.
- The PDFs were not re-opened by this session (A4's reading is the source of A5.1's numbers).
- The merge itself is not repaired — by the spec; waits for probe 1033 data.
- `claude/repo-state.md` not updated (owns the volatile numbers; for the planning session).

## Probe 1033 — what to run

1. Rebuild / `put_body` TCM24PS (planning) in CR7757: `fits`, frame on the opening floor, 3.5 a side; then `:vendor` — the
   community body still at Z 900..1401, face at X 645.0; Entity Info of its definition shows the COMMUNITY text.
2. On PCG366W: `set_body_mode(:planning, 'PCG366W')` → `set_body_mode(:vendor, 'PCG366W')`; definitions / faces / materials
   and the saved file size before and after must return to the start; read the purge line (removed count, faces, foreign left).
3. `tools/probes/a5_merge_diagnose.rb` on DWHD660EPR, then with `MODEL = 'TCM24PS'`; the full output goes into the next
   findings. Also one `prepare_vendor('DWHD660EPR')` to see the new MODE line.
4. Hood box `UCON-CUSTOM-HOOD` with duct_exit top rebuilt: visible edges of the top panel = 108 (the round wall 0 visible).
