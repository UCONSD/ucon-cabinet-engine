# UCON-MODEL: INESSA_KIT_MEP
#
# INESSA_85 (2026-11-16) - MEP / ROUGH-IN COORDINATION SET v0.1, SAMPLE for European Cabinets & Design Studios (Robert).
# Andriy: white-label variant 2 - ECDS name / address / logo in the title block, DRAFTER = UCON, credit line + licence in the
# status text, SAMPLE - NOT FOR CONSTRUCTION. The kitchen is installed: points W1 / diagonal from Andriy's site photo (APPROX),
# W2 = planning defaults from the cabinets (PLANNING). Data: tools/mep/projects/inessa_kit_asis.json.
# Engine: mep_drawing_set.rb with c[:frame] (diagonal wall, 2026-11-16). READ ONLY for the model.
# Writes ~/Documents/INESSA_KIT_MEP_Set_v0.1.layout + .pdf; model snapshot next to it.
load File.expand_path('~/dev/ucon-cabinet-engine/tools/layout/mep_drawing_set.rb')
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'INESSA_KIT_MEP.skp'
['M Plan', 'M W1', 'M W2', 'M D'].each { |n| raise "scene missing: #{n}" unless m.pages[n] }
OUT = File.expand_path('~/Documents/INESSA_KIT_MEP_Set_v0.1.layout')
%w[draft1 draft2 draft3 draft4 draft5].each do |dn|
  src = [OUT, OUT.sub('.layout', '.pdf')]
  next if src.any? { |f| File.exist?(f.sub('_Set_v0.1', "_Set_v0.1_#{dn}")) }
  src.each { |f| File.rename(f, f.sub('_Set_v0.1', "_Set_v0.1_#{dn}")) if File.exist?(f) }
  break
end
raise "STOP: exists #{OUT}" if File.exist?(OUT)
SRC = File.expand_path('~/dev/_claude/INESSA_src')
LOGO = File.join(SRC, 'ECDS_logo_mark.png')
LOGO_W = File.join(SRC, 'ECDS_logo_wide.png')
raise 'STOP: no logo' unless File.exist?(LOGO) && File.exist?(LOGO_W)
DS = UCON::DrawingSet
M = UCON::MEP
skp = m.path
S = Math.sqrt(0.5)
tags = {
  'CompanyName' => 'European Cabinets & Design Studios',
  'CompanyAddress' => "864 San Antonio Rd\nPalo Alto, CA 94303\n(650) 843-0901 · europeancabinets.com",
  'ProjectName' => 'Inessa - Kitchen', 'ProjectAddress' => "5236 Union Ave\nSan Jose, CA 95124", 'ProjectNumber' => 'CON 753912',
  'ClientName' => 'Inessa Davitian', 'Designer' => 'ECDS', 'Drafter' => 'UCON', 'CheckedBy' => ' ',
  'Issue' => 'SAMPLE', 'Revision' => '0.1', 'IssueDate' => '11.16.26',
  'Status' => 'SAMPLE - NOT FOR CONSTRUCTION',
  'StatusDesc' => 'Rough-in coordination by UCON Contemporary Interiors, CA Lic. #1058839. Not engineered; trades verify per code.',
  'Rev1' => '0.1', 'Rev1Desc' => 'Sample for ECDS', 'Rev1Date' => '11.16.26'
}
pr = M.load_json(File.expand_path('~/dev/ucon-cabinet-engine/tools/mep/projects/inessa_kit_asis.json'))
pts = M.points([], pr)
zones_all = M.plumbing_zones(pts.select { |p| p['group'] }) + Array(pr['electrical_zones'])
EZ_IDS = Array(pr['electrical_zones']).flat_map { |z| z['ids'] }
blk = pr['blocking']
w1 = ->(p) { p['x'] && p['x'].abs < 1 && p['y'] < -951 }
w2 = ->(p) { p['x'] && p['y'].abs < 1 && p['x'] > 951 }
dg = ->(p) { p['along'] }
DS.define_singleton_method(:note_text) do |txt, x, y|
  red = txt.start_with?('!')
  t = red ? txt.sub(/\A!\s*/, '') : txt
  lines = t.split("\n")
  w = lines.map(&:length).max * 7 * 0.62 / 72 + 0.10
  h = lines.size * 7 * 1.25 / 72 + 0.06
  @l_note = nil if @l_note && @l_note.document != @doc rescue nil
  @l_note ||= @doc.layers.add('Notes', false)
  rect(x - w / 2, y - 0.03, w, h, @l_note, fill: [255, 255, 255], stroke: red ? self::RED : nil, sw: 0.75)
  text(t, x, y, @l_note, size: 7, font: self::MONO, c: red ? self::RED : self::INK2, align: :center)
