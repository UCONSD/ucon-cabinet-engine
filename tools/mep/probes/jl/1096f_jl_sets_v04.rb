# UCON-MODEL: JL_KIT_MEP
# 1096f: CL-A-202 note line break (double quotes), IN-A-203 bar-end note off the units, RI-G-002 Q8 row one line.
# 1096e: audit v0.4 - bar end free (S wall corner 4394, no east wall), counter receptacles X6-X9 / I6 (data),
#   marks on the boxes (1097), CL question list, hood / sink notes, F3 tag on panel 24, ladder FOR INSTALLATION gate.
# 1096d: ladder texts shortened (S1 box, NEEDED / NOT ALLOWED overflow).
# 1096c: bigger status ladder (text 6.4-7 pt), NOT ALLOWED column wider; CL-A-202 niche note off the overall dim; model 1095e/f (bar tags, upper faces).
# 1096b: status_ladder overwrote the probe's MEP points (block closure on `pts`) -> local cpts; RI failed.
# 1096 (2026-12-13) - JEFFREY LIN v0.4, Andriy's review of v0.3: status ladder on every G-001; client set on our
#   boxes with finishes F1-F6 (CL-F-001 with samples, F-tags on the elevations), bar niche dimension, one 3D per
#   install zone (CL-A-301..303); plans show the windows (heads off on the plan scenes); rough-in elevations on our
#   boxes in pale lines; island feed zone IZ1 (RI-E-101); HVAC registers Q15 / CT8. Model scenes from 1095-1095d.
# 1091h: IN-A-101 centreline row in the aisle (was over the header), IN-A-201 notes apart.
# 1091g: audit 12.13 - one question register Q1-Q14, schedule overlaps, sink / microwave / DW / hood / anchoring questions, CT7, window + centreline row, chains close (panels), RI plans on our boxes, neutral sources, D-501 axis 3".
# 1091f: NKBA check = IN-Q-204 (the model table runs onto Q-203); fresh model snapshot.
# 1091e: engine fixes (table numbering, legend columns / notes); short titles; no plan key on RI; CL plan dims above the raster; set name in Project No.
# 1091d: tbl skips empty heads / cells (FormattedText refuses an empty string).
# 1091c: header(self::NTS) - engine constants are not in the probe's lexical scope.
# 1091b: status_tags through UCON::SheetTemplate (private on DrawingSet).
# 1091 (2026-12-13) - JEFFREY LIN v0.3 BY THE DRAWING-SET STANDARD v1.1: three sets in the ECDS white-label template.
#   CL (client / design, inches): cover + finishes + renders PENDING + colour plan / elevations / 3D + appliances + recommendations
#   IN (installation, mm): NKBA plan (our boxes, wall units dashed, ceiling height) + elevations + schedule + Q&A +
#      checks Q-101..Q-203 (our shell vs A-2.2 overlay, dealer vs A-2.2 overlay, NKBA) + Q-301 recommendations
#   RI (rough-in, inches): G-001 symbols + questions; E / P / M-Framing sheets (own discipline in colour, others pale grey);
#      M sheets carry blocking, duct and the cabinet critical zones CT1-CT6 + their table + D-501
# Status FOR REVIEW · S0 (status_tags). Font scale per set (fsz). READ ONLY for the model.
load File.expand_path('~/dev/ucon-cabinet-engine/tools/layout/mep_drawing_set.rb')
require 'json'
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_MEP.skp'
['M Plan', 'M W', 'M S', 'N Plan', 'N W', 'N S', 'N IW', 'N IE', 'C Plan', 'C W', 'C S', 'C ISO W', 'C ISO S', 'C ISO I'].each { |n| raise "scene missing: #{n}" unless m.pages[n] }
JL = File.expand_path('~/dev/jeffrey-lin-greenleaf')
OUTD = File.join(JL, '02_drawings_out')
OUT = { cl: File.join(OUTD, 'JL_CL_Set_v0.4.layout'), in: File.join(OUTD, 'JL_IN_Set_v0.4.layout'), ri: File.join(OUTD, 'JL_RI_Set_v0.4.layout') }
OUT.each_value do |o|
  (1..9).each do |k|
    src = [o, o.sub('.layout', '.pdf')]
    next unless src.any? { |f| File.exist?(f) }
    next if src.any? { |f| File.exist?(f.sub('_v0.4', "_v0.4_draft#{k}")) }
    src.each { |f| File.rename(f, f.sub('_v0.4', "_v0.4_draft#{k}")) if File.exist?(f) }
    break
  end
  raise "STOP: exists #{o}" if File.exist?(o)
end
LOGO = File.join(JL, '01_working/brand/ECDS_logo_mark.png')
LOGO_W = File.join(JL, '01_working/brand/ECDS_logo_wide.png')
Q101 = File.join(JL, '01_working/v0.3_build/q101_overlay.png')
Q201 = File.join(JL, '01_working/v0.3_build/q201_overlay.png')
B4 = File.join(JL, '01_working/v0.4_build')
[LOGO, LOGO_W, Q101, Q201].each { |f| raise "STOP: missing #{f}" unless File.exist?(f) }
LAY = JSON.parse(File.read(File.join(JL, '01_working/v0.1_build/layout_dealer_v0_1.json')))
SD = JSON.parse(File.read(File.join(JL, '01_working/v0.1_build/sheets_v02.json')))
S3 = JSON.parse(File.read(File.join(JL, '01_working/v0.4_build/sheets_v04.json')))
DS = UCON::DrawingSet
M = UCON::MEP
skp = m.path
red_rows = ->(rows) { rows.map { |r| r.last == 'red' ? r[0..-2] + [:red] : (r.last == ':red' ? r[0..-2] + [:red] : r) } }
base_tags = lambda do |code_pre|
  UCON::SheetTemplate.status_tags(:review, :s0).merge(
    'CompanyName' => 'European Cabinets & Design Studios',
    'CompanyAddress' => "864 San Antonio Rd\nPalo Alto, CA 94303\n(650) 843-0901 · europeancabinets.com",
    'ProjectName' => 'Jeffrey Lin - Kitchen', 'ProjectAddress' => "20683 Greenleaf Dr\nCupertino, CA 95014", 'ProjectNumber' => code_pre,
    'ClientName' => 'Jeffrey Lin', 'Designer' => 'ECDS', 'Drafter' => 'UCON', 'CheckedBy' => ' ',
    'Issue' => 'FOR REVIEW', 'Revision' => '0.4', 'IssueDate' => '12.13.26',
    'Rev1' => '0.1', 'Rev1Desc' => 'Test set', 'Rev1Date' => '12.12.26',
    'Rev2' => '0.2', 'Rev2Desc' => 'ECDS template', 'Rev2Date' => '12.12.26',
    'Rev3' => '0.3', 'Rev3Desc' => 'Standard v1.1, 3 sets', 'Rev3Date' => '12.13.26',
    'Rev4' => '0.4', 'Rev4Desc' => 'Boxes, finishes, 3D', 'Rev4Date' => '12.13.26')
end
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
  fs = fsz(7)
  w = lines.map(&:length).max * fs * 0.62 / 72 + 0.10
  h = lines.size * fs * 1.25 / 72 + 0.06
  @l_note = nil if @l_note && @l_note.document != @doc rescue nil
  @l_note ||= @doc.layers.add('Notes', false)
  rect(x - w / 2, y - 0.03, w, h, @l_note, fill: [255, 255, 255], stroke: red ? self::RED : nil, sw: 0.75)
  text(t, x, y, @l_note, size: 7, font: self::MONO, c: red ? self::RED : self::INK2, align: :center)
end
DS.define_singleton_method(:key_list) do |x, y, w, rows|
  label('KEY - FULL LIST IN THE POINT SCHEDULE', x, y, @l_sheet)
  line(x, y + 0.2, x + w, y + 0.2, @l_sheet, w: 1.0)
  yy = y + 0.27
  rows.each do |id, item, c|
    text(id, x, yy, @l_sheet, size: 6.5, font: self::MONO, c: c)
    nch = ((w - 0.42 * fk) / (fsz(6.5) * 0.52 / 72)).floor
    text(item.to_s[0, nch], x + 0.42 * fk, yy, @l_sheet, size: 6.5, c: c == self::RED ? self::RED : self::INK2)
    yy += 0.165 * fk
  end
  yy
