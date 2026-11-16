# UCON-MODEL: INESSA_KIT_MEP
# INESSA_90 (read only): what sits in diagonal unit 10 - children of the group in the unit's own frame (along the diagonal,
# depth from the wall, height): cooktop, oven, sides, bottom. Plus filler 9 / 11.
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'INESSA_KIT_MEP.skp'
S = Math.sqrt(0.5)
O = Geom::Point3d.new(0, -951.8.mm, 0)
U = Geom::Vector3d.new(S, S, 0); N = Geom::Vector3d.new(S, -S, 0)
fr = ->(pt) { v = pt - O; [(v % U).to_mm.round, (v % N).to_mm.round, pt.z.to_mm.round] }
def walk(ents, tr, depth, out, fr, maxd)
  ents.each do |e|
    next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
    t = tr * e.transformation
    pts = []
    d = e.respond_to?(:definition) ? e.definition : e.entities.parent
    d.entities.grep(Sketchup::Edge).each { |ed| ed.vertices.each { |v| pts << v.position.transform(t) } }
    nm = (e.name.to_s.empty? ? (e.respond_to?(:definition) ? e.definition.name : '') : e.name)
    if pts.empty?
      out << "#{'  ' * depth}#{nm[0, 50]} (no own edges)"
    else
      f = pts.map { |p| fr.(p) }
      a = f.map { |x| x[0] }; dd = f.map { |x| x[1] }; z = f.map { |x| x[2] }
      out << format('%s%-50s along %5d..%5d (%4d)  depth %5d..%5d  z %5d..%5d  mat %s', '  ' * depth, nm[0, 50], a.min, a.max, a.max - a.min, dd.min, dd.max, z.min, z.max, (e.material ? e.material.display_name : '-'))
    end
    walk(d.entities, t, depth + 1, out, fr, maxd) if depth < maxd
  end
end
out = []
m.entities.grep(Sketchup::Group).select { |g| g.name =~ /\AID (09|10|11|20) / }.each do |g|
  walk([g], IDENTITY, 0, out, fr, 3)
  out << ''
end
puts out
