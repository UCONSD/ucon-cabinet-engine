# UCON-MODEL: JL_KIT_MEP
# 1083 - WRITES styles only. The pages of 1082 share one style, so their RenderMode did not stick (all RM 1).
# Uses three of the dealer's existing styles as page styles: one set to wireframe (M W, M S), one to hidden line
# (A W, A S, A IW, A IE), one to shaded (M Plan, M ISO); assigns them with pg.update(2). Check images after. Geometry unchanged.
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
st = m.styles.to_a
puts "styles: #{st.map(&:name).inspect}"
raise "STOP: need 3 styles, have #{st.size}" if st.size < 3
pick = { 0 => st[0], 1 => st[1], 2 => st[2] }   # mode -> style
names = { 0 => 'JL wireframe (MEP elevations)', 1 => 'JL hidden line (A sheets)', 2 => 'JL shaded (plan, iso)' }
MODE = { 'M Plan' => 2, 'M W' => 0, 'M S' => 0, 'A W' => 1, 'A S' => 1, 'A IW' => 1, 'A IE' => 1, 'M ISO' => 2 }
m.options['PageOptions']['ShowTransition'] = false
pick.each do |mode, s|
  m.styles.selected_style = s
  ro = m.rendering_options
  ro['RenderMode'] = mode
  ro['Texture'] = false if mode == 1
  ro['DisplayColorByLayer'] = false
  ro['DrawGround'] = false; ro['DrawHorizon'] = false
  m.styles.update_selected_style
  s.name = names[mode] rescue nil
end
MODE.each do |n, mode|
  pg = m.pages[n] or raise "STOP: no page #{n}"
  m.pages.selected_page = pg
  m.styles.selected_style = pick[mode]
  pg.update(2)
end
VD = File.expand_path('~/dev/jeffrey-lin-greenleaf/01_working/_view')
MODE.each_key do |n|
  pg = m.pages[n]; m.pages.selected_page = pg
  m.active_view.write_image(filename: File.join(VD, "mep_#{n.tr(' ', '_')}.png"), width: 1400, height: 900)
  puts format('%-7s style %-32s RM %s', n, (pg.style.name rescue '-'), m.rendering_options['RenderMode'])
end
puts "saved: #{m.save}"
