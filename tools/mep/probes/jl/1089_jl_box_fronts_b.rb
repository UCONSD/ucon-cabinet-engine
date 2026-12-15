# UCON-MODEL: JL_KIT_MEP
# 1089 - WRITES (moves 1088's edges to a hidden tag, adds edges). 1088 read inner drawer faces as fronts (#8 plane 108 mm):
# the dealer's face normals are partly reversed. Now: |normal| along the front axis, front plane = the outermost such
# plane AND within 40 mm of the item's front from the layout; faces within 6 mm of it, area > 0.01 m2.
# 1088's rectangles are NOT deleted: moved to tag 'JL fronts 1088 (rejected)', hidden in every scene.
require 'json'
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
JL = File.expand_path('~/dev/jeffrey-lin-greenleaf')
LAY = JSON.parse(File.read(File.join(JL, '01_working/v0.1_build/layout_dealer_v0_1.json')))
mm = ->(v) { v / 25.4 }
P = ->(x, y, z) { Geom::Point3d.new(mm.(x), mm.(y), mm.(z)) }
dg = m.entities.grep(Sketchup::Group).find { |g| g.name.start_with?('JL DEALER MODEL') } or raise 'STOP: no dealer group'
root = m.entities.grep(Sketchup::Group).find { |g| g.name == 'JL BOXES (UCON)' } or raise 'STOP: no boxes'
raise 'STOP: 1089 ran' if root.get_attribute('UCON_JL', 'fronts_b')
front_of = lambda do |c|
  case c['run']
  when 'W', 'H' then [0, 1]
  when 'S' then [1, 1]
  when 'I' then c['x0'] < 2000 && c['x1'] < 2500 ? [0, -1] : [0, 1]
  end
end
cfront = ->(c, ax, sg) { ax == 0 ? (sg > 0 ? c['x1'] : c['x0']) : c['y1'] }
CAB = LAY['cabinets'].to_h { |c| [c['item'], c] }
m.start_operation('1089 JL box fronts b', true)
rej = m.layers['JL fronts 1088 (rejected)'] || m.layers.add('JL fronts 1088 (rejected)')
moved = 0
root.entities.grep(Sketchup::Group).each do |g|
  c = CAB[g.get_attribute('UCON_JL', 'item')] or next
  fc = front_of.(c)
  next unless fc
  ax, sg = fc
  f1 = cfront.(c, ax, sg) + sg
  g.entities.grep(Sketchup::Edge).each do |e|
    next unless e.faces.empty?
    cs = [e.start.position, e.end.position].map { |p| ax == 0 ? p.x.to_mm : p.y.to_mm }
    next unless cs.all? { |v| (v - f1).abs < 0.3 }
    e.layer = rej; moved += 1
  end
end
items = {}
dg.entities.each { |e| (it = e.get_attribute('UCON_JL', 'item')) && (items[it] ||= []) << e }
res = {}
LAY['cabinets'].each do |c|
  next if %w[panel filler hood].include?(c['kind'])
  ax, sg = front_of.(c)
  cf = cfront.(c, ax, sg)
  cand = []
  Array(items[c['item']]).each do |e|
    t = dg.transformation * e.transformation
    e.entities.grep(Sketchup::Face).each do |f|
      n = f.normal.transform(t); nv = [n.x, n.y, n.z]
      next unless nv[ax].abs > 0.98
      next if f.area * 0.00064516 < 0.01
      w = f.outer_loop.vertices.map { |v| p = v.position.transform(t); [p.x.to_mm, p.y.to_mm, p.z.to_mm] }
      d = w.map { |q| q[ax] }.sum / w.size
      next if (d - cf).abs > 40
      a = w.map { |q| q[1 - ax] }; z = w.map { |q| q[2] }
      cand << [d, a.min, a.max, z.min, z.max]
    end
  end
  next if cand.empty?
  fp = sg > 0 ? cand.map(&:first).max : cand.map(&:first).min
  band = cand.select { |d, *| (d - fp).abs < 6 }.map { |_, a0, a1, z0, z1| [a0.round, a1.round, z0.round, z1.round] }.uniq
  band.reject! { |r| band.any? { |q| q != r && q[0] <= r[0] + 2 && q[1] >= r[1] - 2 && q[2] <= r[2] + 2 && q[3] >= r[3] - 2 } }
  band.select! { |a0, a1, z0, z1| (a1 - a0) > 100 && (z1 - z0) > 60 }
  res[c['item']] = [fp, band]
end
tf = m.layers['JL boxes fronts'] || m.layers.add('JL boxes fronts')
n = 0
root.entities.grep(Sketchup::Group).each do |g|
  it = g.get_attribute('UCON_JL', 'item'); next unless res[it]
  c = CAB[it]; ax, sg = front_of.(c)
  face = cfront.(c, ax, sg) + 2 * sg
  res[it][1].each do |a0, a1, z0, z1|
    q = ax == 0 ? [P.(face, a0, z0), P.(face, a1, z0), P.(face, a1, z1), P.(face, a0, z1)] : [P.(a0, face, z0), P.(a1, face, z0), P.(a1, face, z1), P.(a0, face, z1)]
    4.times { |i| e = g.entities.add_line(q[i], q[(i + 1) % 4]); e.layer = tf if e }
    n += 1
  end
end
root.set_attribute('UCON_JL', 'fronts_b', n)
m.commit_operation
# hide the rejected tag in every scene (pg.update(32) without selecting the page)
m.pages.each do |pg|
  next unless pg.use_hidden_layers?
  hidden = (pg.layers rescue []).map(&:name)
  vis = m.layers.map { |l| [l, l.visible?] }
  m.layers.each { |l| l.visible = !hidden.include?(l.name) unless l == m.layers[0] }
  rej.visible = false
  tf.visible = !pg.name.start_with?('M ', 'A ', 'C ') && pg.name != 'N Plan'
  pg.update(32)
  vis.each { |l, s| l.visible = s }
end
rej.visible = false
res.each { |k, (fp, b)| puts "##{k}: plane #{fp.round}, #{b.size}: #{b.map { |r| "#{r[1] - r[0]}x#{r[3] - r[2]}@#{r[2]}" }.join(' ')}" }
puts "1088 edges moved to the rejected tag: #{moved}; fronts drawn: #{n}"
VD = File.join(JL, '01_working/_view')
%w[N\ W N\ S N\ IW].each do |nm|
  m.pages.selected_page = m.pages[nm]
  m.active_view.write_image(filename: File.join(VD, "v03_#{nm.tr(' ', '_')}.png"), width: 1600, height: 1000)
end
puts "saved: #{m.save}"
