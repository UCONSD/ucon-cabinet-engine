# frozen_string_literal: true
#
# tools/tangram_place.rb - draws a Tangram CURVED module as a planning volume,
# from the plan the registry holds. Dev tool beside module_grid.rb: nothing in
# src/ requires it and it never goes into an .rbz.
#
#   load '/Users/demchenkoandrew/dev/ucon-cabinet-engine/tools/tangram_place.rb'
#
# Extensions > UCON > Tangram: place module. Pick the code and the hand; the
# module appears at the origin: plinth on the floor, carcass on top, the height
# from its family (H.84 on 60, or H.138). Move it into place.
#
# WHY A TOOL AND NOT THE ENGINE: the engine's builder makes boxes, and a box is
# the wrong shape for a curve. The curve exists as data -
# registry/cesar/tangram_h84.json -> unit_types -> plan_geometry - and since
# 2026-12-17 it is METRON'S: read from the Metron 2X Cesar graphics (door SAT,
# cesar.inc), trust CONTROL, about +/-3 mm. The brochure plan it replaced
# (2026-09-26, +/-10) is kept beside it as superseded_2026_09_26. The module
# marks itself PRELIMINARY: the codes wait for Elda.
#
# THE OUTLINE IS THE CARCASS. Drawn the way the box builder draws a cabinet:
# the 22 mm front 3 mm off the curved face, the engine's materials, black
# edges, and the arc's facet edges softened so the curve reads as a surface.
# THE PLINTH IS TANGRAM'S OWN (Metron, 2026-12-17): a 12 mm board, its face
# 56 behind the carcass front, concentric with the curve, 60 high (100 on
# request) - not the straight run's 18 / 45. The DOOR is 837 (H.138: 1377),
# the carcass less 3 (registry front_height_mm).
#
# GROOVE (2026-12-17, Andriy: geometry, not a texture). The door's outer face
# is drawn with its grooves cut in - half-round channels R4 (8 wide, 4 deep),
# each a 4-segment half circle, at the factory's own spacing: an irregular
# 12 / 17 mm rhythm read from Metron's SAT, a groove centred on each door
# edge (registry unit_types -> groove). About 200-250 faces a door.
#
# THE OPENING is drawn by the engine's rule, on the engine's three dashed
# tags, so the palette's plan / front / door / off buttons switch it with
# every other unit: a V on the door face, the leaf swung out 85 degrees with
# the arc of its free edge in plan, and the open leaf in space. C has two
# doors (the registry says so) and opens as a pair; the others take the
# Hinge asked for - left or right as seen standing in front of the door.
#
# F, THE FIXED END, is in the list too, and it is not a registry unit: the
# book prints no F. Drawn from the brochure plan: carcass, a fixed 22 mm
# facade 3 mm off it in two pieces with the joint at the curve, and a plinth
# round the corner - no door, nothing opens.

require 'json'

