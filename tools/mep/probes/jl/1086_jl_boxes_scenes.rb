# UCON-MODEL: JL_KIT_MEP
# 1086 - WRITES (adds only). Jeffrey Lin v0.3, standard v1.1:
#  1. 'JL BOXES (UCON)': our CAD-style boxes from the dealer bounding boxes (layout_dealer_v0_1.json) - carcass, plinth
#     recess, countertop slabs; fronts (doors / drawers) traced from the dealer's thin front parts when found.
#     Wall units, top units, hood = edges only on tag 'JL boxes wall' with a dashed line style (NKBA plan: wall cabinets
#     long broken lines, base cabinets solid).
#  2. Scenes: N Plan (NKBA plan, cut under the ceiling), N W, N S, N IW, N IE (install elevations, boxes, hidden line),
#     C Plan, C W, C S, C ISO (client set, dealer model in colour, shaded).
# The dealer model, the shell and the old scenes are not touched. Deletes nothing.
require 'json'
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
NEWS = ['N Plan', 'N W', 'N S', 'N IW', 'N IE', 'C Plan', 'C W', 'C S', 'C ISO']
NEWS.each { |n| raise "STOP: scene exists #{n}" if m.pages[n] }
raise 'STOP: boxes exist' if m.entities.grep(Sketchup::Group).any? { |g| g.name == 'JL BOXES (UCON)' }
JL = File.expand_path('~/dev/jeffrey-lin-greenleaf')
LAY = JSON.parse(File.read(File.join(JL, '01_working/v0.1_build/layout_dealer_v0_1.json')))
mm = ->(v) { v / 25.4 }
P = ->(x, y, z) { Geom::Point3d.new(mm.(x), mm.(y), mm.(z)) }
dg = m.entities.grep(Sketchup::Group).find { |g| g.name.start_with?('JL DEALER MODEL') } or raise 'STOP: no dealer group'
m.options['PageOptions']['ShowTransition'] = false

# front direction per run / bank: axis and sign of the front face
front_of = lambda do |c|
  case c['run']
  when 'W', 'H' then [:x, :max]
  when 'S' then [:y, :max]
  when 'I' then c['x0'] < 2000 && c['x1'] < 2500 ? [:x, :min] : [:x, :max]
  end
end

# dealer fronts: thin leaf parts at the front plane of each item (world mm)
def wb(ent, tr)
  bb = ent.bounds
  pts = (0..7).map { |i| bb.corner(i).transform(tr) }
  xs = pts.map { |p| p.x.to_mm }; ys = pts.map { |p| p.y.to_mm }; zs = pts.map { |p| p.z.to_mm }
  [xs.min, xs.max, ys.min, ys.max, zs.min, zs.max]
end

def leaves(ents, tr, depth, out)
  ents.each do |e|
    next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
    t2 = tr * e.transformation
    ch = (e.respond_to?(:definition) ? e.definition.entities : e.entities)
    kids = ch.select { |k| k.is_a?(Sketchup::Group) || k.is_a?(Sketchup::ComponentInstance) }
    if kids.empty? || depth >= 4 then out << wb(e, tr) else out << wb(e, tr); leaves(ch, t2, depth + 1, out) end
  end
end

items = {}
dg.entities.each { |e| (it = e.get_attribute('UCON_JL', 'item')) && (items[it] ||= []) << e }
fronts = {}
LAY['cabinets'].each do |c|
  fc = front_of.(c)
  next unless fc
  ax, sd = fc
  fp = ax == :x ? (sd == :max ? c['x1'] : c['x0']) : c['y1']
  boxes = []
  Array(items[c['item']]).each do |e|
    t = dg.transformation * e.transformation
    ch = e.respond_to?(:definition) ? e.definition.entities : e.entities
    leaves(ch, t, 0, boxes)
  end
  rects = boxes.filter_map do |x0, x1, y0, y1, z0, z1|
    th = ax == :x ? x1 - x0 : y1 - y0
    near = ax == :x ? [(x0 - fp).abs, (x1 - fp).abs].min : [(y0 - fp).abs, (y1 - fp).abs].min
    a0, a1 = ax == :x ? [y0, y1] : [x0, x1]
    next unless th.between?(8, 30) && near < 40 && (a1 - a0) > 120 && (z1 - z0) > 90
    [a0.round, a1.round, z0.round, z1.round]
  end.uniq
  # keep the outer rectangles only (a front may contain its own handle / profile parts)
  rects.reject! { |r| rects.any? { |q| q != r && q[0] <= r[0] + 2 && q[1] >= r[1] - 2 && q[2] <= r[2] + 2 && q[3] >= r[3] - 2 } }
  fronts[c['item']] = rects
