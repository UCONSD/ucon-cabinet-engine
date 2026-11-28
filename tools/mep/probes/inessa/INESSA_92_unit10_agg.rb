# UCON-MODEL: INESSA_KIT_MEP
# INESSA_92 (read only): unit 10 faces aggregated by height band and material, in the diagonal frame.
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
agg = Hash.new { |h, k| h[k] = [1e9, -1e9, 1e9, -1e9, 1e9, -1e9, 0] }
ents.grep(Sketchup::Face).each do |f|
  mt = f.material ? f.material.display_name : (f.back_material ? 'b:' + f.back_material.display_name : '-')
  pts = f.vertices.map { |v| fr.(v.position.transform(t)) }
  zc = pts.map { |p| p[2] }.max
  band = zc > 892 ? 'TOP>892' : (pts.map { |p| p[2] }.min < 80 ? 'LOW<80' : 'MID')
  r = agg[[band, mt]]
  pts.each { |a, d, z| r[0] = [r[0], a].min; r[1] = [r[1], a].max; r[2] = [r[2], d].min; r[3] = [r[3], d].max; r[4] = [r[4], z].min; r[5] = [r[5], z].max }
  r[6] += f.area.to_f * 645.16 / 1e6
end
agg.sort.each { |(b, mt), r| puts format('%-8s %-28s along %6.0f..%6.0f (%4.0f) depth %5.0f..%5.0f (%4.0f) z %6.1f..%6.1f area %.3f m2', b, mt[0, 28], r[0], r[1], r[1] - r[0], r[2], r[3], r[3] - r[2], r[4], r[5], r[6]) }
