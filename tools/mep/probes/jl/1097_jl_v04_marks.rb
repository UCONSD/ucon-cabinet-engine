# UCON-MODEL: JL_KIT_MEP
# 1097 - WRITES (moves the v0.4 marks, repaints one box). Audit v0.4 #3: the sink / cooktop / bar-sink marks sat on the
# architect's positions (sink on the window CL 2443, cooktop 4272) while the boxes are the showroom's (sink base 6 CL
# 2311, cooktop base 9 CL 4454, bar sink base 23) -> each mark centred on its host box along the run. #7: item 17 is
# not identified -> UX, not F2.
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
root = m.entities.grep(Sketchup::Group).find { |g| g.name == 'JL BOXES (UCON)' } or raise 'STOP: no boxes'
marks = root.entities.grep(Sketchup::Group).find { |g| g.name.start_with?('MARKS') } or raise 'STOP: no marks'
raise 'STOP: 1097 ran' if marks.get_attribute('UCON_JL', 'moved_1097')
box = ->(i) { root.entities.grep(Sketchup::Group).find { |g| g.get_attribute('UCON_JL', 'item') == i } or raise "STOP: no box #{i}" }
mm = ->(v) { v / 25.4 }
m.start_operation('1097 marks on the boxes', true)
mt = marks.transformation
cy = ->(b) { (b.min.y + b.max.y) / 2 }; cx = ->(b) { (b.min.x + b.max.x) / 2 }
wb = ->(e) { e.bounds.tap { |b| } }
# sink (W run, along y), bar sink (S run, along x): the named sub-groups
{ 'SINK' => [6, :y], 'BAR SINK' => [23, :x] }.each do |nm, (it, ax)|
  g = marks.entities.grep(Sketchup::Group).find { |s| s.name == nm } or raise "STOP: no mark #{nm}"
  hb = box.(it).bounds
  gb = Geom::BoundingBox.new; (0..7).each { |k| gb.add(g.bounds.corner(k).transform(mt)) }
  d = ax == :y ? cy.(hb) - cy.(gb) : cx.(hb) - cx.(gb)
  v = ax == :y ? Geom::Vector3d.new(0, d, 0) : Geom::Vector3d.new(d, 0, 0)
  g.transform!(Geom::Transformation.translation(v))
  puts "#{nm}: moved #{(d.to_mm).round} mm along #{ax} to box #{it} CL #{((ax == :y ? cy.(hb) : cx.(hb)).to_mm).round}"
end
# cooktop: the stainless slab group + the loose burner circles (edges) in the marks group, along y
hb = box.(9).bounds
slab = marks.entities.grep(Sketchup::Group).find { |s| s.name.empty? && s.bounds.max.z.to_mm > 915 } or raise 'STOP: no cooktop slab'
gb = Geom::BoundingBox.new; (0..7).each { |k| gb.add(slab.bounds.corner(k).transform(mt)) }
d = cy.(hb) - cy.(gb)
loose = marks.entities.grep(Sketchup::Edge).to_a
marks.entities.transform_entities(Geom::Transformation.translation(Geom::Vector3d.new(0, d, 0)), [slab] + loose)
puts "cooktop: moved #{d.to_mm.round} mm to box 9 CL #{cy.(hb).to_mm.round} (slab + #{loose.size} burner edges)"
ux = m.materials.find { |x| x.name.start_with?('JL unidentified') }
b17 = box.(17); b17.material = ux; b17.set_attribute('UCON_JL', 'finish', 'UX')
marks.set_attribute('UCON_JL', 'moved_1097', true)
m.commit_operation
m.pages.selected_page = m.pages['C Plan']
m.active_view.write_image(filename: File.expand_path('~/dev/jeffrey-lin-greenleaf/01_working/_view/v04g_C_Plan.png'), width: 1600, height: 1000)
puts "saved: #{m.save}"
