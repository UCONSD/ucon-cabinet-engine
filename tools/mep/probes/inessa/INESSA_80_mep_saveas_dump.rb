# UCON-MODEL: INESSA_ROOM_ASIS
# INESSA_80 (2026-11-16): MEP sample for ECDS. Saves the open INESSA_ROOM_ASIS as the new live model ~/Documents/INESSA_KIT_MEP.skp
# (ROOM_ASIS on disk stays as it is), then dumps groups / tags / scenes to plan the MEP layer. No geometry change.
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'INESSA_ROOM_ASIS.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
NEW = File.expand_path('~/Documents/INESSA_KIT_MEP.skp')
raise "STOP: exists #{NEW}" if File.exist?(NEW)
puts "save as: #{m.save(NEW)}  now #{m.path}"
def dump(ents, tr, depth, out)
  ents.grep(Sketchup::Group).concat(ents.grep(Sketchup::ComponentInstance)).each do |g|
    b = Geom::BoundingBox.new
    g.bounds.corners.each { |c| b.add(c.transform(tr)) }
    at = g.attribute_dictionary('UCON_INST') ? g.attribute_dictionary('UCON_INST').to_h : {}
    at2 = g.attribute_dictionary('UCON_ROOM') ? g.attribute_dictionary('UCON_ROOM').to_h : {}
    nm = g.respond_to?(:name) && !g.name.to_s.empty? ? g.name : (g.respond_to?(:definition) ? g.definition.name : '?')
    out << format('%s%-46s %-16s x %7.1f..%7.1f y %7.1f..%7.1f z %6.0f..%6.0f %s %s', '  ' * depth, nm[0, 46], g.layer.name[0, 16],
                  b.min.x.to_mm, b.max.x.to_mm, b.min.y.to_mm, b.max.y.to_mm, b.min.z.to_mm, b.max.z.to_mm,
                  at.empty? ? '' : at.inspect[0, 160], at2.empty? ? '' : at2.inspect[0, 200])
  end
end
out = []
dump(m.entities, IDENTITY, 0, out)
puts out
puts "tags: #{m.layers.map { |l| "#{l.name}#{l.visible? ? '' : '(h)'}" }.join(', ')}"
m.pages.each { |pg| puts "scene #{pg.name}: persp #{pg.camera.perspective?} eye #{pg.camera.eye.to_a.map { |v| v.to_mm.round }} tgt #{pg.camera.target.to_a.map { |v| v.to_mm.round }} hidden #{pg.hidden_layers.map(&:name).join('|')}" }
m.attribute_dictionaries.to_a.each { |d| puts "model dict #{d.name}: #{d.to_h.inspect[0, 600]}" } if m.attribute_dictionaries
