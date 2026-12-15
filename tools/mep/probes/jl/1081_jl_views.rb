# UCON-MODEL: JL_KIT_CD_v0.1
# 1081 - re-renders the 6 views of 1080 with the model's own style (1080 forced hidden-line options and got blank images).
# Writes PNGs + v01_cams.json; touches no geometry (the plan section plane 'JL plan cut 1300' is reused or added once). Saves.
require 'json'
m = UCON::ProbeBridge.model || Sketchup.active_model
raise "wrong model #{m.title}" unless File.basename(m.path) == 'JL_KIT_CD_v0.1.skp'
raise 'STOP: not the active model' unless Sketchup.active_model == m
WD = File.expand_path('~/dev/jeffrey-lin-greenleaf/01_working')
VDIR = File.join(WD, '_view')
mm = ->(v) { v.to_f.mm }
log = []
tags = {}
{ 'W' => 'JL run W (west wall)', 'S' => 'JL run S (bar)', 'I' => 'JL island', 'H' => 'JL hood', 'X' => 'JL dealer walls', 'SH' => 'JL shell A-2.2 (S0-CD)' }.each { |k, n| tags[k] = m.layers[n] or raise "no tag #{n}" }
# ---- views
ro = m.rendering_options
log << "style: RenderMode #{ro['RenderMode']} Texture #{ro['Texture']} EdgeColorMode #{ro['EdgeColorMode']} DrawLines? #{ro['EdgeDisplayMode'] rescue '-'}"
sh_vis = m.shadow_info['DisplayShadows']; m.shadow_info['DisplayShadows'] = false
v = m.active_view; cam0 = v.camera
PXMM = 300.0 / 25.4 / 24.0      # 1/2" = 1'-0" at 300 dpi
views = {
  'W'  => { eye: [20000, 3700, 1400], tgt: [0, 3700, 1400], up: [0, 0, 1], w: 7900, h: 3100, show: %w[W H SH], pxmm: PXMM },
  'S'  => { eye: [2100, 20000, 1400], tgt: [2100, 0, 1400], up: [0, 0, 1], w: 4900, h: 3100, show: %w[S SH], pxmm: PXMM },
  'IW' => { eye: [-20000, 3290, 500], tgt: [0, 3290, 500], up: [0, 0, 1], w: 3500, h: 1200, show: %w[I], pxmm: PXMM },
  'IE' => { eye: [20000, 3290, 500], tgt: [0, 3290, 500], up: [0, 0, 1], w: 3500, h: 1200, show: %w[I], pxmm: PXMM },
  'PL' => { eye: [2150, 3450, 20000], tgt: [2150, 3450, 0], up: [-1, 0, 0], w: 9000, h: 5000, show: %w[W S I SH], pxmm: 300.0 / 25.4 / 32.0 },
  'ISO'=> { iso: true, show: %w[W S I H SH] }
}
cams = {}
views.each do |key, q|
  tags.each { |k, t| t.visible = q[:show].include?(k) }
  if q[:iso]
    c = Sketchup::Camera.new(Geom::Point3d.new(mm.(9000), mm.(-4500), mm.(6500)), Geom::Point3d.new(mm.(2000), mm.(3500), mm.(900)), Z_AXIS)
    v.camera = c; v.zoom_extents; v.refresh
    v.write_image(filename: File.join(VDIR, 'v01_ISO.png'), width: 2400, height: 1600, antialias: true, transparent: false)
    next
  end
  wpx = (q[:w] * q[:pxmm]).round; hpx = (q[:h] * q[:pxmm]).round
  c = Sketchup::Camera.new(Geom::Point3d.new(*q[:eye].map { |x| mm.(x) }), Geom::Point3d.new(*q[:tgt].map { |x| mm.(x) }), Geom::Vector3d.new(*q[:up]))
  c.perspective = false
  c.aspect_ratio = wpx.to_f / hpx
  c.height = mm.(q[:h])
  v.camera = c
  if key == 'PL'
    sp = m.entities.grep(Sketchup::SectionPlane).find { |x| x.name == 'JL plan cut 1300' } || m.entities.add_section_plane([ORIGIN.offset(Z_AXIS, mm.(1300)), Geom::Vector3d.new(0, 0, -1)]); sp.name = 'JL plan cut 1300'
    m.entities.active_section_plane = sp
  end
  fn = File.join(VDIR, "v01_#{key}.png")
  v.refresh; v.write_image(filename: fn, width: wpx, height: hpx, antialias: true, transparent: false)
  m.entities.active_section_plane = nil if key == 'PL'
  cams[key] = { 'tgt' => q[:tgt], 'w_mm' => q[:w], 'h_mm' => q[:h], 'wpx' => wpx, 'hpx' => hpx, 'eye' => q[:eye], 'up' => q[:up], 'file' => fn }
  log << format('view %-3s %dx%d px  %s', key, wpx, hpx, File.exist?(fn) ? "#{File.size(fn)} B" : 'MISSING')
end
File.write(File.join(VDIR, 'v01_cams.json'), JSON.pretty_generate(cams))
tags.each { |k, t| t.visible = k != 'X' }
m.shadow_info['DisplayShadows'] = sh_vis
v.camera = cam0
log << "saved #{m.save}"
puts log
