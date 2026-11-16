# UCON-MODEL: INESSA_KIT_MEP
# INESSA_91 (read only): unit 10 geometry by material / connected parts, in the diagonal frame.
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'INESSA_KIT_MEP.skp'
S = Math.sqrt(0.5)
O = Geom::Point3d.new(0, -951.8.mm, 0)
U = Geom::Vector3d.new(S, S, 0); N = Geom::Vector3d.new(S, -S, 0)
fr = ->(pt) { v = pt - O; [(v % U).to_mm, (v % N).to_mm, pt.z.to_mm] }
g = m.entities.grep(Sketchup::Group).find { |x| x.name =~ /\AID 10 / }
t = g.transformation
ents = g.entities
puts "entities: #{ents.size}; groups #{ents.grep(Sketchup::Group).size} comps #{ents.grep(Sketchup::ComponentInstance).size} faces #{ents.grep(Sketchup::Face).size}"
seen = {}
parts = []
ents.grep(Sketchup::Face).each do |f|
  next if seen[f]
  set = f.all_connected.grep(Sketchup::Face)
  set.each { |x| seen[x] = true }
  pts = set.flat_map { |x| x.vertices.map { |v| fr.(v.position.transform(t)) } }
  a = pts.map { |p| p[0] }; d = pts.map { |p| p[1] }; z = pts.map { |p| p[2] }
  mats = set.map { |x| x.material ? x.material.display_name : '-' }.tally.max_by { |_, c| c }[0]
  parts << [a.min, a.max, d.min, d.max, z.min, z.max, set.size, mats]
end
parts.sort_by { |p| [-p[5], p[0]] }.each do |a0, a1, d0, d1, z0, z1, n, mt|
  next if n < 4 && (z1 - z0) < 3
  puts format('along %6.0f..%6.0f (%4.0f)  depth %5.0f..%5.0f (%4.0f)  z %6.1f..%6.1f (%5.1f)  faces %4d  %s', a0, a1, a1 - a0, d0, d1, d1 - d0, z0, z1, z1 - z0, n, mt)
end
ents.grep(Sketchup::ComponentInstance).each { |c| puts "comp #{c.definition.name}" }