end

questions = [
  ['GAS CRITICAL - Shutoff in the blind corner', 'G1: gas stub + valve 6 1/4" from the W1 / diagonal corner, 22 3/4" AFF - behind filler 9 and the side of oven niche 10, closed in after install. GC: move it into the oven niche (unit 10 has no back), or approve a 6" x 9" access panel.', 'G1'],
  ['FC-M3 Oven supply outside the niche', 'E3: low receptacle ~1 1/4" left of oven niche 10, behind filler 9. Oven model not known: 120 V plug or 240 V hardwired? Relocate into zone OZ at the back of the niche.', 'E3 OZ'],
  ['FC-M3 J-box on the backsplash + LED drivers', 'E2 is 6 1/4" below wall unit 13 - visible. CON has 2 LED drivers with 2 m cables: driver 1 in sink base 5 (16 + 17), driver 2 near 13. Proposed: cap E2, feed E8 in base 1.', 'E2 E7 E8 LV'],
  ['FC-M4 / FC-M7 Sink drain window', 'Sink model not selected (ECDS render). LE90H00 lower drawer up to ~17": a usual 18" drain puts the trap in it. Window 20 1/2" - 22 3/4" AFF for a 9" bowl under a 2 cm slab. Client: sink model.', 'P2-P4'],
  ['FC-A1 Dishwasher niche 24" (610) ?', 'DW model not known. Receptacle E5, water and drain through the side of sink base 5 (hole max 1 1/2"). Verify the DW height against the 80 plinth and the 890 carcass.', 'E5'],
  ['FC-C4 Blocking behind closed walls', 'GC to confirm 2x6: B1 - B3 at 93" AFF (W1, W2); B4 backing in the diagonal soffit face. Stosa wall units 340 deep: top row only (hanging rail).', 'B1-B4']
]
notes = [
  'SAMPLE of the rough-in coordination service. Kitchen installed; W1 / diagonal points scaled from a site photo (APPROX +-2"), W2 = planning defaults. NOT FOR CONSTRUCTION.',
  'Cabinets: Stosa Metropolis / Evolution per CON 753912 rev 1 and ECDS A.01 - A.05 (3/22/2026), placed on the measured walls: W1 2578, diagonal 53", W2 3207.',
  'Scope: rough-ins inside / behind the cabinets, appliance connections, LED feeds, blocking. Countertop receptacles, lighting, hood duct - by others.',
  'At cabinet install: capped stubs only, test lines cut; valves by the plumber after the cabinets are set.',
  'Senior review 11.16.26 (UCON Failure Case Library): OPEN gas access, FC-M3, FC-M4, FC-M6, FC-M7, FC-A1, FC-C4. CLOSED: fridge water + receptacle inside the opening.'
]

