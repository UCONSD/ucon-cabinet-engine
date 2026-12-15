# UCON-MODEL: JL_KIT_MEP
# 1094 - READ ONLY. For every front of our boxes (tag 'JL boxes fronts') and every box without fronts: shoot a ray
# from 400 mm outside the front plane at its centre towards the box and record the first DEALER face hit and its
# material (front material of the dealer = finish to put on our box). Writes 01_working/v0.4_build/fronts_1094.json.
# Visibility is restored at the end. Changes nothing in the model.
require 'json'
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
OUT = File.expand_path('~/dev/jeffrey-lin-greenleaf/01_working/v0.4_build')
mm = ->(v) { v / 25.4 }
P = ->(x, y, z) { Geom::Point3d.new(mm.(x), mm.(y), mm.(z)) }
r1 = ->(v) { (v * 10).round / 10.0 }
root = m.entities.grep(Sketchup::Group).find { |g| g.name == 'JL BOXES (UCON)' } or raise 'STOP: no boxes'
dg = m.entities.grep(Sketchup::Group).find { |g| g.name.start_with?('JL DEALER MODEL') } or raise 'STOP: no dealer'
tf = m.layers['JL boxes fronts'] or raise 'STOP: no fronts tag'

# fronts: faces (or groups) on the fronts tag anywhere under root, world coordinates
fronts = []
walk = lambda do |ents, tr, owner|
  ents.each do |e|
    if e.is_a?(Sketchup::Face) && (e.layer == tf || (owner && owner.layer == tf))
      pts = e.outer_loop.vertices.map { |v| v.position.transform(tr) }
      n = e.normal.transform(tr).normalize
      fronts << [pts, n, owner]
    elsif e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
      d = e.respond_to?(:definition) ? e.definition : nil
      walk.(d.entities, tr * e.transformation, (e.layer == tf ? e : owner) || e) if d
    end
  end
end
walk.(root.entities, root.transformation, nil)

# hide everything except the dealer for the ray test
vis = m.layers.map { |l| [l, l.visible?] }
hid = m.entities.to_a.select { |e| e.respond_to?(:hidden?) && e != dg && !e.hidden? }
hid.each { |e| e.hidden = true }
m.layers.each { |l| l.visible = true }
dealer_mat = lambda do |path|
  f = path.last
  mat = f.respond_to?(:material) && f.material
  mat ||= path.reverse.find { |e| e.respond_to?(:material) && e.material }&.material
  mat ? mat.name : '(default)'
end
box_of = lambda do |c|
  root.entities.grep(Sketchup::Group).find do |g|
    next false unless g.name =~ /\AB\d\d/
    b = g.bounds
    c.x.between?(b.min.x - 0.2, b.max.x + 0.2) && c.y.between?(b.min.y - 0.2, b.max.y + 0.2) && c.z.between?(b.min.z - 0.2, b.max.z + 0.2)
  end
end
rows = []
fronts.each_with_index do |(pts, n, owner), i|
  c = Geom::Point3d.new(pts.sum(&:x) / pts.size, pts.sum(&:y) / pts.size, pts.sum(&:z) / pts.size)
  # make the normal point out of the box: the box centre is behind the front
  bx = box_of.(c)
  if bx
    bc = bx.bounds.center
    n = n.reverse if (bc - c).dot(n) > 0
  end
  hits = []
  [[0, 0], [-0.25, 0.25], [0.25, -0.25]].each do |du, dv|
    q = c.offset(n, mm.(400))
    r = m.raytest([q, n.reverse], true)
    hits << (r ? [r1.((r[0].distance(q)).to_mm - 400), dealer_mat.(r[1])] : nil)
  end
  xs = pts.map { |p| r1.(p.x.to_mm) }.minmax; ys = pts.map { |p| r1.(p.y.to_mm) }.minmax; zs = pts.map { |p| r1.(p.z.to_mm) }.minmax
  rows << { 'i' => i, 'box' => bx&.name, 'b' => [xs, ys, zs].flatten, 'n' => n.to_a.map { |v| v.round(2) }, 'hit' => hits.first }
end
hid.each { |e| e.hidden = false }
vis.each { |l, s| l.visible = s }
File.write(File.join(OUT, 'fronts_1094.json'), JSON.pretty_generate(rows))
by = rows.group_by { |r| r['hit'] && r['hit'][1] }.map { |k, v| [k, v.size] }
puts "fronts #{rows.size}; by dealer material: #{by.inspect}"
puts "no box: #{rows.count { |r| r['box'].nil? }}, no hit: #{rows.count { |r| r['hit'].nil? }}"
