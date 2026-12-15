# UCON-MODEL: JL_KIT_MEP
# 1085c: dims layer on top (plan dims were under the opaque floor), notes moved, north MEP cell from 3700 (whole hood), client name short.
# 1085b: W wall split into two MEP sheets (M-201 south / M-202 north) at 3/8, bar M-203 - 1085 did not fit.
# 1085 (2026-12-12) - JEFFREY LIN KITCHEN SET v0.2 in the ECDS template (Inessa INESSA_94 = MEP sample v0.2 for ECDS):
# white-label title block (European Cabinets & Design Studios, DESIGNER ECDS, DRAFTER UCON, UCON licence line), ECDS logo,
# colour by trade, REQUIRED / TYPICAL points, KEY on every MEP sheet, D-501. Plus the install sheets (plan, check, elevations,
# schedule, questions). Status S0 PER CDs - NOT FIELD VERIFIED. READ ONLY for the model.
# Data: tools/mep/projects/jl_kit.json, 01_working/v0.1_build/layout_dealer_v0_1.json + sheets_v02.json.
load File.expand_path('~/dev/ucon-cabinet-engine/tools/layout/mep_drawing_set.rb')
require 'json'
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_MEP.skp'
['M Plan', 'M W', 'M S', 'A W', 'A S', 'A IW', 'A IE', 'M ISO'].each { |n| raise "scene missing: #{n}" unless m.pages[n] }
JL = File.expand_path('~/dev/jeffrey-lin-greenleaf')
OUT = File.join(JL, '02_drawings_out/JL_KIT_Set_v0.2.layout')
%w[draft1 draft2 draft3 draft4 draft5].each do |dn|
  src = [OUT, OUT.sub('.layout', '.pdf')]
  next if src.any? { |f| File.exist?(f.sub('_Set_v0.2', "_Set_v0.2_#{dn}")) }
  src.each { |f| File.rename(f, f.sub('_Set_v0.2', "_Set_v0.2_#{dn}")) if File.exist?(f) }
  break
