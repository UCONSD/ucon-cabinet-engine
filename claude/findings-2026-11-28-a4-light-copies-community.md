# Findings — A4: light copies that save, the community TCM24PS, converted shells off (2026-11-28, appliances 0.10.0)

Spec: `claude/spec-2026-11-28-appliances-a4-core-s7b-fixes.md`, sections "A4 — техника" and "Общее". Core
untouched (§11). **SketchUp was NOT started by this session** — every SketchUp-side claim is code read, not
run; probe 1029 confirms or breaks it. Suites under `/usr/bin/ruby`, `LANG=en_US.UTF-8`: appliances 196 → 206,
seam 52, contract 754, all green.

## 1. The light copies (the main item)

**What changed in `prepare_vendor` (`vendor_light.rb`).**

- **Safe merge** (`merge_coplanar_safe!`). In rounds: a batch of coplanar edges, no two touching the same face,
  each passing `safe_merge_edge?` — exactly two faces, not the same face on both sides, one plane, one material
  (front and back), and **the two faces share no vertex except the edge's own two ends**. The batch is erased;
  then each merge is checked: the faces found at one other edge of each old face must be ONE face with the sum of
  the two areas within 0.01 % (`merge_healed?`, `rules.json` → `vendor_light.merge_area_tol_ratio` 0.0001). A
  failed merge is put back (`restore_edge!`: `add_line` between the old ends splits the face again, then the two
  areas are compared with the old ones) and never tried again. An edge that cannot be put back counts as broken.
- **Fallback "smooth only"**. If anything is broken, or the merged copy fails the model-level bounds / area check
  (`light_copy_problems`), the merged copy is dropped and a fresh copy of the original is made with NO edge erased.
  `light_mode` names the mode: `merged` or `smooth_only`.
- **In both modes** every coplanar edge still standing (all of them in `smooth_only`; the unsafe and put-back ones
  in `merged`) becomes `soft + smooth + hidden` (`hide_coplanar!`) — the diagonals go, the geometry stays. Then the
  < 20° smoothing, textures → colour, empty groups, as in A3.
- The report: a line `<MODEL>: light copy mode MERGED | SMOOTH_ONLY - n erased, n skipped as unsafe, n put back,
  n could not be put back` (+ the hidden count in `smooth_only`); `mode` and `merge` are in `<MODEL>.json`.
- `light_copy_problems` now names a GROWN area separately: "GAINED x % - a merge closed a hole over".

**Why the copies had holes, and why PCG366W's area grew — a reading, NOT verified in SketchUp.**
A3 erased every coplanar edge in one `erase_entities` call. In a triangle mesh, a flat region that surrounds a hole
(a burner opening, a grate foot, a knob collar) is a ring of triangles; merging the whole ring at once asks SketchUp
for a face with an inner loop, and the last edges of the ring are edges whose two sides are the same face, or two
faces touching at a second vertex. That loop SketchUp cannot heal into one face: it deletes faces there (area lost:
MEDMC301WS 0.300 %, DWHD660EPR 3.576 %, VCIN36GWS 10.011 %) or fills the outer loop without the inner one (area
GAINED: PCG366W −1.195 % in the table = +1.195 % of area — a hole closed over). The second-shared-vertex rule refuses
exactly those merges, so the ring stays in ≥ 2 pieces, which are then hidden. If probe 1029 still shows broken edges,
this reading is wrong and the copy will have gone `smooth_only` — it is saved either way.

**Expected on probe 1029 (prediction, not a result):** all four copies saved; at least one may be `smooth_only`.
In `smooth_only` faces before = after (41 518 for PCG366W) — the copy is lighter only in materials / textures.

**PCG366W face count by part — NOT DONE.** Counting faces per part (grates, burners, knobs) needs the file opened;
this session does not run SketchUp. For probe 1029: after `prepare_vendor('PCG366W')`, count faces per top-level
group / component of `_ucon_light/PCG366W.skp` (names as the manufacturer gave them) and per material. That table
is what Andriy needs to decide on decimation; nothing is decimated.

## 2. TCM24PS — community model (decision of Andriy, 2026-11-28)

- `vendor.source: "community"` in `thermador.json`: file
  `sources/appliances/thermador/cad/community/TCM24PS_with_trim_kit_30_3dwarehouse.skp` (on disk, 503 553 B),
  `community` = 3D Warehouse, component "TCM24PS Thermador Coffe Machine", author not recorded, chosen by Andriy
  2026-11-28, `not_manufacturer: true`. Front `+x` (new: `FRONT_TURN_DEG`, −90° about Z, also used for `-x`);
  `for_installation: trim_kit_30` (the frame is in the file — another installation draws it anyway, with a finding).
  Vendor `envelope` 756.4 × 501.0 × 396.8 (the file as measured in probe 1028, not a printed number); vendor anchor:
  face at the fronts (`y_at_body_mm` 0), bottom on the opening floor (`z_at_body_mm` 0), centred.
- Named in three places: `body_problems` requires the four record fields and `not_manufacturer`; the body's NOTES
  start "COMMUNITY MODEL, NOT THE MANUFACTURER'S FILE - 3D Warehouse: ..."; the panel's Body section says
  "3D body: COMMUNITY MODEL (3D Warehouse), not the manufacturer's file". `bodies` shows `source` = community.