# ---------------------------------------------------------------- elevation cells
outl = ->(a0, a1, z0, z1, lab) { { a0: a0, a1: a1, z0: z0, z1: z1, label: lab } }
cell_w1 = { scene: 'M W1', axis: :y, depth: 0, a0: -5300, a1: -951.8, zmax: 2717, scale: 1.0 / 24, view_key: :half, top_from: 930,
            pts: pts.select(&w1), zones: zones_all.select { |z| z['id'] == 'FZ' }, blocks: blk.select { |b| b['wall'] == 'W1' },
            ref: { at: -951.8, text: 'W1 / diagonal corner' }, blk_note_at: [-4400, 2480],
            blk_tail: 'TOP ROW ONLY (STOSA WALL UNITS 340 DEEP); EXTEND TO THE NEXT STUD AT THE OPEN END',
            notes: [["! G1 GAS VALVE IN THE BLIND CORNER\nBEHIND FILLER 9 / OVEN NICHE 10 SIDE\nNOT ACCESSIBLE AFTER INSTALL\nMOVE INTO THE NICHE OR 6\"x9\" PANEL", -4400, 700],
                    ["! E2 J-BOX 6 1/4\" BELOW WALL UNIT 13\nVISIBLE ON THE BACKSPLASH\nPROPOSED: CAP E2, FEED E8 IN BASE 1\n(LED DRIVER 2 FOR UNIT 13)", -4400, 1650]],
            routes: [{ pts: pr['led']['route_w1'], c: [0x6A, 0x3D, 0x9A], label: 'LV CL2 FROM DRIVER 2', at: 1 }],
            outlines: [outl.(-3466, -2816, 0, 2410, 'TALL 8'), outl.(-2766, -1861, 0, 1810, 'FRIDGE'), outl.(-2816, -1851, 1810, 2412, 'LIFT-UP 12'),
                       outl.(-1852, -1355, 80, 890, 'BASE 1'), outl.(-1852, -1152, 1450, 2410, 'WALL 13'), outl.(-1263, -951.8, 80, 890, 'DIAG. 9/10')] }
cell_w2 = { scene: 'M W2', axis: :x, depth: 0, a0: -900, a1: 4300, zmax: 2717, scale: 1.0 / 24, view_key: :half, top_from: 930,
            pts: pts.select(&w2), zones: zones_all.select { |z| z['group'] || z['id'] == 'EZ1' }, blocks: blk.select { |b| b['wall'] == 'W2' },
            ref: { at: 951.8, text: 'W2 / diagonal corner' }, blk_note_at: [0, 2480],
            blk_tail: 'TOP ROW ONLY; B3 ENDS AT THE RETURN WALL',
            notes: [["! DRAIN WINDOW 20 1/2\" - 22 3/4\" AFF\nUSUAL 18\" PUTS THE TRAP IN THE\nLOWER DRAWER OF LE90H00 (FC-M4)\nSINK MODEL TO CONFIRM (FC-M7)", 0, 600],
                    ["! DW NICHE 610 (24\") ?\nDW WATER / DRAIN / RECEPTACLE\nTHROUGH SINK BASE 5 SIDE PANEL", 0, 1350]],
            routes: [{ pts: pr['led']['route_w2'], c: [0x6A, 0x3D, 0x9A], label: 'LV CL2 FROM DRIVER 1', at: 1 },
                     { pts: pr['led']['route_w2b'], c: [0x6A, 0x3D, 0x9A], label: nil }],
            outlines: [outl.(1237, 1290, 80, 890, nil), outl.(1290, 2140, 80, 890, 'BASE 4'), outl.(2140, 3040, 80, 890, 'SINK BASE 5'),
                       outl.(3040, 3650, 0, 890, 'DW 610 ?'), outl.(3650, 4100, 80, 890, 'BASE 6'), outl.(1137, 1837, 1450, 2410, 'WALL 16'),
                       outl.(3352, 4052, 1450, 2410, 'WALL 17'), outl.(2005, 3175, 914, 2335, 'WINDOW'), outl.(2190, 2990, 522, 577, nil)] }
