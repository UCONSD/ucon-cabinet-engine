# UCON-MODEL: JL_KIT_MEP
# 1092 - WRITES one scene. C ISO (client 3D) looked at the shell walls from outside: shell tag hidden in C ISO only
# (pg.update(32) without selecting the page). Geometry unchanged.
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
m.options['PageOptions']['ShowTransition'] = false
pg = m.pages['C ISO'] or raise 'STOP: no C ISO'
sh = m.layers['JL shell A-2.2 (S0-CD)'] or raise 'STOP: no shell tag'
hidden = (pg.layers rescue []).map(&:name)
vis = m.layers.map { |l| [l, l.visible?] }
m.layers.each { |l| l.visible = !hidden.include?(l.name) unless l == m.layers[0] }
sh.visible = false
pg.update(32)
vis.each { |l, s| l.visible = s }
m.pages.selected_page = pg
m.active_view.write_image(filename: File.expand_path('~/dev/jeffrey-lin-greenleaf/01_working/_view/v03_C_ISO.png'), width: 1600, height: 1000)
puts "C ISO hidden: #{(pg.layers rescue []).map(&:name).join('|')}"
puts "saved: #{m.save}"