end

m.start_operation('1086 JL boxes + scenes', true)
tb = m.layers['JL boxes base'] || m.layers.add('JL boxes base')
tw = m.layers['JL boxes wall'] || m.layers.add('JL boxes wall')
tt = m.layers['JL boxes top'] || m.layers.add('JL boxes top')
begin
  ls = m.line_styles['Dash'] || m.line_styles['Dashed'] || m.line_styles.to_a.find { |s| s.name =~ /dash/i }
  tw.line_style = ls if ls
  puts "wall tag line style: #{ls ? ls.name : 'none found'}"
rescue StandardError => e
  puts "line style: #{e.class} #{e.message}"
end
root = m.entities.add_group; root.name = 'JL BOXES (UCON)'
root.entities.add_cpoint(ORIGIN)
WALLK = %w[wall top_unit hood]
nf = 0
box = lambda do |ents, x0, x1, y0, y1, z0, z1, solid|
  pts = [P.(x0, y0, z0), P.(x1, y0, z0), P.(x1, y1, z0), P.(x0, y1, z0)]
  if solid
    f = ents.add_face(pts); f.reverse! if f.normal.z > 0; f.pushpull(-mm.(z1 - z0))
  else
    top = pts.map { |p| p.offset(Z_AXIS, mm.(z1 - z0)) }
    4.times { |i| ents.add_line(pts[i], pts[(i + 1) % 4]); ents.add_line(top[i], top[(i + 1) % 4]); ents.add_line(pts[i], top[i]) }
  end
end
LAY['cabinets'].each do |c|
  wallish = WALLK.include?(c['kind']) || c['item'] == 17
  g = root.entities.add_group; g.name = format('B%02d %s', c['item'], c['name'].to_s[0, 40]); g.layer = wallish ? tw : tb
  g.set_attribute('UCON_JL', 'item', c['item']); g.set_attribute('UCON_JL', 'kind', c['kind'])
  g.entities.add_cpoint(P.(c['x0'], c['y0'], c['z0']))
  x0, x1, y0, y1, z0, z1 = c.values_at('x0', 'x1', 'y0', 'y1', 'z0', 'z1').map(&:to_f)
  floor_unit = z0 < 5 && !%w[panel filler].include?(c['kind']) && c['kind'] != 'fridge'
  if wallish
    box.(g.entities, x0, x1, y0, y1, z0, z1, false)
  elsif floor_unit
    ax, sd = front_of.(c)
    # plinth 80 recessed 50 from the front
    px0, px1, py0, py1 = x0, x1, y0, y1
    if ax == :x then sd == :max ? px1 -= 50 : px0 += 50 else py1 -= 50 end
    box.(g.entities, px0, px1, py0, py1, 0, 80, true)
    box.(g.entities, x0, x1, y0, y1, 80, [z1, 890].min > 80 ? (c['kind'] =~ /tall|oven/ ? z1 : [z1, 890].min) : z1, true)
  else
    box.(g.entities, x0, x1, y0, y1, z0, z1, true)
  end
  # fronts: rectangles on the front plane, 1 mm proud (edges read on hidden line)
  ax, sd = front_of.(c)
  Array(fronts[c['item']]).each do |a0, a1, fz0, fz1|
    fp = ax == :x ? (sd == :max ? x1 + 1 : x0 - 1) : y1 + 1
    q = if ax == :x then [P.(fp, a0, fz0), P.(fp, a1, fz0), P.(fp, a1, fz1), P.(fp, a0, fz1)]
        else [P.(a0, fp, fz0), P.(a1, fp, fz0), P.(a1, fp, fz1), P.(a0, fp, fz1)] end
    4.times { |i| g.entities.add_line(q[i], q[(i + 1) % 4]) }
    nf += 1
  end
end
# countertops: one slab per run from the dealer tops, 20 thick (2 cm plate; visible edge per the dealer)
nt = 0
Array(LAY['tops']).each do |t|
  next unless t['x0'] && t['z1']
  g = root.entities.add_group; g.name = "TOP #{t["item"]}"; g.layer = tt
  box.(g.entities, t['x0'], t['x1'], t['y0'], t['y1'], t['z0'] || t['z1'] - 20, t['z1'], true); nt += 1
end
m.commit_operation
puts "boxes: #{root.entities.grep(Sketchup::Group).size} groups, fronts traced #{nf}, tops #{nt}"
fronts.each { |k, v| puts "  ##{k}: #{v.size} fronts" unless v.empty? }
puts "  items with no fronts: #{fronts.select { |_, v| v.empty? }.keys.join(' ')}"