end
LADDER = [
  [%w[DRAFT], 'DRAFT', 'Work in progress', '-', 'Any use'],
  [%w[INTERNAL QA], 'INTERNAL QA', 'Independent check before issue', 'Draft complete', 'Any use'],
  [%w[FOR REVIEW], 'FOR REVIEW', 'Showroom reviews and comments', 'QA passed', 'Pricing, order, building'],
  [['FOR CLIENT', 'APPROVAL'], 'FOR CLIENT APPROVAL', 'Client checks layout, finishes, appliances', 'Review comments closed', 'Ordering'],
  [%w[APPROVED 1.0], 'APPROVED 1.0', 'Design frozen by the client signature', 'Client signature', 'Ordering, rough-in'],
  [%w[FOR ROUGH-IN], 'FOR ROUGH-IN', 'Trades rough in E / P / M, blocking', 'S1 site check at framing', 'Ordering'],
  [%w[FOR ORDER], 'FOR ORDER', 'Factory order', 'S2 after drywall + APPROVED', '-'],
  [%w[FOR INSTALL.], 'FOR INSTALLATION', 'Installation set', 'Goods on site + S2', '-'],
  [%w[AS-BUILT 2.0], 'AS-BUILT 2.0', 'Record of the installed work', 'Installation complete', '-']
].freeze
DS.define_singleton_method(:poly) do |pts, layer, fill: nil, stroke: nil, sw: 0.75|
  path = Layout::Path.new(pts[0], pts[1])
  pts[2..].each { |q| path.append_point(q) }
  begin; path.close; rescue StandardError; path.append_point(pts[0]); end
  s = Layout::Style.new
  if stroke then s.stroked = true; s.stroke_width = sw; s.stroke_color = color(stroke) else s.stroked = false end
  if fill then s.solid_filled = true; s.fill_color = color(fill) else s.solid_filled = false end
  path.style = s
  add(path, layer)
end
# status ladder (standard v1.1 p. 1.2, Andriy 13.12): 9 steps, this set highlighted, S0/S1/S2 bar under the steps
# aligned to the gates, table below. Fixed sizes (a legend graphic, not drawing text).
DS.define_singleton_method(:status_ladder) do |x, y, w, cur, lev|
  teal = [13, 107, 115]; grey = [150, 150, 150]; light = [226, 226, 226]
  no_scale do
    label('ISSUE STATUS - WHERE THIS SET IS', x, y, @l_sheet)
    line(x, y + 0.2, x + w, y + 0.2, @l_sheet, w: 1.0)
    n = LADDER.size; gap = 0.03; cw = (w - gap * (n - 1)) / n; ch = 0.56; cy = y + 0.34; t = ch * 0.28
    LADDER.each_with_index do |(lines, *), k|
      cx = x + k * (cw + gap)
      cpts = [[cx, cy], [cx + cw - t, cy], [cx + cw, cy + ch / 2], [cx + cw - t, cy + ch], [cx, cy + ch]]
      cpts << [cx + t, cy + ch / 2] unless k.zero?
      fill = k < cur ? light : (k == cur ? teal : nil)
      poly(cpts.map { |a, b| Geom::Point2d.new(a, b) }, @l_sheet, fill: fill, stroke: k == cur ? teal : grey, sw: 0.6)
      ly = cy + ch / 2 - lines.size * 0.065 - 0.01
      lines.each do |ln|
        text(ln, cx + cw / 2 + (k.zero? ? 0 : t / 3), ly, @l_sheet, size: 6.5, bold: k == cur, c: k == cur ? [255, 255, 255] : [90, 90, 90], align: :center)
        ly += 0.125
      end
    end
    xc = x + cur * (cw + gap) + cw / 2
    poly([[xc, cy + ch + 0.03], [xc - 0.05, cy + ch + 0.12], [xc + 0.05, cy + ch + 0.12]].map { |a, b| Geom::Point2d.new(a, b) }, @l_sheet, fill: self::RED)
    text('THIS SET', xc, cy + ch + 0.12, @l_sheet, size: 7, bold: true, c: self::RED, align: :center)
    yl = cy + ch + 0.38; lh = 0.22
    [['S0  PER CDs, NOT FIELD VERIFIED', 0, 4], ['S1  FRAMING', 5, 5], ['S2  AFTER DRYWALL', 6, 8]].each_with_index do |(tx, a, b), k|
      xa = x + a * (cw + gap); xb = x + b * (cw + gap) + cw
      rect(xa, yl, xb - xa, lh, @l_sheet, stroke: k == lev ? teal : grey, sw: 0.6, fill: k == lev ? teal : nil)
      text(tx, xa + 0.05, yl + 0.04, @l_sheet, size: 6.2, bold: k == lev, c: k == lev ? [255, 255, 255] : [90, 90, 90])
    end
    text('S1 OPENS FOR ROUGH-IN, S2 OPENS FOR ORDER', x + w, yl + lh + 0.03, @l_sheet, size: 6, font: self::MONO, c: [110, 110, 110], align: :right)
    ty = yl + lh + 0.25
    cols = [['#', 0.2], ['STATUS', 1.3], ['WHAT IT MEANS', w * 0.29], ['NEEDED BEFORE', w * 0.235], ['NOT ALLOWED', 0]]
    cols[-1][1] = w - cols[0..-2].sum { |_, cwi| cwi }
    xs = cols.each_with_index.map { |_, i| x + cols[0, i].sum { |_, cwi| cwi } }
    cols.each_with_index { |(h, _), i| text(h, xs[i] + 0.03, ty, @l_sheet, size: 6, font: self::MONO, c: self::HEAD) }
    ty += 0.16
    line(x, ty, x + w, ty, @l_sheet, w: 0.6)
    rh = 0.19
    LADDER.each_with_index do |(_, nm, means, needs, nall), k|
      rect(x, ty, w, rh, @l_sheet, fill: [224, 241, 242]) if k == cur
      [(k + 1).to_s, nm, means, needs, nall].each_with_index do |v, i|
        text(v, xs[i] + 0.03, ty + 0.03, @l_sheet, size: 6.4, bold: k == cur && i == 1, c: i == 4 && v != '-' ? self::RED : self::INK)
      end
      ty += rh
      line(x, ty, x + w, ty, @l_sheet, w: 0.3, c: self::ROWLINE)
    end
    ty
  end
end
DS.define_singleton_method(:ftag) do |vp, p3, code|
  q = vp.model_to_paper_point(p3)
  @l_note = nil if @l_note && @l_note.document != @doc rescue nil
  @l_note ||= @doc.layers.add('Notes', false)
  no_scale do
    rect(q.x - 0.19, q.y - 0.1, 0.38, 0.22, @l_note, fill: [255, 255, 255], stroke: self::INK, sw: 0.6)
    text(code, q.x, q.y - 0.075, @l_note, size: 8.5, font: self::MONO, bold: true, align: :center)
  end
end
# simple table at (x, y): cols [[head, width_in]], rows [[cells..., :red?]]
DS.define_singleton_method(:tbl) do |x, y, cols, rows, rh: 0.36, size: 7|
  xs = cols.each_with_index.map { |_, i| x + cols[0, i].sum { |_, w| w } }
  wsum = cols.sum { |_, w| w }
  cols.each_with_index { |(h, _), i| text(h, xs[i] + 0.04, y, @l_sheet, size: 6.5, font: self::MONO, c: self::HEAD) unless h.to_s.empty? }
  y += 0.2 * fk
  line(x, y, x + wsum, y, @l_sheet, w: 1.0)
  rows.each do |r|
    ink = r.last == :red ? self::RED : self::INK_C
    r.each_with_index do |cell, i|
      next if cell.is_a?(Symbol) || i >= cols.size || cell.to_s.strip.empty?
      box_text(cell.to_s, xs[i] + 0.04, y + 0.03, cols[i][1] - 0.08, rh * fk - 0.04, @l_sheet, size: size, font: i.zero? ? self::MONO : self::SANS, c: ink)
    end
    y += rh * fk
    line(x, y, x + wsum, y, @l_sheet, w: 0.4, c: self::ROWLINE)
  end
  y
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
# critical zones (standard v1.1 p. 7): plan boxes (model mm) and elevation boxes (along, z)
CT_PLAN = [{ 'id' => 'CT1', 'x0' => -150, 'x1' => 650, 'y0' => 1676, 'y1' => 3200 },
           { 'id' => 'CT2', 'x0' => 2017, 'x1' => 2967, 'y0' => 0, 'y1' => 722 },
           { 'id' => 'CT3', 'x0' => 0, 'x1' => 650, 'y0' => 0, 'y1' => 7034 },
           { 'id' => 'CT5', 'x0' => 2967, 'x1' => 4185, 'y0' => 0, 'y1' => 366 },
           { 'id' => 'CT6', 'x0' => 1787, 'x1' => 3318, 'y0' => 1762, 'y1' => 4813 },
           { 'id' => 'CT7', 'x0' => 700, 'x1' => 1740, 'y0' => -160, 'y1' => 120 }]