module UCON
  module TangramPlace
    DICT = 'UCON_TANGRAM'
    TAG  = 'UCON_TANGRAM_PRELIMINARY'
    DIR  = File.expand_path('../registry/cesar', __dir__)
    FILES = %w[tangram_h84.json tangram_h138.json].freeze

    module_function

    def mm(v)
      v.to_f.mm
    end

    # code => { 'label', 'height', 'plinth', 'outline', 'geometry', 'source' }
    def catalogue
      @catalogue ||= FILES.each_with_object({}) do |f, h|
        doc = JSON.parse(File.read(File.join(DIR, f)))
        fam = doc['data']
        fam['unit_types'].each_value do |t|
          g = t['plan_geometry'] or next
          t['codes'].each do |c|
            # the door count is the registry's ('2 doors' on C), not guessed
            doors = (t['interior_confirmed'] || []).any? { |l| l =~ /\A2 doors/ } ? 2 : 1
            h[c['code']] = { 'label' => t['description'].split(' - ').first,
                             'height' => fam['height_mm'], 'plinth' => fam['plinth_h_mm'],
                             'outline' => g['outline_mm'], 'geometry' => g, 'doors' => doors,
                             'family' => doc['family'], 'description' => t['description'],
                             'width' => c['width_mm'], 'depth' => c['depth_mm'],
                             'plinth_code' => t['plinth_code'],
                             'front_height' => fam['front_height_mm'] || fam['height_mm'],
                             'groove' => t['groove'],
                             'source_ref' => "CESAR - 2 Kitchen System.pdf #{t['source_ref']}; " \
                                             "plan: #{g['source']}" }
          end
        end
      end.merge('F' => fixed_f)
    end

    # ---- F: the fixed end - NOT a registry unit ---------------------------
    # The Kitchen System prints no F: no code, no price (whole text searched
    # 2026-09-27). It exists only on the brochure's vector plan (PDF p.6), and
    # Andriy (2026-09-27): F is a FIXED element - no door, nothing opens. So it
    # lives here and not in registry/cesar, where a unit without a printed
    # code would be an invented catalog fact (domain rule 1).
    #
    # AS THE BROCHURE DRAWS IT (Andriy, 2026-09-27, on the p.6 crop), in its
    # own frame - y = 0 is the rounded face, the FRONT (flush with the M
    # doors), and y = F_D the back:
    #   FACADE  - 22 mm, 3 mm off the carcass like every front, in TWO pieces
    #             with a joint where the straight side meets the curve: a
    #             straight panel up the side x = 0, and a curved panel round
    #             the R200 corner and along y = 0 to the far side;
    #   CARCASS - behind it, 620 deep like a d.62 Maxima, the corner
    #             concentric at R175, a back panel 85 short of F_D and its
    #             18 mm side (x 282..300) running on to F_D, as the facade's
    #             side does;
    #   PLINTH  - 45 behind the carcass front, round the corner.
    # A SOLID panel and not a door as far as the drawing shows - to confirm
    # with Elda. Overall 300 x 645; at 640 the pieces lay within 7.2 mm of
    # the brochure outline (Hausdorff, measured 2026-09-27).
    # Height: the H.84 family's 840 on 60, ASSUMED - the brochure also shows F
    # at the ends of wall runs (d.35) and tall runs (d.35-67).
    # F_D IS 645, NOT THE 640 MEASURED OFF THE DRAWING. Placed in
    # Tangram_test.skp beside a Maxima BL0601 (2026-09-27), backs aligned, F's
    # face stood 5 mm behind the Maxima door plane: the brochure's 641 is a
    # drawing, and F stands in a d.62 run - 620 carcass + 3 gap + 22 front.
    F_W, F_D, F_R = 300.0, 645.0, 200.0
    F_BACK_Y  = F_D - 85.0 # the carcass back; the sides run on 85 past it
    F_SIDE_T  = 18.0  # the carcass side that runs on to F_D

    # quarter arc about the corner centre (F_R, F_R), from the side (x = c)
    # to the face (y = c); ends included
    def f_arc(r, seg = 24)
      (0..seg).map do |i|
        a = Math::PI + i * (Math::PI / 2) / seg
        [F_R + r * Math.cos(a), F_R + r * Math.sin(a)]
      end
    end

    def fixed_f
      outline = f_arc(F_R) + [[F_W, 0.0], [F_W, F_D], [0.0, F_D]]
      { 'label' => 'Tangram F - fixed rounded end (NO CODE in the book)',
        'height' => 840, 'plinth' => 60, 'doors' => 0, 'fixed' => true,
        'outline' => outline, 'family' => 'Tangram H.84',
        'description' => 'Tangram F - fixed rounded end. NO CODE in the Kitchen System: brochure only',
        'width' => F_W, 'depth' => F_D - front_gap - front_t,
        'source_ref' => 'folder-kitchen-planning-2026 PDF p.6 (vector plan) - no code, no price',
        'geometry' => { 'trust' => 'ILLUSTRATION - measured from the brochure plan, no printed dimension, no code',
                        'source' => 'folder-kitchen-planning-2026 PDF p.6 (vector plan)' } }
    end

    # carcass, the two facade pieces and the plinth, in mm
    def fixed_parts(_rec, mirrored)
      t = front_t
      c = front_gap + front_t # carcass face, 25 in from the facade face
      r_in = F_R - t
      r_c  = F_R - c
      side_panel = [[0.0, F_R], [t, F_R], [t, F_D], [0.0, F_D]]
      curved = f_arc(F_R) + [[F_W, 0.0], [F_W, t]] + f_arc(r_in).reverse
      carcass_face = [[c, F_BACK_Y]] + f_arc(r_c) + [[F_W, c]]
      carcass = carcass_face + [[F_W, F_D], [F_W - F_SIDE_T, F_D], [F_W - F_SIDE_T, F_BACK_Y]]
      polys = { carcass: carcass, fronts: [side_panel, curved], face: carcass_face }
      if mirrored
        flip = ->(pl) { pl.map { |x, y| [F_W - x, y] }.reverse }
        polys = { carcass: flip.(carcass), fronts: [flip.(side_panel), flip.(curved)], face: flip.(carcass_face) }
      end
      polys[:carcass] = clean(polys[:carcass])
      ccw = signed_area(polys[:carcass]) > 0
      polys.merge(plinth: band(polys[:face], -setback, -(setback + plinth_t), ccw))
    end

    def reload!
      @catalogue = nil
      @plinth_spec = nil
      catalogue
    end

    # ---- the engine's look ----------------------------------------------
    # Same materials, same numbers as the box builder (core/10_standards.rb),
    # so a Tangram module reads as one more cabinet in the run. Copied, not
    # read, so this tool never reaches into the engine; test_contract pins
    # them to the Standards so the two cannot drift.
    FRONT_T_MM        = 22.0 # FRONT_T_MM
    FRONT_GAP_MM      = 3.0  # FRONT_GAP_MM
    # THE TANGRAM PLINTH IS NOT THE STRAIGHT RUN'S (Metron globali_azienda.inc,
    # 2026-12-17): a 12 mm board, its face 56 behind the carcass front. Read
    # from the registry (data -> tangram_plinth); these are the fallbacks, and
    # the suite pins them to it. Until 2026-12-17 this tool copied the box
    # builder's 18 / 45.
    TANGRAM_PLINTH_T_MM       = 12.0
    TANGRAM_PLINTH_SETBACK_MM = 56.0
    PLINTH_HEIGHTS_MM         = [60, 100].freeze # H.6 (default) / H.10

    # THE TANGRAM GRIP EDGING, AND HOW IT IS DRAWN.
    #
    # WHAT THE BOOK BUILDS (Project Guidelines printed p.112, 114-115): not an
    # aluminium profile - Cesar makes none that bends - but a 6 cm MDF panel,
    # GOLATNG, per m2, between the carcass and the worktop. Carcass 81, door
    # 84, 6 + 81 + 6 = 93 to the worktop. That is what is ORDERED.
    #
    # WHAT THE DRAWING SHOWS (Andriy, 2026-09-27): the same as every other gola
    # unit, because the sheets are CAD drawings and one rule reads cleaner
    # than two - the DOOR drops 3 cm, 84 -> 81, the carcass stays 84, and no
    # panel is drawn: 6 + 84 = 90. A drawing convention, not a catalog fact:
    # the book's 93 stays recorded (claude/tangram-recon-2026-09-26.md, Elda
    # Q32), and the order still says gola - the Tangram L grip edging.
    L_GRIP_DOOR_CUT_MM = 30.0 # the door: 84 -> 81 on the drawing

    def front_t;   FRONT_T_MM;        end
    def front_gap; FRONT_GAP_MM;      end

    def plinth_spec
      @plinth_spec ||= (JSON.parse(File.read(File.join(DIR, FILES.first)))['data']['tangram_plinth'] || {})
    end

    def plinth_t
      (plinth_spec['thickness_mm'] || TANGRAM_PLINTH_T_MM).to_f
    end

    def setback
      (plinth_spec['front_setback_from_carcass_front_mm'] || TANGRAM_PLINTH_SETBACK_MM).to_f
    end

    def material(model, name, rgb)
      model.materials[name] || model.materials.add(name).tap { |m| m.color = Sketchup::Color.new(*rgb) }
    end

    # ---- plan geometry (pure Ruby, tested without SketchUp) ----------------
    TOL = 0.5

    # The FRONT of the carcass: the outline minus the straight back (y = 0)
    # and the straight sides (x = 0, x = w). What is left is the curve - plus,
    # on B, the short straight run that belongs to it - and it is the face the
    # door stands on and the plinth follows.
    def front_chain(pts)
      w = pts.map(&:first).max
      n = pts.size
      structural = (0...n).map do |i|
        a = pts[i]
        b = pts[(i + 1) % n]
        (a[1].abs < TOL && b[1].abs < TOL) ||
          ((a[0] - b[0]).abs < TOL && (a[0].abs < TOL || (a[0] - w).abs < TOL))
      end
      first = (0...n).find { |i| !structural[i] && structural[(i - 1) % n] }
      raise ArgumentError, 'outline has no front' unless first

      chain = [pts[first]]
      i = first
      until structural[i % n]
        chain << pts[(i + 1) % n]
        i += 1
        raise ArgumentError, 'front does not close' if i - first > n
      end
      # the straight side or back each end of the curve dies into
      @sides = [[pts[(first - 1) % n], pts[first]], [pts[i % n], pts[(i + 1) % n]]]
      chain
    end

    # Where line p + t*u meets the line through a-b; nil when parallel.
    def meet(p, u, a, b)
      v = [b[0] - a[0], b[1] - a[1]]
      den = u[0] * v[1] - u[1] * v[0]
      return nil if den.abs < 1e-9

      t = ((a[0] - p[0]) * v[1] - (a[1] - p[1]) * v[0]) / den
      [p[0] + u[0] * t, p[1] + u[1] * t]
    end

    def signed_area(pts)
      pts.each_with_index.sum { |a, i| b = pts[(i + 1) % pts.size]; a[0] * b[1] - b[0] * a[1] } / 2.0
    end

    # Offset a polyline by d along the outline's OUTWARD normal (d < 0 goes
    # inward), mitred at each joint so the band keeps its thickness.
    def offset(chain, d, ccw, sides = nil)
      normals = chain.each_cons(2).map do |a, b|
        dx = b[0] - a[0]
        dy = b[1] - a[1]
        l = Math.hypot(dx, dy)
        ccw ? [dy / l, -dx / l] : [-dy / l, dx / l]
      end
      chain.each_with_index.map do |p, i|
        na = normals[[i - 1, 0].max]
        nb = normals[[i, normals.size - 1].min]
        mx = na[0] + nb[0]
        my = na[1] + nb[1]
        ml = Math.hypot(mx, my)
        mx /= ml
        my /= ml
        k = d / (mx * na[0] + my * na[1])
        [p[0] + mx * k, p[1] + my * k]
      end.then { |o| sides ? trim_ends(o, sides, ccw) : o }
    end

    # An end is not cut square to the curve. Each end of an offset line is
    # brought to the side (or back) the carcass ends on: cut back where it
    # overshoots it, run on along its last segment where it falls short. So
    # the board and the door stop in the carcass's own side plane, and the
    # plinth never pokes out behind the back.
    def trim_ends(o, sides, ccw)
      o = o.dup
      [[sides[0], false], [sides[1], true]].each do |side_ab, tail|
        next unless side_ab # a split between two leaves is cut square

        a, b = side_ab
        o.reverse! if tail
        side = ->(p) { ((b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])) * (ccw ? 1 : -1) }
        o.shift while o.size > 2 && side.(o[0]) < 0 && side.(o[1]) < 0
        u = [o[0][0] - o[1][0], o[0][1] - o[1][1]]
        hit = meet(o[1], u, a, b)
        o[0] = hit if hit
        o.reverse! if tail
      end
      o
    end

    # A band between two offsets of the front: the door (3 .. 25 out) or the
    # plinth board (45 .. 63 in).
    def band(chain, d0, d1, ccw, sides = nil)
      offset(chain, d0, ccw, sides) + offset(chain, d1, ccw, sides).reverse
    end

    def clean(pts)
      out = pts.map { |x, y| [x.to_f, y.to_f] }.each_with_object([]) do |p, a|
        a << p unless a.last && Math.hypot(p[0] - a.last[0], p[1] - a.last[1]) < 0.01
      end
      out.pop if Math.hypot(out[0][0] - out[-1][0], out[0][1] - out[-1][1]) < 0.01
      out
    end

    # carcass / front / plinth outlines in plan, for a module and a hand
    def plan_parts(outline, mirrored)
      pts = clean(outline)
      if mirrored
        w = pts.map(&:first).max
        pts = pts.map { |x, y| [w - x, y] }.reverse
      end
      ccw = signed_area(pts) > 0
      chain = front_chain(pts)
      sides = @sides
      { carcass: pts, chain: chain, ccw: ccw, sides: sides,
        front: band(chain, front_gap, front_gap + front_t, ccw, sides),
        plinth: band(chain, -setback, -(setback + plinth_t), ccw, sides) }
    end

    # ---- the doors and how they open -------------------------------------
    # The engine's opening convention, bent onto the curve (core/70_symbols):
    #   front tag - a V on the door face, 1 mm proud: base at the hinge edge,
    #               apex at mid-height of the opening edge;
    #   plan tag  - the leaf swung out DOOR_OPEN_DEG about its hinge, plus the
    #               swing arc of its free edge, 1 mm off the floor;
    #   door tag  - the open leaf in space, as a wireframe.
    # A curved door turns on hinges like a flat one; the leaf keeps its curve.
    DOOR_OPEN_DEG = 85.0  # Symbols::DOOR_OPEN_ANGLE_DEG
    PLAN_Z_MM     = 1.0   # Symbols::PLAN_Z_MM
    TAG_FRONT = 'UCON — Opening (front)' # Symbols::TAG_FRONT
    TAG_PLAN  = 'UCON — Opening (plan)'  # Symbols::TAG_PLAN
    TAG_DOOR  = 'UCON — Opening (door)'  # Symbols::TAG_DOOR

    def arc_lengths(pl)
      pl.each_cons(2).each_with_object([0.0]) { |(a, b), acc| acc << acc.last + Math.hypot(b[0] - a[0], b[1] - a[1]) }
    end

    # Split a chain at half its length (C's two doors), the cut point shared.
    def split_half(chain)
      acc = arc_lengths(chain)
      half = acc.last / 2.0
      i = acc.index { |l| l >= half }
      a = chain[i - 1]
      b = chain[i]
      t = (half - acc[i - 1]) / (acc[i] - acc[i - 1])
      m = [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]
      return [chain[0..i], chain[i..]] if t > 0.999 # the half falls on a vertex
      return [chain[0...i], chain[i - 1..]] if t < 0.001

      [chain[0...i] + [m], [m] + chain[i..]]
    end

    # the outward normal where the curve is half-way along
    def mid_normal(chain, ccw)
      acc = arc_lengths(chain)
      i = acc.index { |l| l >= acc.last / 2.0 }
      a = chain[i - 1]
      b = chain[i]
      l = Math.hypot(b[0] - a[0], b[1] - a[1])
      ccw ? [(b[1] - a[1]) / l, -(b[0] - a[0]) / l] : [-(b[1] - a[1]) / l, (b[0] - a[0]) / l]
    end

    def rotate(p, c, ang)
      dx = p[0] - c[0]
      dy = p[1] - c[1]
      [c[0] + dx * Math.cos(ang) - dy * Math.sin(ang), c[1] + dx * Math.sin(ang) + dy * Math.cos(ang)]
    end

    # One entry per leaf, in mm, drawing nothing. hinge: 'lh' | 'rh' as seen
    # standing in front of the door (ignored for a pair: left leaf lh, right rh).
    def door_leaves(parts, doors, hinge)
      chain = parts[:chain]
      ccw = parts[:ccw]
      sides = parts[:sides]
      subs = doors == 2 ? split_half(chain) : [chain]
      leaf_sides = doors == 2 ? [[sides[0], nil], [nil, sides[1]]] : [sides]
      # the viewer's left, facing the door from outside at mid-curve
      n = mid_normal(chain, ccw)
      left = [n[1], -n[0]]
      lval = ->(p) { p[0] * left[0] + p[1] * left[1] }

      subs.each_with_index.map do |sub, i|
        sd = leaf_sides[i]
        inner = offset(sub, front_gap, ccw, sd)
        outer = offset(sub, front_gap + front_t, ccw, sd)
        proud = offset(sub, front_gap + front_t + 1, ccw, sd)
        first_is_left = lval.(sub.first) > lval.(sub.last)
        h = doors == 2 ? (i.zero? == first_is_left ? 'lh' : 'rh') : hinge
        # hinge end first
        at_first = (h == 'lh') == first_is_left
        inner, outer, proud = [inner, outer, proud].map { |pl| at_first ? pl : pl.reverse }
        piv = outer.first
        free = outer.last
        v = [free[0] - piv[0], free[1] - piv[1]]
        # the free edge starts OUT, along the leaf's own outward normal: a
        # small turn +a moves it along (-vy, vx)
        ln = mid_normal(sub, ccw)
        ang = ((-v[1] * ln[0] + v[0] * ln[1]) > 0 ? 1 : -1) * DOOR_OPEN_DEG * Math::PI / 180
        band_pts = inner + outer.reverse
        acc = arc_lengths(proud)
        { hinge: h, band: band_pts, pivot: piv, free: free, angle: ang, inner: inner, outer: outer,
          open_band: band_pts.map { |p| rotate(p, piv, ang) },
          radius: Math.hypot(v[0], v[1]),
          proud: proud, proud_s: acc.map { |l| l / acc.last } }
      end
    end

    # ---- Groove (2026-12-17) ------------------------------------------------
    # Pure: the outer face of one leaf with its grooves cut in. The registry's
    # spacings run from one end of the door (from_end) to the other, a groove
    # centred on each edge; they are stretched by the ratio of this face's
    # length to theirs (under 1 % - Metron's doors stop 1.5 short of the side
    # for the 3 mm joint, ours run to the side plane).
    GROOVE_R_MM  = 4.0
    GROOVE_SEGS  = 4

    def groove_positions(spacing, length)
      cum = spacing.each_with_object([0.0]) { |v, a| a << a.last + v.to_f }
      k = length / cum.last
      cum.map { |v| v * k }
    end

    # outer, inner: the leaf's faces as door_leaves gives them (same order).
    # start_first: the registry's from_end is outer.first. Returns the outer
    # face, grooved, in the order of outer.
    def grooved_face(outer, inner, spacing, start_first)
      line = start_first ? outer : outer.reverse
      acc = arc_lengths(line)
      len = acc.last
      at = lambda do |sv|
        i = (1...line.size).find { |j| acc[j] >= sv - 1e-9 } || line.size - 1
        a = line[i - 1]
        b = line[i]
        l = acc[i] - acc[i - 1]
        f = l.zero? ? 0.0 : ((sv - acc[i - 1]) / l).clamp(0.0, 1.0)
        tx = (b[0] - a[0]) / l
        ty = (b[1] - a[1]) / l
        [[a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f], [tx, ty]]
      end
      r = GROOVE_R_MM
      pos = groove_positions(spacing, len)
      pts = []
      line.each_with_index do |v, i|
        # a vertex a hair outside a groove would sit on the groove's own lip -
        # SketchUp merges points closer than ~0.03 mm and refuses the face
        pts << [acc[i], v] unless pos.any? { |g| (acc[i] - g).abs < r + 0.1 }
      end
      pos.each do |g|
        pnt, t = at.(g)
        nrm = [-t[1], t[0]]
        near = inner.min_by { |q| Math.hypot(q[0] - pnt[0], q[1] - pnt[1]) }
        nrm = nrm.map(&:-@) if (near[0] - pnt[0]) * nrm[0] + (near[1] - pnt[1]) * nrm[1] < 0
        (0..GROOVE_SEGS).each do |k|
          th = Math::PI * (1.0 - k.to_f / GROOVE_SEGS) # 180 -> 0 degrees
          off = r * Math.cos(th)
          next if g + off < -1e-6 || g + off > len + 1e-6 # an edge groove is a half channel

          dep = r * Math.sin(th)
          pts << [g + off, [pnt[0] + t[0] * off + nrm[0] * dep, pnt[1] + t[1] * off + nrm[1] * dep]]
        end
      end
      out = pts.sort_by.with_index { |(sv, _), i| [sv, i] }.map(&:last)
      out = out.each_with_object([]) { |q, a| a << q unless a.last && Math.hypot(q[0] - a.last[0], q[1] - a.last[1]) < 0.1 }
      start_first ? out : out.reverse
    end

    # Which end of a leaf's outer face the registry's spacings start from.
    def groove_start_first(leaf, groove, rec, mirrored, doors)
      return false if groove['from_end'] == 'joint' && doors == 2 # hinge first, joint last

      w = rec['outline'].map(&:first).max.to_f
      x = groove['from_end'] == 'x_0' ? 0.0 : w
      x = w - x if mirrored
      (leaf[:outer].first[0] - x).abs < (leaf[:outer].last[0] - x).abs
    end

    # ---- the joints (2026-09-27) --------------------------------------------
    # plan_geometry -> ends holds, per end: depth, the angle the front meets
    # the side at, and where the door's outer corner lands. A joint is clean
    # when both sides put that corner in the same place and the carcasses
    # meet at the same depth - carcasses aligned front to front, the rule for
    # every unit. A straight neighbour (a Maxima unit) is depth d, slope 0,
    # corner d + 25. Pure; nothing here looks at a model.
    JOINT_TOL_MM = 2.0

    def straight_end(depth_mm)
      { 'depth_mm' => depth_mm.to_f, 'front_slope_deg' => 0.0,
        'door_corner_depth_mm' => depth_mm.to_f + front_gap + front_t }
    end

    def joint_verdict(a, b)
      # ONE RULE: the engine's, when it is loaded (always, in SketchUp and in
      # the suite). This copy answers only for the tool run on its own.
      if defined?(::UCON::CabinetEngine::Placement) && ::UCON::CabinetEngine::Placement.respond_to?(:joint_verdict)
        return ::UCON::CabinetEngine::Placement.joint_verdict(a, b, JOINT_TOL_MM)
      end
      dd = (a['depth_mm'].to_f - b['depth_mm'].to_f).abs
      dc = (a['door_corner_depth_mm'].to_f - b['door_corner_depth_mm'].to_f)
      clean = dd <= JOINT_TOL_MM && dc.abs <= JOINT_TOL_MM
      { clean: clean, carcass_step_mm: dd.round(1), door_step_mm: dc.round(1),
        text: clean ? 'clean joint' :
          (dd > JOINT_TOL_MM ? "the carcasses meet at different depths (#{dd.round} mm)" :
             "the door stands #{dc.abs.round(1)} mm #{dc.positive? ? 'proud of' : 'behind'} its neighbour's - " \
             'not a catalog joint, ask Elda (Q29)') }
    end

    # ---- the hand IS the hinge side (2026-09-27) ---------------------------
    # '1 rh/lh door', one code for both hands (Kitchen System printed
    # p.58-60), so for a one-door module the hand and the hinge side are ONE
    # per-order axis (domain rule 6): choosing the side mirrors the module.
    #
    # WHERE THE HINGE IS, READ OFF THE DRAWING, NOT REASONED FROM THE DEPTH.
    # The brochure's plan (folder-kitchen-planning-2026 PDF p.6) draws a hinge
    # mark on every one-door module, and on all five - A, B, D, E and P - it
    # sits at the RIGHT-HAND end of the plan as drawn, the end at x = w in the
    # registry's frame. Andriy pointed at it on A (2026-09-27). On B that is
    # the SHALLOW end (13), which the first version of this rule - "the deeper
    # end" - got wrong. With the front at the top of the plan, the right-hand
    # end is the LEFT of a person standing in front: every module as drawn is
    # 'lh', and 'rh' is its mirror. C has two doors, hinged at both ends and
    # meeting at the middle of the curve, as the same page draws them.
    #
    # The hand the module has AS DRAWN (always 'lh' - see above), or nil for a
    # module with no single door to hinge.
    def hand_as_drawn(outline)
      outline && 'lh'
    end

    # Does this hinge side need the module mirrored?
    def mirror_for(outline, hinge)
      as_drawn = hand_as_drawn(outline)
      !as_drawn.nil? && as_drawn != hinge
    end

    # WHAT THE OBJECT SAYS ABOUT ITSELF - the Contract (v2.5, geometry_kind
    # 'curved'), so the panel and the order see a Tangram module like any
    # other unit. Pure: it returns the hash and writes nothing. The curve
    # itself is not in it: the plan is the registry's plan_geometry, looked up
    # by code - the object carries its envelope, as domain rule 4 asks.
    def contract_attrs(code, rec, hinge, grip, schema, opening = nil, hardware_ref = nil, hardware_source = nil)
      l_grip = grip == 'l_grip' && rec['height'].to_i == 840
      a = {
        'schema_version' => schema, 'object_class' => 'cabinet', 'manufacturer' => 'cesar',
        'collection' => 'Tangram', 'family' => rec['family'],
        'unit_type' => rec['description'], 'geometry_kind' => 'curved',
        'width_mm' => rec['width'].to_i, 'depth_mm' => rec['depth'].to_i,
        'height_mm' => rec['height'].to_i, 'mounting' => 'floor',
        'code_status' => 'PRELIMINARY', 'status' => 'SOURCE',
        'source_ref' => rec['source_ref'],
        'notes' => "PRELIMINARY - #{rec['geometry']['trust']}. Drawn by tools/tangram_place.rb; " \
                   'the curve is confirmed by Cesar.'
      }
      a['code'] = code unless rec['fixed']
      unless rec['fixed']
        a['opening'] = rec['doors'] == 2 ? 'doors' : 'door'
        # the Tangram L grip edging keeps the door at 84 and drops the carcass
        # to 81 (PG printed p.114) - v2.5 records that 'gola' means this here
        # a handle or push-pull, chosen in the panel, when there is no L grip
        a['opening_method'] = l_grip ? 'gola' : (opening == 'handle' ? 'handle' : 'push_to_open')
        if a['opening_method'] == 'handle'
          a['hardware_source'] = hardware_source == 'client' ? 'client' : 'factory'
          a['hardware_ref'] = hardware_ref if a['hardware_source'] == 'factory' && !hardware_ref.to_s.empty?
        end
        a['front_height_mm'] = (rec['front_height'] || rec['height']).to_i - (l_grip ? L_GRIP_DOOR_CUT_MM.to_i : 0)
        a['hinge_side'] = hinge if rec['doors'] == 1
      end
      a
    end

    # THE PANEL'S CHOICE, turned into what to draw and what to write. PURE -
    # the panel hands the payload over and gets back the arguments for
    # draw_into and contract_attrs, so the rule is headless-testable.
    #   payload: 'hinge_side' lh|rh (one door), 'hand' as_drawn|mirrored (C, F),
    #            'opening' l_grip|push_to_open|handle, 'hardware_mode' factory|client,
    #            'hardware_ref'
    def choice(rec, payload)
      one_door = !rec['fixed'] && rec['doors'] == 1
      hinge = payload['hinge_side'].to_s == 'rh' ? 'rh' : 'lh'
      mirrored = one_door ? mirror_for(rec['outline'], hinge) : payload['hand'].to_s == 'mirrored'
      opening = payload['opening'].to_s
      opening = 'push_to_open' if opening == 'l_grip' && rec['height'].to_i != 840
      grip = opening == 'l_grip' ? 'l_grip' : 'none'
      plinth = payload['plinth_mm'].to_i
      { hinge: hinge, mirrored: mirrored, grip: grip,
        groove: !rec['fixed'] && rec['groove'] && %w[yes groove true].include?(payload['groove'].to_s),
        plinth_mm: PLINTH_HEIGHTS_MM.include?(plinth) ? plinth : nil,
        opening: rec['fixed'] ? nil : opening,
        hardware_ref: payload['hardware_ref'].to_s, hardware_source: payload['hardware_mode'].to_s }
    end

    # Redraw a placed module in place after a change: the same definition,
    # emptied and drawn again, and its Contract rewritten through the engine's
    # validator. Called by the panel inside ITS operation.
    def redraw(defn, code, payload, contract)
      rec = catalogue[code] or raise ArgumentError, "#{code}: no Tangram plan"
      # the panel does not ask for the finish or the plinth: keep what is drawn
      kept = { 'groove' => defn.get_attribute(DICT, 'groove'), 'plinth_mm' => defn.get_attribute(DICT, 'plinth_mm') }
      c = choice(rec, kept.merge(payload.reject { |_, v| v.nil? }))
      defn.entities.clear!
      draw_into(defn.entities, rec, c[:mirrored], c[:hinge], c[:grip], c[:groove], c[:plinth_mm])
      contract.write!(defn, contract_attrs(rec['fixed'] ? nil : code, rec, c[:hinge], c[:grip],
                                           contract::SCHEMA_VERSION, c[:opening],
                                           c[:hardware_ref], c[:hardware_source]))
      { 'hand' => c[:mirrored] ? 'mirrored' : 'as drawn', 'grip' => c[:grip],
        'groove' => c[:groove] ? 'yes' : 'no', 'plinth_mm' => (c[:plinth_mm] || rec['plinth']).to_i,
        'hinge' => !rec['fixed'] && rec['doors'] == 1 ? c[:hinge] : '' }
        .each { |k, v| defn.set_attribute(DICT, k, v) }
      c
    end

    # ---- SketchUp ----------------------------------------------------------
    SMOOTH_DEG = 30

    def prism(ents, name, pts2d, z0, h, mat)
      g = ents.add_group
      g.name = name
      f = g.entities.add_face(pts2d.map { |x, y| Geom::Point3d.new(mm(x), mm(y), mm(z0)) })
      raise "Face creation failed for #{name}" unless f

      f.reverse! if f.normal.z < 0
      f.pushpull(mm(h))
      g.material = mat
      edge_mat = material(ents.model, 'UCON_Edge_Black', [0, 0, 0])
      g.entities.grep(Sketchup::Edge).each do |e|
        e.material = edge_mat
        fs = e.faces
        next unless fs.size == 2 && fs[0].normal.angle_between(fs[1].normal) < SMOOTH_DEG.degrees

        e.soft = true   # the arc is a surface, not a row of facets
        e.smooth = true
      end
      g
    end

    # The carcass front corners at the two ends of a module, in plan (mm).
    def front_corners(parts)
      line = parts[:chain] || parts[:face]
      line && line.size > 1 ? [line.first, line.last] : []
    end

    # Split the vertical edges standing on these corners at z (mm) and hide the
    # piece above - the same rule as Generator.gola_joint! for a box unit.
    def hide_grip_joint(group, corners, z)
      tol = 0.5
      zs = mm(z)
      on = lambda do
        group.entities.grep(Sketchup::Edge).select do |e|
          a = e.start.position
          v = e.end.position - a
          v.x.abs < 0.01 && v.y.abs < 0.01 && v.z.abs > 0.01 &&
            corners.any? { |x, y| (a.x.to_mm - x).abs < tol && (a.y.to_mm - y).abs < tol }
        end
      end
      on.call.each do |e|
        lo, hi = [e.start.position.z.to_f, e.end.position.z.to_f].minmax
        next unless lo < zs.to_f - 0.01 && hi > zs.to_f + 0.01

        a = e.start.position
        e.split(Geom::Point3d.new(a.x, a.y, zs))
      end
      up = on.call.select { |e| [e.start.position.z.to_f, e.end.position.z.to_f].min > zs.to_f - 0.01 }
      up.each { |e| e.hidden = true }
      up.size
    end

    def symbol_tag(model, name)
      layer = model.layers[name] || model.layers.add(name)
      if layer.respond_to?(:line_style=) && model.respond_to?(:line_styles)
        want = model.line_styles['Dash']
        layer.line_style = want if want && layer.line_style != want
      end
      layer
    end

    def pt(x, y, z)
      Geom::Point3d.new(mm(x), mm(y), mm(z))
    end

    def symbol_group(ents, name, layer, mat)
      g = ents.add_group
      g.name = name
      yield g.entities
      g.entities.grep(Sketchup::Face).each(&:erase!)
      g.layer = layer
      g.entities.grep(Sketchup::Edge).each { |e| e.layer = layer; e.material = mat }
      g
    end

    def draw_symbols(ents, leaves, z0, h)
      model = ents.model
      mat = material(model, 'UCON_Symbol_Gray', [128, 128, 128])
      model.rendering_options['EdgeColorMode'] = 0 rescue nil
      t_front = symbol_tag(model, TAG_FRONT)
      t_plan  = symbol_tag(model, TAG_PLAN)
      t_door  = symbol_tag(model, TAG_DOOR)
      leaves.each_with_index do |lf, i|
        n = i + 1
        # V on the curved face - curves, so the dash runs on across the bend
        symbol_group(ents, "SYM_FRONT_#{n}", t_front, mat) do |e|
          e.add_curve(lf[:proud].zip(lf[:proud_s]).map { |(x, y), f| pt(x, y, z0 + f * h / 2.0) })
          e.add_curve(lf[:proud].zip(lf[:proud_s]).map { |(x, y), f| pt(x, y, z0 + h - f * h / 2.0) })
        end
        # plan: the open leaf and the swing arc of its free edge
        symbol_group(ents, "SYM_PLAN_#{n}", t_plan, mat) do |e|
          ring = lf[:open_band] + [lf[:open_band].first]
          e.add_curve(ring.map { |x, y| pt(x, y, PLAN_Z_MM) })
          c = pt(lf[:pivot][0], lf[:pivot][1], PLAN_Z_MM)
          xa = Geom::Vector3d.new(lf[:free][0] - lf[:pivot][0], lf[:free][1] - lf[:pivot][1], 0)
          a0, a1 = [0.0, lf[:angle]].minmax
          e.add_arc(c, xa, Geom::Vector3d.new(0, 0, 1), mm(lf[:radius]), a0, a1, 12)
        end
        # the open leaf in space
        symbol_group(ents, "SYM_DOOR_#{n}", t_door, mat) do |e|
          ob = lf[:open_band]
          [z0, z0 + h].each { |z| e.add_curve((ob + [ob.first]).map { |x, y| pt(x, y, z) }) }
          m = ob.size / 2
          [0, m - 1, m, ob.size - 1].each { |k| e.add_line(pt(ob[k][0], ob[k][1], z0), pt(ob[k][0], ob[k][1], z0 + h)) }
        end
      end
    end

    # GROOVE EDGES (1240d, the axo read as a black slab): every vertical edge
    # of the grooved face is softened - the channels read by their shading, as
    # on the real door - but the door's four corners keep their lines.
    def soften_grooves(g, corners_xy)
      tol = 0.2
      g.entities.grep(Sketchup::Edge).each do |e|
        a = e.start.position
        v = e.end.position - a
        next unless v.x.abs < 0.01 && v.y.abs < 0.01 && v.z.abs > 0.01 && e.faces.size == 2
        next if corners_xy.any? { |x, y| (a.x.to_mm - x).abs < tol && (a.y.to_mm - y).abs < tol }

        e.soft = true
        e.smooth = true
      end
    end

    def hide_vertical_edges(g)
      g.entities.grep(Sketchup::Edge).each do |e|
        v = e.end.position - e.start.position
        e.hidden = true if v.x.abs < 0.5.mm && v.y.abs < 0.5.mm && v.z.abs > 0.5.mm
      end
    end

    def place(code, mirrored, hinge = 'lh', grip = 'l_grip', groove: false, plinth_mm: nil)
      rec = catalogue[code] or return UI.messagebox("#{code} has no plan in the registry.")
      model = Sketchup.active_model
      # one door: the hinge side IS the hand - it decides the mirror
      mirrored = mirror_for(rec['outline'], hinge) if !rec['fixed'] && rec['doors'] == 1
      model.start_operation("Tangram #{code}", true)
      defn = model.definitions.add("Tangram #{code}")
      groove = groove && !rec['fixed'] && !rec['groove'].nil?
      plinth_mm = nil unless PLINTH_HEIGHTS_MM.include?(plinth_mm.to_i)
      draw_into(defn.entities, rec, mirrored, hinge, grip, groove, plinth_mm)
      # THE CONTRACT, through the engine's own validator, when the engine is
      # loaded - which it always is in SketchUp. Written on the DEFINITION, as
      # Contract v2 §2 asks, so a copy made by hand carries it.
      contract = defined?(::UCON::CabinetEngine::Contract) ? ::UCON::CabinetEngine::Contract : nil
      if contract
        contract.write!(defn, contract_attrs(code, rec, hinge, grip, contract::SCHEMA_VERSION))
      else
        warn 'Tangram: the engine is not loaded - placed without a Contract'
      end
      l_grip = grip == 'l_grip' && rec['height'].to_i == 840
      { 'code' => code, 'hand' => mirrored ? 'mirrored' : 'as drawn',
        'grip' => l_grip ? 'l_grip' : 'none', 'hinge' => rec['doors'] == 1 && !rec['fixed'] ? hinge : '',
        'groove' => groove ? 'yes' : 'no', 'plinth_mm' => (plinth_mm || rec['plinth']).to_i,
        'trust' => rec['geometry']['trust'], 'source' => rec['geometry']['source'] }
        .each { |k, v| defn.set_attribute(DICT, k, v) }
      # BESIDE THE SELECTED UNIT, by the engine's rule (Andriy, 2026-08-24):
      # right, or left when the right is taken. At the origin when nothing is
      # selected, or the engine is not loaded.
      gen = defined?(::UCON::CabinetEngine::Generator) ? ::UCON::CabinetEngine::Generator : nil
      pl  = defined?(::UCON::CabinetEngine::Placement) ? ::UCON::CabinetEngine::Placement : nil
      where = Geom::Transformation.new
      if gen && pl
        desc =
          if rec['fixed']
            { kind: :fixed, width: rec['width'].to_f, ends: pl.fixed_ends(rec['depth'].to_f, mirrored) }
          else
            { kind: :curved, width: rec['width'].to_f, ends: pl.curved_ends(rec['geometry']['ends'], mirrored) }
          end
        where = gen.placement_transform(model, { 'width_mm' => rec['width'], 'placement_desc' => desc })
      end
      inst = model.active_entities.add_instance(defn, where)
      inst.layer = model.layers[TAG] || model.layers.add(TAG)
      model.commit_operation
      model.selection.clear
      model.selection.add(inst)
      puts "Tangram: placed #{code} (#{rec['label']}), #{rec['height']} on #{plinth_mm || rec['plinth']}" \
           "#{mirrored ? ', mirrored' : ''}#{groove ? ', Groove' : ''}."
      inst
    rescue StandardError => e
      model&.abort_operation
      UI.messagebox("Tangram place failed: #{e.class}: #{e.message}")
      nil
    end

    # Everything the module is made of, drawn into ents. Used by place, and
    # by the panel when it redraws a module after a change.
    def draw_into(ents, rec, mirrored, hinge, grip, groove = false, plinth_mm = nil)
      model = ents.model
      parts = rec['fixed'] ? fixed_parts(rec, mirrored) : plan_parts(rec['outline'], mirrored)
      pl = (plinth_mm || rec['plinth']).to_f
      h  = rec['height'].to_f
      fh = (rec['front_height'] || h).to_f
      plinth = prism(ents, 'PLINTH', parts[:plinth], 0, pl,
                     material(model, 'UCON_Plinth_White', [245, 245, 245]))
      hide_vertical_edges(plinth)
      m_front = material(model, 'UCON_Front_White', [245, 245, 245])
      # the L grip edging is the H.84 system's; the H.138 sideboard's is
      # another (PG p.115: carcass 135, door 134) and is not drawn here
      l_grip = grip == 'l_grip' && h == 840
      # the drawing rule: the carcass keeps the family height, the fronts drop
      # (the factory's GOLATNG rule - carcass -30, panel H60 - is recorded in
      # the registry, l_grip_factory, and not drawn: Andriy 2026-12-17)
      front_h = l_grip ? fh - L_GRIP_DOOR_CUT_MM : fh
      carcass = prism(ents, 'CARCASS', parts[:carcass], pl, h,
                      material(model, 'UCON_Carcass_Light_Gray', [220, 220, 216]))
      # the joint in the grip zone reads as one line, like the plinth's: the
      # carcass front corners at both ends are hidden above the dropped door
      hide_grip_joint(carcass, front_corners(parts), pl + front_h) if l_grip
      # F: its facade in two pieces - the joint between them is the seam; it
      # drops with the doors, so the front line of the run stays one line
      (parts[:fronts] || []).each_with_index do |pts, i|
        prism(ents, i.zero? ? 'FACADE_SIDE (fixed)' : 'FACADE_CURVED (fixed)', pts, pl, front_h, m_front)
      end
      leaves = rec['fixed'] ? [] : door_leaves(parts, rec['doors'], hinge)
      leaves.each_with_index do |lf, i|
        band = lf[:band]
        if groove && rec['groove']
          g = rec['groove']
          face = grooved_face(lf[:outer], lf[:inner], g['spacing_mm'],
                              groove_start_first(lf, g, rec, mirrored, rec['doors']))
          band = lf[:inner] + face.reverse
        end
        name = leaves.size > 1 ? "FRONT_#{i + 1}_OF_#{leaves.size}" : 'FRONT'
        g = prism(ents, groove ? "#{name} (Groove)" : name, band, pl, front_h, m_front)
        soften_grooves(g, [band.first, band.last, band[lf[:inner].size - 1], band[lf[:inner].size]]) if groove && rec['groove']
      end
      draw_symbols(ents, leaves, pl, front_h)
      leaves
    end

    # ---- MODULE T 2026 (2026-12-17) -----------------------------------------
    # The 300 wide terminal module of Tangram 2026: one front corner rounded,
    # the rounded door wrapping it, a FIXED door on the rest of that side.
    # HELD - not in the printed catalog, 0 points (registry_held/cesar/
    # tangram_t_2026.json). Drawn for presentation, priced only through Elda.
    # Numbers from Metron cesar.inc (Ass_BasPenCol_TeminaleCurva,
    # PosaAntaFissa_BasPenCol_TeminaleCurva, R_TerminaleCurvo) and the
    # FrontaleTerminaleCurvo SAT doors; read 2026-12-17.
    #
    # Frame AS DRAWN = Metron SX: the rounded corner on the LEFT seen from the
    # front. x along the back from the left, y from the back to the front.
    # DX (rounded corner on the right) is the mirror.
    T_HELD_FILE = File.expand_path('../registry_held/cesar/tangram_t_2026.json', __dir__)
    T_W        = 300.0
    T_DOOR_R   = 180.0   # door face radius
    T_DOOR_W   = 298.5   # L_AntaCurva
    T_DOOR_P   = 235.0   # P_AntaCurva: the rounded door runs this far back along the side
    T_CARC_R   = 155.5   # R_TerminaleCurvo
    T_SIDE_T   = 22.0    # the fixed side door; the carcass is X - 22 wide
    T_ON_TOP_RAISE = 2.0 # SeiSovraTop: the door sits 2 mm up

    def t_held
      @t_held ||= JSON.parse(File.read(T_HELD_FILE))
    end

    def t_arc(cx, cy, r, a0, a1, seg = 24)
      (0..seg).map { |i| a = a0 + (a1 - a0) * i / seg; [cx + r * Math.cos(a), cy + r * Math.sin(a)] }
    end

    # carcass, rounded door (inner / outer faces), fixed side door - in mm.
    # depth: the carcass depth (the front of the door is depth + 25).
    def t_parts(depth, mirrored)
      d = depth.to_f
      fy = d + front_gap + front_t            # the door face
      cx = T_DOOR_R                           # the door's corner centre
      cy = fy - T_DOOR_R
      outer = [[0.0, fy - T_DOOR_P]] + t_arc(cx, cy, T_DOOR_R, Math::PI, Math::PI / 2) + [[T_DOOR_W, fy]]
      ri = T_DOOR_R - front_t
      inner = [[front_t, fy - T_DOOR_P]] + t_arc(cx, cy, ri, Math::PI, Math::PI / 2) + [[T_DOOR_W, fy - front_t]]
      cr = T_CARC_R
      ccy = d - cr
      ccx = cx
      carcass = [[ccx - cr, 0.0], [T_W, 0.0], [T_W, d]] + t_arc(ccx, ccy, cr, Math::PI / 2, Math::PI)
      side = [[0.0, front_gap], [T_SIDE_T, front_gap], [T_SIDE_T, fy - T_DOOR_P - front_gap], [0.0, fy - T_DOOR_P - front_gap]]
      parts = { carcass: carcass, outer: outer, inner: inner, side: side }
      if mirrored
        fx = ->(pl) { pl.map { |x, y| [T_W - x, y] } }
        parts = { carcass: fx.(carcass).reverse, outer: fx.(outer), inner: fx.(inner), side: fx.(side).reverse }
      end
      parts[:carcass] = clean(parts[:carcass])
      parts
    end

    # Place one module T. code: a T code in registry_held (C1030T, PE030T ...);
    # height_mm: the carcass height drawn (a custom height is a modification -
    # recorded, not checked); on_worktop: SeiSovraTop (door +2).
    # mount_bottom_mm goes to the Contract (wall_hung). Returns the instance at
    # the origin - the caller moves it.
    def place_t(code, mirrored, height_mm:, mount_bottom_mm:, on_worktop: false, groove: true, model: Sketchup.active_model)
      held = t_held
      c = held['codes'].find { |k| k['code'] == code } or raise ArgumentError, "#{code}: not a module T code"
      depth = c['depth_mm'].to_f
      h = height_mm.to_f
      model.start_operation("Tangram T #{code}", true)
      defn = model.definitions.add("Tangram T #{code}")
      ents = defn.entities
      p = t_parts(depth, mirrored)
      m_front = material(model, 'UCON_Front_White', [245, 245, 245])
      prism(ents, 'CARCASS', p[:carcass], 0, h, material(model, 'UCON_Carcass_Light_Gray', [220, 220, 216]))
      z0 = on_worktop ? T_ON_TOP_RAISE : 1.5
      fh = h - z0 - 1.5
      face = p[:outer]
      gr = held.dig('geometry', 'groove')
      if groove && gr
        face = grooved_face(p[:outer], p[:inner], gr['spacing_mm'], true)
      end
      band = p[:inner] + face.reverse
      g = prism(ents, groove ? 'FRONT (Groove, rounded)' : 'FRONT (rounded)', band, z0, fh, m_front)
      soften_grooves(g, [band.first, band.last, band[p[:inner].size - 1], band[p[:inner].size]]) if groove
      prism(ents, 'FRONT_FIXED_SIDE', p[:side], z0, fh, m_front)
      contract = defined?(::UCON::CabinetEngine::Contract) ? ::UCON::CabinetEngine::Contract : nil
      if contract
        contract.write!(defn, {
          'schema_version' => contract::SCHEMA_VERSION, 'object_class' => 'cabinet', 'manufacturer' => 'cesar',
          'collection' => 'Tangram', 'family' => 'Tangram module T 2026 (HELD)',
          'unit_type' => "Tangram module T #{c['class']} - rounded door R180 + fixed side door",
          'geometry_kind' => 'curved', 'code' => code,
          'width_mm' => T_W.to_i, 'depth_mm' => depth.to_i, 'height_mm' => h.round,
          'mounting' => 'wall_hung', 'mount_bottom_mm' => mount_bottom_mm.to_f.round,
          'opening' => 'door', 'opening_method' => 'push_to_open', 'front_height_mm' => fh.round,
          'hinge_side' => mirrored ? 'lh' : 'rh',
          'code_status' => 'PRELIMINARY', 'status' => 'SOURCE',
          'source_ref' => "registry_held/cesar/tangram_t_2026.json (Metron 2026-12-17); cesar.inc TerminaleCurva",
          'notes' => "HELD - module T 2026: not in the printed catalog, 0 points, order and price only through Elda. " \
                     "#{h.round == c['height_mm'].to_i ? '' : "Height #{h.round} vs catalog #{c['height_mm']} - modification. "}" \
                     "#{on_worktop ? 'Stands on the worktop (SeiSovraTop, door +2). ' : ''}Drawn by tools/tangram_place.rb place_t."
        })
      end
      { 'code' => code, 'hand' => mirrored ? 'DX (mirrored)' : 'SX (as drawn)', 'groove' => groove ? 'yes' : 'no',
        'module' => 'T', 'held' => 'yes', 'height_mm' => h.round, 'on_worktop' => on_worktop ? 'yes' : 'no' }
        .each { |k, v| defn.set_attribute(DICT, k, v) }
      inst = model.active_entities.add_instance(defn, Geom::Transformation.new)
      inst.layer = model.layers[TAG] || model.layers.add(TAG)
      model.commit_operation
      inst
    rescue StandardError
      model&.abort_operation
      raise
    end

    def ask
      codes = catalogue.keys
      labels = codes.map { |c| "#{c}  #{catalogue[c]['label']}" }
      res = UI.inputbox(['Module', 'Hand (C and F)', 'Hinge (one-door modules: mirrors the module)', 'Grip',
                         'Door', 'Plinth'],
                        [labels.first, 'as drawn', 'left', 'L grip edging (door 807)', 'smooth', '60'],
                        [labels.join('|'), 'as drawn|mirrored', 'left|right', 'L grip edging (door 807)|none (door 837)',
                         'smooth|Groove', '60|100'],
                        'UCON Tangram - place module')
      return unless res

      place(codes[labels.index(res[0])], res[1] == 'mirrored', res[2] == 'right' ? 'rh' : 'lh',
            res[3].start_with?('L') ? 'l_grip' : 'none', groove: res[4] == 'Groove', plinth_mm: res[5].to_i)
    end

    if defined?(Sketchup) && !defined?(@loaded)
      menu = UCON.respond_to?(:extensions_menu) ? UCON.extensions_menu : UI.menu('Extensions').add_submenu('UCON')
      menu.add_item('Tangram: place module') { ask }
      @loaded = true
    end
    if defined?(Sketchup)
      reload!
      puts "UCON Tangram placer loaded: #{catalogue.size} curved/straight modules with a plan. Extensions > UCON > Tangram: place module."
    end
  end
end
