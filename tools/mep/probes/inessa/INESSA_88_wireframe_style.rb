# UCON-MODEL: INESSA_KIT_MEP
# INESSA_88: the page style overrides pg.rendering_options - select each elevation page, set wireframe on the model,
# update the selected style, pg.update(2). Stored hidden tags of these pages are already right (INESSA_84). Then a check image.
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'INESSA_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
m.options['PageOptions']['ShowTransition'] = false
cur = m.pages.selected_page
['M W1', 'M W2', 'M D'].each do |n|
  pg = m.pages[n]
  m.pages.selected_page = pg
  m.rendering_options['RenderMode'] = 0
  m.styles.update_selected_style
  pg.update(2)
  puts "#{n}: model RM #{m.rendering_options['RenderMode']} page RM #{pg.rendering_options['RenderMode']} style #{pg.style.name rescue '-'} hidden #{pg.layers.map(&:name).size}"
end
f = File.expand_path('~/dev/_claude/INESSA_src/_view/mep_M_W1.png')
m.pages.selected_page = m.pages['M W1']
m.active_view.write_image(filename: f, width: 1000, height: 650)
m.pages.selected_page = cur if cur
puts "saved: #{m.save}"
