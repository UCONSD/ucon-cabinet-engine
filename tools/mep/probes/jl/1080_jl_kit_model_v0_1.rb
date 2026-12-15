# UCON-MODEL: JL_dealer_v0.0
# 1080 - WRITES. Saves the dealer copy AS 01_working/JL_KIT_CD_v0.1.skp (refuses if it exists), then in the new file:
#  - wraps all dealer groups into 'JL DEALER MODEL (Robert 11_14)', rotates 180 deg about Z and moves +4242 mm in X, so the
#    model axes are: X east from the west-wall face, Y north from the south-wall face (= A-2.2 axes, layout_arch_v0_1.json);
#  - names every dealer group '#NN description' + attributes UCON_JL (item, run, dealer_name); tags by run;
#  - dealer walls/floor -> tag 'JL dealer walls' (hidden); dealer countertops made visible; section planes moved with the model;
#  - shell from A-2.2 (shell_v0_1.json) in group 'JL SHELL A-2.2 (S0-CD)';
#  - renders 6 ortho views (hidden line, white) for the sheets + JSON with the camera of each view; adds 6 scenes.
# Deletes nothing. Rendering options restored after the images.
require 'json'
m = UCON::ProbeBridge.model || Sketchup.active_model
raise "wrong model #{m.title}" unless File.basename(m.path) == 'JL_dealer_v0.0.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
WD = File.expand_path('~/dev/jeffrey-lin-greenleaf/01_working')
NEW = File.join(WD, 'JL_KIT_CD_v0.1.skp')
raise "STOP: exists #{NEW}" if File.exist?(NEW)
MAP = JSON.parse(File.read(File.join(WD, 'v0.1_build/items_map.json')))
SHELL = JSON.parse(File.read(File.join(WD, 'v0.1_build/shell_v0_1.json')))
VDIR = File.join(WD, '_view'); Dir.mkdir(VDIR) unless Dir.exist?(VDIR)
log = []
ok = m.save(NEW)
log << "saved as #{NEW}: #{ok}  title now #{m.title}"
raise 'STOP: save-as failed' unless ok && File.basename(m.path) == 'JL_KIT_CD_v0.1.skp'
mm = ->(v) { v.to_f.mm }
m.start_operation('1080 JL kitchen model v0.1', true)
tags = {}
%w[W S I H X].each { |r| tags[r] = m.layers.add({ 'W' => 'JL run W (west wall)', 'S' => 'JL run S (bar)', 'I' => 'JL island', 'H' => 'JL hood', 'X' => 'JL dealer walls' }[r]) }
tags['SH'] = m.layers.add('JL shell A-2.2 (S0-CD)')
dealer_ents = m.entities.to_a.select { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }
secs = m.entities.grep(Sketchup::SectionPlane)
dg = m.entities.add_group(dealer_ents)
dg.name = 'JL DEALER MODEL (Robert 11_14)'
T = Geom::Transformation.translation([mm.(4242), 0, 0]) * Geom::Transformation.rotation(ORIGIN, Z_AXIS, 180.degrees)
dg.transform!(T)
m.entities.transform_entities(T, secs) unless secs.empty?
m.entities.active_section_plane = nil rescue nil
named = 0; unmapped = []
dg.entities.each do |e|
  next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
  dn = e.name.to_s
  it = MAP[dn]
  unless it
    unmapped << dn; next
  end
  e.set_attribute('UCON_JL', 'item', it[0]); e.set_attribute('UCON_JL', 'run', it[1]); e.set_attribute('UCON_JL', 'dealer_name', dn)
  e.set_attribute('UCON_JL', 'desc', it[2])
  e.name = format('#%02d %s', it[0], it[2])
  e.layer = tags[it[1]]
  e.hidden = false if [50, 51, 52].include?(it[0])
  named += 1
end
tags['X'].visible = false
log << "dealer groups named #{named}, unmapped #{unmapped.inspect}"
# shell
sh = m.entities.add_group; sh.name = 'JL SHELL A-2.2 (S0-CD)'; sh.layer = tags['SH']
sh.entities.add_cpoint(ORIGIN)
SHELL['boxes'].each do |b|
  g = sh.entities.add_group; g.name = b['id']
  pts = [[b['x0'], b['y0']], [b['x1'], b['y0']], [b['x1'], b['y1']], [b['x0'], b['y1']]].map { |x, y| Geom::Point3d.new(mm.(x), mm.(y), mm.(b['z0'])) }
  f = g.entities.add_face(pts); f.reverse! if f.normal.z < 0
  f.pushpull(mm.(b['z1'] - b['z0']))
  g.material = b['kind'] == 'new' ? [200, 200, 200] : [235, 235, 235]
end
fl = sh.entities.add_group; fl.name = 'FLOOR'
f = fl.entities.add_face([[-130, -900], [4500, -900], [4500, 7700], [-130, 7700]].map { |x, y| Geom::Point3d.new(mm.(x), mm.(y), mm.(-50)) })
f.reverse! if f.normal.z < 0; f.pushpull(mm.(50))
sh.set_attribute('UCON_SHELL', 'status', 'S0-CD')
sh.set_attribute('UCON_SHELL', 'source', 'A-2.2 vectors (Erik Betina Design 07/10/2026), A-2.3 schedule, A-5.5 levels')
m.commit_operation
# item bounds in model axes
items = {}
dg.entities.each do |e|
  it = e.get_attribute('UCON_JL', 'item'); next unless it
  b = Geom::BoundingBox.new; 8.times { |i| b.add(e.bounds.corner(i).transform(dg.transformation)) }
  (items[it.to_s] ||= []) << { 'name' => e.name, 'dealer' => e.get_attribute('UCON_JL', 'dealer_name'), 'run' => e.get_attribute('UCON_JL', 'run'),
                               'min' => b.min.to_a.map { |v| (v * 25.4).round(1) }, 'max' => b.max.to_a.map { |v| (v * 25.4).round(1) } }