- Order (`VENDOR_ORDER`): manufacturer SKP → community → converted (only `allow_converted: true`) → box. The
  catalogue holds one `vendor` slot, so the first two are one lookup; a model with BOTH would need a second slot.
- The old `vendor_absent` text is kept as `vendor_absent_before` (history, not erased).
- **Not checked:** the file has never been loaded by this code; whether its origin / face are as recorded, and
  whether the `+x` turn puts the face at the fronts, is probe 1029 (expected: Z 900..1401 in CR7757, as in LA v0.37).

## 3. Converted RFA shells — off by default

`vendor_spec` uses `cad/converted/` only when `convertible_from.allow_converted == true`; all four (TCM24PS,
T24IR905SP, T24IF905SP, T24IW905SP) say `false`, with the reason. `converted_file` still FINDS the file; it is just
not drawn, so `set_body_mode(:vendor)` leaves the columns as boxes. `body_problems` requires the flag to be stated.
Conversion record filled from the spec: convert3d.org (`/rfa-to-skp`), 2026-11-28, by Andriy, from `TCM24PS-3D.rfa`
and `T24IR905SP.rfa`, "files arrive with the Y axis up".

## 4. TCM24PS dimensions — the catalogue is WRONG, NOT corrected in this commit

Read from the rendered page images (3x, PDFKit) of `thermador-design-guide-vol10.1.pdf` printed p.226–229 (PDF 115–116,
footers checked) and spec sheet 28311963 p.1–3:

| what | printed | where |
|---|---|---|
| front width | **23 3/8 in (594)** — drawn along the bottom edge of the front | guide p.227, p.228; sheet p.2; sheet p.1 "Overall (HxWxD) 17 7/8 x 23 3/8 x 14*" |
| front height × thickness | 17 7/8 (455) × 3/4 (19) | guide p.227 |
| body width | 22 in (558) — along the top edge of the box | guide p.227 |
| body height | 17 5/8 (449) on p.227 / p.228 / sheet p.2; 17 11/16 on p.229 / sheet p.3 (449 = 17.68 in) | |
| overall depth | **14 in (356)**, front plane to back, without the transformer (sheet p.1 footnote) | guide p.227; sheet p.1 |
| depth on the trim-kit drawing | 13 3/4 (349) / 14 3/4 (374) with the 1 in kit | guide p.229 |
| cutout | 22 +5/16 (560 +8) × 17 3/4 +1/8 (450 +2) × min 23 1/2 (597) incl. transformer | guide p.227 |

So the catalogue's "front 22 in (558)" and "body 23 3/8 in (594) behind the front" swap a width for a depth: the
front is 594 wide, the body 558 wide, and the machine is ~356 deep (Thermador's own Revit family agrees:
594.3 × 455, body 558 × 449 × 356). The body depth behind the front is NOT printed (356 − 19 = 337 would be derived).
14 (p.227) against 13 3/4 (p.229) is a 7 mm contradiction the documents do not explain.
**Why not corrected here:** the envelope and the planning parts feed the column fit, the trim-frame check and five
A2/A3 checks (frame x −98.5 is computed on the 558 width); changing them is a planning-box change with its own
verification, and the vendor body now comes from the community file anyway. **For Andriy: say yes and it is the next
small task** (envelope 594 × 455 × 356, body 558 × 449 × 337 DERIVED, frame x −80.5, hole 594 wide).

## 5. Small items

- `bodies` shows `detail` = `original` for a vendor body drawn before 0.9.0 (empty `BODY_DETAIL`), nothing for a
  planning body (`body_detail_shown`).
- `pick_column_aperture(..., opening: 2)` on CR7744: the A2 check exists (`tools/test_appliances.rb`, "two openings
  with no front between them are one aperture; opening: n takes one alone") on the PRE-S7 column — opening 2 =
  z 1180..1780. A2's findings record `opening: 2` → refused +632 with the oven. After S7 fits the door to the
  appliance, the column's slots change and this check does not see that (it uses a fixed table). Not changed here:
  the fitted column is core's geometry; probe 1029 should call it on the fitted CR7744 and record the answer.
- **Oven body above its opening by 12** (top 1784 against the opening's 1772, probe 1028): this is the printed trim
  overlap — the spec sheet prints "trim overlap top 1/2 in" (≈ 12.7). Not a fit error; written here as a number, not
  silenced. (The page number of that line on the MEDMC301WS sheet was not re-read from the image in this session.)

## Not done / not verified

- Everything SketchUp-side: the safe merge, `add_line` restoring a split, `Edge#hidden=` on the copy, the community
  file's orientation — probe 1029.
- PCG366W faces by part (above).
- The TCM24PS catalogue correction (above, waits for Andriy).
- `claude/repo-state.md` not updated (owns the numbers; for the planning session).

## Probe 1029 — what to run

1. `UCON::Appliances.prepare_vendor` → per model the MODE line, before / after, saved or not.
2. Per-part face count of `_ucon_light/PCG366W.skp`.
3. `put_body(CR7757, 'TCM24PS', installation: 'trim_kit_30', body: :vendor)` → community body, NOTES, Z 900..1401.
4. `set_body_mode(:vendor)` on the whole model → T24I* stay planning boxes.
5. `bodies` on LA v0.37 → old vendor bodies show `detail` original.
