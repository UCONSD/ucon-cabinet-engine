# UCON-MODEL: JL_KIT_MEP
# 1084 - WRITES tags/styles only. Dealer countertops (#50-#52) -> own tag 'JL top (dealer)', hidden in M Plan (template: plan
# without the top). White background in the three JL page styles. Pages updated with pg.update(32) without selecting them.
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
m.options['PageOptions']['ShowTransition'] = false
m.start_operation('1084 JL tops tag', true)
tt = m.layers['JL top (dealer)'] || m.layers.add('JL top (dealer)')
dg = m.entities.grep(Sketchup::Group).find { |g| g.name.start_with?('JL DEALER MODEL') } or raise 'STOP: no dealer group'
n = 0
dg.entities.each do |e|
  next unless [50, 51, 52].include?(e.get_attribute('UCON_JL', 'item'))
  e.layer = tt; n += 1
end
m.commit_operation
puts "tops moved: #{n}"
HIDE_TOP = ['M Plan']
m.pages.each do |pg|
  hidden = (pg.layers rescue []).map(&:name)
  vis = m.layers.map { |l| [l, l.visible?] }
  m.layers.each { |l| l.visible = !hidden.include?(l.name) unless l == m.layers[0] }
  tt.visible = !HIDE_TOP.include?(pg.name)
  pg.update(32) if pg.use_hidden_layers?
  vis.each { |l, s| l.visible = s }
end
cur = m.pages.selected_page
m.styles.each do |s|
  next unless s.name.start_with?('JL ')
  m.styles.selected_style = s
  m.rendering_options['BackgroundColor'] = Sketchup::Color.new(255, 255, 255)
  m.rendering_options['DrawGround'] = false; m.rendering_options['DrawHorizon'] = false
  m.styles.update_selected_style
end
VD = File.expand_path('~/dev/jeffrey-lin-greenleaf/01_working/_view')
%w[M\ Plan A\ S A\ IW].each do |nm|
  m.pages.selected_page = m.pages[nm]
  m.active_view.write_image(filename: File.join(VD, "mep_#{nm.tr(' ', '_')}.png"), width: 1400, height: 900)
end
m.pages.each { |pg| puts "#{pg.name}: hidden #{(pg.layers rescue []).map(&:name).join('|')}" }
puts "saved: #{m.save}"
