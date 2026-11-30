# UCON-MODEL: INESSA_KIT_MEP
#
# INESSA_94 (2026-11-16) - MEP / ROUGH-IN COORDINATION SAMPLE v0.2 for ECDS. Built from INESSA_85 (v0.1).
# Andriy's notes on v0.1: (1) REQUIRED locations, not the as-is photo points; TYPICAL where the appliance is not specified;
# (2) oven supply inside niche 10; (3) hood duct: red circles 6" + 8", insert + route; (4) short KEY (ID + item) on every sheet;
# (5) colour by trade, red = conflicts only; (6) S1 switch legs (dashed arcs) to the LED driver receptacles on the plan;
# (7) generic oven + hood insert drawn; (8) soffit 12" + 3/4" shadow gap -> required top of the wall units.
# Engine: @mep_colors, c[:levels] (2026-11-16). Data: tools/mep/projects/inessa_kit_asis.json (v0.2). READ ONLY for the model.
load File.expand_path('~/dev/ucon-cabinet-engine/tools/layout/mep_drawing_set.rb')
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'INESSA_KIT_MEP.skp'
['M Plan', 'M W1', 'M W2', 'M D'].each { |n| raise "scene missing: #{n}" unless m.pages[n] }
OUT = File.expand_path('~/Documents/INESSA_KIT_MEP_Set_v0.2.layout')
%w[draft1 draft2 draft3 draft4 draft5].each do |dn|
  src = [OUT, OUT.sub('.layout', '.pdf')]
  next if src.any? { |f| File.exist?(f.sub('_Set_v0.2', "_Set_v0.2_#{dn}")) }
  src.each { |f| File.rename(f, f.sub('_Set_v0.2', "_Set_v0.2_#{dn}")) if File.exist?(f) }
  break
end
raise "STOP: exists #{OUT}" if File.exist?(OUT)
SRC = File.expand_path('~/dev/_claude/INESSA_src')
LOGO = File.join(SRC, 'ECDS_logo_mark.png')
LOGO_W = File.join(SRC, 'ECDS_logo_wide.png')
DS = UCON::DrawingSet
M = UCON::MEP
skp = m.path
S = Math.sqrt(0.5)
tags = {
  'CompanyName' => 'European Cabinets & Design Studios',
  'CompanyAddress' => "864 San Antonio Rd\nPalo Alto, CA 94303\n(650) 843-0901 · europeancabinets.com",
  'ProjectName' => 'Inessa - Kitchen', 'ProjectAddress' => "5236 Union Ave\nSan Jose, CA 95124", 'ProjectNumber' => 'CON 753912',
  'ClientName' => 'Inessa Davitian', 'Designer' => 'ECDS', 'Drafter' => 'UCON', 'CheckedBy' => ' ',
  'Issue' => 'SAMPLE', 'Revision' => '0.2', 'IssueDate' => '11.16.26',
  'Status' => 'SAMPLE - NOT FOR CONSTRUCTION',
  'StatusDesc' => 'Rough-in coordination by UCON Contemporary Interiors, CA Lic. #1058839. Not engineered; trades verify per code.',
  'Rev1' => '0.1', 'Rev1Desc' => 'Sample for ECDS', 'Rev1Date' => '11.16.26',
  'Rev2' => '0.2', 'Rev2Desc' => 'Required locations', 'Rev2Date' => '11.16.26'
}
pr = M.load_json(File.expand_path('~/dev/ucon-cabinet-engine/tools/mep/projects/inessa_kit_asis.json'))
pts = M.points([], pr)
zones_all = M.plumbing_zones(pts.select { |p| p['group'] }) + Array(pr['electrical_zones'])
EZ_IDS = Array(pr['electrical_zones']).flat_map { |z| z['ids'] }
blk = pr['blocking']
LV = pr['levels']; DU = pr['duct']
w1 = ->(p) { p['x'] && p['x'].abs < 1 && p['y'] < -951 }
w2 = ->(p) { p['x'] && p['y'].abs < 1 && p['x'] > 951 }
dg = ->(p) { p['along'] }
RED_C = DS::RED
LVC = [0x6A, 0x3D, 0x9A]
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
# KEY on the sheet (Andriy 2026-11-16): ID + item only, trade colour, red = flagged; the full schedule stays on M-601
DS.define_singleton_method(:key_list) do |x, y, w, rows|
  label('KEY - FULL LIST ON M-601', x, y, @l_sheet)
  line(x, y + 0.2, x + w, y + 0.2, @l_sheet, w: 1.0)
  yy = y + 0.27
  rows.each do |id, item, c|
    text(id, x, yy, @l_sheet, size: 6.5, font: self::MONO, c: c)
    text(item.to_s[0, 44], x + 0.42, yy, @l_sheet, size: 6.5, c: c == self::RED ? self::RED : self::INK2)
    yy += 0.165
  end
  yy