CT_W = [{ 'id' => 'CT1', 'a0' => 1676, 'a1' => 3200, 'z0' => 1000, 'z1' => 2100 },
        { 'id' => 'CT3', 'a0' => 0, 'a1' => 7034, 'z0' => -40, 'z1' => 40 },
        { 'id' => 'CT4', 'a0' => 0, 'a1' => 7034, 'z0' => 2690, 'z1' => 2760 }]
CT_S = [{ 'id' => 'CT2', 'a0' => 2017, 'a1' => 2967, 'z0' => 0, 'z1' => 2160 },
        { 'id' => 'CT5', 'a0' => 2967, 'a1' => 4185, 'z0' => 1470, 'z1' => 2710 },
        { 'id' => 'CT7', 'a0' => 762, 'a1' => 1676, 'z0' => 0, 'z1' => 2032 }]
ct_in = ->(list, lo, hi) { list.select { |c| c['a1'] > lo && c['a0'] < hi }.map { |c| c.merge('a0' => [c['a0'], lo].max, 'a1' => [c['a1'], hi].min) } }
mk_w = lambda do |lo, hi, notes, outl_items, disc|
  { scene: 'M W', axis: :y, depth: 0, a0: lo, a1: hi, zmax: 2743, scale: 1.0 / 32, view_key: :three_eighths, top_from: 910,
    pts: pts.select { |p| onw.(p) && inr.(p['y'], lo, hi) },
    zones: zones_all.select { |z| (%w[EZ1 CZ OZ].include?(z['id']) || (z['group'] && z['y1'].to_f > 1)) && inr.((z['y0'].to_f + z['y1'].to_f) / 2, lo, hi) },
    blocks: [], levels: lev, ref: { at: 0, text: 'south wall face' }, notes: notes, routes: [],
    cts: disc == :m ? ct_in.(CT_W, lo, hi) : [],
    ducts: disc == :m && hi > 4000 ? [{ a: DU['along'], d: DU['d10'], z0: 2550, z1: 2743, label: 'M1 DUCT 10" UP' }] : [],
    outlines: outl_items.map { |i, lab| ow.(i, lab) } }
end
W1_NOTES = { e: [["! X1 X2 = A-3.1 42\" RECEPTACLES\nBEHIND TALL UNITS - DELETE / MOVE", 700, 2350]],
             p: [["! SINK 6: DRAIN ARM WINDOW 21 1/2\" - 22\" (9\" BOWL), P2 AT 21 3/4\"\n10\" WORKSTATION BOWL: NO WINDOW,\nTRAP IN THE LOWER DRAWER (FC-M4)\nSINK MODEL + DRAWER CUT-OUT", 3150, 1650]],
             m: [["CT1: WINDOW A06 CL +/-1/4\"\nOVER SINK 6 (AFTER R1)", 2440, 2350], ["! TALL 2 / 3: ANCHORING AT THE TOP\nTO STUDS / BLOCKING - Q12", 700, 1700]] }
W2_NOTES = { e: [["! X3 X4 = A-3.1 42\" RECEPTACLES\nBEHIND TALL UNIT 14 - DELETE / MOVE", 6700, 1950]],
             p: [["G1 GAS: ACCESSIBLE SHUT-OFF;\nBEHIND THE CABINET = ACCESS PANEL 6x9", 4450, 1250]],
             m: [["! HOOD 62 OFF THE COOKTOP CL (DEALER)\nBOTTOM 22 3/4\" OVER THE COUNTER - CHECK VAH MIN\nDUCT 10\" UP (M1); CFM TBD: >400 = MAKE-UP AIR\nHOOD BLOCKING PER VAH - Q11", 4450, 1150], ["! TALL 13 / 14: ANCHORING\nAT THE TOP - Q12", 6700, 1700]] }
W1_OUT = [[2, 'TALL 2'], [3, 'TALL 3'], [6, 'SINK BASE 6'], [7, 'DW 7'], [8, 'BASE 8']]
W2_OUT = [[9, 'COOKTOP BASE 9'], [10, 'BASE 10'], [11, 'BASE 11'], [13, 'OVEN COLUMN 13'], [14, 'TALL 14']]
mk_s = lambda do |disc|
  { scene: 'M S', axis: :x, depth: 0, a0: -60, a1: 4240, zmax: 2743, scale: 1.0 / 24, view_key: :half, top_from: 910,
    pts: pts.select(&ons), zones: zones_all.select { |z| z['id'] == 'EZ2' || (z['group'] && z['x1'].to_f > 1 && z['y1'].to_f.abs < 1) },
    blocks: blk.select { |b| b['wall'] == 'S' }, levels: lev, ref: { at: 0, text: 'west wall face' },
    blk_note_at: [1000, 2420], blk_tail: 'TOP ROW ONLY (WALL UNITS 366 DEEP), UNDER THE TOP PLATE; EXTEND EACH END TO THE NEXT STUD',
    cts: disc == :m ? CT_S : [],
    notes: { e: [["! SUB-ZERO CL3650UFD/S: E11 AT THE TOP RIGHT\n(75 1/2\"-82 1/2\" AFF); X5 (A-3.1, 18\") MOVE", 1000, 1250]],
             p: [["P5 ICE MAKER: BOX PER SUB-ZERO;\nOPENING 35 1/2\" x 83 3/4\" x 24\" (FC-A1)", 1000, 1250]],
             m: [["CT2: SUB-ZERO NICHE - FLOOR LEVEL,\nWALL FLAT + PLUMB 1/8\" IN 8 FT", 1000, 1250]] }[disc],
    routes: [{ pts: pr['led']['route_s'], c: LVC, label: 'LV CL2 (IF LIT)', at: 1, sys: 'L' }, { pts: pr['led']['route_s2'], c: LVC, label: nil, sys: 'L' }],
    outlines: [os.(19, 'FRIDGE (DEALER MODEL)'), os.(22, 'BASE 22'), os.(23, 'BAR SINK BASE 23'), os.(25, 'WALL 25'), os.(26, 'WALL 26')] }
end
loc = lambda do |p|
  if (ez = Array(pr['electrical_zones']).find { |z| z['ids'].include?(p['id']) }) then "anywhere in #{ez['id']}"
  elsif oni.(p) then "island, x #{DS.in_q(p['x'])} from the W wall, y #{DS.in_q(p['y'])} from the S wall"
  elsif onw.(p) then "W wall, #{DS.in_q(p['y'])} from the S wall face"
  elsif ons.(p) then "S wall, #{DS.in_q(p['x'])} from the W wall face"
  elsif p['sym'] == 'DUCT' then "plan: #{DS.in_q(p['x'])} off the W wall, #{DS.in_q(p['y'])} from the S wall"
  else 'see note' end