end
raise "STOP: exists #{OUT}" if File.exist?(OUT)
LOGO = File.join(JL, '01_working/brand/ECDS_logo_mark.png')
LOGO_W = File.join(JL, '01_working/brand/ECDS_logo_wide.png')
[LOGO, LOGO_W].each { |f| raise "STOP: no logo #{f}" unless File.exist?(f) }
LAY = JSON.parse(File.read(File.join(JL, '01_working/v0.1_build/layout_dealer_v0_1.json')))
SD = JSON.parse(File.read(File.join(JL, '01_working/v0.1_build/sheets_v02.json')))
DS = UCON::DrawingSet
M = UCON::MEP
skp = m.path
tags = {
  'CompanyName' => 'European Cabinets & Design Studios',
  'CompanyAddress' => "864 San Antonio Rd\nPalo Alto, CA 94303\n(650) 843-0901 · europeancabinets.com",
  'ProjectName' => 'Jeffrey Lin - Kitchen', 'ProjectAddress' => "20683 Greenleaf Dr\nCupertino, CA 95014", 'ProjectNumber' => 'Metron order TBD',
  'ClientName' => 'Jeffrey Lin', 'Designer' => 'ECDS', 'Drafter' => 'UCON', 'CheckedBy' => ' ',
  'Issue' => 'FOR COORDINATION', 'Revision' => '0.2', 'IssueDate' => '12.12.26',
  'Status' => 'PER CDs - NOT FIELD VERIFIED',
  'StatusDesc' => 'S0. Coordination by UCON Contemporary Interiors, CA Lic. #1058839. Not engineered; trades verify per code.',
  'Rev1' => '0.1', 'Rev1Desc' => 'Test set', 'Rev1Date' => '12.12.26',
  'Rev2' => '0.2', 'Rev2Desc' => 'ECDS template', 'Rev2Date' => '12.12.26'
}
pr = M.load_json(File.expand_path('~/dev/ucon-cabinet-engine/tools/mep/projects/jl_kit.json'))
pts = M.points([], pr)
zones_all = M.plumbing_zones(pts.select { |p| p['group'] }) + Array(pr['electrical_zones'])
EZ_IDS = Array(pr['electrical_zones']).flat_map { |z| z['ids'] }
blk = pr['blocking']; LV = pr['levels']; DU = pr['duct']
onw = ->(p) { p['x'] && p['x'].abs < 1 && p['y'] > 1 }
ons = ->(p) { p['y'] && p['y'].abs < 1 && p['x'] > 1 }
oni = ->(p) { p['where'].to_s.include?('island') }
RED_C = DS::RED
LVC = [0x6A, 0x3D, 0x9A]
P0 = ->(x, y, z = 0) { Geom::Point3d.new(x / 25.4, y / 25.4, z / 25.4) }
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
CABS = LAY['cabinets']
cab = ->(i) { CABS.find { |c| c['item'] == i } }
lev = [[LV['top_units'], 'TOP UNITS'], [LV['ceiling'], 'CEILING 108"']]
outl = ->(a0, a1, z0, z1, lab) { { a0: a0, a1: a1, z0: z0, z1: z1, label: lab } }
ow = ->(i, lab) { c = cab.(i); outl.(c['y0'], c['y1'], c['z0'], [c['z1'], 2710].min, lab) }
os = ->(i, lab) { c = cab.(i); outl.(c['x0'], c['x1'], c['z0'], [c['z1'], 2710].min, lab) }
inr = ->(v, lo, hi) { v.to_f >= lo && v.to_f <= hi }
mk_w = lambda do |lo, hi, notes, outl_items|
  { scene: 'M W', axis: :y, depth: 0, a0: lo, a1: hi, zmax: 2743, scale: 1.0 / 32, view_key: :three_eighths, top_from: 910,
    pts: pts.select { |p| onw.(p) && inr.(p['y'], lo, hi) },
    zones: zones_all.select { |z| (%w[EZ1 CZ OZ].include?(z['id']) || (z['group'] && z['y1'].to_f > 1)) && inr.((z['y0'].to_f + z['y1'].to_f) / 2, lo, hi) },
    blocks: [], levels: lev, ref: { at: 0, text: 'south wall face' }, notes: notes, routes: [],
    outlines: outl_items.map { |i, lab| ow.(i, lab) } }
end
cell_w1 = mk_w.(-100, 3999, [["! SINK 6: DRAIN ARM 21 1/2\" - 22\" (9\" BOWL)\n10\" WORKSTATION BOWL: NO WINDOW,\nTRAP IN THE LOWER DRAWER (FC-M4)\nSINK MODEL + DRAWER CUT-OUT", 3150, 1650],
                                ["! X1 X2 = A-3.1 42\" RECEPTACLES\nBEHIND TALL UNITS - DELETE / MOVE", 700, 2350]],
                [[2, 'TALL 2'], [3, 'TALL 3'], [6, 'SINK BASE 6'], [7, 'DW 7'], [8, 'BASE 8']])
cell_w2 = mk_w.(3700, 7134, [["! X3 X4 = A-3.1 42\" RECEPTACLES\nBEHIND TALL UNIT 14 - DELETE / MOVE", 6700, 1950],
                               ["! HOOD 62 OFF THE COOKTOP CL (DEALER)\nBOTTOM 22 3/4\" OVER THE COUNTER - CHECK\nVAH / WOLF MIN; DUCT 10\" UP (M1)", 4450, 1150]],
                [[9, 'COOKTOP BASE 9'], [10, 'BASE 10'], [11, 'BASE 11'], [13, 'OVEN COLUMN 13'], [14, 'TALL 14']])