end
key_rows = lambda do |ps, zs, bs, extra = []|
  r = ps.map { |p| [p['id'], p['item'], p['flag'] ? DS::RED : DS::MEP_TRADE_C[p['sys']] || DS::INK] }
  zs.each { |z| r << [z['tag'] || 'PZ', (z['label'] || 'PLUMBING ZONE').sub(/ ZONE .*/, ' ZONE') + ': ' + (z['ids'] || []).join(' '), z['color'] || [0x1F, 0x5F, 0x9E]] }
  bs.each { |b| r << [b['id'], "2x6 blocking CL #{DS.in_q(b['cl'])} (D-501)", DS::MEP_TRADE_C['B']] }
  r + extra
end

questions = [
  ['CRITICAL - Soffit, shadow gap, wall-unit height', "Soffit 12\" over the wall units. With a 3/4\" shadow gap the top of the wall units must be 94 1/4\" AFF (ceiling 107\" assumed). As ordered the top is 95\" - no gap. GC: ceiling + soffit heights. Dealer: wall units lower, tall 8 plinth or height.", 'SOFFIT'],
  ['FC-A1 CRITICAL - Oven + cooktop models', 'Niche 10 clear 28 1/2" W x 29 1/4" H - a 30" oven needs about the same: no margin. A gas cooktop body ~4" under the top meets the rail at 32 1/4". Client: oven + cooktop models (approved pair) before the order.', 'OZ G1'],
  ['Hood + duct', 'Hood not specified: generic 28" insert in lift-up 20. Duct 6" min / 8" preferred, up through the cabinet into the soffit - per the hood CFM, never reduced. Over 400 CFM make-up air (CMC). GC: route + exterior cap.', 'M1 E4'],
  ['FC-M4 / FC-M7 Sink drain window', 'Sink not selected. LE90H00 lower drawer up to ~17": a usual 18" drain puts the trap in it. Required arm 20 1/2" - 22 3/4" AFF for a 9" bowl under a 2 cm slab. Client: sink model.', 'P2-P4'],
  ['FC-M3 Under-cabinet LED', 'CON: 2 drivers, 2 m cables. Driver 1 in sink base 5 (16 + 17), driver 2 in base 1 (13); receptacles E7 / E8 switched by S1 on the W1 backsplash; LV cable in the wall to each wall unit.', 'S1 E7 E8 LV'],
  ['FC-C4 Blocking + DW niche', 'GC: 2x6 B1 - B3 at 92 1/4" AFF (under the required wall-unit top), B4 backing in the diagonal soffit face, duct opening clear. DW niche 24" (610) - DW model; supplies through sink base 5.', 'B1-B4 E5']
]
notes = [
  'SAMPLE: REQUIRED rough-in locations for the ordered cabinets; TYPICAL generic appliances where none is specified (30" oven, 28" hood insert, 36" freestanding fridge, 24" DW). NOT FOR CONSTRUCTION.',
  'Cabinets: Stosa CON 753912 rev 1 + ECDS A.01 - A.05 on the measured walls W1 2578 / diagonal 53" / W2 3207. Soffit 12" over the kitchen; ceiling 107" assumed.',
  'Scope: rough-ins inside / behind the cabinets, appliance connections, LED feeds, blocking, duct path through the cabinets. Countertop receptacles, lighting, duct sizing - by others.',
  'At cabinet install: capped stubs only, test lines cut; valves by the plumber after the cabinets are set.',
  'Senior review 11.16.26: OPEN soffit / shadow gap, FC-A1 oven + cooktop, hood duct + make-up air, FC-M4 / M7, FC-M3, FC-C4. CLOSED: gas valve accessible in niche 10.'
]