# ---------------- scenes
T = { 'W' => 'JL run W (west wall)', 'S' => 'JL run S (bar)', 'I' => 'JL island', 'H' => 'JL hood', 'X' => 'JL dealer walls',
      'SH' => 'JL shell A-2.2 (S0-CD)', 'TD' => 'JL top (dealer)', 'B' => 'JL boxes base', 'BW' => 'JL boxes wall', 'BT' => 'JL boxes top' }
T.each_value { |n| raise "STOP: no tag #{n}" unless m.layers[n] }
SHOW = { 'N Plan' => %w[B BW SH], 'N W' => %w[B BW BT SH], 'N S' => %w[B BW BT SH], 'N IW' => %w[B BT], 'N IE' => %w[B BT],
         'C Plan' => %w[W S I H TD SH], 'C W' => %w[W H TD SH], 'C S' => %w[S TD SH], 'C ISO' => %w[W S I H TD SH] }
STYLE = { 'N Plan' => 'JL hidden line (A sheets)', 'N W' => 'JL hidden line (A sheets)', 'N S' => 'JL hidden line (A sheets)',
          'N IW' => 'JL hidden line (A sheets)', 'N IE' => 'JL hidden line (A sheets)',
          'C Plan' => 'JL shaded (plan, iso)', 'C W' => 'JL shaded (plan, iso)', 'C S' => 'JL shaded (plan, iso)', 'C ISO' => 'JL shaded (plan, iso)' }
STYLE.values.uniq.each { |s| raise "STOP: no style #{s}" unless m.styles[s] }
ortho = lambda do |tgt, dir, h, up = Z_AXIS|
  c = Sketchup::Camera.new(tgt.offset(dir.reverse, mm.(30_000)), tgt, up, false); c.height = mm.(h); c
end
top = ortho.(P.(2150, 3550, 0), Geom::Vector3d.new(0, 0, -1), 5200, Geom::Vector3d.new(-1, 0, 0))
CAM = { 'N Plan' => top, 'C Plan' => top,
        'N W' => ortho.(P.(0, 3550, 1371), Geom::Vector3d.new(-1, 0, 0), 3000), 'C W' => ortho.(P.(0, 3550, 1371), Geom::Vector3d.new(-1, 0, 0), 3000),
        'N S' => ortho.(P.(2150, 0, 1371), Geom::Vector3d.new(0, -1, 0), 3000), 'C S' => ortho.(P.(2150, 0, 1371), Geom::Vector3d.new(0, -1, 0), 3000),
        'N IW' => ortho.(P.(2400, 3290, 455), Geom::Vector3d.new(1, 0, 0), 1300), 'N IE' => ortho.(P.(2400, 3290, 455), Geom::Vector3d.new(-1, 0, 0), 1300) }
iso = Sketchup::Camera.new(P.(9000, -4500, 6000), P.(2000, 3500, 900), Z_AXIS, true); iso.fov = 35
CAM['C ISO'] = iso
m.start_operation('1086 JL scenes', true)
vis = m.layers.map { |l| [l, l.visible?] }
spc = m.entities.grep(Sketchup::SectionPlane).find { |s| s.name == 'JL plan cut ceiling' }
unless spc
  spc = m.entities.add_section_plane([P.(0, 0, 2730), Geom::Vector3d.new(0, 0, -1)]); spc.name = 'JL plan cut ceiling'
end
SHOW.each do |n, show|
  m.layers.each { |l| l.visible = T.any? { |k, tn| tn == l.name && show.include?(k) } || !T.value?(l.name) unless l == m.layers[0] }
  m.entities.active_section_plane = %w[N\ Plan C\ Plan].include?(n) ? spc : nil
  m.active_view.camera = CAM[n]
  pg = m.pages.add(n)
  pg.use_camera = true; pg.use_hidden_layers = true; pg.use_rendering_options = true; pg.use_section_planes = true
  pg.update
end
m.entities.active_section_plane = nil
vis.each { |l, s| l.visible = s }
m.commit_operation
SHOW.each_key do |n|
  pg = m.pages[n]; m.pages.selected_page = pg
  m.styles.selected_style = m.styles[STYLE[n]]
  pg.update(2)
end
VD = File.join(JL, '01_working/_view')
%w[N\ Plan N\ W N\ S N\ IW C\ Plan C\ ISO].each do |n|
  m.pages.selected_page = m.pages[n]
  m.active_view.write_image(filename: File.join(VD, "v03_#{n.tr(' ', '_')}.png"), width: 1600, height: 1000)
end
SHOW.each_key { |n| pg = m.pages[n]; puts format('%-7s style %-28s hidden %s', n, (pg.style.name rescue '-'), (pg.layers rescue []).map(&:name).join('|')) }
puts "saved: #{m.save} #{File.size(m.path)} B"