cell_s = { scene: 'M S', axis: :x, depth: 0, a0: -60, a1: 4240, zmax: 2743, scale: 1.0 / 24, view_key: :half, top_from: 910,
           pts: pts.select(&ons), zones: zones_all.select { |z| z['id'] == 'EZ2' || (z['group'] && z['x1'].to_f > 1 && z['y1'].to_f.abs < 1) },
           blocks: blk.select { |b| b['wall'] == 'S' }, levels: lev, ref: { at: 0, text: 'west wall face' },
           blk_note_at: [1000, 2420], blk_tail: 'TOP ROW ONLY (WALL UNITS 366 DEEP), UNDER THE TOP PLATE; EXTEND EACH END TO THE NEXT STUD',
           notes: [["! SUB-ZERO CL3650UFD/S: OPENING\n35 1/2\" x 83 3/4\" x 24\" - DEALER MODEL\nSHOWS 36\" x 85\" + DISPENSER (FC-A1)\nE11 AT THE TOP, X5 (A-3.1) MOVE", 1000, 1250]],
           routes: [{ pts: pr['led']['route_s'], c: LVC, label: 'LV CL2 (IF LIT)', at: 1 }, { pts: pr['led']['route_s2'], c: LVC, label: nil }],
           outlines: [os.(19, 'FRIDGE (DEALER MODEL)'), os.(22, 'BASE 22'), os.(23, 'BAR SINK BASE 23'), os.(25, 'WALL 25'), os.(26, 'WALL 26')] }
loc = lambda do |p|
  if (ez = Array(pr['electrical_zones']).find { |z| z['ids'].include?(p['id']) }) then "anywhere in #{ez['id']} (see #{{ 'EZ1' => 'M-201', 'CZ' => 'M-202', 'OZ' => 'M-202', 'EZ2' => 'M-203' }[ez['id']]})"
  elsif oni.(p) then "island, x #{DS.in_q(p['x'])} from the W wall, y #{DS.in_q(p['y'])} from the S wall"
  elsif onw.(p) then "W wall, #{DS.in_q(p['y'])} from the S wall face"
  elsif ons.(p) then "S wall, #{DS.in_q(p['x'])} from the W wall face"
  elsif p['sym'] == 'DUCT' then "plan: #{DS.in_q(p['x'])} off the W wall, #{DS.in_q(p['y'])} from the S wall"
  else 'see note' end
end
rows = pts.map do |p|
  r = [p['id'], p['item'].to_s, p['req'].to_s, loc.(p), EZ_IDS.include?(p['id']) ? 'in zone' : DS.in_q(p['z']), p['status'], p['src'].to_s]
  p['flag'] ? r + [:red] : r
end
blk.each { |b| rows << [b['id'], '2x6 blocking (see D-501)', b['item'] + '. GC: in place before drywall.', 'S wall, behind wall units 25-26', DS.in_q(b['cl']), b['status'], b['src']] }
cols = [['ID', 0.45], ['ITEM', 2.1], ['REQUIRED', 4.9], ['LOCATION', 1.7], ['AFF', 0.6], ['STATUS', 1.0], ['SOURCE', 2.1]]
plan_dims = { groups: [
  { along: :y, at: 0, ref: 0, toward: [-1500, 3000], off: 0.55, zero: 'S WALL FACE',
    stops: [[2311, 'P2 SINK CL'], [1912, 'EZ1'], [2710, 'EZ1'], [4048, 'CZ'], [4860, 'CZ'], [4392, 'M1 HOOD CL'], [5867, 'OZ'], [6365, 'OZ']] },
  { along: :x, at: 0, ref: 0, toward: [2000, -1500], off: 0.55, zero: 'W WALL FACE',
    stops: [[2111, 'E11'], [2416, 'P5'], [3618, 'EZ2'], [4116, 'EZ2'], [3867, 'P6 SINK CL']] }
], locate: [] }
plan_notes = [['! M1 DUCT 10" UP THROUGH THE CEILING - SEE M-202', 2700, 6200], ['ISLAND POINTS I1-I5: SEE M-601', 3800, 3300]]
plan_after = lambda do |vp|
  l = DS.send(:mep_layer)
  pt = ->(x, y) { vp.model_to_paper_point(P0.(x, y)) }
  c = pt.(DU['depth'], DU['along'])
  r = pt.(DU['depth'] + DU['d10'] / 2.0, DU['along']).distance(c)
  DS.send(:mep_circle, c.x, c.y, 2 * r, l, 0.9, RED_C)
  DS.send(:text, 'DUCT 10"', c.x + 0.2, c.y - 0.05, l, size: 6, font: DS::MONO, c: RED_C)
