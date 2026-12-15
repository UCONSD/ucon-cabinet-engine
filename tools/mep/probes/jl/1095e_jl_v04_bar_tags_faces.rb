# UCON-MODEL: JL_KIT_MEP
# 1095e - WRITES (adds faces, retags, deletes nothing). Checks of the v0.4 sets (1096b):
#  (a) the bar boxes (S run) stood in front of the W run in every W elevation (marble end panel 24 over tall unit 2) ->
#      tags 'JL boxes bar' (bases, panels, fridge, top 51) and 'JL boxes bar upper' (17, 20, 25, 26); hidden in the
#      W elevations; bar uppers also hidden in the plans (the dashed outlines stay);
#  (b) upper units and the hood were edges only (1086) -> no colour; faces added from each group's own bounds;
#  (c) F4 (glass doors) opaque - the raster lost the transparency and drew white.
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
root = m.entities.grep(Sketchup::Group).find { |g| g.name == 'JL BOXES (UCON)' } or raise 'STOP: no boxes'
raise 'STOP: 1095e ran' if root.get_attribute('UCON_JL', 'v04_1095e')
m.options['PageOptions']['ShowTransition'] = false
m.start_operation('1095e bar tags + faces', true)
tb = m.layers['JL boxes bar'] || m.layers.add('JL boxes bar')
tbu = m.layers['JL boxes bar upper'] || m.layers.add('JL boxes bar upper')
BAR = [16, 18, 19, 21, 22, 23, 24]
BARU = [17, 20, 25, 26]
nb = nu = nf = 0
root.entities.grep(Sketchup::Group).each do |g|
  it = g.get_attribute('UCON_JL', 'item')
  if g.name == 'TOP 51' || BAR.include?(it)
    g.layer = tb; nb += 1
  elsif BARU.include?(it)
    g.layer = tbu; nu += 1
  end
  next unless it && g.entities.grep(Sketchup::Face).empty?
  bb = g.definition.bounds
  x0, y0, z0 = bb.min.to_a; x1, y1, z1 = bb.max.to_a
  f = g.entities.add_face([[x0, y0, z0], [x1, y0, z0], [x1, y1, z0], [x0, y1, z0]].map { |a| Geom::Point3d.new(*a) })
  f.reverse! if f.normal.z < 0
  f.pushpull(z1 - z0)
  nf += 1
end
f4 = m.materials.find { |mt| mt.name.start_with?('JL F4') }
f4.alpha = 1.0 if f4
puts "bar boxes #{nb}, bar uppers #{nu}, faces added to #{nf} edge-only boxes"
W_SC = ['N W', 'C W', 'M W']
NO_BARU = W_SC + ['N Plan', 'C Plan', 'M Plan', 'N IW', 'N IE', 'C ISO I']
m.pages.each do |pg|
  next unless pg.use_hidden_layers?
  hidden = (pg.layers rescue []).map(&:name)
  vis = m.layers.map { |l| [l, l.visible?] }
  m.layers.each { |l| l.visible = !hidden.include?(l.name) unless l == m.layers[0] }
  base_on = !hidden.include?('JL boxes base')
  tb.visible = base_on && !W_SC.include?(pg.name)
  tb.visible = true if pg.name == 'C ISO S'
  tbu.visible = !NO_BARU.include?(pg.name) && (base_on || pg.name.start_with?('C ISO'))
  tb.visible = false if pg.name == 'C ISO I'
  pg.update(32)
  vis.each { |l, s| l.visible = s }
end
root.set_attribute('UCON_JL', 'v04_1095e', true)
m.commit_operation
VD = File.expand_path('~/dev/jeffrey-lin-greenleaf/01_working/_view')
%w[N\ Plan C\ W C\ S N\ W C\ ISO\ W C\ ISO\ S].each do |nm|
  m.pages.selected_page = m.pages[nm]
  m.active_view.write_image(filename: File.join(VD, "v04e_#{nm.tr(' ', '_')}.png"), width: 1600, height: 1000)
  puts "#{nm}: hidden #{(m.pages[nm].layers rescue []).map(&:name).grep(/bar/).inspect}"
end
puts "saved: #{m.save}"