end
prow = ->(p) { r = [p['id'], p['item'].to_s, p['req'].to_s, loc.(p), EZ_IDS.include?(p['id']) ? 'in zone' : DS.in_q(p['z']), p['status'], p['src'].to_s.gsub(/UCON\s*/, '')]; p['flag'] ? r + [:red] : r }
cols_pt = [['ID', 0.45], ['ITEM', 2.1], ['REQUIRED', 4.9], ['LOCATION', 1.7], ['AFF', 0.6], ['STATUS', 1.0], ['SOURCE', 2.1]]
PLAN_DIMS = {
  e: { groups: [{ along: :y, at: 0, ref: 0, toward: [-1500, 3000], off: 0.55, zero: 'S WALL FACE', stops: [[1912, 'EZ1'], [2710, 'EZ1'], [4048, 'CZ'], [4860, 'CZ'], [5867, 'OZ'], [6365, 'OZ'], [4033, 'IZ1', 2422], [4476, 'IZ1', 2422]] },
                { along: :x, at: 0, ref: 0, toward: [2000, -1500], off: 0.55, zero: 'W WALL FACE', stops: [[2111, 'E11'], [3618, 'EZ2'], [4116, 'EZ2'], [2422, 'IZ1', 4033], [2572, 'IZ1', 4033]] }], locate: [] },
  p: { groups: [{ along: :y, at: 0, ref: 0, toward: [-1500, 3000], off: 0.55, zero: 'S WALL FACE', stops: [[2311, 'P2 SINK CL']] },
                { along: :x, at: 0, ref: 0, toward: [2000, -1500], off: 0.55, zero: 'W WALL FACE', stops: [[2416, 'P5'], [3867, 'P6 SINK CL']] }], locate: [] },
  m: { groups: [{ along: :y, at: 0, ref: 0, toward: [-1500, 3000], off: 0.55, zero: 'S WALL FACE', stops: [[4392, 'M1 HOOD CL'], [4454, 'COOKTOP CL']] }], locate: [] }
}
plan_after_m = lambda do |vp|
  l = DS.send(:mep_layer)
  pt = ->(x, y) { vp.model_to_paper_point(P0.(x, y)) }
  c = pt.(DU['depth'], DU['along'])
  r = pt.(DU['depth'] + DU['d10'] / 2.0, DU['along']).distance(c)
  DS.send(:mep_circle, c.x, c.y, 2 * r, l, 0.9, RED_C)
  DS.send(:text, 'DUCT 10"', c.x + 0.2, c.y - 0.05, l, size: 6, font: DS::MONO, c: RED_C)
end
# island feed zone IZ1 (Andriy 13.12): all island circuits up through the floor at the back of unit 34
plan_after_e = lambda do |vp|
  l = DS.send(:mep_layer)
  a = vp.model_to_paper_point(P0.(2422, 4033)); b = vp.model_to_paper_point(P0.(2572, 4476))
  DS.send(:rect, [a.x, b.x].min, [a.y, b.y].min, (b.x - a.x).abs, (b.y - a.y).abs, l, stroke: [178, 74, 26], sw: 1.2, dash: true)
  c = vp.model_to_paper_point(P0.(2497, 4254))
  DS.send(:text, 'IZ1', c.x, c.y - 0.06, l, size: 6.5, font: DS::MONO, c: [178, 74, 26], align: :center)
end
# A-sheet elevation (IN set): scene viewport, bubbles, a chain under it (overall dual), heights at the right
a_elev = lambda do |scene, zone, sc, pt3, a0, a1, z0, z1, items, chain, zl, right_a, toward_dn, toward_r, dims: true, render: :raster|
  zx, zy, zw, zh = zone
  vp = DS.send(:viewport, skp, scene, zx, zy, zw, zh, scale: sc, render: render)
  pa = vp.model_to_paper_point(pt3.(a0, z0)); pb = vp.model_to_paper_point(pt3.(a1, z1))
  w = (pb.x - pa.x).abs; h = (pb.y - pa.y).abs
  raise "STOP: #{scene} does not fit: #{w.round(2)} x #{h.round(2)} in #{zw.round(2)} x #{zh.round(2)}" if w > zw - 1.2 || h > zh - 1.0
  vp.transform!(Geom::Transformation2d.new([1, 0, 0, 1, zx + (zw - w) / 2 - [pa.x, pb.x].min - 0.3, zy + (zh - h) / 2 - [pa.y, pb.y].min - 0.25]))
  q1 = vp.model_to_paper_point(pt3.(a0, z0)); q2 = vp.model_to_paper_point(pt3.(a1, z1))
  vp.clip_mask = Layout::Rectangle.new(Geom::Bounds2d.new([q1.x, q2.x].min, [q1.y, q2.y].min, (q2.x - q1.x).abs, (q2.y - q1.y).abs))
  vp.render if vp.render_needed?
  taken = []
  items.each { |lab, a, z, red| DS.send(:bubble, vp.model_to_paper_point(pt3.(a, z)), lab.to_s, taken, red) }
  if dims
    r = DS::ROW * DS.fk
    chain.each_cons(2) { |u, v| DS.send(:dim_toward, vp, pt3.(u, 0), pt3.(v, 0), r, toward_dn.()) if (v - u).abs > 5 }
    DS.send(:dim_toward, vp, pt3.(chain.first, 0), pt3.(chain.last, 0), 2 * r, toward_dn.(), dual: true) if chain.size > 2
    zl.each_cons(2) { |u, v| DS.send(:dim_toward, vp, pt3.(right_a, u), pt3.(right_a, v), r, toward_r.()) }
  else
    DS.send(:dim_toward, vp, pt3.(chain.first, 0), pt3.(chain.last, 0), DS::ROW * DS.fk, toward_dn.()) if chain.size > 1
  end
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
qa_rows = S3['qreg'].map { |id, to, tx, st, rd| r = [id, to, tx, st]; rd == 'red' ? r + [:red] : r }
sched_rows = red_rows.(SD['sched']).map do |r|
  fx = S3['sched_fix'][r[0].to_s] or next r
  r = r.dup; r[3] = fx['3'] if fx['3']; r[2] = "#{r[2]} - #{fx['9']}" if fx['9']
  r.last == :red ? r : r + [:red]
end
check_rows = red_rows.(SD['checks'])
RESULT = {}

# common closing for every set: index, logo, status box, red S0 line on every page
finish_set = lambda do |set, out, rev_note|
  DS.instance_eval do
    fill_legend(@index.size, '0.4')
    @page = @legend_page
    lw = (self::WW - self::GUT) / 2
    status_ladder(self::WX + lw + self::GUT, self::WY + self::WH - 3.75, lw, 2, 0)
    w = (self::WW - self::GUT) / 2
    by = self::WY + 0.22 + 0.30 * @index.size + 0.45
    add(Layout::Image.new(LOGO_W, Geom::Bounds2d.new(self::WX, by, 3.4, 3.4 * 247 / 1425.0)), @l_sheet)
    by += 0.85
    rect(self::WX, by, w, 0.62, @l_sheet, stroke: self::RED, sw: 1.0)
    text('FOR REVIEW · S0 PER CDs - NOT FIELD VERIFIED', self::WX + w / 2, by + 0.08, @l_sheet, size: 11.5, bold: true, c: self::RED, align: :center)
    text(rev_note, self::WX + w / 2, by + 0.36, @l_sheet, size: 8, c: self::RED, align: :center)
    by += 0.85
    box_text("Prepared for European Cabinets & Design Studios. Installation and rough-in coordination: UCON Contemporary Interiors, CA Lic. #1058839.",
             self::WX, by, w, 0.6, @l_sheet, size: 8, c: self::INK2)
    @doc.pages.each do |pg|
      @page = pg
      no_scale { text('FOR REVIEW · S0 NOT FIELD VERIFIED', self::HX1, 0.62, @l_sheet, size: 9, bold: true, c: self::RED, align: :right) }
    end
    @log << "#{set}: #{@index.map(&:first).join(' ')}"
    finish(out)
    RESULT[set] = [@log.dup, @stops.dup, @dims, @connected]
  end
end

