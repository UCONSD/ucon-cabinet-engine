# Findings — A6 (appliances 0.12.0): an edge is erased only between faces SketchUp takes as one plane (2026-11-28)

Spec: `claude/spec-2026-11-28-appliances-a6-merge-erase-angle.md`. Inputs: `claude/report-2026-11-28-la-kitchen-v040-a5-s7c-check.md`
(probes 1033r, 1033), the probe 1034r table in the spec, `claude/findings-2026-11-28-a5-merge-orphans-tcm-dims.md` §A5.3.
**SketchUp was NOT started by this session.** Every SketchUp-side sentence below is a reading of code, not a run; probe 1035
confirms or breaks it. Suites under `/usr/bin/ruby` with `LANG=en_US.UTF-8`: appliances 224 → 232, seam 52, contract 756, all
green. Boundary §11 kept: nothing under `src/ucon_cabinet_engine/` touched. No decimation (decision 14). SMOOTH_ONLY untouched.

## A6.1 — erase_deg 0.02

- `src/ucon_appliances/data/rules.json:133` `vendor_light.erase_deg = 0.02`, with `erase_deg_source` beside it: probe 1034r, five
  files, 1 955 broken merges, all `no_face` / `no_face_at_line`, angle 0.058922..0.499708°, 0 below 0.02° — **a working number
  from these data, not a SketchUp constant** (written so in the file). `coplanar_deg 0.5` (`rules.json:132`) unchanged.
- `lib/appliances.rb:812` `erase_tol_deg(erase_deg)` — argument, else rules, else 0.02.
- `lib/appliances.rb:820` `merge_decision(normals, materials, erase_deg:, coplanar_deg:)` — pure: `:erase` (angle < erase_deg),
  `:hide` (erase_deg ≤ angle < coplanar_deg), `nil` (not coplanar, or materials differ).
- `vendor_light.rb:210` `merge_coplanar_safe!(defn, tol_deg, stat, trace = nil, erase_deg: nil)`: an edge is a merge candidate
  only on `:erase`. A `:hide` edge is counted once in `stat['kept_angle']` (keyed by its end points, like `never`) and left
  standing; `hide_coplanar!` (`vendor_light.rb:320`, still `coplanar_deg`) makes it soft + smooth + hidden afterwards, as before.
  `safe_merge_edge?` still runs, with the erase tolerance.
- `vendor_light.rb:41` `prepare_vendor(model_no = nil, keep_textures:, soft_deg:, coplanar_deg:, erase_deg: nil)` → `prepare_one`
  → the merge. For probe 1035: `prepare_vendor('PCG366W', erase_deg: 0.005)` with no code edit.
- SMOOTH_ONLY: unchanged — one broken edge still discards the merged copy and makes a fresh one with nothing erased.
- `tools/probes/a5_merge_diagnose.rb` calls `merge_coplanar_safe!(d, nil, stat, trace)` — it now runs with erase_deg 0.02 from
  rules, so on rerun it is a check of A6 rather than a diagnosis. Not edited.

## A6.2 — probe_gone (25 cases): fixed, with the cause a READING

- **The A5 reading was incomplete.** A5 §A5.3 item 2 said a probe edge can never be erased by a neighbour, because no batch edge
  touches the face. True for `erase_entities`, but probe 1034r counted 25 `probe_gone` (spec table: 1 / 5 / 2 / 16 / 0). The cause
  this session reads in the code (NOT verified): after a neighbouring merge in the same batch, a probe edge can be left
  collinear with another edge at a vertex where only those two meet; SketchUp joins the two into one edge and one of the two
  Edge objects becomes invalid. The merge healed; the check had nothing to look through, so the edge went back (harmless —
  that is why those 25 never made a broken edge).
- **Fix** (`lib/appliances.rb:836` `probe_faces`, pure; `vendor_light.rb:266`): the batch row keeps EVERY other edge of each
  old face, in order, not one. After the erase, the first still-valid edge on each side is the probe; `probe_faces` returns
  `[alive, faces bounded by both]`. When the first edge is valid the result is exactly A5's. `probe_gone` remains only when
  no other edge of an old face survived. A merge checked through a fallback edge is counted in `stat['probe_fallback']` and
  printed on the MODE line when > 0 — so probe 1035 shows whether the fallback is what happens in those 25 cases.
- Not done: no change to `restore_edge!` or to `merge_fail_reason`.

## A6.3 — report and <MODEL>.json

- MODE line (`lib/appliances.rb:1024`, `light_mode_words`): after the A5 counts, `; N coplanar edges kept (angle >= erase_deg
  0.02, soft + smooth + hidden, never erased); R rounds` and, if any, `; N merges checked through a second probe edge`. A stat
  without `erase_deg` (A4/A5 shape) prints exactly as before (check A6.3).
- `new_merge_stat` (`lib/appliances.rb:922`) gains `kept_angle`, `probe_fallback`, `erase_deg`.
- `<MODEL>.json` (`vendor_light.rb:125` and `params`): `params.erase_deg` (the tolerance actually used) and
  `light_rules_version` = `rules.json vendor_light.version`.
