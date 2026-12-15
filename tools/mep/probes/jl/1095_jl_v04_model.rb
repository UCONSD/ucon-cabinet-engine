# UCON-MODEL: JL_KIT_MEP
# 1095 - WRITES (adds / retags / paints, deletes nothing). Jeffrey Lin v0.4 model, Andriy's review of v0.3 (13.12):
#  1. windows A06, A05 as CAD assemblies (frame, meeting rail, glass) in the shell; shell walls on orientation tags
#     'JL shell west' / 'JL shell south' so 3D scenes can drop the walls in front of the camera;
#  2. plan scenes N Plan / C Plan cut at 1300 (through the windows, NKBA), plan outlines of the upper units moved
#     from z 2700 to z 1250 (under the cut);
#  3. finishes F1..F6 + appliance materials; our boxes painted by the dealer's front finish (probe 1094b ray test);
#     cooktop and sink marks on the tops;
#  4. client scenes C Plan / C W / C S on our boxes (dealer model hidden); new 3D scenes, one per install zone:
#     'C ISO W', 'C ISO S', 'C ISO I', camera in front of the zone, raised, turned 30 deg to the open side;
#  5. rough-in elevations M W / M S on our boxes with a new pale style 'JL pale (RI)' (light grey edges, hidden line).
require 'json'
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
root = m.entities.grep(Sketchup::Group).find { |g| g.name == 'JL BOXES (UCON)' } or raise 'STOP: no boxes'
raise 'STOP: 1095 ran' if root.get_attribute('UCON_JL', 'v04_1095')
shell = m.entities.grep(Sketchup::Group).find { |g| g.name.start_with?('JL SHELL') } or raise 'STOP: no shell'
JL = File.expand_path('~/dev/jeffrey-lin-greenleaf')
B4 = File.join(JL, '01_working/v0.4_build')
LAY = JSON.parse(File.read(File.join(JL, '01_working/v0.1_build/layout_dealer_v0_1.json')))
mm = ->(v) { v / 25.4 }
P = ->(x, y, z) { Geom::Point3d.new(mm.(x), mm.(y), mm.(z)) }
m.options['PageOptions']['ShowTransition'] = false
log = []
m.start_operation('1095 JL v0.4 model', true)

# ---------------------------------------------------------------- 1. windows + shell tags
mat = lambda do |name, rgb, alpha = 1.0, tex: nil, tex_mm: nil|
  mt = m.materials[name] || m.materials.add(name)
  mt.color = Sketchup::Color.new(*rgb)
  mt.alpha = alpha
  if tex && File.exist?(tex)
    mt.texture = tex
    mt.texture.size = [mm.(tex_mm), mm.(tex_mm)]
  end
  mt
end
frame_m = mat.('JL window frame (white)', [250, 250, 250])
glass_m = mat.('JL window glass', [235, 242, 245], 0.15)
box = lambda do |ents, x0, x1, y0, y1, z0, z1, mt = nil|
  g = ents.add_group
  f = g.entities.add_face([P.(x0, y0, z0), P.(x1, y0, z0), P.(x1, y1, z0), P.(x0, y1, z0)])
  f.reverse! if f.normal.z < 0
  f.pushpull(mm.(z1 - z0))
  g.material = mt if mt
  g
