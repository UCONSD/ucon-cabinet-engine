# UCON-MODEL: JL_KIT_MEP
# 1095d - WRITES style only. 1095c check: pale RI scenes still grey with washed-out lines -> the reused style had fog
# on. Fog off; edges 130 grey on white.
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
m.options['PageOptions']['ShowTransition'] = false
pale = m.styles.find { |s| s.name == 'JL pale (RI)' } or raise 'STOP: no pale style'
pg = m.pages['M W']; m.pages.selected_page = pg
m.styles.selected_style = pale
ro = m.rendering_options
puts "before: fog #{ro['DisplayFog']}, rm #{ro['RenderMode']}"
ro['DisplayFog'] = false
m.styles.update_selected_style
VD = File.expand_path('~/dev/jeffrey-lin-greenleaf/01_working/_view')
%w[M\ W M\ S].each do |nm|
  m.pages.selected_page = m.pages[nm]
  m.active_view.write_image(filename: File.join(VD, "v04d_#{nm.tr(' ', '_')}.png"), width: 1600, height: 1000)
end
puts "after: fog #{m.rendering_options['DisplayFog']}; saved: #{m.save}"