# =============================================================== CL - client / design (inches)
DS.instance_eval do
  start([LOGO], base_tags.('CLIENT SET'))
  @font_k = 1.6; @font_min = 12.0
  @index = []; @stops = []; @dims = 0; @connected = 0; @mep_in = true
  @notes = S3['cl_notes']
  @l_vp = @doc.layers.add('Views', false)
  @doc.layers.reorder(@l_dims, @doc.layers.length - 1)
  legend_page('CL-G-001')
  # renders: placeholders until the showroom sends them
  next_page('RENDERS'); header(self::NTS); sheet_code('CL-V-101')
  hw = (self::WW - self::GUT) / 2
  [0, 1].each do |i|
    x = self::WX + i * (hw + self::GUT)
    rect(x, self::WY, hw, self::WH - 0.7, @l_sheet, stroke: self::MINOR, sw: 0.5, fill: self::FILL, dash: true)
    no_scale { text("RENDER #{i + 1} BY SHOWROOM - PENDING", x + hw / 2, self::WY + (self::WH - 0.7) / 2 - 0.1, @l_sheet, size: 14, font: self::MONO, c: self::MINOR, align: :center) }
  end
  @index << ['CL-V-101', 'RENDERS (PENDING)']
  next_page('FINISH SCHEDULE'); header(self::NTS); sheet_code('CL-F-001')
  fcols = [['CODE', 0.8], ['SAMPLE', 1.35], ['WHERE', 3.75], ['FINISH (SHOWROOM MODEL 11/14)', 3.4], ['STATUS / DECIDES', 3.1]]
  fxs = fcols.each_with_index.map { |_, i| self::WX + fcols[0, i].sum { |_, w| w } }
  fw = fcols.sum { |_, w| w }
  fy = self::WY
  fcols.each_with_index { |(h, _), i| label(h, fxs[i] + 0.04, fy, @l_sheet) }
  fy += 0.24
  line(self::WX, fy, self::WX + fw, fy, @l_sheet, w: 1.0)
  frh = 0.78
  S3['finishes4'].each do |code, rgb, tex, where, fin, stt, red|
    ink = red == 'red' ? self::RED : self::INK
    text(code, fxs[0] + 0.06, fy + 0.1, @l_sheet, size: 9, font: self::MONO, bold: true)
    sx = fxs[1] + 0.06; sy = fy + 0.08; sww = 1.2; shh = frh - 0.16
    if tex
      add(Layout::Image.new(File.join(B4, tex), Geom::Bounds2d.new(sx, sy, sww, shh)), @l_sheet)
      rect(sx, sy, sww, shh, @l_sheet, stroke: self::INK, sw: 0.5)
    else
      rect(sx, sy, sww, shh, @l_sheet, fill: rgb, stroke: self::INK, sw: 0.5)
    end
    box_text(where, fxs[2] + 0.06, fy + 0.08, fcols[2][1] - 0.12, frh - 0.1, @l_sheet, size: 7)
    box_text(fin, fxs[3] + 0.06, fy + 0.08, fcols[3][1] - 0.12, frh - 0.1, @l_sheet, size: 7)
    box_text(stt, fxs[4] + 0.06, fy + 0.08, fcols[4][1] - 0.12, frh - 0.1, @l_sheet, size: 7, c: ink)
    fy += frh
    line(self::WX, fy, self::WX + fw, fy, @l_sheet, w: 0.4, c: self::ROWLINE)
  end
  box_text(S3['finish_note'], self::WX, fy + 0.12, fw, 0.6, @l_sheet, size: 7, c: self::INK2)
  @index << ['CL-F-001', 'FINISH SCHEDULE']
  # colour plan
  next_page('KITCHEN PLAN'); header(%(SCALE 3/8" = 1'-0")); sheet_code('CL-A-101')
  zx, zy, zw, zh = work_zone
  vp = viewport(skp, 'C Plan', zx, zy, zw, zh, scale: 1.0 / 32, render: :raster)
  a = vp.model_to_paper_point(P0.(-400, -500)); b = vp.model_to_paper_point(P0.(4600, 7400))
  vp.transform!(Geom::Transformation2d.new([1, 0, 0, 1, zx + (zw - (b.x - a.x).abs) / 2 - [a.x, b.x].min, zy + (zh - (b.y - a.y).abs) / 2 - [a.y, b.y].min]))
  vp.render if vp.render_needed?
  r = self::ROW * fk
  keep_d = @l_dims; @l_dims = @doc.layers.add('Dimensions (over views)', false)
  dim_toward(vp, P0.(0, 0), P0.(0, 7034), r, P0.(-3000, 3000))
  it = LAY['island_top']
  dim_toward(vp, P0.(620, 3300), P0.(it['x0'], 3300), r, P0.(1200, 0))
  dim_toward(vp, P0.(it['x0'], it['y1']), P0.(it['x1'], it['y1']), r, P0.(2500, 9000))
  dim_toward(vp, P0.(it['x1'], it['y0']), P0.(it['x1'], it['y1']), r, P0.(9000, 3000))
  dim_toward(vp, P0.(3400, 620), P0.(3400, it['y0']), r, P0.(9000, 1000))
  @l_dims = keep_d
  q = vp.model_to_paper_point(P0.(3900, 6400))
  note_text("CEILING HEIGHT 108\" (9'-0\")\nPLAN NORTH -> (WEST WALL AT THE TOP)", q.x - 0.4, q.y + 0.5)
  view(self::WX, self::WY, self::WW, self::WH, 1, 'CL-A-101', 'KITCHEN PLAN', :three_eighths, placeholder: false)
  @index << ['CL-A-101', 'KITCHEN PLAN']
  # colour elevations
  next_page('WEST WALL'); header(%(SCALE 3/8" = 1'-0")); sheet_code('CL-A-201')
  pw = ->(a, z) { P0.(0, a, z) }
  vcw = a_elev.('C W', work_zone, 1.0 / 32, pw, -100, 7134, -50, 2790, [], [0, 7034], [], 7134, -> { pw.(3500, -2000) }, -> { pw.(12000, 1400) }, dims: false)
  [['F2', 1100, 1800], ['F1', 2300, 520], ['F3', 3700, 900], ['F6', 2300, 40], ['SS', 4392, 2150], ['F2', 6400, 1800], ['F1', 5200, 520]].each { |cd, a, z| ftag(vcw, pw.(a, z), cd) }
  qd = vcw.model_to_paper_point(pw.(3080, 1500))
  note_text("! DISHWASHER FRONT: PANEL OR STAINLESS? (Q7)\nSINK + FAUCET MODELS TBD - NOT DRAWN (Q6)", qd.x, qd.y - 0.5)
  qh2 = vcw.model_to_paper_point(pw.(4392, 2500))
  note_text("! HOOD: HEIGHT + CFM TO CONFIRM (Q11, R2)", qh2.x + 1.6, qh2.y)
  view(self::WX, self::WY, self::WW, self::WH, 1, 'CL-A-201', 'WEST WALL - MAIN RUN', :three_eighths, placeholder: false)
  @index << ['CL-A-201', 'WEST WALL']
  next_page('SOUTH WALL - BAR'); header(%(SCALE 1/2" = 1'-0")); sheet_code('CL-A-202')
  ps = ->(a, z) { P0.(a, 0, z) }
  vcs = a_elev.('C S', work_zone, 1.0 / 24, ps, -100, 4450, -50, 2790, [], [], [], 4450, -> { ps.(2000, -2000) }, -> { ps.(-6000, 1400) }, dims: false)
  rr = self::ROW * fk
  # bar wall (Andriy 13.12, audit #1): the S wall from the dining opening jamb 1676 to the corner 4394 first, then the
  # elements; the bar end is free (no wall east of the bar - the stub at 4267-4394 turns south, away from the kitchen)
  [1676, 2017, 4185, 4394].each_cons(2) { |u, v| dim_toward(vcs, ps.(u, 0), ps.(v, 0), rr, ps.(2000, -2000)) }
  dim_toward(vcs, ps.(1676, 0), ps.(4394, 0), 2 * rr, ps.(2000, -2000))
  qnn = vcs.model_to_paper_point(ps.(2970, -1150))
  note_text("OVERALL = S WALL: DINING OPENING JAMB TO THE CORNER\nBAR END FREE - 209 [8 1/4\"] TO THE CORNER (Q4)", qnn.x + 1.2, qnn.y)
  [['F2', 2450, 2500], ['F4', 3270, 2050], ['F1', 3270, 520], ['F3', 3700, 900], ['SS', 2450, 1100], ['F6', 3270, 40], ['F3', 4196, 450], ['UX', 1880, 1500]].each { |cd, a, z| ftag(vcs, ps.(a, z), cd) }
  qf = vcs.model_to_paper_point(ps.(2500, 2300))
  note_text("! REFRIGERATOR SHOWN = SHOWROOM PLACEHOLDER;\nCLIENT: SUB-ZERO CL3650UFD/S (Q2)\nITEMS 16 / 17 WEST (RIGHT) OF IT NOT IDENTIFIED (Q3)", qf.x + 2.6, qf.y)
  view(self::WX, self::WY, self::WW, self::WH, 1, 'CL-A-202', 'SOUTH WALL - BAR & REFRIGERATOR', :half, placeholder: false)
  @index << ['CL-A-202', 'SOUTH WALL - BAR']
  [['CL-A-301', 'C ISO W', '3D - WEST WALL'], ['CL-A-302', 'C ISO S', '3D - BAR + REFRIGERATOR'], ['CL-A-303', 'C ISO I', '3D - ISLAND']].each do |cd, sc, ttl|
    next_page(ttl); header(self::NTS); sheet_code(cd)
    zx, zy, zw, zh = work_zone
    viewport(skp, sc, zx, zy, zw, zh, render: :raster)
    view(self::WX, self::WY, self::WW, self::WH, 1, cd, "#{ttl} (BOXES, FINISHES CL-F-001 - NOT A RENDER)", :nts, placeholder: false)
    @index << [cd, ttl]
  end
  mep_table('APPLIANCES', 'CL-A-601', [['APPLIANCE', 1.6], ['MODEL', 2.6], ['WHERE', 2.2], ['BY', 0.8], ['NOTE', 4.6]], red_rows.(S3['appliances']),
            'Appliances supplied by the client. RED = model or fit to confirm.', row_h: 0.42 * fk, size: 7)
  mep_table('OPEN QUESTIONS', 'CL-Q-201', [['#', 0.45], ['TO / TYPE', 1.4], ['QUESTION / ASSUMPTION', 8.8], ['STATUS', 0.9]], qa_rows,
            'The Q numbers on the client sheets refer to this list (same numbers in the installation and rough-in sets).', row_h: 0.5 * fk)
  mep_table('RECOMMENDATIONS', 'CL-Q-301', [['#', 0.5], ['FINDING', 3.6], ['OPTIONS', 5.2], ['DECIDES', 1.8]], red_rows.(S3['recs']),
            'Findings from comparing the showroom model with the architect\'s drawings and the NKBA planning guidelines. The house is not built yet: some can be solved on site, some in the cabinets.', row_h: 0.5 * fk, size: 7)
