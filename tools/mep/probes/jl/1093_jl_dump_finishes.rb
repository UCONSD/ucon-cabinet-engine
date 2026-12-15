# UCON-MODEL: JL_KIT_MEP
# 1093 - READ ONLY. Jeffrey Lin v0.4 prep: (1) finish materials per dealer item (face area by material, colour,
# texture) and texture files for the finish swatches; (2) our boxes / fronts / plan outlines with world bounds and
# tags; (3) scene list with camera, section plane, style. Writes JSON + texture PNGs to 01_working/v0.4_build/.
# Changes nothing in the model.
require 'json'
require 'fileutils'
m = UCON::ProbeBridge.model
raise "wrong file: #{m.path}" unless File.basename(m.path) == 'JL_KIT_MEP.skp'
OUT = File.expand_path('~/dev/jeffrey-lin-greenleaf/01_working/v0.4_build')
FileUtils.mkdir_p(File.join(OUT, 'tex'))
r1 = ->(v) { (v * 10).round / 10.0 }

def wbox(e, tr)
  bb = e.bounds
  pts = (0..7).map { |i| bb.corner(i).transform(tr) }
  [pts.map { |p| p.x.to_mm }.minmax, pts.map { |p| p.y.to_mm }.minmax, pts.map { |p| p.z.to_mm }.minmax].flatten
end

def walk(ents, tr, inh, acc)
  ents.each do |e|
    case e
    when Sketchup::Face
      mat = e.material || e.back_material || inh
      k = mat ? mat.name : '(default)'
      a = e.area(tr) * 645.16 / 1e6   # sq in -> m2
      acc[k] = (acc[k] || 0) + a
    when Sketchup::Group, Sketchup::ComponentInstance
      d = e.respond_to?(:definition) ? e.definition : e.entities.parent
      walk(d.entities, tr * e.transformation, e.material || inh, acc)
    end
  end
end

dg = m.entities.grep(Sketchup::Group).find { |g| g.name.start_with?('JL DEALER MODEL') } or raise 'STOP: no dealer group'
items = {}
dg.entities.each do |e|
  it = e.get_attribute('UCON_JL', 'item') or next
  acc = {}
  walk([e], dg.transformation, nil, acc)
  (items[it] ||= { 'mats' => Hash.new(0), 'bounds' => [] })
  acc.each { |k, v| items[it]['mats'][k] += v }
  items[it]['bounds'] << wbox(e, dg.transformation).map { |v| r1.(v) }
end
items.each_value { |h| h['mats'] = h['mats'].sort_by { |_, v| -v }.map { |k, v| [k, (v * 1000).round / 1000.0] } }

used = items.values.flat_map { |h| h['mats'].map(&:first) }.uniq
mats = {}
m.materials.each do |mt|
  next unless used.include?(mt.name)
  c = mt.color
  h = { 'rgb' => [c.red, c.green, c.blue], 'alpha' => mt.alpha.round(2) }
  if (t = mt.texture)
    fn = "tex/#{mt.name.gsub(/[^A-Za-z0-9_-]/, '_')}.png"
    ok = (t.write(File.join(OUT, fn)) rescue false)
    h['texture'] = { 'file' => (ok ? fn : nil), 'px' => [t.image_width, t.image_height], 'size_mm' => [r1.(t.width.to_mm), r1.(t.height.to_mm)], 'src' => File.basename(t.filename.to_s) }
  end
  mats[mt.name] = h
end

root = m.entities.grep(Sketchup::Group).find { |g| g.name == 'JL BOXES (UCON)' } or raise 'STOP: no boxes'
boxes = []
root.entities.each do |e|
  next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) || e.is_a?(Sketchup::Face) || e.is_a?(Sketchup::Edge)
  next if e.is_a?(Sketchup::Edge)
  nm = e.respond_to?(:name) ? e.name : 'face'
  boxes << { 'name' => nm, 'tag' => e.layer.name, 'b' => wbox(e, root.transformation).map { |v| r1.(v) },
             'item' => (e.get_attribute('UCON_JL', 'item') rescue nil), 'kind' => e.class.name.split('::').last }
end

shell = m.entities.grep(Sketchup::Group).find { |g| g.name.start_with?('JL SHELL') }
sh = shell ? shell.entities.grep(Sketchup::Group).map { |g| { 'name' => g.name, 'b' => wbox(g, shell.transformation).map { |v| r1.(v) } } } : []

scenes = m.pages.map do |pg|
  cam = pg.camera
  { 'name' => pg.name, 'style' => (pg.style.name rescue nil), 'persp' => cam.perspective?,
    'eye' => cam.eye.to_a.map { |v| r1.(v.to_mm) }, 'target' => cam.target.to_a.map { |v| r1.(v.to_mm) },
    'hidden' => (pg.layers rescue []).map(&:name), 'use_sp' => pg.use_section_planes? }
end
sps = m.entities.grep(Sketchup::SectionPlane).map { |s| { 'name' => s.name, 'plane' => s.get_plane.map { |v| v.round(4) } } }

File.write(File.join(OUT, 'dump_1093.json'), JSON.pretty_generate('items' => items, 'materials' => mats, 'boxes' => boxes,
  'shell' => sh, 'scenes' => scenes, 'section_planes' => sps, 'styles' => m.styles.map(&:name)))
puts "items #{items.size}, materials #{mats.size} (textured #{mats.count { |_, h| h['texture'] }}), boxes #{boxes.size}, shell #{sh.size}, scenes #{scenes.size}"
puts "styles: #{m.styles.map(&:name).join(' | ')}"