outl = ->(a0, a1, z0, z1, lab) { { a0: a0, a1: a1, z0: z0, z1: z1, label: lab } }
lev = [[LV['wall_top_required'], 'WALL TOP REQ.'], [LV['soffit_bottom'], 'SOFFIT'], [LV['ceiling'], 'CEILING (ASSUMED)']]
soff = ->(a0, a1) { [outl.(a0, a1, LV['soffit_bottom'], LV['ceiling'], 'SOFFIT 12" (BY GC)'), outl.(a0, a1, LV['wall_top_required'], LV['soffit_bottom'], nil)] }
gap_note = "! WALL UNITS TOP 94 1/4\" AFF REQUIRED\n= SOFFIT 95\" - SHADOW GAP 3/4\"\nAS ORDERED 95\": NO GAP\nCEILING 107\" ASSUMED - VERIFY"
cell_w1 = { scene: 'M W1', axis: :y, depth: 0, a0: -5000, a1: -951.8, zmax: 2717, scale: 1.0 / 24, view_key: :half, top_from: 930,
            pts: pts.select(&w1), zones: [], blocks: blk.select { |b| b['wall'] == 'W1' }, levels: lev,
            ref: { at: -951.8, text: 'W1 / diagonal corner' }, blk_note_at: [-4250, 2000],
            blk_tail: 'TOP ROW ONLY (STOSA WALL UNITS 340 DEEP); EXTEND TO THE NEXT STUD AT THE OPEN END',
            notes: [[gap_note, -4250, 1300]],
            routes: [{ pts: pr['led']['route_w1'], c: LVC, label: 'LV CL2 FROM DRIVER 2', at: 1 }],
            outlines: [outl.(-3466, -2816, 0, 2410, 'TALL 8'), outl.(-2766, -1861, 0, 1781, 'FRIDGE 36" (TYPICAL)'), outl.(-2816, -1851, 1810, 2412, 'LIFT-UP 12'),
                       outl.(-1852, -1355, 80, 890, 'BASE 1'), outl.(-1852, -1152, 1450, 2410, 'WALL 13')] + soff.(-3530, -951.8) }
cell_w2 = { scene: 'M W2', axis: :x, depth: 0, a0: 600, a1: 4300, zmax: 2717, scale: 1.0 / 24, view_key: :half, top_from: 930,
            pts: pts.select(&w2), zones: zones_all.select { |z| z['group'] || z['id'] == 'EZ1' }, blocks: blk.select { |b| b['wall'] == 'W2' }, levels: lev,
            ref: { at: 951.8, text: 'W2 / diagonal corner' }, blk_note_at: [2590, 2180],
            blk_tail: 'TOP ROW ONLY; B3 ENDS AT THE RETURN WALL',
            notes: [["! DRAIN ARM 20 1/2\" - 22 3/4\" AFF\nUSUAL 18\" PUTS THE TRAP IN THE\nLOWER DRAWER OF LE90H00 (FC-M4)\nSINK MODEL TO CONFIRM (FC-M7)", 2590, 1150],
                    [gap_note, 2590, 1650]],
            routes: [{ pts: pr['led']['route_w2'], c: LVC, label: 'LV CL2 FROM DRIVER 1', at: 1 }, { pts: pr['led']['route_w2b'], c: LVC, label: nil }],
            outlines: [outl.(1237, 1290, 80, 890, nil), outl.(1290, 2140, 80, 890, 'BASE 4'), outl.(2140, 3040, 80, 890, 'SINK BASE 5'),
                       outl.(3040, 3650, 0, 890, 'DW 24" (610) ?'), outl.(3650, 4100, 80, 890, 'BASE 6'), outl.(1137, 1837, 1450, 2410, 'WALL 16'),
                       outl.(3352, 4052, 1450, 2410, 'WALL 17'), outl.(2005, 3175, 914, 2335, nil), outl.(2190, 2990, 522, 577, nil)] + soff.(951.8, 4158.6) }
