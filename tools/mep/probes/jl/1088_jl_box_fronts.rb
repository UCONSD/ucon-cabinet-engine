# UCON-MODEL: JL_KIT_MEP
# 1088 - WRITES (adds edges only). Dealer items are flat face soup (1087: no sub-groups), so 1086 traced no fronts.
# Here: per item, the faces whose normal points out of the front and that lie in the front band (within 30 mm of the
# outermost front plane), area > 0.015 m2 -> their 2D bounds = door / drawer fronts. Outer rectangles only.
# Drawn as rectangles 1 mm proud on the front of our box group 'B##'. Then re-renders N W / N S / N IW for a check.
require 'json'
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
JL = File.expand_path('~/dev/jeffrey-lin-greenleaf')
LAY = JSON.parse(File.read(File.join(JL, '01_working/v0.1_build/layout_dealer_v0_1.json')))
mm = ->(v) { v / 25.4 }
P = ->(x, y, z) { Geom::Point3d.new(mm.(x), mm.(y), mm.(z)) }
dg = m.entities.grep(Sketchup::Group).find { |g| g.name.start_with?('JL DEALER MODEL') } or raise 'STOP: no dealer group'
root = m.entities.grep(Sketchup::Group).find { |g| g.name == 'JL BOXES (UCON)' } or raise 'STOP: no boxes (1086)'
raise 'STOP: fronts already added' if root.get_attribute('UCON_JL', 'fronts')
front_of = lambda do |c|
  case c['run']
  when 'W', 'H' then [0, 1]
  when 'S' then [1, 1]
  when 'I' then c['x0'] < 2000 && c['x1'] < 2500 ? [0, -1] : [0, 1]
  end
end
items = {}
dg.entities.each { |e| (it = e.get_attribute('UCON_JL', 'item')) && (items[it] ||= []) << e }
res = {}
LAY['cabinets'].each do |c|
  next if %w[panel filler hood].include?(c['kind'])
  ax, sg = front_of.(c)
  cand = []
  Array(items[c['item']]).each do |e|
    t = dg.transformation * e.transformation
    e.entities.grep(Sketchup::Face).each do |f|
      n = f.normal.transform(t); nv = [n.x, n.y, n.z]
      next unless nv[ax] * sg > 0.98
      next if f.area * 0.00064516 < 0.015 # in2 -> m2
      vs = f.outer_loop.vertices.map { |v| v.position.transform(t) }
      w = vs.map { |p| [p.x.to_mm, p.y.to_mm, p.z.to_mm] }
      d = w.map { |q| q[ax] }.sum / w.size
      a = w.map { |q| q[1 - ax] }; z = w.map { |q| q[2] }
      cand << [d, a.min, a.max, z.min, z.max]
    end
  end
  next if cand.empty?
  fp = sg > 0 ? cand.map(&:first).max : cand.map(&:first).min
  band = cand.select { |d, *| (d - fp).abs < 30 }.map { |_, a0, a1, z0, z1| [a0.round, a1.round, z0.round, z1.round] }.uniq
  band.reject! { |r| band.any? { |q| q != r && q[0] <= r[0] + 2 && q[1] >= r[1] - 2 && q[2] <= r[2] + 2 && q[3] >= r[3] - 2 } }
  band.select! { |a0, a1, z0, z1| (a1 - a0) > 100 && (z1 - z0) > 60 }
  res[c['item']] = [fp, band]
end
m.start_operation('1088 JL box fronts', true)
n = 0
root.entities.grep(Sketchup::Group).each do |g|
  it = g.get_attribute('UCON_JL', 'item'); next unless res[it]
  c = LAY['cabinets'].find { |cc| cc['item'] == it }
  ax, sg = front_of.(c)
  face = ax == 0 ? (sg > 0 ? c['x1'] + 1 : c['x0'] - 1) : c['y1'] + 1
  res[it][1].each do |a0, a1, z0, z1|
    q = ax == 0 ? [P.(face, a0, z0), P.(face, a1, z0), P.(face, a1, z1), P.(face, a0, z1)] : [P.(a0, face, z0), P.(a1, face, z0), P.(a1, face, z1), P.(a0, face, z1)]
    4.times { |i| g.entities.add_line(q[i], q[(i + 1) % 4]) }
    n += 1
  end
end
root.set_attribute('UCON_JL', 'fronts', n)
m.commit_operation
res.each { |k, (fp, b)| puts "##{k}: front plane #{fp.round}, #{b.size} fronts #{b.map { |r| "#{r[1] - r[0]}x#{r[3] - r[2]}@#{r[2]}" }.join(' ')}" }
puts "fronts drawn: #{n}"
VD = File.join(JL, '01_working/_view')
%w[N\ W N\ S N\ IW].each do |nm|
  m.pages.selected_page = m.pages[nm]
  m.active_view.write_image(filename: File.join(VD, "v03_#{nm.tr(' ', '_')}.png"), width: 1600, height: 1000)
end
puts "saved: #{m.save}"