- **Rules revision** — the spec says "версия правил", and rules.json had none. Added `vendor_light.version = 2`
  (`rules.json:135`) with a note: 1 = A3/A4/A5 (no erase_deg), 2 = A6. This number is this session's choice (ДОПУЩЕНИЕ: bump it
  by hand whenever a vendor_light rule that shapes the copy changes).
- **Stale copy** (`lib/appliances.rb:757` `light_copy_stale_words`, called from `vendor_file_choice` at `:735` when the light
  copy is chosen): if `<MODEL>.json` is missing, or its `light_rules_version` / `params.erase_deg` differ from the current ones,
  the choice carries `"<MODEL>: light copy is STALE - made with … - it is still used; run prepare_vendor('<MODEL>') again"`.
  `vendor_definition` (`bodies.rb`) already pushes `choice['why']` into put_body's findings. Nothing is rebuilt.
- **Consequence on the laptop:** all five copies on disk were made by A4/A5 (no `light_rules_version`, no `erase_deg`), so every
  put_body / set_body_mode of a vendor body will print the STALE line until prepare_vendor is rerun. That is intended.

## A6.4 — TCMTK30RS frame 755 × 498 × 0: flat ON PURPOSE

- **Code:** the part is `"d": 0` in `data/brands/thermador.json:994`, and `bodies.rb:698` `draw_part` has an explicit branch
  `if d.zero?` — "a FACE in the x-z plane: a printed outline with no printed thickness", with the 594 × 455 hole cut out. Its
  `source` says "drawn as a FACE (its thickness is not printed)" (A1/A3). Not lost geometry.
- **Page** (read this session from the PDF's text layer via PDFKit, and the drawing looked at, index 115 of
  `sources/appliances/thermador/thermador-design-guide-vol10.1.pdf`, printed p.229; spec sheet 28311963 p.3 the same drawing):
  printed are the frame face 29 3/4 in (755) × 19 5/8 in (498), the machine 22 in (558) × 17 11/16 in (449), the front
  23 1/2 in (596) × 17 7/8 in (455), side depths 13 3/4 in (349) and 14 3/4 in (374), and on the side view `1" (25)` from the
  reveal cleats to the front. **No dimension is labelled as the frame's thickness.** The 1 in (25) = 374 − 349 is what stands
  in front of the cleats — frame and machine front together; splitting it (25 − 19 = 6 for the frame) would be DERIVED from
  the front's 3/4 in (19, p.227), not printed. Not applied.
- No code change; one check added that pins the flat frame and the d = 0 branch, so a future "fix" has to change it knowingly.
- Seen in passing, not acted on: the 596 front on p.229 against 594 on p.227 (2 mm), and 349 / 374 against the 356 overall
  depth — the latter is already in `envelope.source_note`.

## Checks

Changed, was → now (`tools/test_appliances.rb`):
- `A5: the version moved to 0.11.0` → `A6: the version moved to 0.12.0 (A5 was 0.11.0)`.
- `A4: prepare_vendor tries the safe merge …`: `merge_coplanar_safe!(d, coplanar_deg, merge)` → `…, erase_deg: erase_deg)`.
- `A5.3: the algorithm is the A4 one …`: signature `(defn, tol_deg, stat, trace = nil)` → `(…, trace = nil, erase_deg: nil)`.

New (8): erase_deg in rules with its source; merge_decision erase / hide / nil incl. the lowest broken angle 0.058922 → hide;
the merge source uses it, hide_coplanar! keeps coplanar_deg, SMOOTH_ONLY intact; probe_faces fallback; MODE line; stale words;
vendor_file_choice reports a stale copy and still uses it; A6.4 frame flat on purpose.

## Not done / not verified

- Everything in SketchUp: the erase rule on real meshes, the fallback probe, kept_angle numbers, the STALE line → probe 1035.
- Whether 0.02 leaves too few merges to make the copies lighter — unknown until 1035 prints erased counts.
- `claude/repo-state.md` not updated (planning session).

## Probe 1035 — what to check

1. `prepare_vendor` on all five (DWHD660EPR, MEDMC301WS, VCIN36GWS, TCM24PS, PCG366W): mode MERGED or SMOOTH_ONLY, faces
   before → after, `broken` (expected 0), `kept_angle`, `rounds`, `probe_fallback`, `why_not_healed` (expected no `probe_gone`
   or far fewer than 25), bounds and area within tolerance. Each `<MODEL>.json` has `params.erase_deg 0.02` and
   `light_rules_version 2`.
2. If any edge breaks: the same model with `prepare_vendor('<MODEL>', erase_deg: 0.005)`.
3. Before rerunning prepare_vendor: one `put_body` / `set_body_mode(:vendor, …)` on an old copy must print the STALE line; after,
   it must not.
4. Bodies replaced by the new copies: shift 0.0 mm, `fits`, no diagonals, no holes on screenshots; file size before / after.
