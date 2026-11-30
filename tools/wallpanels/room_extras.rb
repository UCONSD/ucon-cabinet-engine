# UCON::RoomExtras - the pieces around the wall panels that are not panels, frames or clips: the TM door (frame, stops,
# leaves, cladding, back casing), the L-liners and the slot strips B / A at the openings, the stone plinth (by others)
# and the TM closet cabinets - as BOXES in wall-local mm (x along the wall, y from the wall face, negative into the
# room, z from the subfloor). Written 2026-10-16 for AP Capital ML Foyer from the pieces Main Kitchen built by hand
# (probes 624 / 631 / 634, read back 2026-10-16 by probe 766d):
#   DK1 (TM rev 5 = D01 profile): jambs 35 at the opening -4.3, depth -32.3 .. wall_t - 0.5; head 35 under the opening
#   head - 9; stop 32 x 44 (y -30.3..13.7) to head - 79; head stop 35 (y -31.8..23.2); leaf 43 thick (y -29.3..13.7)
#   FFL+10 .. head - 79; cladding 12 (y -44.3..-32.3) at the opening + 55.5, FFL+10 .. the panel joint; back casing
#   69.5 x 18.2 from the jamb line -35.2 at the back face -8.7..+9.5.
#   Liner (window W2 / niche): MDF 6 leg, flange 35.2 behind the panel at y -22.3..-16.3; strips MDF 6: B 6x34 at
#   y -16.3..-10.3 and A 6x17 at y -22.3..-16.3, both from 42.7 behind the panel edge; frame 46 behind the panel edge.
#   Stone: 20 thick, face = panel face (-44.3..-24.3), FFL .. 260.35, notch 10 x 10 at the top front edge.
# PURE RUBY for the pieces (headless, tested); build() needs SketchUp. The foyer's own choices are marked FOYER.
require 'json'
require_relative 'wall_panels'

