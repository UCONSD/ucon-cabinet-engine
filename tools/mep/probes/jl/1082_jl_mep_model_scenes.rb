# UCON-MODEL: JL_KIT_CD_v0.1
# 1082 - WRITES. Live MEP model for Jeffrey Lin (ECDS template = Inessa INESSA_82/84/88): Save As
# 01_working/JL_KIT_MEP.skp (no version in the name; JL_KIT_CD_v0.1.skp stays as the v0.1 snapshot), then scenes:
#   M Plan (top, cut 1300, shaded, west up / north right), M W, M S (ortho elevations, wireframe),
#   A W, A S, A IW, A IE (ortho, hidden line, for the A-sheets), M ISO (perspective). Each scene shows only its own run.
# Geometry unchanged. Deletes nothing.
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_CD_v0.1.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
NEW = File.expand_path('~/dev/jeffrey-lin-greenleaf/01_working/JL_KIT_MEP.skp')
raise "STOP: exists #{NEW}" if File.exist?(NEW)
raise 'STOP: save-as failed' unless m.save(NEW) && File.basename(m.path) == 'JL_KIT_MEP.skp'
puts "saved as #{m.path}"
mm = ->(v) { v / 25.4 }
P = ->(x, y, z) { Geom::Point3d.new(mm.(x), mm.(y), mm.(z)) }
T = { 'W' => 'JL run W (west wall)', 'S' => 'JL run S (bar)', 'I' => 'JL island', 'H' => 'JL hood', 'X' => 'JL dealer walls', 'SH' => 'JL shell A-2.2 (S0-CD)' }
T.each_value { |n| raise "STOP: no tag #{n}" unless m.layers[n] }
SHOW = { 'M Plan' => %w[W S I SH], 'M W' => %w[W H SH], 'M S' => %w[S SH], 'A W' => %w[W H SH], 'A S' => %w[S SH],
         'A IW' => %w[I], 'A IE' => %w[I], 'M ISO' => %w[W S I H SH] }
MODE = { 'M Plan' => 2, 'M W' => 0, 'M S' => 0, 'A W' => 1, 'A S' => 1, 'A IW' => 1, 'A IE' => 1, 'M ISO' => 2 }
m.options['PageOptions']['ShowTransition'] = false
SHOW.each_key { |n| raise "STOP: scene exists #{n}" if m.pages[n] }
ortho = lambda do |tgt, dir, h, up = Z_AXIS|
  c = Sketchup::Camera.new(tgt.offset(dir.reverse, mm.(30_000)), tgt, up, false); c.height = mm.(h); c
end
CAM = {
  'M Plan' => ortho.(P.(2150, 3550, 0), Geom::Vector3d.new(0, 0, -1), 5200, Geom::Vector3d.new(-1, 0, 0)),
  'M W' => ortho.(P.(0, 3550, 1371), Geom::Vector3d.new(-1, 0, 0), 3000), 'A W' => ortho.(P.(0, 3550, 1371), Geom::Vector3d.new(-1, 0, 0), 3000),
  'M S' => ortho.(P.(2150, 0, 1371), Geom::Vector3d.new(0, -1, 0), 3000), 'A S' => ortho.(P.(2150, 0, 1371), Geom::Vector3d.new(0, -1, 0), 3000),
  'A IW' => ortho.(P.(2400, 3290, 455), Geom::Vector3d.new(1, 0, 0), 1300), 'A IE' => ortho.(P.(2400, 3290, 455), Geom::Vector3d.new(-1, 0, 0), 1300)
}
iso = Sketchup::Camera.new(P.(9000, -4500, 6000), P.(2000, 3500, 900), Z_AXIS, true); iso.fov = 35
CAM['M ISO'] = iso
m.start_operation('1082 JL MEP scenes', true)
vis = m.layers.map { |l| [l, l.visible?] }
sp = m.entities.grep(Sketchup::SectionPlane).find { |s| s.name == 'JL plan cut 1300' }
unless sp
  sp = m.entities.add_section_plane([P.(0, 0, 1300), Geom::Vector3d.new(0, 0, -1)]); sp.name = 'JL plan cut 1300'
end
ro = m.rendering_options
SHOW.each do |n, show|
  m.layers.each { |l| l.visible = T.any? { |k, tn| tn == l.name && show.include?(k) } || !T.value?(l.name) unless l == m.layers[0] }
  m.entities.active_section_plane = n == 'M Plan' ? sp : nil
  ro['RenderMode'] = MODE[n]
  m.active_view.camera = CAM[n]
  pg = m.pages.add(n)
  pg.use_camera = true; pg.use_hidden_layers = true; pg.use_rendering_options = true; pg.use_section_planes = true
  pg.update
end
m.entities.active_section_plane = nil
vis.each { |l, s| l.visible = s }
ro['RenderMode'] = 1
m.commit_operation
# page styles (INESSA_88): select each page, set its mode on the model, update the selected style, pg.update(2)
SHOW.each_key do |n|
  pg = m.pages[n]; m.pages.selected_page = pg
  m.rendering_options['RenderMode'] = MODE[n]
  m.styles.update_selected_style
  pg.update(2)
end
VD = File.expand_path('~/dev/jeffrey-lin-greenleaf/01_working/_view')
SHOW.each_key do |n|
  m.pages.selected_page = m.pages[n]
  m.active_view.write_image(filename: File.join(VD, "mep_#{n.tr(' ', '_')}.png"), width: 1400, height: 900)
  pg = m.pages[n]
  puts format('%-7s RM %s hidden %s', n, pg.rendering_options['RenderMode'], (pg.layers rescue []).map(&:name).join('|'))
end
puts "saved: #{m.save} #{File.size(m.path)} B"
