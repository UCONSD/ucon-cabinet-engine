# UCON-MODEL: JL_KIT_MEP
# 1087 - READ ONLY. Why 1086 found no fronts: the structure of dealer items 5, 6, 13, 22 (children per level, bbox in world mm).
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_MEP.skp'
dg = m.entities.grep(Sketchup::Group).find { |g| g.name.start_with?('JL DEALER MODEL') } or raise 'no dealer group'
wbb = lambda do |ent, tr|
  bb = ent.bounds
  pts = (0..7).map { |i| bb.corner(i).transform(tr) }
  [pts.map { |p| p.x.to_mm }.minmax, pts.map { |p| p.y.to_mm }.minmax, pts.map { |p| p.z.to_mm }.minmax].map { |a, b| "#{a.round}..#{b.round}" }.join(' ')
end
dump = lambda do |ents, tr, depth, lim|
  ents.each do |e|
    if e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
      ch = e.respond_to?(:definition) ? e.definition.entities : e.entities
      nf = ch.grep(Sketchup::Face).size
      puts "#{'  ' * depth}#{e.class.name.split('::').last[0, 4]} '#{(e.name.empty? ? (e.respond_to?(:definition) ? e.definition.name : '') : e.name)[0, 40]}' faces #{nf} | #{wbb.(e, tr)}"
      dump.(ch, tr * e.transformation, depth + 1, lim) if depth < lim
    end
  end
end
[5, 6, 13, 22].each do |it|
  es = dg.entities.select { |e| e.get_attribute('UCON_JL', 'item') == it }
  puts "== item #{it}: #{es.size} entities"
  es.each do |e|
    ch = e.respond_to?(:definition) ? e.definition.entities : e.entities
    puts "#{e.class.name.split('::').last} '#{e.name[0, 50]}' faces #{ch.grep(Sketchup::Face).size} groups #{ch.count { |k| k.is_a?(Sketchup::Group) || k.is_a?(Sketchup::ComponentInstance) }} | #{wbb.(e, dg.transformation)}"
    dump.(ch, dg.transformation * e.transformation, 1, 3)
  end
end
