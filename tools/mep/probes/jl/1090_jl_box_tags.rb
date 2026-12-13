# UCON-MODEL: JL_KIT_MEP
# 1090 - WRITES tags / adds plan outlines. 1086 checks: (1) N W and N S showed the island in front of the run - island
# boxes go to their own tag 'JL boxes island'; (2) the dashed wall-unit tag made wall units dashed in the elevations
# too (NKBA: dashed only on the plan). Upper boxes -> solid tag 'JL boxes upper'; for the plan a footprint outline
# group 'P## ...' on the dashed tag 'JL boxes wall'. Scenes: plan = base + island + wall (dashed); W / S elevations =
# base + upper + top (no island); island elevations = island + top. Deletes nothing.
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
root = m.entities.grep(Sketchup::Group).find { |g| g.name == 'JL BOXES (UCON)' } or raise 'STOP: no boxes'
raise 'STOP: 1090 ran' if root.get_attribute('UCON_JL', 'tags_1090')
mm = ->(v) { v / 25.4 }
P = ->(x, y, z) { Geom::Point3d.new(mm.(x), mm.(y), mm.(z)) }
m.options['PageOptions']['ShowTransition'] = false
m.start_operation('1090 JL box tags', true)
ti = m.layers['JL boxes island'] || m.layers.add('JL boxes island')
tu = m.layers['JL boxes upper'] || m.layers.add('JL boxes upper')
tw = m.layers['JL boxes wall'] or raise 'STOP: no wall tag'
ni = nu = np = 0
root.entities.grep(Sketchup::Group).to_a.each do |g|
  next unless g.name =~ /\AB\d\d/
  if g.layer == tw
    g.layer = tu; nu += 1
    bb = g.bounds
    x0, x1 = bb.min.x.to_mm, bb.max.x.to_mm; y0, y1 = bb.min.y.to_mm, bb.max.y.to_mm
    pg = root.entities.add_group; pg.name = g.name.sub(/\AB/, 'P'); pg.layer = tw
    q = [P.(x0, y0, 2700), P.(x1, y0, 2700), P.(x1, y1, 2700), P.(x0, y1, 2700)]
    4.times { |i| pg.entities.add_line(q[i], q[(i + 1) % 4]) }
    np += 1
  elsif g.bounds.min.x.to_mm > 1500 && g.bounds.min.y.to_mm > 1500
    g.layer = ti; ni += 1
  end
end
root.set_attribute('UCON_JL', 'tags_1090', true)
m.commit_operation
puts "island boxes #{ni}, upper boxes #{nu}, plan outlines #{np}"
SHOWN = {
  'N Plan' => ['JL boxes base', 'JL boxes island', 'JL boxes wall', 'JL shell A-2.2 (S0-CD)'],
  'N W' => ['JL boxes base', 'JL boxes upper', 'JL boxes top', 'JL boxes fronts', 'JL shell A-2.2 (S0-CD)'],
  'N S' => ['JL boxes base', 'JL boxes upper', 'JL boxes top', 'JL boxes fronts', 'JL shell A-2.2 (S0-CD)'],
  'N IW' => ['JL boxes island', 'JL boxes top', 'JL boxes fronts'],
  'N IE' => ['JL boxes island', 'JL boxes top', 'JL boxes fronts']
}
BOXT = ['JL boxes base', 'JL boxes island', 'JL boxes wall', 'JL boxes upper', 'JL boxes top', 'JL boxes fronts', 'JL fronts 1088 (rejected)']
# every other scene: no box tag at all
m.pages.each do |pg|
  next unless pg.use_hidden_layers?
  hidden = (pg.layers rescue []).map(&:name)
  vis = m.layers.map { |l| [l, l.visible?] }
  m.layers.each { |l| l.visible = !hidden.include?(l.name) unless l == m.layers[0] }
  if (show = SHOWN[pg.name])
    BOXT.each { |n| m.layers[n].visible = show.include?(n) if m.layers[n] }
    m.layers['JL shell A-2.2 (S0-CD)'].visible = show.include?('JL shell A-2.2 (S0-CD)')
  else
    BOXT.each { |n| m.layers[n].visible = false if m.layers[n] }
  end
  pg.update(32)
  vis.each { |l, s| l.visible = s }
end
VD = File.expand_path('~/dev/jeffrey-lin-greenleaf/01_working/_view')
%w[N\ Plan N\ W N\ S N\ IW N\ IE].each do |nm|
  m.pages.selected_page = m.pages[nm]
  m.active_view.write_image(filename: File.join(VD, "v03_#{nm.tr(' ', '_')}.png"), width: 1600, height: 1000)
end
m.pages.each { |pg| puts "#{pg.name}: hidden #{(pg.layers rescue []).map(&:name).join('|')}" if pg.name.start_with?('N ') }
puts "saved: #{m.save}"
