# Findings — A1, appliance bodies and swap (2026-11-27, appliances 0.7.0)

Spec: `claude/spec-2026-11-27-appliances-a1-bodies-swap.md`. Core untouched (§11).
All numbers below were read from the PAGE IMAGE of `thermador-design-guide-vol10.1.pdf`
(rendered with PDFKit), not from the text layer. Printed pages.

## What was done

- `data/brands/thermador.json`: a `body` block on all 12 models. Vendor SKP: MEDMC301WS,
  CIT36YWBB, VTI1FZ (the only three with a `.skp` in `sources/appliances/thermador/cad/`).
  Parametric from printed APPLIANCE dimensions: T24IR905SP (p.155), T24IF905SP (p.157),
  T24IW905SP (p.158), T36IT100NP (p.150), DWHD660EPR (p.220), TCM24PS (p.227), UCVM36XS (p.132),
  VCIN36GWS (p.136), PCG366W (p.42, p.46).
- PCG366W added: cutout 892 x 579, 195 below the countertop (p.46, p.42); 120 V / 15 A /
  NEMA 5-15 (p.43); gas inlet 11 in from the left, 2 1/4 in from the rear (p.44).
- TCMTK30RS as `companions.trim_kits` of TCM24PS, plus installation `trim_kit_30`
  (724 x 488, frame 755 x 498, flush 762 / 511 / baseplate 8 x 724 x 571, p.229).
- `lib/appliances.rb`: `body`, `body_anchor`, `body_parts`, `body_problems`, `body_fit`,
  `fit_words`, `body_depth_inside` — pure, headless.
- `bodies.rb` (new): `UCON::Appliances.put_body`, `swap_body`, `bodies`. No dialog anywhere;
  refusals in `findings`. One body per niche, link `HOST_PID` on the body only. Tag
  `UCON — Appliances 3D`, dictionary `UCON_APPLIANCE`, materials APPLIANCE_STEEL /
  GLASS_BLACK / PANEL / DARK; vendor textures remapped and the imported materials removed.
- `main.rb`: `place(quiet: true)` no longer opens a messagebox on a refusal (`last_findings`).
- 23 new headless checks (121 -> 144).

## Findings

1. **A cutout comparison would refuse every LA column.** Engine niches are d.62 = 620; every
   Thermador column asks for a 635 CUTOUT. The fit check therefore refuses on the machine's
   printed ENVELOPE (610 deep goes into 620) and reports the cutout disagreement under `seam`,
   non-blocking — §13 finding 2 ("two states") from the other side. Narrower is a GAP with mm,
   never a refusal.
2. **p.44 prints inches and millimetres that disagree**: 11 in (267 mm) and 2 1/4 in (54 mm).
   267 mm is 10 1/2 in, 54 mm is 2 1/8 in. The inches are kept in the service note; the mm are
   not used.
3. **p.46 draws a 7 5/8 in (194) dimension on the rangetop whose ends are not clear.** Not used.
   The body uses the overall 206 (p.42) and 195 below the top (p.46); the 11 mm top slab is
   DERIVED (206 - 195) and says so.
4. **TCM24PS depth with the trim kit**: p.229 prints 504-597, p.228 prints min 597 including the
   transformer. The stricter 597 is kept. p.227 also prints a 14 in (356) dimension on the
   machine whose meaning is not clear; not used.
5. **MEDMC301WS vendor file vs page**: the OBJ beside the SKP is 674.5 deep; the page gives
   597 + 25 face + 61 handle = 683. The body is aligned by the BACK of its bounding box.
6. **Not printed, so drawn as a representation and labelled**: centring of a body under its
   trim (UCVM36XS, VCIN36GWS, TCMTK30RS frame), the chassis position under the rangetop top,
   the coffee body's vertical alignment, the downdraft drawn at the 16 mm minimum from the
   cabinet back (p.133). Thickness of trims is not printed: drawn as FACES, not boxes.
7. **No panel part on panel-ready bodies**: the Cesar front is the custom panel. DW panel
   thickness is a range (5/8-7/8 in, p.223); a body in a niche without a Cesar front is
   reported in findings, not given an invented panel.
8. **The register**: bodies carry no `ID` key, so `LIST OF APPLIANCES` does not count them
   beside housings. Whether bodies should replace housings in the schedule is open.

## Not done in this session

- **The SketchUp probe on a copy of LA v0.32 was NOT run** (put_body in every niche, swap
  there and back, bodies list). Everything SketchUp-side is unverified in SketchUp: in
  particular the vendor SKP FRONT DIRECTION (`front: "-y"` is ASSUMED on all three), the
  CIT36YWBB origin on the worktop plane (read from the OBJ, not the SKP), the hood cut-out read
  from the bottom panel's inner loop, and the worktop lookup over a base unit.
- `swap_body` is checked headless on a stand-in SketchUp for its refusal (no operation opened,
  old body kept); the drawing path is not.

## Swap candidates — Thermador, LIST ONLY (not added; Andriy to choose)

From the guide's model tables (models named on these pages; their dimensions not yet read):

- **610, 24 in columns** (p.146-158): T24IR905SP, T24IF905SP, T24IW905SP (in the catalogue);
  T24ID905LP / T24ID905RP (24 in, LH / RH, p.156).
- **762, 30 in wall ovens** (p.52-61): single ME301WS, MED301WS, MED301LWS / MED301RWS,
  MEDS301BS, PO301W, POD301W, POD301LW / POD301RW, PODS301B; double ME302WS, MED302WS,
  MED302LWS / MED302RWS, PO302W, POD302W, POD302LW / POD302RW, PODS302B; combination
  MEDMC301WS (in the catalogue), MEDS302BS, MEM301WS, MEDMCW31WS (61 3/16 in tall, p.61).
  Heights differ by family: width fits, height must be checked per model.
- **30 in opening, coffee** (p.224-229): TCM24TS (non-plumbed, same cutouts, same TCMTK30RS).
- **600, dishwasher** (p.220): DWHD660EPR (in the catalogue), DWHD661EPR (Star Sapphire),
  DWHD640EPR (Emerald) custom panel; stainless DWHD661EFP/EFM, DWHD660EFP/EFM, DWHD640EFP/EFM.
  All 33 7/8 in, none ADA (p.220).