cell_d = { scene: 'M D', axis: :x, depth: 0, frame: { o: [0.0, -951.8], u: [S, S] }, a0: -1900, a1: 1346, zmax: 2717, scale: 1.0 / 24, view_key: :half, top_from: 930,
           pts: pts.select(&dg), zones: zones_all.select { |z| z['id'] == 'OZ' }, blocks: blk.select { |b| b['wall'] == 'D' },
           ref: { at: 0, text: 'W1 end of the diagonal' }, blk_note_at: [-1000, 2480],
           blk_tail: 'BACKING IN THE SOFFIT FACE - GC FRAMING',
           notes: [["! E3 OUTSIDE THE OVEN NICHE (~1 1/4\")\nBEHIND FILLER 9 - RELOCATE INTO OZ\nOVEN MODEL / SUPPLY TO CONFIRM", -1000, 450],
                   ["E4 HOOD FEED INSIDE LIFT-UP 20 - OK\nNO DUCT SEEN: RECIRCULATING HOOD?", -1000, 1700]],
           outlines: [outl.(230, 330, 80, 890, nil), outl.(330, 1092, 80, 890, 'OVEN NICHE 10'), outl.(1092, 1192, 80, 890, nil),
                      outl.(216, 1130, 1892, 2410, 'LIFT-UP 20'), outl.(66, 216, 1892, 2410, nil), outl.(1130, 1280, 1892, 2410, nil)] }

loc = lambda do |p|
  if (ez = Array(pr['electrical_zones']).find { |z| z['ids'].include?(p['id']) }) then "anywhere in #{ez['id']} (see #{{ 'FZ' => 'M-201', 'EZ1' => 'M-202', 'OZ' => 'M-203' }[ez['id']]})"
  elsif p['along'] then "diagonal, #{DS.in_q(p['along'])} from its W1 end"
  elsif w1.(p) then "W1, #{DS.in_q(p['horiz_mm'])} from the W1 / diagonal corner"
  elsif w2.(p) then "W2, #{DS.in_q(p['horiz_mm'])} from the W2 / diagonal corner"
  else 'see note' end
end
rows = pts.map do |p|
  r = [p['id'], p['item'].to_s, p['req'].to_s, loc.(p), EZ_IDS.include?(p['id']) ? 'in zone' : DS.in_q(p['z']), p['status'], p['src'].to_s]
  p['flag'] ? r + [:red] : r
end
blk.each { |b| rows << [b['id'], '2x6 blocking (see D-501)', b['item'] + '. Wall closed - GC to confirm in place.', "#{b['wall']}, along the wall units", DS.in_q(b['cl']), b['status'], b['src']] }
cols = [['ID', 0.45], ['ITEM', 2.1], ['REQUIREMENT', 4.9], ['LOCATION', 1.6], ['AFF', 0.6], ['STATUS', 1.1], ['SOURCE', 2.2]]

plan_dims = { groups: [
  { along: :y, at: 0, ref: -951.8, toward: [-3000, -2000], off: 0.55, zero: 'W1 / DIAG. CORNER',
    stops: [[-1109.8, 'G1'], [-1502, 'LV3'], [-1600, 'E2 E8'], [-1911, 'FZ'], [-2716, 'FZ']] },
  { along: :x, at: 0, ref: 951.8, toward: [2500, 3000], off: 0.55, zero: 'W2 / DIAG. CORNER',
    stops: [[1487, 'LV1'], [2190, 'EZ1'], [2990, 'EZ1'], [2590, 'P2 SINK CL'], [3702, 'LV2']] }
], locate: [] }
plan_notes = [["! G1 GAS VALVE IN THE BLIND CORNER - SEE M-201", 2300, -1500], ["! E3 OUTSIDE THE OVEN NICHE - SEE M-203", 2300, -1850],
              ["W2 POINTS = PROPOSED (PLANNING) - SEE M-202", 2300, -2200]]
P0 = ->(x, y, z = 0) { Geom::Point3d.new(x / 25.4, y / 25.4, z / 25.4) }
dpt = ->(a, off) { [(a + off) * S, -951.8 + (a - off) * S] }
KEY = [['8', 313, -3141], ['REF', 370, -2313], ['1', 321, -1604], ['2', 321, -1284], ['9', *dpt.(280, 305)], ['10', *dpt.(711, 305)], ['11', *dpt.(1142, 305)],
       ['3', 1263, -306], ['4', 1715, -306], ['5', 2590, -306], ['DW', 3345, -306], ['6', 3875, -306], ['7', 4129, -306]].freeze

