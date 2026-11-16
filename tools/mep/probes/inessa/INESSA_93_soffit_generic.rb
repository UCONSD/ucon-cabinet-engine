# UCON-MODEL: INESSA_KIT_MEP
# INESSA_93 (2026-11-16, Andriy, v0.2): (1) soffit 12" over the kitchen along W1 / diagonal / W2, bottom 2412 (ceiling 2717 ASSUMED),
# depth 360 ASSUMED (wall-unit depth + overhang); (2) generic 30" built-in oven in niche 10 (TYPICAL - no spec);
# (3) generic 28" hood insert in the bottom of lift-up 20. Tags 'INESSA Soffit' and 'INESSA Generic appliances';
# all M scenes show them (pg.update(32), page not selected). Existing geometry unchanged.
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'INESSA_KIT_MEP.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
raise 'STOP: soffit exists' if m.entities.grep(Sketchup::Group).any? { |g| g.name.start_with?('Soffit 12') }
S = Math.sqrt(0.5)
mm = ->(v) { v / 25.4 }
W = ->(x, y, z) { Geom::Point3d.new(mm.(x), mm.(y), mm.(z)) }
D = ->(a, d, z) { W.(a * S + d * S, -951.8 + a * S - d * S, z) } # diagonal frame: a along from the W1 end, d out of the wall
CEIL = 2717.0; SOF = 2412.0; DEP = 360.0
def solid(ents, pts, h)
  f = ents.add_face(pts)
  f.reverse! if f.normal.z < 0
  f.pushpull(h)
  f
end
def mat(m, n, rgb, a = 1.0)
  x = m.materials[n] || m.materials.add(n); x.color = Sketchup::Color.new(*rgb); x.alpha = a; x
end
m.start_operation('INESSA v0.2 soffit + generic appliances', true)
begin
  ts = m.layers['INESSA Soffit'] || m.layers.add('INESSA Soffit')
  tg = m.layers['INESSA Generic appliances'] || m.layers.add('INESSA Generic appliances')
  yd = -(951.8 + DEP * Math.sqrt(2) - DEP) # W1 front line meets the diagonal front line
  xd = 951.8 + DEP * Math.sqrt(2) - DEP
  so = m.entities.add_group; so.name = 'Soffit 12" (bottom 2412, ceiling 2717 ASSUMED, depth 360 ASSUMED)'; so.layer = ts
  solid(so.entities, [W.(0, -3529.8, SOF), W.(DEP, -3529.8, SOF), W.(DEP, yd, SOF), W.(xd, -DEP, SOF), W.(4158.6, -DEP, SOF), W.(4158.6, 0, SOF), W.(951.8, 0, SOF), W.(0, -951.8, SOF)], mm.(CEIL - SOF))
  so.material = mat(m, 'INESSA Soffit', [236, 233, 226])
  so.set_attribute('UCON_MEP', 'source', 'Andriy 2026-11-16: soffit 12" over the installed kitchen, shadow gap 3/4" required under it; ceiling and depth assumed')
  ov = m.entities.add_group; ov.name = 'Generic oven 30" built-in (TYPICAL - no spec)'; ov.layer = tg
  solid(ov.entities, [D.(355, 90, 80), D.(1067, 90, 80), D.(1067, 650, 80), D.(355, 650, 80)], mm.(711))
  ov.material = mat(m, 'INESSA Generic steel', [170, 172, 175])
  fp = ov.entities.add_group
  solid(fp.entities, [D.(334, 650, 84), D.(1088, 650, 84), D.(1088, 672, 84), D.(334, 672, 84)], mm.(733))
  fp.material = mat(m, 'INESSA Generic glass', [60, 62, 66])
  ov.set_attribute('UCON_MEP', 'source', 'TYPICAL 30" built-in oven: body 28" x 28" x 22", front 29 3/4" x 28 7/8" - no oven in the spec (Andriy 2026-11-16)')
  hd = m.entities.add_group; hd.name = 'Generic hood insert 28" (TYPICAL - no spec)'; hd.layer = tg
  solid(hd.entities, [D.(317, 20, 1894), D.(1029, 20, 1894), D.(1029, 300, 1894), D.(317, 300, 1894)], mm.(160))
  hd.material = mat(m, 'INESSA Generic steel', [170, 172, 175])
  hd.set_attribute('UCON_MEP', 'source', 'TYPICAL 28" hood insert in the bottom of lift-up 20 (site photo: slot in the cabinet bottom); duct up through the cabinet into the soffit')
  vis = m.layers.map { |l| [l, l.visible?] }
  base = ['INESSA Ceiling', 'INESSA Spare parts', 'INESSA VERIFY hidden', 'ASIS Dims', 'ASIS Points']
  per = { 'M Plan' => ['INESSA Top by others', 'INESSA Soffit'],
          'M W1' => ['INESSA D diagonal', 'INESSA W2 sink wall', 'ASIS D', 'ASIS W2', 'ASIS W3', 'INESSA Top by others', 'INESSA Generic appliances'],
          'M W2' => ['INESSA D diagonal', 'INESSA W1 fridge wall', 'ASIS D', 'ASIS W1', 'INESSA Top by others', 'INESSA Generic appliances'],
          'M D' => ['INESSA W1 fridge wall', 'INESSA W2 sink wall', 'ASIS W1', 'ASIS W2', 'ASIS W3', 'INESSA Top by others'],
          'M ISO' => [] }
  per.each do |n, extra|
    hide = base + extra
    m.layers.each { |l| l.visible = !hide.include?(l.name) unless l == m.layers[0] }
    m.pages[n].update(32)
  end
  vis.each { |l, s| l.visible = s }
  ts.visible = true; tg.visible = true
  m.commit_operation
rescue StandardError
  m.abort_operation
  raise
end
[so, ov, hd].each { |g| b = g.bounds; puts format('%-60s x %6.0f..%6.0f y %6.0f..%6.0f z %5.0f..%5.0f', g.name[0, 60], b.min.x.to_mm, b.max.x.to_mm, b.min.y.to_mm, b.max.y.to_mm, b.min.z.to_mm, b.max.z.to_mm) }
m.pages.each { |pg| puts "#{pg.name}: hidden #{pg.layers.map(&:name).join('|')}" if pg.name.start_with?('M ') }
puts "saved: #{m.save}"