end
st = shell.transformation.inverse
LAY['windows'].each do |w|
  next if shell.entities.grep(Sketchup::Group).any? { |g| g.name == "#{w['id']} window (CAD)" }
  wg = shell.entities.add_group; wg.name = "#{w['id']} window (CAD)"
  wg.transformation = st
  y0, y1, z0, z1 = w['y0'], w['y1'], w['sill'], w['head']
  fx0, fx1 = -105.0, -22.0                      # frame 83 deep, behind the stucco (ASSUMED, as LA)
  box.(wg.entities, fx0, fx1, y0, y0 + 50, z0, z1, frame_m)
  box.(wg.entities, fx0, fx1, y1 - 50, y1, z0, z1, frame_m)
  box.(wg.entities, fx0, fx1, y0 + 50, y1 - 50, z0, z0 + 50, frame_m)
  box.(wg.entities, fx0, fx1, y0 + 50, y1 - 50, z1 - 50, z1, frame_m)
  ym = (y0 + y1) / 2
  box.(wg.entities, fx0 + 15, fx1 - 15, ym - 20, ym + 20, z0 + 50, z1 - 50, frame_m)   # meeting stile (ASSUMED type)
  box.(wg.entities, -67.0, -61.0, y0 + 50, y1 - 50, z0 + 50, z1 - 50, glass_m)
  wg.set_attribute('UCON_SHELL', 'source', "#{w['src']}; profiles ASSUMED (frame 50 x 83, glass 6)")
  log << "window #{w['id']}: #{(y1 - y0).round} x #{(z1 - z0).round}, sill #{z0.round}"
end
tw_ = m.layers['JL shell west'] || m.layers.add('JL shell west')
ts_ = m.layers['JL shell south'] || m.layers.add('JL shell south')
shell.entities.grep(Sketchup::Group).each do |g|
  next if g.name == 'FLOOR'
  g.layer = g.name =~ /south|east-stub/ ? ts_ : tw_
end

# ---------------------------------------------------------------- 2. plan cut + outlines
cut = m.entities.grep(Sketchup::SectionPlane).find { |s| s.name == 'JL plan cut 1300' } or raise 'STOP: no 1300 cut'
nout = 0
root.entities.grep(Sketchup::Group).each do |g|
  next unless g.name =~ /\AP\d\d/
  next unless g.bounds.min.z.to_mm > 2000
  g.transform!(Geom::Transformation.translation(Geom::Vector3d.new(0, 0, mm.(-1450))))
  nout += 1
end
log << "plan outlines moved to z 1250: #{nout}"

# ---------------------------------------------------------------- 3. finishes
FIN = {
  'F1' => mat.('JL F1 base + island fronts (fluted, off-white)', [236, 234, 230]),
  'F2' => mat.('JL F2 tall + top units, panels (dark teal)', [40, 55, 60]),
  'F3' => mat.('JL F3 countertops + waterfall panels (white marble)', [236, 235, 235], tex: File.join(B4, 'tex/img15_36.png'), tex_mm: 900),
  'F4' => mat.('JL F4 bar wall units, glass doors (smoked)', [62, 71, 68], 0.85),
  'F5' => mat.('JL F5 carcass + handle channel (graphite)', [62, 58, 57]),
  'F6' => mat.('JL F6 plinth (black)', [27, 27, 27]),
  'SS' => mat.('JL appliance stainless', [200, 200, 205]),
  'BG' => mat.('JL appliance black glass', [20, 20, 22]),
  'UX' => mat.('JL unidentified (Q3)', [193, 193, 193])
}
PAINT = {
  'F1' => [5, 6, 8, 9, 10, 11, 22, 23, 27, 28, 29, 30, 32, 33, 34],
  'F2' => [1, 2, 3, 4, 12, 13, 14, 15, 17, 18, 20, 21],
  'F3' => [24, 35, 36], 'F4' => [25, 26], 'SS' => [7, 19, 40], 'BG' => [31], 'UX' => [16]
}
item_fin = {}
PAINT.each { |f, its| its.each { |i| item_fin[i] = f } }
np = 0
root.entities.grep(Sketchup::Group).each do |g|
  if g.name.start_with?('TOP ')
    g.material = FIN['F3']; np += 1
    next
  end
  it = g.get_attribute('UCON_JL', 'item') or next
  f = item_fin[it] or next
  g.material = FIN[f]
  g.set_attribute('UCON_JL', 'finish', f)
  # plinth faces (under 80 mm, floor units) black
  if g.bounds.min.z.to_mm < 5 && f != 'SS'
    g.entities.grep(Sketchup::Face).each do |fc|
      zs = fc.vertices.map { |v| v.position.z.to_mm }
      fc.material = FIN['F6'] if zs.max <= 80.5 && !(zs.min > 79.5)   # plinth sides, not the z 80 plane
    end
  end
  np += 1