DS.instance_eval do
  start([LOGO], tags)
  @index = []; @stops = []; @dims = 0; @connected = 0
  @notes = [
    'SAMPLE - illustration of the cabinet rough-in coordination service, prepared by UCON Contemporary Interiors (CA Lic. #1058839) for European Cabinets & Design Studios. Not for construction.',
    'Rough-ins: W1 and the diagonal from a site photo of the installed kitchen (APPROX, +-2"); W2 = PLANNING defaults derived from the ordered cabinets. In a real set every point is taped on site (to 1/8").',
    'Cabinets: Stosa Metropolis / Evolution, CON 753912 rev 1; ECDS drawings A.01 - A.05 (3/22/2026). Walls: W1 2578 and W2 3207 laser-measured, diagonal 53"; ceiling 2717 assumed.',
    'Plinth 80, carcass 890, top 930 (2 cm slab + edge); wall units 1450 - 2410, 340 deep; lift-up over the fridge 1810; diagonal lift-up 1892. A-sheets in mm, M-sheets in inches.',
    'RED = conflict or to verify with the GC / client. Questions on M-001; every point with its requirement and source on M-601.',
    'Not engineered drawings: circuits, loads, pipe and gas sizing by licensed trades per CEC / CPC / CMC. Locations are for cabinet coordination only.'
  ]
  @l_vp = @doc.layers.add('Views', false)
  @l_blk = @doc.layers.add('Blocking', false)
  @doc.layers.reorder(@l_blk, @doc.layers.index(@l_vp))
  @blk_under_view = true
  @l_mep = @doc.layers.add('MEP', false)
  r = self::ROW

  legend_page('G-001')

  # A-101 - cabinets on the measured walls (mm)
  @mep_in = false
  next_page('PLAN - CABINETS'); header(%(SCALE 1/2" = 1'-0" · DIMENSIONS IN MM)); sheet_code('A-101')
  zx, zy, zw, zh = work_zone
  vp = viewport(skp, 'M Plan', zx, zy, zw, zh, scale: 1.0 / 24, render: :vector)
  a = vp.model_to_paper_point(P0.(-400, 400)); b = vp.model_to_paper_point(P0.(4500, -3750))
  vp.transform!(Geom::Transformation2d.new([1, 0, 0, 1, zx + (zw - (b.x - a.x).abs) / 2 - [a.x, b.x].min, zy + (zh - (b.y - a.y).abs) / 2 - [a.y, b.y].min]))
  vp.render if vp.render_needed?
  taken = []
  KEY.each { |lab, x, y| bubble(vp.model_to_paper_point(P0.(x, y)), lab, taken, lab == 'DW') }
  dim_toward(vp, P0.(-120, -3529.8), P0.(-120, -951.8), r, P0.(-3000, -2000))
  dim_toward(vp, P0.(951.8, 120), P0.(4158.6, 120), r, P0.(2500, 3000))
  qd = vp.model_to_paper_point(P0.(260, -420))
  text('DIAGONAL 1346 (53")', qd.x, qd.y, @l_sheet, size: 7, font: self::MONO, c: self::INK2, align: :right)
  q = vp.model_to_paper_point(P0.(2300, -1700))
  note_text("NUMBERS = STOSA CON 753912 LINE IDs\nDW NICHE 610 ? (ORDER 600) - VERIFY\nWALL UNITS NOT SHOWN (PLAN CUT AT 1300)", q.x, q.y)
  view(self::WX, self::WY, self::WW, self::WH, 1, 'A-101', 'PLAN - CABINETS ON THE MEASURED WALLS', :half, placeholder: false)
  @index << ['A-101', 'PLAN - CABINETS']

  @mep_in = true
  @mep_scale = %(SCALE 1/2" = 1'-0" · DIMENSIONS IN INCHES)
  mep_page_legend_questions('M-001', questions, notes: notes)
  mep_page_plan(skp, 'M-101', 'KITCHEN - MEP PLAN', 'M Plan', [-400, 4500, -3600, 1000], pts, plan_notes, render: :vector, dims: plan_dims)
  mep_page_elevations(skp, 'M-201', 'W1 - FRIDGE WALL', [[cell_w1, 'W1 - FRIDGE WALL (PHOTO POINTS)', self::WX, self::WY, self::WW, self::WH]])
  mep_page_elevations(skp, 'M-202', 'W2 - SINK WALL', [[cell_w2, 'W2 - SINK WALL (PROPOSED)', self::WX, self::WY, self::WW, self::WH]])
  mep_page_elevations(skp, 'M-203', 'DIAGONAL - COOKTOP', [[cell_d, 'DIAGONAL - COOKTOP / OVEN NICHE (PHOTO POINTS)', self::WX, self::WY, self::WW, self::WH]])
  mep_table('POINT SCHEDULE', 'M-601', cols, rows, 'Locations from the wall corners named; heights to the centre above finished floor (tile). APPROX = scaled from a site photo +-2" - in a real set taped to 1/8". ' \
            'PLANNING = proposed from the cabinets and typical appliance manuals. RED rows: conflict or to verify. At cabinet install: capped stubs only, test lines cut.')
  mep_page_detail_blocking('D-501', off: 2.0, bottom: false)
  fill_legend(@index.size, '0.1')
  # G-001: client logo + sample banner + credit under the sheet index
  @page = @legend_page
  w = (self::WW - self::GUT) / 2
  by = self::WY + 0.22 + 0.30 * @index.size + 0.45
  add(Layout::Image.new(LOGO_W, Geom::Bounds2d.new(self::WX, by, 3.4, 3.4 * 247 / 1425.0)), @l_sheet)
  by += 0.85
  rect(self::WX, by, w, 0.62, @l_sheet, stroke: self::RED, sw: 1.0)
  text('SAMPLE - ILLUSTRATION OF THE SERVICE', self::WX + w / 2, by + 0.08, @l_sheet, size: 12, bold: true, c: self::RED, align: :center)
  text('NOT FOR CONSTRUCTION', self::WX + w / 2, by + 0.34, @l_sheet, size: 10, c: self::RED, align: :center)
  by += 0.85
  box_text("Cabinet rough-in coordination (MEP) prepared for European Cabinets & Design Studios by\nUCON Contemporary Interiors · European Cabinetry & Interior Systems Installation · CA Lic. #1058839 · ucon.us",
           self::WX, by, w, 0.6, @l_sheet, size: 8, c: self::INK2)
  # every page: SAMPLE stamp in the header band
  @doc.pages.each do |pg|
    @page = pg
    text('SAMPLE - NOT FOR CONSTRUCTION', self::HX1, 0.62, @l_sheet, size: 9, bold: true, c: self::RED, align: :right)
  end
  @log << "pages: #{@index.map(&:first).join(' ')}"
  finish(OUT)
end
puts DS.instance_variable_get(:@log)
stops = DS.instance_variable_get(:@stops)
puts "STOPS: #{stops.inspect}" unless stops.empty?
[OUT, OUT.sub('.layout', '.pdf')].each { |f| puts "#{File.basename(f)}  #{File.size(f)} b" }
require 'fileutils'
FileUtils.cp(OUT.sub('.layout', '.pdf'), File.join(SRC, 'INESSA_KIT_MEP_Set_v0.1.pdf'))
snap = File.join(File.dirname(m.path), 'INESSA_KIT_MEP_at_Set_v0.1.skp')
FileUtils.cp(m.path, snap) unless File.exist?(snap)
puts "snapshot: #{File.basename(snap)} #{File.size(snap)} b"
