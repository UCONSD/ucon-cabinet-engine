# UCON-MODEL: INESSA_KIT_MEP
# INESSA_84: tags of the M scenes - each elevation shows only its own wall (skill: everything in front of the wall hidden);
# plan without the countertop. Visibility set, pg.update(32) WITHOUT selecting the page. Geometry unchanged.
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'INESSA_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
BASE = ['INESSA Ceiling', 'INESSA Spare parts', 'INESSA VERIFY hidden', 'ASIS Dims', 'ASIS Points'].freeze
PER = {
  'M Plan' => ['INESSA Top by others'],
  'M W1' => ['INESSA D diagonal', 'INESSA W2 sink wall', 'ASIS D', 'ASIS W2', 'ASIS W3', 'INESSA Top by others'],
  'M W2' => ['INESSA D diagonal', 'INESSA W1 fridge wall', 'ASIS D', 'ASIS W1', 'INESSA Top by others'],
  'M D' => ['INESSA W1 fridge wall', 'INESSA W2 sink wall', 'ASIS W1', 'ASIS W2', 'ASIS W3', 'INESSA Top by others'],
  'M ISO' => []
}.freeze
m.start_operation('INESSA MEP scene tags', true)
vis = m.layers.map { |l| [l, l.visible?] }
PER.each do |n, extra|
  pg = m.pages[n] or raise "STOP: no scene #{n}"
  hide = BASE + extra
  m.layers.each { |l| l.visible = !hide.include?(l.name) unless l == m.layers[0] }
  pg.update(32)
  puts "#{n}: hidden #{pg.layers.map(&:name).join('|')}"
end
vis.each { |l, s| l.visible = s }
m.commit_operation
puts "saved: #{m.save}"
