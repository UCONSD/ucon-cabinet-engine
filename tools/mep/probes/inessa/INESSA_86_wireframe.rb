# UCON-MODEL: INESSA_KIT_MEP
# INESSA_86: M W1 / M W2 / M D - wireframe set on the page itself (the LayOut set showed them shaded: blocking bands hidden).
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'INESSA_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
m.start_operation('INESSA MEP wireframe', true)
['M W1', 'M W2', 'M D'].each do |n|
  pg = m.pages[n]
  pg.rendering_options['RenderMode'] = 0
  pg.rendering_options['Texture'] = false rescue nil
  puts "#{n}: RenderMode #{pg.rendering_options['RenderMode']} style #{pg.style ? pg.style.name : '-'}"
end
m.commit_operation
puts "saved: #{m.save}"