end
log << "boxes painted: #{np}"
# cooktop + sink marks on the tops (tag of the tops)
tt = m.layers['JL boxes top']
marks = root.entities.add_group; marks.name = 'MARKS cooktop + sinks (v0.4)'; marks.layer = tt
ck = LAY['cooktop']
cg = box.(marks.entities, ck['x0'] + 30, ck['x1'] - 20, ck['y0'] + 20, ck['y1'] - 20, 910, 916, FIN['SS'])
[[0.3, 0.25], [0.3, 0.75], [0.7, 0.25], [0.7, 0.75], [0.5, 0.5]].each do |fx, fy|
  cx = ck['x0'] + 30 + (ck['x1'] - ck['x0'] - 50) * fx; cy = ck['y0'] + 20 + (ck['y1'] - ck['y0'] - 40) * fy
  marks.entities.add_circle(P.(cx, cy, 917), Z_AXIS, mm.(fx == 0.5 ? 75 : 55), 24)
end
LAY['sinks'].each do |s|
  box.(marks.entities, s['x0'], s['x1'], s['y0'], s['y1'], 910, 911, FIN['BG']).name = s['id']
end
log << 'marks: cooktop + 2 sinks'

# ---------------------------------------------------------------- 4/5. scenes
DEALER = ['JL run W (west wall)', 'JL run S (bar)', 'JL island', 'JL hood', 'JL top (dealer)', 'JL dealer walls', 'JL fronts 1088 (rejected)']
ALL_T = m.layers.map(&:name)
SH = 'JL shell A-2.2 (S0-CD)'
show = {
  'C Plan' => ['JL boxes base', 'JL boxes island', 'JL boxes wall', 'JL boxes top', 'JL boxes fronts', SH, 'JL shell west', 'JL shell south'],
  'C W' => ['JL boxes base', 'JL boxes upper', 'JL boxes top', 'JL boxes fronts', SH, 'JL shell west', 'JL shell south'],
  'C S' => ['JL boxes base', 'JL boxes upper', 'JL boxes top', 'JL boxes fronts', SH, 'JL shell west', 'JL shell south'],
  'C ISO W' => ['JL boxes base', 'JL boxes upper', 'JL boxes top', 'JL boxes fronts', SH, 'JL shell west'],
  'C ISO S' => ['JL boxes base', 'JL boxes upper', 'JL boxes top', 'JL boxes fronts', SH, 'JL shell south'],
  'C ISO I' => ['JL boxes island', 'JL boxes top', 'JL boxes fronts'],
  'M W' => ['JL boxes base', 'JL boxes upper', 'JL boxes top', 'JL boxes fronts', SH, 'JL shell west', 'JL shell south'],
  'M S' => ['JL boxes base', 'JL boxes upper', 'JL boxes top', 'JL boxes fronts', SH, 'JL shell west', 'JL shell south'],
  'N Plan' => nil
}
# pale style: the unused 'Style'
pale = m.styles.find { |s| s.name == 'JL pale (RI)' } || m.styles.find { |s| s.name == 'Style' } or raise 'STOP: no spare style'
shaded = m.styles.find { |s| s.name == 'JL shaded (plan, iso)' } or raise 'STOP: no shaded style'
m.styles.selected_style = pale
ro = m.rendering_options
ro['RenderMode'] = 1; ro['Texture'] = false; ro['DisplayColorByLayer'] = false
ro['EdgeColorMode'] = 0; ro['ForegroundColor'] = Sketchup::Color.new(165, 165, 165)
ro['DrawSilhouettes'] = false; ro['DrawDepthQue'] = false; ro['ExtendLines'] = false
ro['DrawGround'] = false; ro['DrawHorizon'] = false
m.styles.update_selected_style
pale.name = 'JL pale (RI)'

