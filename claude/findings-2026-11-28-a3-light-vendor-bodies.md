# Findings — A3, light vendor bodies, converted files, the TCM24PS frame (2026-11-28, appliances 0.9.0)

Spec: `claude/spec-2026-11-28-appliances-a3-light-vendor-bodies.md` ("Решения Андрея" 1-3 are
requirements). Core untouched (§11). **SketchUp was NOT started by this session** — every
SketchUp-side claim below is code read, not run; probe 1023 confirms or breaks it.

Page numbers: design guide = PRINTED pages of `thermador-design-guide-vol10.1.pdf` (PDF page =
spread: printed 228/229 are PDF page 116). Spec sheets print only "Page n of N"; "p." is that n.
Every number was read from the RENDERED PAGE IMAGE (PDFKit, 2x and 4x), not the text layer.

## What was done

- **`vendor_light.rb` (new)** — `UCON::Appliances.prepare_vendor(model_no = nil, keep_textures:
  false, soft_deg: nil, coplanar_deg: nil)`. nil = every model with a vendor body (converted files
  included). Per model: load the manufacturer file, make a working copy whose WHOLE tree is its own
  (a second instance forces `make_unique`, then every nested definition), and on it: (1) erase the
  edge between two faces of one material whose normals differ < 0.5°; (2) edges between faces
  < 20° → `soft = smooth = true`; (3) every material on the copy replaced by a NEW one
  `UCON_L_<MODEL>_<n>` — a texture becomes its average colour (64 × 64 samples via
  `ImageRep#color_at_uv`, fallback SketchUp's own average `Material#color`, the line says which),
  colours within 8 per channel merged; (4) empty groups / components removed. Then
  `definition.save_as(<brand>/cad/_ucon_light/<MODEL>.skp)` and a report beside it
  (`<MODEL>.json`: before / after faces, edges, soft edges, materials, textures, bytes, w / d / h,
  area, parameters, SketchUp version). Refused — nothing saved, original stays in use — when the
  bounds move > 0.1 mm or the face area changes > 0.1 %. The whole run is ONE operation that is
  ABORTED after the save, so the user's model goes back as it was; the definition and material
  counts before / after are printed to prove it. No decimation anywhere.
- **lib (pure)**: `merge_edge?`, `soft_edge?`, `normal_angle_deg`, `average_rgb`, `color_groups`,
  `light_copy_problems`, `light_report_words`, `light_file`, `light_choice`, `vendor_file_choice`,
  `vendor_root`, `converted_file`, `vendor_spec`, `trim_frame_check`; `body_view` /
  `vendor_body?` / `body_mode_for` read `vendor_spec`, so a converted file counts as a vendor body;
  `body_problems` knows `vendor_rfa_converted` and `convertible_from`; `body_fit` (column opening)
  runs the trim-frame check. `rules.json` → `vendor_light` holds every threshold.
- **bodies.rb**: `put_body(..., detail: :light | :original)` (default light), same on
  `set_body_mode` and `swap_body` (swap keeps the old body's detail). The light copy is loaded when
  it exists and is not older than the original; otherwise the original and the line "light copy
  not prepared" / "OLDER". Body attributes `BODY_DETAIL`, `BODY_LIGHT_FILE`; NOTES say which.
  `load_vendor_file`: .skp by `definitions.load`; .dwg / .dae / .ifc by `model.import`, the new top
  definition taken, the importer's placement erased. What every load brought (definitions,
  materials) is listed in the model dictionary `UCON_APPLIANCE_MODEL` (`BROUGHT_DEFINITIONS`,
  `BROUGHT_MATERIALS`); `purge_brought!` after `set_body_mode` / `swap_body` removes
  `UCON_BODY_*` definitions with no instance and listed definitions / materials nobody uses —
  nothing else (no `purge_unused`). A remapped body (`keep_vendor_materials: false`) now remaps
  its OWN copy of the tree (`remap_copy`); in A2 it remapped the loaded definition in place, so a
  kept body of the same model in the same model would have been repainted too.
- **thermador.json**: every `vendor` names `light_file` (+ `light_facts: null`, see "Not done");
  TCM24PS, T24IR905SP, T24IF905SP, T24IW905SP carry `convertible_from` (RFA, archive,
  `converted_dir`, assumed front, conversion record); the TCMTK30RS frame moved (finding 2).
- Suite: 170 → 196 checks. Contract 750, seam 52 (the other two numbers include the S7 session's
  uncommitted work in the same folder — see "Not verified").

## Findings

1. **Andriy has already converted two files.** `cad/converted/TCM24PS.skp` (121 115 B) and
   `cad/converted/T24IR905SP.skp` (64 086 B), dated 16:02–16:03 on 2026-11-28. Both headers read
   `SketchUp Model {21.0.391}` (SketchUp 2021 format); the exporter is not named in the file. So on
   the laptop TCM24PS and T24IR905SP ALREADY have a vendor body (`vendor_rfa_converted`) with no
   code change — exactly the spec's test, met by real files. The conversion record was filled
   with what is known: by "Andriy - assumed from decision 3", date = file date on disk, tool
   **null** ("not named in the file"). **For Andriy: which program and version wrote these, and
   from which RFA (TCM24PS has both -3D.rfa and -2D.rfa; the catalogue assumes -3D).** Not opened
   in SketchUp by this session: size, orientation and front are unknown (front ASSUMED −y).
   The archive also holds `TCM24PS-2D.rfa`, which is not a body.
2. **TCM24PS frame — the documents do not fix its height; the position is DERIVED.** Read from
   the image of guide p.229 (both trim-kit drawings) and spec sheet 28311963 p.3 (the same
   drawing) and p.2: the frame is 29 3/4 × 19 5/8 in (755 × 498), the face 17 7/8 (455), the body
   17 11/16 (449), the trim-kit cutout 28 1/2 × 19 1/4 in (724 × 488); the machine stands on the
   cutout floor (p.227; sheet p.2), and the 8 mm baseplate is for the FLUSH installation only
   (p.229 note). **Nothing dimensions the frame against the machine or the cutout.** A frame
   covers a 488 cutout only if its bottom lies 0..10 below the cutout floor; A1's centring on the
   455 face put it 21.5 below — leaving the top 11.5 of a 488 cutout uncovered and running 21.5
   below CR7757's opening (probe 1021). The only position that covers a 488 cutout AND stays in a
   larger opening is **frame bottom on the cutout floor**; that is what is drawn now (part z 0,
   hole z 0, the face drawn whole — rail widths are not printed). Written on the part as DERIVED.
3. **Remainder in CR7757 (opening 762 × 600, frame 755 × 498): below 0, above 102; 3.5 each
   side.** The frame does NOT close the opening: 102 stays open above it. The trim kit is made
   for a 488 cutout; CR7757 has a 600 hole. Someone has to build the 488 (a shelf / filler in the
   column) — **a core / Cesar question, not decided here** (same family as S7's door fitting).
4. **The new rule, `trim_frame_check`**: where the opening is LARGER than the frame on an axis, a
   frame leaving the opening is refused with the number ("trim frame below the opening floor by
   21.5 mm …"); where it is SMALLER (a proper 488 cutout), the overlap is by design and only a
   seam line. Applied only to trim-kit parts (`when_installation`), only for column openings.
5. **The A2 remap bug** (above, bodies.rb): `remap_vendor!` edited the definition
   `definitions.load` returned. If that file was already in the model for a kept body, both
   would turn APPLIANCE_*. Fixed by `remap_copy`; whether `definitions.load` returns the existing
   definition for an already-loaded path is itself unverified (probe 1023).
6. **PCG366W after merging — unknown until probe 1023.** The OBJ has 41 518 triangles. Merging
   only removes edges INSIDE flat regions; a rangetop's grates and knobs are curved, so the
   result may well stay above 15 000. If so, the report prints the proposal line (a decimated copy
   with a stated tolerance, a separate task) — nothing is decimated.
7. **The headless suite had a hidden dependency on the disk**: loading `bodies.rb` on the stand
   now sets `vendor_root` to the repository, and with the two converted files present the A2
   check "no SKP for the columns" saw a vendor body. The stand resets `vendor_root = nil`; one A3
   check lists what `converted/` holds on the machine it runs on.

## How to check by hand (panel buttons cannot be pressed by a probe)

UCON → Appliances panel, a Thermador model card, Body section:
1. **Planning** → every body of that model becomes the printed box; the line under the buttons
   (`bodymsg`) reports how many changed.
2. **Manufacturer 3D** → redrawn from the light copy if `_ucon_light/<MODEL>.skp` exists and is
   newer than the original, else the original; Entity Info → Attributes → `UCON_APPLIANCE`
   `BODY_DETAIL` = light / original. For TCM24PS / T24IR905SP it must load the converted file
   (NOTES: "converted from RFA …").
3. **Spec sheet** → opens the PDF; for a model with none, `bodymsg` says why, no dialog.
4. `keep_vendor_materials: false` (no button — Ruby Console):
   `UCON::Appliances.set_body_mode(:vendor, 'PCG366W', keep_vendor_materials: false)` → faces
   APPLIANCE_STEEL / _DARK, `VENDOR_MATERIALS` = remapped; then `(…, keep_vendor_materials: true)`
   and the manufacturer colours come back (a kept body must not have been repainted).

## Not done

- `light_facts` in thermador.json stays `null`: the numbers exist only after probe 1023 runs
  `prepare_vendor`. They are written by it to `_ucon_light/<MODEL>.json` (beside the copy, in
  git-ignored `sources/`); copying them into the catalogue is for the planning session after the
  probe. Writing the tracked catalogue from SketchUp automatically was not done on purpose.
- No UI for `prepare_vendor` or `detail:` (probe / console only; spec asked for none).
- The 488 cutout inside CR7757 (finding 3) — core.
- The `.dwg` / `.dae` / `.ifc` import path exists but there is no such file to try it on (the two
  conversions are .skp).
- `claude/repo-state.md` not updated (owns the numbers; for the planning session).

## Not verified (all of it needs SketchUp — probe 1023)

- That erasing an edge between coplanar faces via `erase_entities` HEALS them into one face
  (as the Eraser does) and does not delete them. The area check (> 0.1 % → refused) is the guard;
  if every copy is refused for area, this assumption is wrong.
- `ImageRep#color_at_uv` on these textures; `definition.save_as` writes nested definitions and
  only the used materials; `su.materials.unique_name`, `definitions.remove` (SketchUp 2018+).
- That `abort_operation` really undoes `definitions.load` (the printed counts show it).
- `model.import` returning a usable definition and the placement erase — untried, no file.
- `purge_brought!` on LA v0.34: that the original vendor definitions and their 90 → ? materials
  leave the model after `set_body_mode(:vendor)` redraws from light copies, and that nothing else
  is removed. The model size (8 744 047 B in v0.34) after saving.
- The converted TCM24PS / T24IR905SP: orientation, size against the page (the "is %g along %s"
  line will say), front.
- The suites ran in this session's shell under `/usr/bin/ruby` with `LANG=en_US.UTF-8`; the
  working tree holds the S7 session's uncommitted core changes, so the contract / seam numbers
  are of the working tree, not of the A3 commit alone.

## Probe 1023 — what to run

1. `UCON::Appliances.prepare_vendor` (all; PCG366W, MEDMC301WS, VCIN36GWS, DWHD660EPR, CIT36YWBB,
   VTI1FZ, TCM24PS, T24IR905SP) → per model the before / after line, the bounds / area verdict,
   the definition / material counts after the abort.
2. `set_body_mode(:vendor)` on LA v0.34 → bodies redrawn with `BODY_DETAIL` light; the purge line;
   materials count (was 90) and file size after save.
3. `put_body(CR7757, 'TCM24PS', installation: 'trim_kit_30', body: :planning)` → fits; frame
   z 900..1398 in the opening 900..1500; then `body: :vendor` → the converted file.
4. `set_body_mode(:vendor, 'PCG366W', keep_vendor_materials: false)` and back (above).
5. Screenshots: PCG366W before / after — the diagonals gone, the knob creases still drawn.

## The commit

S7 (core 1.9.38) finished in the same folder the same evening and had already written its own commit
into `build/go.sh` / `build/commit-msg.txt`. A3 did not overwrite them: it APPENDED step 5 to
`build/go.sh`, which stages the A3 files by name and commits with `build/commit-msg-a3.txt`. One
`sh build/go.sh` → two commits, S7 then A3. S7's step stages `claude/README.md` whole, so A3's two
index lines ride in the S7 commit (one commit ahead of their files); A3's step inserts exactly its
two lines into the index copy if they are not there yet, never S7's.