dr = ->(d) { [[DU['along'] - d / 2, DU['z0']], [DU['along'] - d / 2, DU['z1']], [DU['along'] + d / 2, DU['z1']], [DU['along'] + d / 2, DU['z0']], [DU['along'] - d / 2, DU['z0']]] }
cell_d = { scene: 'M D', axis: :x, depth: 0, frame: { o: [0.0, -951.8], u: [S, S] }, a0: -1900, a1: 1346, zmax: 2717, scale: 1.0 / 24, view_key: :half, top_from: 930,
           pts: pts.select(&dg), zones: zones_all.select { |z| z['id'] == 'OZ' }, blocks: blk.select { |b| b['wall'] == 'D' }, levels: lev,
           ref: { at: 0, text: 'W1 end of the diagonal' }, blk_note_at: [-1000, 2550],
           blk_tail: 'BACKING IN THE SOFFIT FACE - GC FRAMING; KEEP THE DUCT OPENING CLEAR',
           notes: [["! M1 HOOD DUCT 6\" MIN / 8\" PREFERRED\nUP THROUGH LIFT-UP 20 INTO THE SOFFIT\nSIZE PER THE HOOD CFM - VERIFY ON SITE\n> 400 CFM: MAKE-UP AIR (CMC)", -1000, 1900],
                   ["! NICHE 10 CLEAR 28 1/2\" x 29 1/4\"\n30\" OVEN: NO MARGIN; COOKTOP BODY\nVS RAIL AT 32 1/4\" - MODELS REQUIRED", -1000, 1150],
                   ["G1 GAS + SHUTOFF IN THE NICHE, RIGHT\nREACHED BY SLIDING THE OVEN OUT", -1000, 450]],
           routes: [{ pts: dr.(DU['d6']), c: RED_C, label: nil }, { pts: dr.(DU['d8']), c: RED_C, label: 'DUCT 6" / 8"', at: 1 }],
           outlines: [outl.(230, 330, 80, 890, nil), outl.(330, 1092, 80, 890, nil), outl.(355, 1067, 80, 791, 'OVEN 30" (TYPICAL)'), outl.(1092, 1192, 80, 890, nil),
                      outl.(216, 1130, 1892, 2410, 'LIFT-UP 20'), outl.(317, 1029, 1894, 2054, 'HOOD INSERT 28" (TYPICAL)'), outl.(66, 216, 1892, 2410, nil), outl.(1130, 1280, 1892, 2410, nil)] + soff.(0, 1346) }

loc = lambda do |p|
  if (ez = Array(pr['electrical_zones']).find { |z| z['ids'].include?(p['id']) }) then "anywhere in #{ez['id']} (see #{{ 'EZ1' => 'M-202', 'OZ' => 'M-203' }[ez['id']]})"
  elsif p['along'] then "diagonal, #{DS.in_q(p['along'])} from its W1 end"
  elsif w1.(p) then "W1, #{DS.in_q(p['horiz_mm'])} from the W1 / diagonal corner"
  elsif w2.(p) then "W2, #{DS.in_q(p['horiz_mm'])} from the W2 / diagonal corner"
  else 'see note' end
end
rows = pts.map do |p|
  r = [p['id'], p['item'].to_s, p['req'].to_s, loc.(p), EZ_IDS.include?(p['id']) ? 'in zone' : DS.in_q(p['z']), p['status'], p['src'].to_s]
  p['flag'] ? r + [:red] : r
end
rows << ['SOF', 'Soffit 12" + shadow gap 3/4"', "Top of the wall units, lift-ups and tall 8 = soffit bottom 95\" - 3/4\" = 94 1/4\" AFF. As ordered 95\": no gap - dealer to adjust. Ceiling 107\" ASSUMED.", 'over W1 / diagonal / W2', '94 1/4"', 'REQUIRED', 'site: soffit over the installed kitchen', :red]
blk.each { |b| rows << [b['id'], '2x6 blocking (see D-501)', b['item'] + '. Wall closed - GC to confirm in place.', "#{b['wall']}, along the wall units", DS.in_q(b['cl']), b['status'], b['src']] }
cols = [['ID', 0.45], ['ITEM', 2.1], ['REQUIRED', 4.9], ['LOCATION', 1.6], ['AFF', 0.6], ['STATUS', 1.1], ['SOURCE', 2.2]]

plan_dims = { groups: [
  { along: :y, at: 0, ref: -951.8, toward: [-3000, -2000], off: 0.55, zero: 'W1 / DIAG. CORNER',
    stops: [[-1502, 'LV3'], [-1604, 'E8'], [-1800, 'S1'], [-2163, 'E1'], [-2513, 'P1']] },
  { along: :x, at: 0, ref: 951.8, toward: [2500, 3000], off: 0.55, zero: 'W2 / DIAG. CORNER',
    stops: [[1487, 'LV1'], [2190, 'EZ1'], [2990, 'EZ1'], [2590, 'P2 SINK CL'], [3702, 'LV2']] }
], locate: [] }
plan_notes = [['! M1 DUCT 6" / 8" UP INTO THE SOFFIT - SEE M-203', 2300, -1500], ['DASHED ORANGE = SWITCH LEG S1 -> E7 / E8', 2300, -1850],
              ['DASHED VIOLET = LV CABLE IN THE WALL', 2300, -2150]]
