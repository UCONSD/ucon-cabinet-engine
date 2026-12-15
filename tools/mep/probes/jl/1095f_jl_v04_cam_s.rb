# UCON-MODEL: JL_KIT_MEP
# 1095f - WRITES the 'C ISO S' page camera only. 1095b/c camera did not stick (view camera set after selecting the
# page) -> set the page camera itself. Target = middle of the bar niche (jamb 1676 .. east wall 4267).
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
mm = ->(v) { v / 25.4 }
P = ->(x, y, z) { Geom::Point3d.new(mm.(x), mm.(y), mm.(z)) }
m.options['PageOptions']['ShowTransition'] = false
fov = 35.0; c = [2970, 300, 1200]; d = (3600 / 2.0) / Math.tan(fov / 2 * Math::PI / 180) * 1.6
az = Math.atan2(1, 0) - 25 * Math::PI / 180; el = 26 * Math::PI / 180
eye = [c[0] + d * Math.cos(el) * Math.cos(az), c[1] + d * Math.cos(el) * Math.sin(az), c[2] + d * Math.sin(el)]
pg = m.pages['C ISO S'] or raise 'STOP: no page'
before = pg.camera.target.to_a.map { |v| v.to_mm.round }
pg.camera.set(P.(*eye), P.(*c), Z_AXIS)
pg.camera.perspective = true
pg.camera.fov = fov
puts "target before #{before.inspect}, after #{pg.camera.target.to_a.map { |v| v.to_mm.round }.inspect}"
m.pages.selected_page = pg
m.active_view.write_image(filename: File.expand_path('~/dev/jeffrey-lin-greenleaf/01_working/_view/v04f_C_ISO_S.png'), width: 1600, height: 1000)
puts "saved: #{m.save}"