end
File.write(File.join(WD, 'items_v0.1.json'), JSON.pretty_generate(items))
log << "items json: #{items.size} item numbers"
# ---- views
ro = m.rendering_options; keep = {}
want = { 'RenderMode' => 1, 'Texture' => false, 'DrawSilhouettes' => false, 'DrawDepthQue' => false, 'DrawHorizon' => false,
         'DrawGround' => false, 'DisplayColorByLayer' => false, 'BackgroundColor' => Sketchup::Color.new(255, 255, 255),
         'EdgeColorMode' => 0, 'ForegroundColor' => Sketchup::Color.new(0, 0, 0), 'DisplaySketchAxes' => false }
want.each { |k, v| begin; keep[k] = ro[k]; ro[k] = v; rescue StandardError; end }
sh_vis = m.shadow_info['DisplayShadows']; m.shadow_info['DisplayShadows'] = false
v = m.active_view; cam0 = v.camera
PXMM = 300.0 / 25.4 / 24.0      # 1/2" = 1'-0" at 300 dpi
views = {
  'W'  => { eye: [20000, 3700, 1400], tgt: [0, 3700, 1400], up: [0, 0, 1], w: 7900, h: 3100, show: %w[W H SH], pxmm: PXMM },
  'S'  => { eye: [2100, 20000, 1400], tgt: [2100, 0, 1400], up: [0, 0, 1], w: 4900, h: 3100, show: %w[S SH], pxmm: PXMM },
  'IW' => { eye: [-20000, 3290, 500], tgt: [0, 3290, 500], up: [0, 0, 1], w: 3500, h: 1200, show: %w[I], pxmm: PXMM },
  'IE' => { eye: [20000, 3290, 500], tgt: [0, 3290, 500], up: [0, 0, 1], w: 3500, h: 1200, show: %w[I], pxmm: PXMM },
  'PL' => { eye: [2150, 3450, 20000], tgt: [2150, 3450, 0], up: [-1, 0, 0], w: 9000, h: 5000, show: %w[W S I SH], pxmm: 300.0 / 25.4 / 32.0 },
  'ISO'=> { iso: true, show: %w[W S I H SH] }
}
cams = {}
views.each do |key, q|
  tags.each { |k, t| t.visible = q[:show].include?(k) }
  if q[:iso]
    c = Sketchup::Camera.new(Geom::Point3d.new(mm.(9000), mm.(-4500), mm.(6500)), Geom::Point3d.new(mm.(2000), mm.(3500), mm.(900)), Z_AXIS)
    v.camera = c; v.zoom_extents
    v.write_image(filename: File.join(VDIR, 'v01_ISO.png'), width: 2400, height: 1600, antialias: true, transparent: false)
    next
  end
  wpx = (q[:w] * q[:pxmm]).round; hpx = (q[:h] * q[:pxmm]).round
  c = Sketchup::Camera.new(Geom::Point3d.new(*q[:eye].map { |x| mm.(x) }), Geom::Point3d.new(*q[:tgt].map { |x| mm.(x) }), Geom::Vector3d.new(*q[:up]))
  c.perspective = false
  c.aspect_ratio = wpx.to_f / hpx
  c.height = mm.(q[:h])
  v.camera = c
  if key == 'PL'
    sp = m.entities.add_section_plane([ORIGIN.offset(Z_AXIS, mm.(1300)), Geom::Vector3d.new(0, 0, -1)]); sp.name = 'JL plan cut 1300'
    m.entities.active_section_plane = sp
  end
  fn = File.join(VDIR, "v01_#{key}.png")
  v.write_image(filename: fn, width: wpx, height: hpx, antialias: true, transparent: false)
  m.entities.active_section_plane = nil if key == 'PL'
  cams[key] = { 'tgt' => q[:tgt], 'w_mm' => q[:w], 'h_mm' => q[:h], 'wpx' => wpx, 'hpx' => hpx, 'eye' => q[:eye], 'up' => q[:up], 'file' => fn }
  log << format('view %-3s %dx%d px  %s', key, wpx, hpx, File.exist?(fn) ? "#{File.size(fn)} B" : 'MISSING')
end
File.write(File.join(VDIR, 'v01_cams.json'), JSON.pretty_generate(cams))
# scenes for Andriy (current camera + tag visibility at add time)
names = { 'W' => 'A-201 West wall', 'S' => 'A-203 Bar', 'IW' => 'A-202 Island west', 'IE' => 'A-202 Island east', 'PL' => 'A-101 Plan' }
cams.each do |key, q|
  tags.each { |k, t| t.visible = views[key][:show].include?(k) }
  c = Sketchup::Camera.new(Geom::Point3d.new(*q['eye'].map { |x| mm.(x) }), Geom::Point3d.new(*q['tgt'].map { |x| mm.(x) }), Geom::Vector3d.new(*q['up']))
  c.perspective = false; c.height = mm.(q['h_mm']); v.camera = c
  m.pages.add(names[key]) unless m.pages[names[key]]
end
tags.each { |k, t| t.visible = k != 'X' }
keep.each { |k, val| begin; ro[k] = val; rescue StandardError; end }
m.shadow_info['DisplayShadows'] = sh_vis
v.camera = cam0
m.set_attribute('UCON_SHELL', 'status', 'S0-CD')
ok2 = m.save
log << "saved #{ok2} #{m.path} #{File.size(m.path)} B"
puts log
