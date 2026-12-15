# UCON-MODEL: JL_KIT_MEP
# 1095b - WRITES (retags / scene fixes, deletes nothing). Checks of 1095:
#  (a) the 1300 plan cut cut the tall units -> black section fill on the cabinets. Back to the ceiling cut; instead the
#      window heads (A06-head, A05-head) go to tag 'JL shell window heads', hidden in the plan scenes, so the window
#      frames show in the wall line from above;
#  (b) island tops (TOP 52) on the run-top tag floated in the W / S elevations and the island 3D -> own tag
#      'JL boxes island top', shown only where the island is;
#  (c) 'C ISO S' cropped -> camera further and higher target; (d) pale RI edges a bit darker (140).
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
root = m.entities.grep(Sketchup::Group).find { |g| g.name == 'JL BOXES (UCON)' } or raise 'STOP: no boxes'
raise 'STOP: 1095 not run' unless root.get_attribute('UCON_JL', 'v04_1095')
shell = m.entities.grep(Sketchup::Group).find { |g| g.name.start_with?('JL SHELL') } or raise 'STOP: no shell'
mm = ->(v) { v / 25.4 }
P = ->(x, y, z) { Geom::Point3d.new(mm.(x), mm.(y), mm.(z)) }
m.options['PageOptions']['ShowTransition'] = false
m.start_operation('1095b JL v0.4 fixes', true)
th = m.layers['JL shell window heads'] || m.layers.add('JL shell window heads')
ti = m.layers['JL boxes island top'] || m.layers.add('JL boxes island top')
nh = 0
shell.entities.grep(Sketchup::Group).each { |g| (g.layer = th; nh += 1) if g.name =~ /-head\z/ }
nt = 0
root.entities.grep(Sketchup::Group).each { |g| (g.layer = ti; nt += 1) if g.name == 'TOP 52' }
puts "window heads retagged #{nh}, island tops retagged #{nt}"

ISL = ['N Plan', 'C Plan', 'N IW', 'N IE', 'C ISO I']
HEADS_OFF = ['N Plan', 'C Plan']
m.pages.each do |pg|
  next unless pg.use_hidden_layers?
  hidden = (pg.layers rescue []).map(&:name)
  vis = m.layers.map { |l| [l, l.visible?] }
  m.layers.each { |l| l.visible = !hidden.include?(l.name) unless l == m.layers[0] }
  ti.visible = ISL.include?(pg.name)
  th.visible = !HEADS_OFF.include?(pg.name)
  m.layers['JL boxes top'].visible = false if pg.name == 'C ISO I'
  pg.update(32)
  vis.each { |l, s| l.visible = s }
end
ceil = m.entities.grep(Sketchup::SectionPlane).find { |s| s.name == 'JL plan cut ceiling' } or raise 'STOP: no ceiling cut'
['N Plan', 'C Plan'].each do |pn|
  pg = m.pages[pn]; m.pages.selected_page = pg
  m.entities.active_section_plane = ceil
  pg.update(64)
end
# C ISO S camera: bar + fridge from the north-east, further, target higher
fov = 35.0; c = [2950, 300, 1250]; d = (3400 / 2.0) / Math.tan(fov / 2 * Math::PI / 180) * 1.65
az = Math.atan2(1, 0) - 30 * Math::PI / 180; el = 26 * Math::PI / 180
eye = [c[0] + d * Math.cos(el) * Math.cos(az), c[1] + d * Math.cos(el) * Math.sin(az), c[2] + d * Math.sin(el)]
cam = Sketchup::Camera.new(P.(*eye), P.(*c), Z_AXIS); cam.perspective = true; cam.fov = fov
pg = m.pages['C ISO S']; m.pages.selected_page = pg
m.entities.active_section_plane = nil
m.active_view.camera = cam
pg.update(1)
pale = m.styles.find { |s| s.name == 'JL pale (RI)' } or raise 'STOP: no pale style'
pg = m.pages['M W']; m.pages.selected_page = pg
m.styles.selected_style = pale
m.rendering_options['ForegroundColor'] = Sketchup::Color.new(140, 140, 140)
m.styles.update_selected_style
m.commit_operation
VD = File.expand_path('~/dev/jeffrey-lin-greenleaf/01_working/_view')
%w[N\ Plan C\ Plan C\ W C\ S N\ W C\ ISO\ W C\ ISO\ S C\ ISO\ I M\ W].each do |nm|
  m.pages.selected_page = m.pages[nm]
  m.active_view.write_image(filename: File.join(VD, "v04b_#{nm.tr(' ', '_')}.png"), width: 1600, height: 1000)
end
puts "saved: #{m.save}"