P0 = ->(x, y, z = 0) { Geom::Point3d.new(x / 25.4, y / 25.4, z / 25.4) }
dpt = ->(a, off) { [(a + off) * S, -951.8 + (a - off) * S] }
KEY = [['8', 313, -3141], ['REF', 370, -2313], ['1', 321, -1604], ['2', 321, -1284], ['9', *dpt.(280, 305)], ['10', *dpt.(711, 305)], ['11', *dpt.(1142, 305)],
       ['3', 1263, -306], ['4', 1715, -306], ['5', 2590, -306], ['DW', 3345, -306], ['6', 3875, -306], ['7', 4129, -306]].freeze
pp_of = ->(id) { p = pts.find { |q| q['id'] == id }; [p['x'], p['y']] }
plan_after = lambda do |vp|
  l = DS.send(:mep_layer)
  pt = ->(x, y) { vp.model_to_paper_point(P0.(x, y)) }
  # duct circles (Andriy): 6" and 8" on the hood CL
  cx, cy = dpt.(DU['along'], DU['depth'])
  c = pt.(cx, cy)
  [DU['d6'], DU['d8']].each { |d| r = pt.(cx + d / 2.0, cy).distance(c); DS.send(:mep_circle, c.x, c.y, 2 * r, l, 0.9, RED_C) }
  DS.send(:text, 'DUCT 6" / 8"', c.x + 0.2, c.y - 0.05, l, size: 6, font: DS::MONO, c: RED_C)
  # switch legs: dashed arcs S1 -> E8, S1 -> E7 (bulging into the room)
  s = pt.(*pp_of.('S1'))
  [['E8', 0.35], ['E7', 1.2]].each do |id, bulge|
    e = pt.(*pp_of.(id))
    mx = (s.x + e.x) / 2; my = (s.y + e.y) / 2; dx = e.x - s.x; dy = e.y - s.y; n = Math.sqrt(dx * dx + dy * dy)
    nx = -dy / n; ny = dx / n
    nx, ny = -nx, -ny if (pt.(2000, -2000).x - mx) * nx + (pt.(2000, -2000).y - my) * ny < 0
    q = (0..16).map do |i|
      t = i / 16.0; cxx = mx + nx * bulge; cyy = my + ny * bulge
      [(1 - t)**2 * s.x + 2 * (1 - t) * t * cxx + t**2 * e.x, (1 - t)**2 * s.y + 2 * (1 - t) * t * cyy + t**2 * e.y]
    end
    q.each_cons(2) { |(x0, y0), (x1, y1)| DS.send(:line, x0, y0, x1, y1, l, w: 0.6, c: DS::MEP_TRADE_C['E'], dash: true) }
  end
  # LV cables in the wall, drawn just off the wall face
  [[[60, -1604], [60, -1502]], [[2380, -60], [1487, -60]], [[2380, -60], [3702, -60]]].each do |a, b|
    u = pt.(*a); v = pt.(*b); DS.send(:line, u.x, u.y, v.x, v.y, l, w: 0.7, c: LVC, dash: true)
  end
end

