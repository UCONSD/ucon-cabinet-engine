# UCON-MODEL: INESSA_KIT_MEP
# INESSA_82 (2026-11-16): MEP sample scenes in the live model INESSA_KIT_MEP. Adds a plan section at 1300 and five scenes:
# 'M Plan' (top, cut at 1300, shaded), 'M W1' / 'M W2' / 'M D' (orthographic elevations, wireframe), 'M ISO'. Geometry unchanged.
# Hidden in every M scene: ceiling, spare panels, VERIFY, ASIS Dims, ASIS Points (the sheets draw the symbols).
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'INESSA_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
puts "scenes before: #{m.pages.map(&:name).join(' | ')}"
S = Math.sqrt(0.5)
mm = ->(v) { v / 25.4 }
P = ->(x, y, z) { Geom::Point3d.new(mm.(x), mm.(y), mm.(z)) }
HIDE = ['INESSA Ceiling', 'INESSA Spare parts', 'INESSA VERIFY hidden', 'ASIS Dims', 'ASIS Points'].freeze
m.options['PageOptions']['ShowTransition'] = false
m.start_operation('INESSA MEP scenes', true)
begin
  %w[M\ Plan M\ W1 M\ W2 M\ D M\ ISO].each { |n| raise "STOP: scene exists #{n}" if m.pages[n] }
  vis = m.layers.map { |l| [l, l.visible?] }
  m.layers.each { |l| l.visible = !HIDE.include?(l.name) unless l == m.layers[0] }
  sp = m.entities.add_section_plane([P.(0, 0, 1300), Geom::Vector3d.new(0, 0, -1)])
  sp.name = 'M Plan cut 1300'
  vw = m.active_view
  ro = m.rendering_options
  ro['DisplayText'] = false
  add = lambda do |name, cam, mode, cut|
    m.entities.active_section_plane = cut ? sp : nil
    ro['RenderMode'] = mode
    vw.camera = cam
    pg = m.pages.add(name)
    pg.use_camera = true; pg.use_hidden_layers = true; pg.use_rendering_options = true; pg.use_section_planes = true
    pg.update
    pg
  end
  ortho = lambda do |tgt, dir, h, up = Z_AXIS|
    c = Sketchup::Camera.new(tgt.offset(dir.reverse, mm.(30_000)), tgt, up, false); c.height = mm.(h); c
  end
  add.('M Plan', ortho.(P.(1900, -1700, 0), Geom::Vector3d.new(0, 0, -1), 4600, Geom::Vector3d.new(0, 1, 0)), 2, true)
  add.('M W1', ortho.(P.(0, -2240, 1350), Geom::Vector3d.new(-1, 0, 0), 3000), 0, false)
  add.('M W2', ortho.(P.(2555, 0, 1350), Geom::Vector3d.new(0, 1, 0), 3000), 0, false)
  add.('M D', ortho.(P.(475.9, -475.9, 1350), Geom::Vector3d.new(-S, S, 0), 3000), 0, false)
  iso = Sketchup::Camera.new(P.(5200, -5600, 3600), P.(1500, -1300, 900), Z_AXIS, true); iso.fov = 40
  add.('M ISO', iso, 2, false)
  m.entities.active_section_plane = nil
  ro['RenderMode'] = 2
  vis.each { |l, s| l.visible = s }
  m.commit_operation
rescue StandardError
  m.abort_operation
  raise
end
m.pages.each { |pg| puts "scene #{pg.name}: persp #{pg.camera.perspective?} RenderMode #{pg.rendering_options['RenderMode']} hidden #{(pg.layers rescue []).map(&:name).join('|')}" }
puts "saved: #{m.save}"