end
qa_rows = SD['qa'].map { |r| r.last == ':red' ? r[0..-2] + [:red] : r }
sched_rows = SD['sched'].map { |r| r.last == ':red' ? r[0..-2] + [:red] : r }
check_rows = SD['checks'].map { |r| r.last == ':red' ? r[0..-2] + [:red] : r }

# A-sheet elevation: scene viewport at a scale, centred on [a0..a1] x [z0..z1], item bubbles, a chain under it, heights at the right
a_elev = lambda do |scene, zone, sc, pt3, a0, a1, z0, z1, items, chain, zl, right_a, toward_dn, toward_r|
  zx, zy, zw, zh = zone
  vp = DS.send(:viewport, skp, scene, zx, zy, zw, zh, scale: sc, render: :raster)
  pa = vp.model_to_paper_point(pt3.(a0, z0)); pb = vp.model_to_paper_point(pt3.(a1, z1))
  w = (pb.x - pa.x).abs; h = (pb.y - pa.y).abs
  raise "STOP: #{scene} does not fit: #{w.round(2)} x #{h.round(2)} in #{zw.round(2)} x #{zh.round(2)}" if w > zw - 1.2 || h > zh - 1.0
  vp.transform!(Geom::Transformation2d.new([1, 0, 0, 1, zx + (zw - w) / 2 - [pa.x, pb.x].min - 0.3, zy + (zh - h) / 2 - [pa.y, pb.y].min - 0.25]))
  q1 = vp.model_to_paper_point(pt3.(a0, z0)); q2 = vp.model_to_paper_point(pt3.(a1, z1))
  vp.clip_mask = Layout::Rectangle.new(Geom::Bounds2d.new([q1.x, q2.x].min, [q1.y, q2.y].min, (q2.x - q1.x).abs, (q2.y - q1.y).abs))
  vp.render if vp.render_needed?
  taken = []
  items.each { |lab, a, z, red| DS.send(:bubble, vp.model_to_paper_point(pt3.(a, z)), lab.to_s, taken, red) }
  chain.each_cons(2) { |u, v| DS.send(:dim_toward, vp, pt3.(u, 0), pt3.(v, 0), DS::ROW, toward_dn.()) if (v - u).abs > 30 }
  DS.send(:dim_toward, vp, pt3.(chain.first, 0), pt3.(chain.last, 0), 2 * DS::ROW, toward_dn.()) if chain.size > 2
  zl.each_cons(2) { |u, v| DS.send(:dim_toward, vp, pt3.(right_a, u), pt3.(right_a, v), DS::ROW, toward_r.()) }
  vp
end
bubbles_of = lambda do |run, along, zf|
  CABS.select { |c| c['run'] == run || (run == 'W' && c['run'] == 'H') }.map do |c|
    a = along == :y ? (c['y0'] + c['y1']) / 2 : (c['x0'] + c['x1']) / 2
    z = c['kind'] == 'panel' || c['item'] == 1 ? 2620 : zf.(c)
    [c['item'], a, z, %w[unknown fridge].include?(c['kind'])]
  end