end
finish_set.(:cl, OUT[:cl], 'DESIGN INTENT FOR CLIENT REVIEW - NOT FOR ORDERING')

# =============================================================== IN - installation (mm)
DS.instance_eval do
  start([LOGO], base_tags.('INSTALLATION SET'))
  @font_k = 1.4; @font_min = 10.0
  @index = []; @stops = []; @dims = 0; @connected = 0; @mep_in = false
  @notes = S3['notes_in']
  @l_vp = @doc.layers.add('Views', false)
  @doc.layers.reorder(@l_dims, @doc.layers.length - 1)
  r = self::ROW * fk
  legend_page('IN-G-001')
  next_page('PLAN - CABINETS'); header(%(SCALE 3/8" = 1'-0" · DIMENSIONS IN MM)); sheet_code('IN-A-101')
  zx, zy, zw, zh = work_zone
  vp = viewport(skp, 'N Plan', zx, zy, zw, zh, scale: 1.0 / 32, render: :vector)
  a = vp.model_to_paper_point(P0.(-400, -500)); b = vp.model_to_paper_point(P0.(4600, 7400))
  vp.transform!(Geom::Transformation2d.new([1, 0, 0, 1, zx + (zw - (b.x - a.x).abs) / 2 - [a.x, b.x].min, zy + (zh - (b.y - a.y).abs) / 2 - [a.y, b.y].min]))
  vp.render if vp.render_needed?
  taken = []
  CABS.each do |c|
    next if %w[panel top_unit wall hood].include?(c['kind']) || c['item'] == 1 || c['item'] == 17
    bubble(vp.model_to_paper_point(P0.((c['x0'] + c['x1']) / 2, (c['y0'] + c['y1']) / 2)), c['item'].to_s, taken, %w[unknown fridge].include?(c['kind']))
  end
  wr = CABS.select { |c| c['run'] == 'W' }
  cuts.(wr, 'y0', 'y1').each_cons(2) { |u, v| dim_toward(vp, P0.(0, u), P0.(0, v), r, P0.(-3000, 3000)) if v - u > 5 }
  dim_toward(vp, P0.(0, 0), P0.(0, 7034), 2 * r, P0.(-3000, 3000), dual: true)
  # centrelines + window jambs: a row in the aisle, along the cabinet fronts (NKBA: centreline dimensions on one line)
  [0, 1676, 2311, 3200, 4454].each_cons(2) { |u, v| dim_toward(vp, P0.(660, u), P0.(660, v), r, P0.(3000, 3000)) }
  q3 = vp.model_to_paper_point(P0.(1150, 5300))
  note_text("AISLE ROW: FROM THE S WALL - A06 JAMB 1676,\nSINK CL 2311, A06 JAMB 3200, COOKTOP CL 4454\n(HOOD CL 4392)", q3.x, q3.y)
  qa6 = vp.model_to_paper_point(P0.(-330, 2438))
  note_text('A06', qa6.x, qa6.y - 0.1)
  qn = vp.model_to_paper_point(P0.(3900, -300))
  note_text("PLAN NORTH -> (WEST WALL AT THE TOP)", qn.x, qn.y)
  sr = CABS.select { |c| c['run'] == 'S' && !%w[wall top_unit].include?(c['kind']) && c['item'] != 17 }
  (cuts.(sr, 'x0', 'x1') + [762, 1676, 4394]).uniq.sort.each_cons(2) { |u, v| dim_toward(vp, P0.(u, 0), P0.(v, 0), r, P0.(2000, -3000)) if v - u > 5 }
  dim_toward(vp, P0.(2035, 700), P0.(2949, 700), r, P0.(2500, 3000), dual: true)
  it = LAY['island_top']
  dim_toward(vp, P0.(620, 3300), P0.(it['x0'], 3300), r, P0.(1200, 0), dual: true)
  dim_toward(vp, P0.(it['x0'], it['y1']), P0.(it['x1'], it['y1']), r, P0.(2500, 9000), dual: true)
  dim_toward(vp, P0.(it['x1'], it['y0']), P0.(it['x1'], it['y1']), r, P0.(9000, 3000), dual: true)
  dim_toward(vp, P0.(3400, 620), P0.(3400, it['y0']), r, P0.(9000, 1000), dual: true)
  q = vp.model_to_paper_point(P0.(3900, 6400))
  note_text("CEILING HEIGHT 2743 [108\"]\nNUMBERS = ITEMS (METRON LINES TBD)\nWALL UNITS DASHED (NKBA)", q.x, q.y)
  view(self::WX, self::WY, self::WW, self::WH, 1, 'IN-A-101', 'PLAN - CABINETS (NKBA, CUT UNDER THE CEILING)', :three_eighths, placeholder: false)
  @index << ['IN-A-101', 'PLAN - CABINETS']
  next_page('WEST WALL - MAIN RUN'); header(%(SCALE 3/8" = 1'-0" · DIMENSIONS IN MM)); sheet_code('IN-A-201')
  pw = ->(a, z) { P0.(0, a, z) }
  a_elev.('N W', work_zone, 1.0 / 32, pw, -100, 7134, -50, 2790, bubbles_of.('W', :y, zf_w), cuts.(CABS.select { |c| c['run'] == 'W' }, 'y0', 'y1'),
          [0, 80, 890, 910, 1118, 1487, 2032, 2420, 2710, 2743], 7134, -> { pw.(3500, -2000) }, -> { pw.(12000, 1400) }, render: :vector).tap do |v1|
    qh = v1.model_to_paper_point(pw.(4392, 1300))
    note_text("! HOOD BOX 1487-2792 RUNS ABOVE THE CEILING 2743;\nBOTTOM 1487 = 577 [22 3/4\"] OVER THE COUNTER - Q11", qh.x, qh.y)
    qw = v1.model_to_paper_point(pw.(2438, 1700))
    note_text("WINDOW A06 60\" x 36\"\nSILL 1118 [44\"], HEAD 2032 [80\"]", qw.x, qw.y)
    qs = v1.model_to_paper_point(pw.(400, 3150))
    note_text("! SOUTH END: DEALER FRONT OF 2 SPANS FILLER 1;\nFILLER TOP 2421 - CONFIRM (Q5)", qs.x + 0.9, qs.y)
  end
  view(self::WX, self::WY, self::WW, self::WH, 1, 'IN-A-201', 'WEST WALL - MAIN RUN (LOOKING WEST)', :three_eighths, placeholder: false)
  @index << ['IN-A-201', 'WEST WALL - MAIN RUN']
  next_page('ISLAND - ELEVATIONS'); header(%(SCALE 1/2" = 1'-0" · DIMENSIONS IN MM)); sheet_code('IN-A-202')
  zx, zy, zw, zh = work_zone
  hh = zh / 2
  it = LAY['island_top']
  ia = CABS.select { |c| c['run'] == 'I' }
  piw = ->(a, z) { P0.(1788, a, z) }; pie = ->(a, z) { P0.(3017, a, z) }
  wf = ia.select { |c| c['x0'] < 2000 || c['kind'] == 'panel' }; ef = ia.select { |c| c['x0'] > 2000 || c['kind'] == 'panel' }
  bi = ->(lst) { lst.map { |c| [c['item'], (c['y0'] + c['y1']) / 2, c['kind'] == 'panel' ? 960 : 450, false] } }
  a_elev.('N IW', [zx, zy, zw, hh], 1.0 / 24, piw, it['y0'] - 80, it['y1'] + 80, -50, 960, bi.(wf), cuts.(wf.reject { |c| c['kind'] == 'panel' }, 'y0', 'y1').reject(&:zero?),
          [0, 80, 890, 910], it['y0'] - 80, -> { piw.(3300, -2000) }, -> { piw.(-5000, 400) }, render: :vector)
  text('ISLAND - WEST FACE (WORK SIDE, LOOKING EAST)', zx, zy + 0.1, @l_sheet, size: 9, bold: true)
  a_elev.('N IE', [zx, zy + hh, zw, hh], 1.0 / 24, pie, it['y0'] - 80, it['y1'] + 80, -50, 960, bi.(ef), cuts.(ef.reject { |c| c['kind'] == 'panel' }, 'y0', 'y1').reject(&:zero?),
          [0, 80, 890, 910], it['y1'] + 80, -> { pie.(3300, -2000) }, -> { pie.(12000, 400) }, render: :vector)
  text('ISLAND - EAST FACE (SEATING SIDE, LOOKING WEST)', zx, zy + hh + 0.1, @l_sheet, size: 9, bold: true)
  view(self::WX, self::WY, self::WW, self::WH, 1, 'IN-A-202', 'ISLAND - WEST AND EAST FACES', :half, placeholder: false)
  @index << ['IN-A-202', 'ISLAND - ELEVATIONS']
  next_page('SOUTH WALL - BAR'); header(%(SCALE 1/2" = 1'-0" · DIMENSIONS IN MM)); sheet_code('IN-A-203')
  ps = ->(a, z) { P0.(a, 0, z) }
  sb = CABS.select { |c| c['run'] == 'S' && !%w[wall top_unit].include?(c['kind']) && c['item'] != 17 }
  vpa = a_elev.('N S', work_zone, 1.0 / 24, ps, -100, 4450, -50, 2790, bubbles_of.('S', :x, zf_s), (cuts.(sb, 'x0', 'x1') + [762, 1676, 4394]).uniq.sort,
                [0, 80, 890, 910, 1470, 2710, 2743], 4300, -> { ps.(2000, -2000) }, -> { ps.(-6000, 1400) }, render: :vector)
  dim_toward(vpa, ps.(1676, 0), ps.(4394, 0), 3 * r, ps.(2000, -2000), dual: true)
  qbe = vpa.model_to_paper_point(ps.(4750, 2550))
  note_text("! BAR END FREE:\n209 TO THE CORNER (Q4)", qbe.x, qbe.y)
  q = vpa.model_to_paper_point(ps.(1100, 1700))
  note_text("! OPENING 914 x 2160 (PANELS 18 / 21, TOP UNIT 20)\nSUB-ZERO CL3650UFD/S NEEDS 902 x 2127 x 610 (Q2)\nDEALER FRIDGE = PLACEHOLDER\nITEMS 16 / 17 NOT IDENTIFIED (Q3)", q.x, q.y)
  view(self::WX, self::WY, self::WW, self::WH, 1, 'IN-A-203', 'SOUTH WALL - BAR (LOOKING SOUTH)', :half, placeholder: false)
  @index << ['IN-A-203', 'SOUTH WALL - BAR & REFRIGERATOR']
  mep_table('CABINET SCHEDULE', 'IN-A-601', [['ITEM', 0.45], ['RUN', 0.9], ['DESCRIPTION', 2.6], ['W', 0.5], ['H', 0.5], ['D', 0.5], ['Z0', 0.45], ['CODE', 0.8], ['CLIENT APPLIANCE', 2.2], ['DEALER GROUP', 1.6]],
            sched_rows, 'W x H x D = bounding box in the dealer model, mm. CODE: the dealer\'s Metron code replaces "by dealer". RED = to confirm.', row_h: 0.28 * fk, size: 6.5)
  mep_table('OPEN QUESTIONS & ASSUMPTIONS', 'IN-A-701', [['#', 0.45], ['TO / TYPE', 1.2], ['QUESTION / ASSUMPTION', 9.0], ['STATUS', 0.9]], qa_rows,
            'Q1-Q8 sent to the showroom 12.12.26; Q9-Q15 new in v0.3 / v0.4. Answers go into the next version.', row_h: 0.5 * fk)
  # ---- Q-101 our shell vs A-2.2
  next_page('CHECK - SHELL vs A-2.2'); header(self::NTS); sheet_code('IN-Q-101')
  ih = self::WH - 0.2; iw = ih * 1650 / 2450.0
  add(Layout::Image.new(Q101, Geom::Bounds2d.new(self::WX, self::WY, iw, ih)), @l_sheet)
  tx = self::WX + iw + 0.3; tw = self::WW - iw - 0.3
  label('ARCHITECT DIMENSION vs OUR SHELL (mm, +/-3)', tx, self::WY, @l_sheet)
  y = tbl(tx, self::WY + 0.25, [['#', 0.3], ['A-2.2 / A-2.3', tw - 3.6], ['CD', 0.9], ['MODEL', 0.9], ['D', 0.45], ['', 1.05]], red_rows.(S3['q102']), rh: 0.36, size: 6.5)
  label('WALL TYPES', tx, y + 0.25, @l_sheet)
  y = tbl(tx, y + 0.5, [['WALL', 2.0], ['TYPE TAG', 1.4], ['DRAWN', tw - 5.1], ['MODEL', 0.6], ['', 1.1]], red_rows.(S3['walltypes']), rh: 0.4, size: 6.5)
  box_text('Overlay: A-2.2 at 300 dpi in grey, our shell walls red, windows blue. Red lies on the bold wall lines. Wall types not legible (the PDF text is in curves): 5" assumed from the drawn thickness - confirm with the architect.',
           tx, y + 0.2, tw, 0.8, @l_sheet, size: 7, c: self::INK2)
  @index << ['IN-Q-101', 'CHECK - SHELL vs A-2.2']
  # ---- Q-201 dealer vs A-2.2
  next_page('CHECK - MODEL vs A-2.2'); header(self::NTS); sheet_code('IN-Q-201')
  add(Layout::Image.new(Q201, Geom::Bounds2d.new(self::WX, self::WY, iw, ih)), @l_sheet)
  box_text("Overlay: A-2.2 in grey, the showroom model 11/14 in blue (dashed = wall units, hood, tops). Red labels = the main differences, full table on IN-Q-202.\n\nThe showroom model lines up with the architect's west and south walls exactly (its west wall = the 23'-6\" chain).",
           tx, self::WY, tw, 1.6, @l_sheet, size: 7.5, c: self::INK2)
  @index << ['IN-Q-201', 'CHECK - MODEL vs A-2.2']
  mep_table('CHECK TABLE - MODEL', 'IN-Q-202', [['#', 0.4], ['WHAT', 1.5], ['DEALER MODEL', 3.4], ['A-2.2 / SPEC', 2.6], ['DELTA mm', 1.0], ['NOTE', 3.0]], check_rows,
            'Positions in mm from the A-2.2 wall faces (X from the west wall, Y from the south wall). DELTA = dealer - A-2.2. RED = to resolve with the dealer before ordering.', row_h: 0.42 * fk)
  mep_table('CHECK - NKBA', 'IN-Q-204', [['NKBA', 0.6], ['GUIDELINE', 3.0], ['RECOMMENDED', 3.0], ['THIS KITCHEN', 2.6], ['RESULT', 2.8]], red_rows.(S3['nkba']),
            'NKBA Kitchen & Bathroom Planning Guidelines with Access Standards - recommendations, not code; code references to be checked against the current CRC / CMC. Values from the showroom model.', row_h: 0.42 * fk, size: 6.8)
  mep_table('RECOMMENDATIONS', 'IN-Q-301', [['#', 0.5], ['FINDING', 3.6], ['OPTIONS', 5.2], ['DECIDES', 1.8]], red_rows.(S3['recs']),
            'Option A = change on site (cheap before framing / drywall), option B = change in the cabinets.', row_h: 0.5 * fk, size: 7)
