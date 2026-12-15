# UCON-MODEL: JL_KIT_MEP
# 1094b - READ ONLY (1094 found 0 fronts: fronts are edges on the box faces, so sample per box). For every front of our boxes (tag 'JL boxes fronts') and every box without fronts: shoot a ray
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

# boxes: front side from the name / position (W run +x, S run +y, island west bank -x, east bank +x)
dir_of = lambda do |g|
  b = g.bounds
  return Geom::Vector3d.new(-1, 0, 0) if g.name =~ /Island west|Wine cooler|Island end panel/ && g.name !~ /east/
  return Geom::Vector3d.new(1, 0, 0) if g.name =~ /Island east/
  return Geom::Vector3d.new(1, 0, 0) if b.max.x.to_mm < 800
  Geom::Vector3d.new(0, 1, 0)
end
fronts = root.entities.grep(Sketchup::Group).select { |g| g.name =~ /\AB\d\d/ }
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
fronts.each do |g|
  n = dir_of.(g)
  b = g.bounds
  res = Hash.new(0); dist = []
  [0.2, 0.5, 0.8].each do |fu|
    [0.15, 0.5, 0.85].each do |fz|
      x = n.x.abs > 0 ? (n.x > 0 ? b.max.x : b.min.x) : b.min.x + (b.max.x - b.min.x) * fu
      y = n.y.abs > 0 ? b.max.y : b.min.y + (b.max.y - b.min.y) * fu
      z = b.min.z + (b.max.z - b.min.z) * fz
      q = Geom::Point3d.new(x, y, z).offset(n, mm.(400))
      r = m.raytest([q, n.reverse], true)
      next unless r
      d = r[0].distance(q).to_mm - 400
      next if d > 80
      res[dealer_mat.(r[1])] += 1; dist << r1.(d)
    end
  end
  rows << { 'box' => g.name, 'dir' => n.to_a.map(&:round), 'mats' => res.sort_by { |_, v| -v }, 'dist' => dist }
end
hid.each { |e| e.hidden = false }
vis.each { |l, s| l.visible = s }
File.write(File.join(OUT, 'fronts_1094.json'), JSON.pretty_generate(rows))
rows.each { |r| puts "#{r['box'][0, 44].ljust(44)} #{r['dir'].inspect} #{r['mats'].inspect} #{r['dist'].minmax.inspect}" }