end
zf_w = ->(c) { { 'tall' => 1500, 'oven_col' => 1500, 'hood' => 1900 }[c['kind']] || 450 }
zf_s = ->(c) { { 'wall' => 2100, 'top_unit' => 2430, 'fridge' => 1100 }[c['kind']] || (c['item'] == 17 ? 2050 : 450) }
cuts = ->(list, k0, k1) { (list.flat_map { |c| [c[k0], c[k1]] } + [0.0]).map { |v| v.round }.uniq.sort.each_with_object([]) { |v, a| a << v if a.empty? || v - a[-1] > 3 } }

DS.instance_eval do
  start([LOGO], tags)
  @index = []; @stops = []; @dims = 0; @connected = 0
  @mep_colors = true
  @notes = SD['notes']
  @l_vp = @doc.layers.add('Views', false)
  @l_blk = @doc.layers.add('Blocking', false)
  @doc.layers.reorder(@l_blk, @doc.layers.index(@l_vp))
  @blk_under_view = true
  @l_mep = @doc.layers.add('MEP', false)
  @doc.layers.reorder(@l_dims, @doc.layers.length - 1)   # dims above the views: the shell floor is opaque in the plan
  r = self::ROW
  kx = self::WX + self::WW - 2.75; kw = 2.75
  legend_page('G-001')
  @mep_in = false
  # ---------------- A-101 plan
  next_page('PLAN - CABINETS'); header(%(SCALE 3/8" = 1'-0" · DIMENSIONS IN MM)); sheet_code('A-101')
  zx, zy, zw, zh = work_zone
  vp = viewport(skp, 'M Plan', zx, zy, zw, zh, scale: 1.0 / 32, render: :vector)
  a = vp.model_to_paper_point(P0.(-400, -500)); b = vp.model_to_paper_point(P0.(4600, 7400))
  vp.transform!(Geom::Transformation2d.new([1, 0, 0, 1, zx + (zw - (b.x - a.x).abs) / 2 - [a.x, b.x].min, zy + (zh - (b.y - a.y).abs) / 2 - [a.y, b.y].min]))
  vp.render if vp.render_needed?
  taken = []
  CABS.each do |c|
    next if %w[panel top_unit wall hood].include?(c['kind']) || c['item'] == 1 || c['item'] == 17
    bubble(vp.model_to_paper_point(P0.((c['x0'] + c['x1']) / 2, (c['y0'] + c['y1']) / 2)), c['item'].to_s, taken, %w[unknown fridge].include?(c['kind']))
  end
  wr = CABS.select { |c| c['run'] == 'W' }
  cuts.(wr, 'y0', 'y1').each_cons(2) { |u, v| dim_toward(vp, P0.(0, u), P0.(0, v), r, P0.(-3000, 3000)) if v - u > 30 }
  dim_toward(vp, P0.(0, 0), P0.(0, 7034), 2 * r, P0.(-3000, 3000))
  sr = CABS.select { |c| c['run'] == 'S' && !%w[wall top_unit].include?(c['kind']) && c['item'] != 17 }
  (cuts.(sr, 'x0', 'x1') + [762, 1676]).uniq.sort.each_cons(2) { |u, v| dim_toward(vp, P0.(u, 0), P0.(v, 0), r, P0.(2000, -3000)) if v - u > 30 }
  it = LAY['island_top']
  dim_toward(vp, P0.(620, 3300), P0.(it['x0'], 3300), r, P0.(1200, 0))
  dim_toward(vp, P0.(it['x0'], it['y1']), P0.(it['x1'], it['y1']), r, P0.(2500, 9000))
  dim_toward(vp, P0.(it['x1'], it['y0']), P0.(it['x1'], it['y1']), r, P0.(9000, 3000))
  dim_toward(vp, P0.(3400, 620), P0.(3400, it['y0']), r, P0.(9000, 1000))
  q = vp.model_to_paper_point(P0.(3800, 6300))
  note_text("NUMBERS = UCON ITEMS (METRON LINES TBD)\nDEALER MODEL ON THE A-2.2 WALLS - SEE A-102\nWALL UNITS 25-26 NOT SHOWN (CUT AT 1300)", q.x, q.y)
  view(self::WX, self::WY, self::WW, self::WH, 1, 'A-101', 'PLAN - CABINETS (DEALER MODEL ON THE A-2.2 WALLS)', :three_eighths, placeholder: false)
  @index << ['A-101', 'PLAN - CABINETS']
  mep_table('CHECK - DEALER MODEL vs A-2.2', 'A-102', [['#', 0.4], ['WHAT', 1.5], ['DEALER MODEL', 3.4], ['A-2.2 / SPEC', 2.6], ['DELTA mm', 1.0], ['NOTE', 3.0]], check_rows,
            'Positions in mm from the A-2.2 wall faces (X from the west wall, Y from the south wall). DELTA = dealer - A-2.2. RED = to resolve with the dealer before ordering.', row_h: 0.42)
  # ---------------- A-201 / A-202 / A-203 elevations
  next_page('WEST WALL - MAIN RUN'); header(%(SCALE 3/8" = 1'-0" · DIMENSIONS IN MM)); sheet_code('A-201')
  pw = ->(a, z) { P0.(0, a, z) }
  a_elev.('A W', work_zone, 1.0 / 32, pw, -100, 7134, -50, 2790, bubbles_of.('W', :y, zf_w), cuts.(CABS.select { |c| c['run'] == 'W' }, 'y0', 'y1'),
          [0, 80, 890, 910, 2420, 2710, 2743], 7134, -> { pw.(3500, -2000) }, -> { pw.(12000, 1400) })
  view(self::WX, self::WY, self::WW, self::WH, 1, 'A-201', 'WEST WALL - MAIN RUN (LOOKING WEST)', :three_eighths, placeholder: false)
  @index << ['A-201', 'WEST WALL - MAIN RUN']
  next_page('ISLAND - ELEVATIONS'); header(%(SCALE 1/2" = 1'-0" · DIMENSIONS IN MM)); sheet_code('A-202')
  zx, zy, zw, zh = work_zone
  hh = zh / 2
  it = LAY['island_top']
  ia = CABS.select { |c| c['run'] == 'I' }
  piw = ->(a, z) { P0.(1788, a, z) }; pie = ->(a, z) { P0.(3017, a, z) }
  wf = ia.select { |c| c['x0'] < 2000 || c['kind'] == 'panel' }; ef = ia.select { |c| c['x0'] > 2000 || c['kind'] == 'panel' }
  bi = ->(lst) { lst.map { |c| [c['item'], (c['y0'] + c['y1']) / 2, c['kind'] == 'panel' ? 960 : 450, false] } }
  a_elev.('A IW', [zx, zy, zw, hh], 1.0 / 24, piw, it['y0'] - 80, it['y1'] + 80, -50, 960, bi.(wf), cuts.(wf.reject { |c| c['kind'] == 'panel' }, 'y0', 'y1').reject(&:zero?),
          [0, 80, 890, 910], it['y0'] - 80, -> { piw.(3300, -2000) }, -> { piw.(-5000, 400) })
  text('ISLAND - WEST FACE (WORK SIDE, LOOKING EAST)', zx, zy + 0.1, @l_sheet, size: 9, bold: true)
  a_elev.('A IE', [zx, zy + hh, zw, hh], 1.0 / 24, pie, it['y0'] - 80, it['y1'] + 80, -50, 960, bi.(ef), cuts.(ef.reject { |c| c['kind'] == 'panel' }, 'y0', 'y1').reject(&:zero?),
          [0, 80, 890, 910], it['y1'] + 80, -> { pie.(3300, -2000) }, -> { pie.(12000, 400) })
  text('ISLAND - EAST FACE (SEATING SIDE, LOOKING WEST)', zx, zy + hh + 0.1, @l_sheet, size: 9, bold: true)
  view(self::WX, self::WY, self::WW, self::WH, 1, 'A-202', 'ISLAND - WEST AND EAST FACES', :half, placeholder: false)
  @index << ['A-202', 'ISLAND - ELEVATIONS']
  next_page('SOUTH WALL - BAR & REFRIGERATOR'); header(%(SCALE 1/2" = 1'-0" · DIMENSIONS IN MM)); sheet_code('A-203')
  ps = ->(a, z) { P0.(a, 0, z) }
  sb = CABS.select { |c| c['run'] == 'S' && !%w[wall top_unit].include?(c['kind']) && c['item'] != 17 }
  vpa = a_elev.('A S', work_zone, 1.0 / 24, ps, -100, 4300, -50, 2790, bubbles_of.('S', :x, zf_s), (cuts.(sb, 'x0', 'x1') + [762, 1676]).uniq.sort,
                [0, 80, 890, 910, 1470, 2710, 2743], 4300, -> { ps.(2000, -2000) }, -> { ps.(-6000, 1400) })
  q = vpa.model_to_paper_point(ps.(1100, 1700))
  note_text("! OPENING 914 x 2160 (PANELS 18 / 21, TOP UNIT 20)\nSUB-ZERO CL3650UFD/S NEEDS 902 x 2127 x 610\nDEALER FRIDGE = PLACEHOLDER WITH DISPENSER\nITEMS 16 / 17 NOT IDENTIFIED", q.x, q.y)
  view(self::WX, self::WY, self::WW, self::WH, 1, 'A-203', 'SOUTH WALL - BAR (LOOKING SOUTH)', :half, placeholder: false)
  @index << ['A-203', 'SOUTH WALL - BAR & REFRIGERATOR']
  mep_table('CABINET SCHEDULE', 'A-601', [['ITEM', 0.45], ['RUN', 0.9], ['DESCRIPTION', 2.6], ['W', 0.5], ['H', 0.5], ['D', 0.5], ['Z0', 0.45], ['CODE', 0.8], ['CLIENT APPLIANCE', 2.2], ['DEALER GROUP', 1.6]],
            sched_rows, 'W x H x D = bounding box in the dealer model, mm (H incl. the plinth for floor units, tall units incl. the top unit). CODE: the dealer\'s Metron code replaces "by dealer". RED = to confirm.', row_h: 0.28, size: 6.5)
  mep_table('OPEN QUESTIONS & ASSUMPTIONS', 'A-701', [['#', 0.45], ['TO / TYPE', 1.2], ['QUESTION / ASSUMPTION', 9.0], ['STATUS', 0.9]], qa_rows,
            'Answers go into v0.3. Email to Robert: draft in the UCON report, not sent.', row_h: 0.5)
  # ---------------- MEP
  @mep_in = true
  @mep_scale = %(SCALE 3/8" = 1'-0" · DIMENSIONS IN INCHES)
  mep_page_legend_questions('M-001', SD['mepq'], notes: ['REQUIRED = derived from the dealer cabinets + the client\'s appliances; TYPICAL = model not given - verify with its manual.',
                                                          'At cabinet install: capped stubs only, test lines cut; valves by the plumber after the cabinets are set.',
                                                          'Senior review 12.12.26: OPEN FC-A1 fridge, FC-M4 / M7 sink 6, FC-C1 cooktop, hood + duct, FC-M3, FC-C4. Status S0: per CDs, not field verified.'])
  mep_page_plan(skp, 'M-101', 'KITCHEN - MEP PLAN', 'M Plan', [-400, 4600, -500, 7300], pts, plan_notes, render: :vector, dims: plan_dims, after: plan_after, scale: 1.0 / 32, view_key: :three_eighths)
  key_list(kx + 0.55, self::WY + 0.1, kw - 0.55, key_rows.(pts, zones_all, blk, [['M1', 'DUCT 10" - red circle', RED_C]]))
  cw = self::WW - kw - 0.1
  mep_page_elevations(skp, 'M-201', 'W - MAIN RUN, SOUTH PART', [[cell_w1, 'W - SINK / DW (LOOKING WEST)', self::WX, self::WY, cw, self::WH]])
  key_list(kx, self::WY + 0.1, kw, key_rows.(cell_w1[:pts], cell_w1[:zones], [], []))
  mep_page_elevations(skp, 'M-202', 'W - MAIN RUN, NORTH PART', [[cell_w2, 'W - COOKTOP / HOOD / OVEN (LOOKING WEST)', self::WX, self::WY, cw, self::WH]])
  key_list(kx, self::WY + 0.1, kw, key_rows.(cell_w2[:pts], cell_w2[:zones], [], [['M1', 'DUCT 10" UP THROUGH THE CEILING', RED_C]]))
  @mep_scale = %(SCALE 1/2" = 1'-0" · DIMENSIONS IN INCHES)
  mep_page_elevations(skp, 'M-203', 'S - BAR + REFRIGERATOR', [[cell_s, 'S - BAR + REFRIGERATOR (LOOKING SOUTH)', self::WX, self::WY, cw, self::WH]])
  key_list(kx, self::WY + 0.1, kw, key_rows.(cell_s[:pts], cell_s[:zones], cell_s[:blocks], []))
  mep_table('POINT SCHEDULE', 'M-601', cols, rows, 'Locations from the wall faces named; heights to the centre above the finished floor. REQUIRED = derived from the dealer cabinets and the client\'s appliances; TYPICAL = model not given - verify with its manual. ' \
            'RED rows: to confirm. At cabinet install: capped stubs only, test lines cut.')
  mep_page_detail_blocking('D-501', off: 2.0, bottom: false)
  fill_legend(@index.size, '0.2')
  @page = @legend_page
  w = (self::WW - self::GUT) / 2
  by = self::WY + 0.22 + 0.30 * @index.size + 0.45
  add(Layout::Image.new(LOGO_W, Geom::Bounds2d.new(self::WX, by, 3.4, 3.4 * 247 / 1425.0)), @l_sheet)
  by += 0.85
  rect(self::WX, by, w, 0.62, @l_sheet, stroke: self::RED, sw: 1.0)
  text('PER CDs - NOT FIELD VERIFIED (S0)', self::WX + w / 2, by + 0.08, @l_sheet, size: 12, bold: true, c: self::RED, align: :center)
  text('FOR COORDINATION - NOT FOR ORDERING', self::WX + w / 2, by + 0.34, @l_sheet, size: 10, c: self::RED, align: :center)
  by += 0.85
  box_text("Cabinet installation and rough-in coordination prepared for European Cabinets & Design Studios by\nUCON Contemporary Interiors · European Cabinetry & Interior Systems Installation · CA Lic. #1058839 · ucon.us",
           self::WX, by, w, 0.6, @l_sheet, size: 8, c: self::INK2)
  @doc.pages.each do |pg|
    @page = pg
    text('PER CDs - NOT FIELD VERIFIED', self::HX1, 0.62, @l_sheet, size: 9, bold: true, c: self::RED, align: :right)
  end
  @log << "pages: #{@index.map(&:first).join(' ')}"
  finish(OUT)
end
puts DS.instance_variable_get(:@log)
stops = DS.instance_variable_get(:@stops)
puts "STOPS: #{stops.inspect}" unless stops.empty?
[OUT, OUT.sub('.layout', '.pdf')].each { |f| puts "#{File.basename(f)}  #{File.size(f)} b" }
require 'fileutils'
snap = File.join(File.dirname(m.path), 'JL_KIT_MEP_at_Set_v0.2.skp')
FileUtils.cp(m.path, snap) unless File.exist?(snap)
puts "snapshot: #{File.basename(snap)} #{File.size(snap)} b"