end
finish_set.(:in, OUT[:in], 'FOR THE SHOWROOM REVIEW - NOT FOR ORDERING OR INSTALLATION')

# =============================================================== RI - rough-in by discipline (inches)
DS.instance_eval do
  start([LOGO], base_tags.('ROUGH-IN SET'))
  @font_k = 1.25; @font_min = 9.0
  @index = []; @stops = []; @dims = 0; @connected = 0
  @mep_colors = true
  @notes = S3['notes_ri']
  @l_vp = @doc.layers.add('Views', false)
  @l_blk = @doc.layers.add('Blocking', false)
  @doc.layers.reorder(@l_blk, @doc.layers.index(@l_vp))
  @blk_under_view = true
  @l_mep = @doc.layers.add('MEP', false)
  @doc.layers.reorder(@l_dims, @doc.layers.length - 1)
  kx = self::WX + self::WW - 2.75; kw = 2.75
  cw = self::WW - kw - 0.1
  legend_page('RI-G-001')
  @mep_in = true
  @mep_scale = %(SCALE 3/8" = 1'-0" · DIMENSIONS IN INCHES)
  mep_page_legend_questions('RI-G-002', S3['mepq'], notes: ['Sheets by trade: E = electrical, P = plumbing + gas, M = mechanical (hood duct) + framing (blocking, critical zones). The other trades stay pale grey on each sheet.',
                                                             'At cabinet install: capped stubs only, test lines cut; valves by the plumber after the cabinets are set.',
                                                             'Status S0: per the architect\'s CDs and the showroom model, not field verified.'])
  { e: ['E', 'ELECTRICAL'], p: ['P', 'PLUMBING + GAS'], m: ['M', 'MECH / FRAMING'] }.each do |d, (pre, name)|
    @mep_disc = self::MEP_DISC[d]
    on = ->(p) { @mep_disc.include?(p['sys']) }
    @mep_scale = %(SCALE 3/8" = 1'-0" · DIMENSIONS IN INCHES)
    pnotes = { e: [["IZ1 = ISLAND FEED ZONE: ALL ISLAND CIRCUITS\nUP THROUGH THE FLOOR, BACK OF UNIT 34\nRAISED WOOD SUB-FLOOR (S-1): HOLES CLEAR\nOF JOISTS - VERIFY FROM THE CRAWL SPACE\nI1-I5: RI-E-601 (Q9)", 3950, 5900]],
               p: [['ISLAND: NO PLUMBING', 3800, 3300]],
               m: [['! M1 DUCT 10" UP THROUGH THE CEILING', 2700, 6200],
                   ["! HVAC: NO MECHANICAL PLAN IN THE SET\nLOCATE FLOOR / TOE-KICK REGISTERS\nBEFORE ROUGH-IN - NONE UNDER CABINETS\n(Q15, CT8)", 3950, 2600]] }[d]
    mep_page_plan(skp, "RI-#{pre}-101", "#{name} - PLAN", 'N Plan', [-400, 4600, -500, 7300], pts, pnotes, render: :vector, dims: PLAN_DIMS[d],
                  after: { m: plan_after_m, e: plan_after_e }[d], scale: 1.0 / 32, view_key: :three_eighths, cts: d == :m ? CT_PLAN : [])
    c1 = mk_w.(-100, 3999, W1_NOTES[d], W1_OUT, d)
    mep_page_elevations(skp, "RI-#{pre}-201", "#{name} - W SOUTH", [[c1, "W - SINK / DW (LOOKING WEST)", self::WX, self::WY, cw, self::WH]])
    key_list(kx, self::WY + 0.1, kw, key_rows.(c1[:pts].select(&on), c1[:zones].select { |z| zone_on?(z) }, [], []))
    c2 = mk_w.(3700, 7134, W2_NOTES[d], W2_OUT, d)
    mep_page_elevations(skp, "RI-#{pre}-202", "#{name} - W NORTH", [[c2, "W - COOKTOP / HOOD / OVEN (LOOKING WEST)", self::WX, self::WY, cw, self::WH]])
    key_list(kx, self::WY + 0.1, kw, key_rows.(c2[:pts].select(&on), c2[:zones].select { |z| zone_on?(z) }, [], d == :m ? [['M1', 'DUCT 10" UP THROUGH THE CEILING', RED_C]] : []))
    @mep_scale = %(SCALE 1/2" = 1'-0" · DIMENSIONS IN INCHES)
    c3 = mk_s.(d)
    mep_page_elevations(skp, "RI-#{pre}-203", "#{name} - S BAR", [[c3, 'S - BAR + REFRIGERATOR (LOOKING SOUTH)', self::WX, self::WY, cw, self::WH]])
    key_list(kx, self::WY + 0.1, kw, key_rows.(c3[:pts].select(&on), c3[:zones].select { |z| zone_on?(z) }, d == :m ? c3[:blocks] : [], []))
    if d == :m
      mep_page_ct('RI-M-601', 'CRITICAL ZONES', S3['ct'], S3['ct_notes'])
      rows = blk.map { |b| [b['id'], '2x6 blocking (see RI-D-501)', b['item'].gsub(/UCON\s*/, '') + '. GC: in place before drywall.', 'S wall, behind wall units 25-26', DS.in_q(b['cl']), b['status'], b['src'].to_s.gsub(/UCON\s*/, '')] }
      rows << ['B2', 'Hood blocking (Vent-A-Hood JDH348)', 'Blocking behind the hood per the VAH mounting instructions - size / height TBD (Q11). GC: before drywall.', 'W wall, hood CL 173" from the S wall', 'TBD', 'DECISION', 'VAH manual (to get)', :red]
      rows << ['B3', 'Tall unit anchoring (2, 3, 13, 14)', 'Anchoring at the top into studs or blocking - installer to confirm stud positions; blocking by GC if no stud (Q12).', 'W wall, tall units', 'top', 'DECISION', 'standard practice', :red]
      rows += pts.select(&on).map(&prow)
      mep_table('MECH / FRAMING - POINTS', 'RI-M-602', cols_pt, rows, 'Blocking and duct. Critical zones: RI-M-601.', row_h: 0.46 * fk)
      @mep_disc = nil
      mep_page_detail_blocking('RI-D-501', off: 3.0, bottom: false)
    else
      mep_table("#{name} - POINTS", "RI-#{pre}-601", cols_pt, pts.select(&on).map(&prow),
                'Locations from the wall faces named; heights to the centre above the finished floor. RED rows: to confirm.', row_h: 0.46 * fk)
    end
  end
  @mep_disc = nil
end
finish_set.(:ri, OUT[:ri], 'FOR THE SHOWROOM REVIEW - NOT FOR ROUGH-IN (NEEDS S1)')

RESULT.each do |k, (log, stops, dims, conn)|
  puts "==== #{k}: dims #{dims}, connected #{conn}"
  puts log.last(6)
  puts "STOPS: #{stops.inspect}" unless stops.empty?
end
OUT.each_value { |o| [o, o.sub('.layout', '.pdf')].each { |f| puts "#{File.basename(f)}  #{File.exist?(f) ? File.size(f) : 'MISSING'} b" } }
require 'fileutils'
snap = File.join(File.dirname(m.path), 'JL_KIT_MEP_at_Set_v0.4.skp')
# a rebuild before the issue: the earlier snapshot becomes _draftN (deletes nothing)
if File.exist?(snap)
  k = (1..9).find { |i| !File.exist?(snap.sub('.skp', "_draft#{i}.skp")) }
  File.rename(snap, snap.sub('.skp', "_draft#{k}.skp"))
end
FileUtils.cp(m.path, snap)
puts "snapshot: #{File.basename(snap)} #{File.size(snap)} b"