module UCON
  module RoomExtras
    WP = UCON::WallPanels
    module_function

    # TM back casing, U profile (REC-LAU DWG rev.3, probe 511): plan polygon relative to the opening edge xe (dir +1 = the
    # left jamb, -1 = the right), y from the wall back face wt; extruded z0..z1 (:xy piece)
    CASING_U = [[-35.2, 9.5], [-35.2, -0.5], [-30.2, -0.5], [-30.2, 2.5], [31.3, 2.5], [31.3, -8.7], [34.3, -8.7], [34.3, 9.5]].freeze
    def casing_u(tag, name, xe, dir, wt, z0, z1)
      pts = CASING_U.map { |dx, dy| [WP.r1(xe + dir * dx), WP.r1(wt + dy)] }
      b = box(tag, name, pts.map(&:first).min, pts.map(&:first).max, pts.map(&:last).min, pts.map(&:last).max, z0, z1)
      b[:xy] = pts
      b
    end

    def box(tag, name, x0, x1, y0, y1, z0, z1)
      { tag: tag, name: name, x: [x0, x1].minmax.map { |v| WP.r1(v) }, y: [y0, y1].minmax.map { |v| WP.r1(v) },
        z: [z0, z1].minmax.map { |v| WP.r1(v) } }
    end

    # -> list of boxes for one wall (spec = the wall JSON, out = WP.build(spec))
    def pieces(spec, out)
      bu = spec['build_up']; face = -bu['face'].to_f; pback = face + bu['panel_t'].to_f
      ffl = spec['levels']['ffl'].to_f
      len = spec['wall']['length'].to_f
      list = []
      spec['openings'].each do |o|
        list.concat(door(spec, o, ffl, face)) if o['kind'] == 'door'
        list.concat(liner(spec, o, ffl, face, pback, len)) if o['liner']
        list.concat(cabinet(spec, o, ffl, face)) if o['cabinet']
      end
      list.concat(strips(spec, out, pback))
      (out[:blocks] || []).each { |b| list << box('blocks', "#{b[:id]} joint block MDF 6 | #{b[:joint]}", b[:x0], b[:x1], -6, 0, b[:z0], b[:z1]) }
      list.concat(stone(spec, out, ffl, face))
      # 2026-10-19 (AP Office): TM furniture as reference boxes, wall-local, straight from the wall JSON (bases in the
      # niches, the bookcase on wall B) - drawn for position only, made by TM
      (spec['tm_boxes'] || []).each do |b|
        next if b['ref_only']   # 2026-10-19 (AP Office): drawn on the sheets only - the model holds the engine-built unit instead
        bx = box(b['tag'] || 'tm', b['name'], b['x'][0], b['x'][1], b['y'][0], b['y'][1], b['z'][0], b['z'][1])
        # 2026-10-19 (AP Office wall B fronts): 'yz' = a side profile [[y, z], ...] extruded over x0..x1 (a chamfered front edge)
        bx[:yz] = b['yz'].map { |y, z| [y.to_f, z.to_f] } if b['yz']
        list << bx
      end
      list
    end

    # TM door as Main Kitchen DK1; FOYER: double - two leaves and two claddings meeting at the centre, stops both sides
    def door(spec, o, ffl, face)
      return door_tm_pull(o, ffl, face) if o['profile'] == 'tm_pull'
      f = o['frame']; t = 'doors'; id = o['id']
      x0 = o['x0'].to_f; x1 = o['x1'].to_f; h = o['h'].to_f
      gs = f['gap_side'].to_f; jt = f['head'].to_f
      jy0 = f['jamb_y0'].to_f; jy1 = f['jamb_y1'].to_f; wt = f['wall_t'].to_f
      hz = h - f['gap_head'].to_f            # top of the frame head
      lt = hz - jt - 35                      # leaf top = head stop bottom (kitchen 2740 = 2819 - 79)
      ct = o['leaf']['floor_gap'].to_f + o['leaf']['h'].to_f   # cladding top = the panel joint
      cz0 = o['leaf']['floor_gap'].to_f
      fa = x0 + gs; fb = x1 - gs; c = (x0 + x1) / 2.0
      n = (o['leaf']['leaves'] || 1).to_i   # leaves of the door (model); the GRID column stays one (leaf.n)
      ls = [
        box(t, "#{id} frame jamb L", fa, fa + jt, jy0, jy1, ffl, hz),
        box(t, "#{id} frame jamb R", fb - jt, fb, jy0, jy1, ffl, hz),
        box(t, "#{id} frame head", fa, fb, jy0, jy1, hz - jt, hz),
        box(t, "#{id} head stop", fa + jt, fb - jt, -31.8, 23.2, lt, hz - jt),
        # 2026-10-20 (AP Bedroom 3, Andriy: "the U-shape profile at the back of the wall, as our other drawings"): the
        # back casings are TM's U PROFILE (REC-LAU DWG rev.3, probe 511): a cap 69.5 wide, 10 thick over the jamb end,
        # a 5 leg on the wall back face and a 3 leg hooked over the jamb - was a plain 69.5 x 18.2 block here
        casing_u(t, "#{id} back casing L (U profile)", x0, 1, wt, ffl, hz + 5.1),
        casing_u(t, "#{id} back casing R (U profile)", x1, -1, wt, ffl, hz + 5.1),
        box(t, "#{id} back casing head", x0 - 35.2, x1 + 35.2, wt - 7.2, wt + 10.0, hz + 5.1, hz + 74.6)
      ]
      # stops: FOYER (double) both sides; 2026-10-20 (AP Bedroom 3, Andriy "the door is drawn wrong - look at the CAD"):
      # opening.stops = 'hinge' - TM rev 5 / REC-LAU D01 profile (DWG rev.3, probe 511): ONE stop (hinge insert 32) on the
      # hinge side, the leaf 3 clear of the bare jamb on the latch side
      hs = o['stops'] == 'hinge' ? (o['hinge'] == 'left' ? [:l] : [:r]) : %i[l r]
      ls << box(t, "#{id} stop L#{hs == [:l] ? ' (hinge insert)' : ''}", fa + jt, fa + jt + 32, -30.3, 13.7, ffl, lt) if hs.include?(:l)
      ls << box(t, "#{id} stop R#{hs == [:r] ? ' (hinge insert)' : ''}", fb - jt - 32, fb - jt, -30.3, 13.7, ffl, lt) if hs.include?(:r)
      la = fa + jt + (hs.include?(:l) ? 35 : 3); lb = fb - jt - (hs.include?(:r) ? 35 : 3)   # leaf edges 3 clear of the stop / the jamb
      ci = (o['clad_inset'] || 55.5).to_f; ca = x0 + ci; cb = x1 - ci
      jn = (o['leaf']['joint'] || 10).to_f / 2   # cladding joint at the centre (leaves 3 apart)
      if n == 2
        ls << box(t, "#{id} leaf L", la, c - 1.5, -29.3, 13.7, cz0, lt) << box(t, "#{id} leaf R", c + 1.5, lb, -29.3, 13.7, cz0, lt)
        ls << box(t, "#{id} cladding L", ca, c - jn, face, face + 12, cz0, ct) << box(t, "#{id} cladding R", c + jn, cb, face, face + 12, cz0, ct)
      else
        ls << box(t, "#{id} leaf", la, lb, -29.3, 13.7, cz0, lt) << box(t, "#{id} cladding", ca, cb, face, face + 12, cz0, ct)
      end
      ls
    end

    # AP SAFE / AV (2026-10-17): TM pull door, rev3 DISEGNO PORTE - no stops, no casings, no cladding. Jamb = body
    # `face` wide from lip_depth behind its front to jamb_y1, plus a front lip `lip` wide (4 behind the panel face);
    # the veneered leaf (t, TM 50) sits flush with the panel face, clad_inset from the opening edge, 2.5 clear of the lips;
    # its back step (leaf.step t x inset, TM 12 x 12) runs inside the jamb body, 2.5 clear of it.
    # Head the same: body head - 38 .. hz (the leaf top runs under it), lip from the leaf top + 3.
    def door_tm_pull(o, ffl, face)
      f = o['frame']; t = 'doors'; id = o['id']
      x0 = o['x0'].to_f; x1 = o['x1'].to_f; h = o['h'].to_f
      gs = f['gap_side'].to_f; fw = f['face'].to_f; lw = f['lip'].to_f; ld = f['lip_depth'].to_f
      jy0 = f['jamb_y0'].to_f; jy1 = f['jamb_y1'].to_f; jb = jy0 + ld
      hz = h - f['gap_head'].to_f
      lf = o['leaf']; cz0 = lf['floor_gap'].to_f; ct = cz0 + lf['h'].to_f
      ci = o['clad_inset'].to_f; ca = x0 + ci; cb = x1 - ci
      st = (lf['step'] || {})['t'].to_f; si = (lf['step'] || {})['inset'].to_f   # back step of the leaf (TM 12 x 12)
      fa = x0 + gs; fb = x1 - gs
      [
        box(t, "#{id} frame jamb L", fa, fa + fw, jb, jy1, ffl, hz),
        box(t, "#{id} frame jamb R", fb - fw, fb, jb, jy1, ffl, hz),
        box(t, "#{id} frame head", fa + fw, fb - fw, jb, jy1, hz - f['head'].to_f, hz),
        box(t, "#{id} frame lip L", fa, fa + lw, jy0, jb, ffl, hz),
        box(t, "#{id} frame lip R", fb - lw, fb, jy0, jb, ffl, hz),
        box(t, "#{id} frame lip head", fa + lw, fb - lw, jy0, jb, ct + 3, hz),
        box(t, "#{id} leaf", ca, cb, face, face + lf['t'].to_f - st, cz0, ct),
        box(t, "#{id} leaf step", ca + si, cb - si, face + lf['t'].to_f - st, face + lf['t'].to_f, cz0, ct)
      ].reject { |b| b[:y][1] - b[:y][0] < 0.05 }
    end

    # FOYER: leg against the bare reveal (0..6 inside the jamb), 64 past the wall face; flange 35.2 behind the panel;
    # a jamb at a wall end has no leg; the head piece runs jamb to jamb (or to the wall end)
    # L-liner: leg = [la, lb] into the opening from the jamb line (ML Foyer [0, 6] against the reveal, Main Kitchen windows
    # [23, 29] on the trim step, niche [-6, 0] in line with the niche wall); flange from the leg out to the backing frame
    # (flange = from the jamb line); a window ('sill') also gets the sill piece. Corners overlap = mitred 45 in the shop.
    def liner(spec, o, ffl, face, pback, len)
      l = o['liner']; t = 'liners'; id = o['id']; tk = l['t'].to_f; dp = l['depth'].to_f; fl = l['flange'].to_f
      la, lb = (l['leg'] || [0, tk]).map(&:to_f)
      x0 = o['x0'].to_f; x1 = o['x1'].to_f; h = o['h'].to_f
      # 2026-10-19 (AP Dining window to the floor): liner.z0 = where the legs / flanges start (Andriy: 'down to the stone')
      zb = l['z0'] ? l['z0'].to_f : (o['sill'] ? o['sill'].to_f + la : ffl)
      ls = []
      if x0 > WP::EPS
        ls << box(t, "#{id} liner L leg", x0 + la, x0 + lb, face, dp, zb, h - la)
        ls << box(t, "#{id} liner L flange", x0 - fl, x0 + la, pback, pback + tk, zb, h - la)
      end
      if x1 < len - WP::EPS
        ls << box(t, "#{id} liner R leg", x1 - lb, x1 - la, face, dp, zb, h - la)
        ls << box(t, "#{id} liner R flange", x1 - la, x1 + fl, pback, pback + tk, zb, h - la)
      end
      ls << box(t, "#{id} liner head leg", x0 + la, x1 - la, face, dp, h - lb, h - la)
      ha = x0 > WP::EPS ? x0 - fl : x0; hb = x1 < len - WP::EPS ? x1 + fl : x1
      ls << box(t, "#{id} liner head flange", ha, hb, pback, pback + tk, h - la, h + fl)
      if o['sill']
        s = o['sill'].to_f
        ls << box(t, "#{id} liner sill leg", x0 + la, x1 - la, face, dp, s + la, s + lb)
        ls << box(t, "#{id} liner sill flange", ha, hb, pback, pback + tk, s - fl, s + la)
      end
      ls
    end

    # strips B / A behind every panel edge that meets a liner (pier edges at a jamb, the bottom edge over the head)
    def strips(spec, out, pback)
      t = 'strips'; ls = []
      lo = spec['openings'].select { |o| o['liner'] && o['liner']['strips'] }   # 2026-10-17 foyer: wide flange, no strips
      out[:grid][:panels].each do |p|
        lo.each do |o|
          x0 = o['x0'].to_f; x1 = o['x1'].to_f; h = o['h'].to_f
          ztop = [p[:z1], h + 12.7].min
          # 2026-10-19 (AP Dining v2.0): the panel edge at the jamb / head = the opening edge - panel_overlap (ML Foyer -10:
          # 10 short of the jamb; Dining window +4: 4 into the opening); the head panel at head + head_gap, or head -
          # panel_overlap for a window-type head (Dining B: 3108 = 3112 - 4)
          po = (o['panel_overlap'] || -10).to_f
          hz = o['head_gap'] ? h + o['head_gap'].to_f : h - po
          zs = o['liner']['z0'] ? [p[:z0], o['liner']['z0'].to_f].max : p[:z0]
          if (p[:x1] - (x0 + po)).abs < 0.05 && p[:z0] < h          # pier panel left of the opening
            ls << box(t, "#{p[:id]} strip B 6x34 | #{o['id']}", p[:x1] - 42.7, p[:x1] - 8.7, pback + 6, pback + 12, zs, ztop)
            ls << box(t, "#{p[:id]} strip A 6x17 | #{o['id']}", p[:x1] - 42.7, p[:x1] - 25.7, pback, pback + 6, zs, ztop)
          end
          if (p[:x0] - (x1 - po)).abs < 0.05 && p[:z0] < h          # pier panel right of the opening
            ls << box(t, "#{p[:id]} strip B 6x34 | #{o['id']}", p[:x0] + 8.7, p[:x0] + 42.7, pback + 6, pback + 12, zs, ztop)
            ls << box(t, "#{p[:id]} strip A 6x17 | #{o['id']}", p[:x0] + 25.7, p[:x0] + 42.7, pback, pback + 6, zs, ztop)
          end
          if p[:x0] >= x0 + po - 0.05 && p[:x1] <= x1 - po + 0.05 && (p[:z0] - hz).abs < 0.05   # over the head
            ls << box(t, "#{p[:id]} strip B 6x34 | #{o['id']} head", p[:x0], p[:x1], pback + 6, pback + 12, p[:z0] + 8.7, p[:z0] + 42.7)
            ls << box(t, "#{p[:id]} strip A 6x17 | #{o['id']} head", p[:x0], p[:x1], pback, pback + 6, p[:z0] + 25.7, p[:z0] + 42.7)
          end
        end
      end
      ls
    end

    # stone by others under every lower panel, to its edges; where it passes in front of a door frame its back is cut
    # to 9.5 thick (kitchen: back cut d 24.3..34.8, frame at d 32.3) - there only the part below the notch remains
    def stone(spec, out, ffl, face)
      st = spec['levels']['stone_top'] or return []
      t = 'stone'; ls = []
      sd = spec['levels']['stone'] || {}
      th = (sd['t'] || 20).to_f; nt = (sd['notch'] || 10).to_f; bc = (sd['back_cut'] || 9.5).to_f
      cuts = spec['openings'].select { |o| o['kind'] == 'door' }.map { |d| [d['x0'] + 1.8, d['x1'] - 1.8] }
      # 2026-10-20 (AP Master Bedroom, Andriy: "do not split the stone baseboard"): levels.stone.continuous - one stone piece
      # per levels.stone_runs [x0, x1] (cut only at the doors), not one under every panel; the runs stand in for panels
      segs = if sd['continuous'] && spec['levels']['stone_runs']
               spec['levels']['stone_runs'].each_with_index.map { |(a, b), i| { id: "run #{i + 1}", x0: a.to_f, x1: b.to_f, mitre_start: false, mitre_end: false } }
             else
               out[:grid][:panels].select { |p| (p[:z0] - st).abs < 0.05 }
             end
      segs.each do |p|
        # 2026-10-19 (AP Office niche mouths): under a mitred end the stone stops at the panel's short (back) point - the
        # long point runs a panel thickness past the reveal, where the niche side panel comes down
        # (levels.stone.stop_at_mitre; Main Kitchen's 45° wall corners keep the stone to the long point)
        sm = sd['stop_at_mitre'] ? spec['build_up']['panel_t'].to_f : 0
        pa = p[:x0] + (p[:mitre_start] ? sm : 0); pb = p[:x1] - (p[:mitre_end] ? sm : 0)
        edges = ([pa, pb] + cuts.flatten.select { |x| x > pa && x < pb }).sort
        edges.each_cons(2) do |a, b|
          mid = (a + b) / 2.0
          if cuts.any? { |c0, c1| mid > c0 && mid < c1 }
            ls << box(t, "stone under #{p[:id]} | back cut at the door frame", a, b, face, face + bc, ffl, st - nt)
          else
            ls << box(t, "stone under #{p[:id]}", a, b, face, face + th, ffl, st - nt)
            ls << box(t, "stone under #{p[:id]} | top behind the notch #{WallPanels.f1(nt)} x #{WallPanels.f1(nt)}", a, b, face + nt, face + th, st - nt, st)
          end
        end
      end
      ls
    end

    # FOYER: TM shoe cabinet as an envelope - carcass + two fronts flush with the panel face, 3 clear of the reveals
    def cabinet(spec, o, ffl, face)
      cb = o['cabinet']; t = 'cabinets'; id = o['id']
      x0 = o['x0'].to_f + cb['side_gap'].to_f; x1 = o['x1'].to_f - cb['side_gap'].to_f
      # height: WallPanels.cab_top (fit_niche: niche head - top_gap; else TM's tm_top_ffl). Width: niche - 2 x side_gap
      top = WallPanels.cab_top(spec, o) || o['h'].to_f - cb['top_gap'].to_f
      ft = cb['front_t'].to_f; dp = cb['depth'].to_f; g = cb['gap'].to_f
      # 2026-11-15 (AP Foyer v2, Andriy): optional FULL-OVERLAY fronts - front_floor_gap above FFL, front_top_gap under
      # the carcass top (0 = to the top), `leaves` side by side with leaf_joint between them; without these keys the old
      # single-leaf fronts with gap g all round are drawn (v1 unchanged)
      fg = cb.key?('front_floor_gap') ? cb['front_floor_gap'].to_f : g
      tg = cb.key?('front_top_gap') ? cb['front_top_gap'].to_f : g
      n = (cb['leaves'] || 1).to_i; lj = cb['leaf_joint'].to_f
      zl = ffl + fg; zl1 = zl + cb['lower_h'].to_f
      lw = (x1 - x0 - (n - 1) * lj) / n
      cols = (0...n).map { |k| [x0 + k * (lw + lj), x0 + k * (lw + lj) + lw] }
      list = [box(t, "#{id} cabinet carcass (TM, envelope)", x0, x1, face + ft, face + dp, ffl, top)]
      cols.each_with_index do |(a, b), k|
        tag = n == 1 ? '' : " #{%w[L R][k] || k + 1}"
        list << box(t, "#{id} front lower#{tag} #{cb['doors'][n == 1 ? 0 : k]} (TM)", a, b, face, face + ft, zl, zl1)
        list << box(t, "#{id} front upper#{tag} #{cb['doors'][n == 1 ? 1 : k]} (TM)", a, b, face, face + ft, zl1 + g, top - tg)
      end
      list
    end

    # ------------------------------------------------------------------ SketchUp side (ARMED only)
    TAGS = { 'doors' => '04 Doors (TM)', 'liners' => '07 Liners', 'strips' => '07 Liners - strips B / A', 'blocks' => '07 Liners - joint blocks MDF 6 (UCON)',
             'stone' => '05 Stone plinth - by others (ref)', 'stonewall' => '05 Stone cladding - by others (ref)', 'cabinets' => '09 Closet cabinets (TM, ref)', 'tm' => '09 TM furniture (ref)', 'counter' => '10 Countertop - by others (ref)', 'wood' => '03 Panels - wood blocking 2x4 flat (UCON)', 'wallref' => '00 Wall body - reference (not surveyed)' }.freeze
    COLORS = { 'doors' => [235, 225, 200], 'liners' => [250, 250, 246], 'strips' => [210, 190, 150], 'blocks' => [120, 120, 120],
               'stone' => [214, 208, 198], 'stonewall' => [228, 224, 216], 'cabinets' => [200, 205, 215], 'tm' => [205, 200, 190], 'counter' => [150, 150, 150], 'wood' => [222, 184, 135], 'wallref' => [205, 205, 205] }.freeze
    ALPHA = { 'counter' => 0.35 }.freeze   # 2026-10-19 (AP Office): the countertop by others drawn see-through

    def build(model, pieces, prefix, origin)
      groups = {}
      pieces.group_by { |p| p[:tag] }.each do |tg, ps|
        tag = model.layers[TAGS[tg]] || model.layers.add(TAGS[tg])
        mat = model.materials["FOY #{tg}"] || model.materials.add("FOY #{tg}")
        mat.color = Sketchup::Color.new(*COLORS[tg])
        mat.alpha = ALPHA[tg] if ALPHA[tg]
        grp = model.entities.add_group; grp.name = "#{prefix} | #{TAGS[tg]}"; grp.layer = tag
        ps.each do |p|
          g = grp.entities.add_group; g.name = p[:name]; g.layer = tag; g.material = mat
          x0, x1 = p[:x]; y0, y1 = p[:y]; z0, z1 = p[:z]
          if p[:xy]
            f = g.entities.add_face(p[:xy].map { |a, b| Geom::Point3d.new(a.mm, b.mm, z0.mm) })
            f.reverse! if f.normal.z < 0
            f.pushpull((z1 - z0).mm)
          elsif p[:yz]
            f = g.entities.add_face(p[:yz].map { |b, c| Geom::Point3d.new(x0.mm, b.mm, c.mm) })
            f.reverse! if f.normal.x < 0
            f.pushpull((x1 - x0).mm)
          else
            f = g.entities.add_face([[x0, y0, z0], [x1, y0, z0], [x1, y1, z0], [x0, y1, z0]].map { |a, b, c| Geom::Point3d.new(a.mm, b.mm, c.mm) })
            f.reverse! if f.normal.z < 0
            f.pushpull((z1 - z0).mm)
          end
          raise "#{p[:name]} not solid" unless g.manifold?
        end
        grp.transform!(origin)
        groups[tg] = grp
      end
      groups
    end
  end
end