DS.instance_eval do
  start([LOGO], tags)
  @index = []; @stops = []; @dims = 0; @connected = 0
  @mep_colors = true
  @notes = [
    'SAMPLE - illustration of the cabinet rough-in coordination service, prepared by UCON Contemporary Interiors (CA Lic. #1058839) for European Cabinets & Design Studios. Not for construction.',
    'Every point is where the rough-in is REQUIRED for the ordered cabinets. Where the appliance is not specified a TYPICAL generic unit is drawn and named - verify with its manual before rough-in.',
    'Cabinets: Stosa Metropolis / Evolution, CON 753912 rev 1; ECDS A.01 - A.05 (3/22/2026). Walls: W1 2578 and W2 3207 laser-measured, diagonal 53". Soffit 12" over the kitchen; ceiling 2717 (107") assumed.',
    'Plinth 80, carcass 890, top 930 (2 cm slab + edge). Wall units under the soffit with a 3/4" shadow gap: top 2393 (94 1/4") required. A-sheets in mm, M-sheets in inches.',
    'Colour = trade (see M-001); RED = conflict or to confirm. Questions on M-001; every point with its requirement and source on M-601; a short key on each sheet.',
    'Not engineered drawings: circuits, loads, pipe, gas and duct sizing by licensed trades per CEC / CPC / CMC. Locations are for cabinet coordination only.'
  ]
  @l_vp = @doc.layers.add('Views', false)
  @l_blk = @doc.layers.add('Blocking', false)
  @doc.layers.reorder(@l_blk, @doc.layers.index(@l_vp))
  @blk_under_view = true
  @l_mep = @doc.layers.add('MEP', false)
  r = self::ROW
  kx = self::WX + self::WW - 2.75; kw = 2.75

  legend_page('G-001')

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
  note_text("NUMBERS = STOSA CON 753912 LINE IDs\nDW NICHE 610 ? (ORDER 600) - VERIFY\nOVEN 30\" IN NICHE 10 = TYPICAL (NO SPEC)\nWALL UNITS + SOFFIT NOT SHOWN (CUT AT 1300)", q.x, q.y)
  view(self::WX, self::WY, self::WW, self::WH, 1, 'A-101', 'PLAN - CABINETS ON THE MEASURED WALLS', :half, placeholder: false)
  @index << ['A-101', 'PLAN - CABINETS']

  @mep_in = true
  @mep_scale = %(SCALE 1/2" = 1'-0" · DIMENSIONS IN INCHES)
  mep_page_legend_questions('M-001', questions, notes: notes)
  mep_page_plan(skp, 'M-101', 'KITCHEN - MEP PLAN', 'M Plan', [-400, 4500, -3600, 1000], pts, plan_notes, render: :vector, dims: plan_dims, after: plan_after)
  key_list(kx + 0.55, self::WY + 0.1, kw - 0.55, key_rows.(pts, zones_all, blk, [['M1', 'DUCT 6" / 8" - red circles', RED_C]]))
  cw = self::WW - kw - 0.1
  mep_page_elevations(skp, 'M-201', 'W1 - FRIDGE WALL', [[cell_w1, 'W1 - FRIDGE WALL', self::WX, self::WY, cw, self::WH]])
  key_list(kx, self::WY + 0.1, kw, key_rows.(cell_w1[:pts], [], cell_w1[:blocks], [['SOF', 'Soffit 12" - shadow gap 3/4"', RED_C]]))
  mep_page_elevations(skp, 'M-202', 'W2 - SINK WALL', [[cell_w2, 'W2 - SINK WALL', self::WX, self::WY, cw, self::WH]])
  key_list(kx, self::WY + 0.1, kw, key_rows.(cell_w2[:pts], cell_w2[:zones], cell_w2[:blocks], [['SOF', 'Soffit 12" - shadow gap 3/4"', RED_C]]))
  mep_page_elevations(skp, 'M-203', 'DIAGONAL - COOKTOP', [[cell_d, 'DIAGONAL - COOKTOP / OVEN NICHE / HOOD', self::WX, self::WY, cw, self::WH]])
  key_list(kx, self::WY + 0.1, kw, key_rows.(cell_d[:pts], cell_d[:zones], cell_d[:blocks], [['SOF', 'Soffit 12" - shadow gap 3/4"', RED_C]]))
  mep_table('POINT SCHEDULE', 'M-601', cols, rows, 'Locations from the wall corners named; heights to the centre above finished floor (tile). REQUIRED = derived from the ordered cabinets; TYPICAL = generic appliance (none specified) - verify with its manual. ' \
            'RED rows: to confirm. At cabinet install: capped stubs only, test lines cut.')
  mep_page_detail_blocking('D-501', off: 2.0, bottom: false)
  fill_legend(@index.size, '0.2')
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
FileUtils.cp(OUT.sub('.layout', '.pdf'), File.join(SRC, 'INESSA_KIT_MEP_Set_v0.2.pdf'))
snap = File.join(File.dirname(m.path), 'INESSA_KIT_MEP_at_Set_v0.2.skp')
FileUtils.cp(m.path, snap)
puts "snapshot: #{File.basename(snap)} #{File.size(snap)} b"
