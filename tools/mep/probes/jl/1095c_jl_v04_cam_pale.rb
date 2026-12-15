# UCON-MODEL: JL_KIT_MEP
# 1095c - WRITES scene camera + style only. 1095b checks: 'C ISO S' still cropped on the right (W run) -> target
# further east, smaller turn (20 deg), further away; pale RI style showed grey faces -> background white, edges 130.
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
mm = ->(v) { v / 25.4 }
P = ->(x, y, z) { Geom::Point3d.new(mm.(x), mm.(y), mm.(z)) }
m.options['PageOptions']['ShowTransition'] = false
m.start_operation('1095c cam + pale', true)
fov = 35.0; c = [3150, 300, 1250]; d = (3600 / 2.0) / Math.tan(fov / 2 * Math::PI / 180) * 1.7
az = Math.atan2(1, 0) - 20 * Math::PI / 180; el = 26 * Math::PI / 180
eye = [c[0] + d * Math.cos(el) * Math.cos(az), c[1] + d * Math.cos(el) * Math.sin(az), c[2] + d * Math.sin(el)]
cam = Sketchup::Camera.new(P.(*eye), P.(*c), Z_AXIS); cam.perspective = true; cam.fov = fov
pg = m.pages['C ISO S']; m.pages.selected_page = pg
m.active_view.camera = cam
pg.update(1)
pale = m.styles.find { |s| s.name == 'JL pale (RI)' } or raise 'STOP: no pale style'
pg = m.pages['M W']; m.pages.selected_page = pg
m.styles.selected_style = pale
ro = m.rendering_options
ro['BackgroundColor'] = Sketchup::Color.new(255, 255, 255)
ro['FaceFrontColor'] = Sketchup::Color.new(255, 255, 255); ro['FaceBackColor'] = Sketchup::Color.new(255, 255, 255)
ro['ForegroundColor'] = Sketchup::Color.new(130, 130, 130)
m.styles.update_selected_style
m.commit_operation
VD = File.expand_path('~/dev/jeffrey-lin-greenleaf/01_working/_view')
%w[C\ ISO\ S M\ W M\ S].each do |nm|
  m.pages.selected_page = m.pages[nm]
  m.active_view.write_image(filename: File.join(VD, "v04c_#{nm.tr(' ', '_')}.png"), width: 1600, height: 1000)
end
puts "saved: #{m.save}"