# 3D cameras, one per install zone: in front of the zone, raised (elevation 28 deg), turned 30 deg to the open side
zone_cam = lambda do |c, n, side, span|
  fov = 35.0
  d = (span / 2.0) / Math.tan(fov / 2 * Math::PI / 180) * 1.25
  az = Math.atan2(n[1], n[0]) + side * 30 * Math::PI / 180
  el = 28 * Math::PI / 180
  eye = [c[0] + d * Math.cos(el) * Math.cos(az), c[1] + d * Math.cos(el) * Math.sin(az), c[2] + d * Math.sin(el)]
  cam = Sketchup::Camera.new(P.(*eye), P.(*c), Z_AXIS)
  cam.perspective = true; cam.fov = fov
  cam
end
CAMS = {
  'C ISO W' => zone_cam.([300, 3500, 1100], [1, 0], 1, 7400),     # west run, turned to the north (island hidden)
  'C ISO S' => zone_cam.([3100, 300, 1100], [0, 1], -1, 3400),    # bar + fridge, turned to the east (island hidden)
  'C ISO I' => zone_cam.([2550, 3290, 700], [1, 0], 1, 3400)      # island east (seating) face + north end
}
base_pg = m.pages['C ISO'] or raise 'STOP: no C ISO'
CAMS.each_key { |n| m.pages.add(n) unless m.pages[n] }
show.each do |pn, tags|
  pg = m.pages[pn] or raise "STOP: no page #{pn}"
  vis = m.layers.map { |l| [l, l.visible?] }
  if tags
    m.layers.each { |l| l.visible = tags.include?(l.name) unless l == m.layers[0] }
  else
    hidden = (pg.layers rescue []).map(&:name)
    m.layers.each { |l| l.visible = !hidden.include?(l.name) unless l == m.layers[0] }
    ['JL shell west', 'JL shell south'].each { |n| m.layers[n].visible = true }
  end
  pg.use_hidden_layers = true
  pg.update(32)
  vis.each { |l, s| l.visible = s }
end
# section planes, cameras, styles
[['N Plan', cut], ['C Plan', cut]].each do |pn, sp|
  pg = m.pages[pn]; m.pages.selected_page = pg
  m.entities.active_section_plane = sp
  pg.use_section_planes = true; pg.update(64)
end
CAMS.each do |pn, cam|
  pg = m.pages[pn]; m.pages.selected_page = pg
  m.entities.active_section_plane = nil
  m.active_view.camera = cam
  m.styles.selected_style = shaded
  pg.use_camera = true; pg.use_section_planes = true; pg.use_style = true
  pg.update(1 | 2 | 64)
end
%w[M\ W M\ S].each do |pn|
  pg = m.pages[pn]; m.pages.selected_page = pg
  m.styles.selected_style = pale
  pg.update(2)
end
root.set_attribute('UCON_JL', 'v04_1095', true)
m.commit_operation
log.each { |l| puts l }

# check images
VD = File.join(JL, '01_working/_view'); Dir.mkdir(VD) unless Dir.exist?(VD)
%w[N\ Plan C\ Plan C\ W C\ S C\ ISO\ W C\ ISO\ S C\ ISO\ I M\ W M\ S N\ W].each do |nm|
  m.pages.selected_page = m.pages[nm]
  m.active_view.write_image(filename: File.join(VD, "v04_#{nm.tr(' ', '_')}.png"), width: 1600, height: 1000)
  puts "#{nm}: style #{(m.pages[nm].style.name rescue '-')}, hidden #{(m.pages[nm].layers rescue []).size}"
end
puts "saved: #{m.save}"
