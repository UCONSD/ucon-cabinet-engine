# UCON MEP drawing set - MEP rough-in sheets for a GC, a set of its own (Andriy 2026-10-15: separate from the cabinet
# and demolition sets). Extends UCON::DrawingSet (ucon_drawing_set.rb): the same 11x17 template, viewports, line
# weights. The points come from tools/mep/mep_points.rb (rules + project data, tested by tools/test_mep.rb); this file
# only draws them: a symbol per point on the plan viewport, its ID beside it, notes on white boxes.
# Runs inside SketchUp. Reads the model, never writes it. Writes one new .layout and its .pdf.
require 'json'
load File.join(__dir__, 'ucon_drawing_set.rb')
load File.join(__dir__, '..', 'mep', 'mep_points.rb')
load File.join(__dir__, 'details', 'blocking_2x6.rb')

module UCON
  module DrawingSet
    MEP_SYM_D = 0.11   # in, symbol size on paper
    MEP_LAB_OFF = 0.24 # in, symbol centre to label centre
    MEP_LAB_STEP = 0.24
    MEP_DIRS = { 'N' => [0, 1], 'S' => [0, -1], 'E' => [1, 0], 'W' => [-1, 0] }.freeze

    # COLOUR BY TRADE (Andriy 2026-11-16, Inessa v0.2): a set may switch on @mep_colors - symbol, ID and type line in the
    # trade colour; dimensions and cabinet lines stay black; RED stays for conflicts only.
    MEP_TRADE_C = { 'E' => [0xD9, 0x6C, 0x00], 'L' => [0x6A, 0x3D, 0x9A], 'P' => [0x1F, 0x5F, 0x9E], 'W' => [0x1F, 0x5F, 0x9E],
                    'G' => [0x9A, 0x74, 0x00], 'M' => [0x2E, 0x7D, 0x32], 'B' => [0x6E, 0x6E, 0x6A] }.freeze
    MEP_TRADE_WHO = [['E', 'ELECTRICIAN'], ['L', 'LOW VOLTAGE'], ['P', 'PLUMBER'], ['G', 'GAS'], ['M', 'HVAC / DUCT'], ['B', 'GC FRAMING']].freeze

    # SHEETS BY DISCIPLINE (2026-12-13, standard v1.1 p. 3.3): @mep_disc = the systems this sheet is for (E sheet:
    # %w[E L]; P sheet: %w[P W G]; M / Framing: %w[M B]). The others stay on the sheet pale grey - symbol only, no ID,
    # no dimension - so the trade sees what else is there without reading it. nil = all systems (old sets).
    MEP_OFF_C = [0xB9, 0xB9, 0xB5].freeze
    MEP_DISC = { e: %w[E L], p: %w[P W G], m: %w[M B] }.freeze

    def mep_sys(p) = p.is_a?(Hash) ? p['sys'] : p
    def mep_on?(p) = @mep_disc.nil? || @mep_disc.include?(mep_sys(p))
    def zone_sys(zn) = zn['sys'] || (zn['tag'] ? 'E' : 'P')
    def zone_on?(zn) = @mep_disc.nil? || @mep_disc.include?(zone_sys(zn))

    # spacing follows the font scale (fsz): labels and ordinate texts step further apart - fk is in ucon_drawing_set.rb

    def mep_c(p)
      return MEP_OFF_C unless mep_on?(p)
      return INK unless @mep_colors
      MEP_TRADE_C[mep_sys(p)] || INK
    end

    def mep_circle(x, y, d, layer, sw, c)
      e = Layout::Ellipse.new(Geom::Bounds2d.new(x - d / 2, y - d / 2, d, d))
      st = Layout::Style.new; st.stroked = true; st.stroke_width = sw; st.stroke_color = color(c); st.solid_filled = false
      e.style = st
      add(e, layer)
    end

    def mep_layer
      @l_mep = nil if @l_mep && @l_mep.document != @doc rescue nil
      @l_mep ||= @doc.layers.add('MEP', false)
    end

    # boxes from collect (symbol keys) -> the string-keyed boxes mep_points.rb reads
    # model given: 'back' = world direction of the carcass back ('x+' 'x-' 'y+' 'y-'), the instance's local +y (the
    # engine builds y = 0 at the front, depth along +y; probe 746). Blocking goes only where a back is on the wall.
    def mep_boxes(model = nil)
      out = @boxes.map do |b|
        h = { 'code' => b[:code], 'cls' => b[:cls], 'x0' => b[:x0], 'x1' => b[:x1], 'y0' => b[:y0], 'y1' => b[:y1], 'z0' => b[:z0], 'z1' => b[:z1] }
        if model && (e = model.find_entity_by_id(b[:id]))
          v = e.transformation.yaxis
          h['back'] = v.x.abs > v.y.abs ? (v.x > 0 ? 'x+' : 'x-') : (v.y > 0 ? 'y+' : 'y-')
        end
        h
      end
      # sink marks (core 1.9.31): the plumbing of a sink role follows them
      sinks = Array(@sinks).map do |s|
        { 'code' => 'SINK-MARK', 'cls' => 'sink', 'x0' => s[:x0], 'x1' => s[:x1], 'y0' => s[:y0], 'y1' => s[:y1], 'z0' => s[:z0], 'z1' => s[:z1] }
      end
      out + sinks
    end

    # ---------------------------------------------------------------- units
    # Inches to the nearest 1/4" (Andriy 2026-10-15, kitchen). INCHES ONLY, never feet-inches (Andriy 2026-11-04, 1791
    # Powder: 49 1/4", not 4'-1 1/4") - replaces the feet-inches form of 2026-10-15. Scale notes (1" = 1'-0") stay as they are.
    def in_q(mmv)
      q = (mmv.to_f / 25.4 * 4).round
      neg = q.negative?; q = q.abs
      whole = q / 4; frac = q % 4
      fr = { 0 => '', 1 => ' 1/4', 2 => ' 1/2', 3 => ' 3/4' }[frac]
      t = "#{whole}#{fr}\""
      t = t.sub(/\A0 /, '') if whole.zero? && !fr.empty?
      neg ? "-#{t}" : t
    end

    def mep_len(mmv) = @mep_in ? in_q(mmv) : mmv.round.to_s
    def dim_text(mmv) = @mep_in ? in_q(mmv) : d1(mmv)

    # ---------------------------------------------------------------- symbols
    # US residential plan symbols (NECA 100 / common practice, recon 2026-10-15): duplex receptacle = circle with two
    # parallel lines; GFCI = duplex + "GFCI"; 240 V receptacle = circle with three lines; split-wired (half switched)
    # = duplex with half the circle filled; junction box / hardwired = circle with "J"; gas valve = bow-tie; plumbing
    # stub = square; duct = circle to scale (plan). dir: paper unit vector from the wall into the room.
    def mep_symbol(sys, x, y, sym: nil, dir: [0, 1], c: INK)
      d = MEP_SYM_D; l = mep_layer; r = d / 2
      px, py = -dir[1], dir[0] # along the wall
      lines = lambda do |n|
        offs = n == 2 ? [-0.022, 0.022] : [-0.032, 0, 0.032]
        offs.each do |o|
          ax = x + px * o; ay = y + py * o
          line(ax - dir[0] * r * 1.45, ay - dir[1] * r * 1.45, ax + dir[0] * r * 1.45, ay + dir[1] * r * 1.45, l, w: 0.5, c: c)
        end
      end
      case sym
      when 'DUP', 'GFCI'
        mep_circle(x, y, d, l, 0.6, c); lines.(2)
      when 'SPLIT'
        mep_circle(x, y, d, l, 0.6, c); lines.(2)
        e = Layout::Ellipse.new(Geom::Bounds2d.new(x - r * 0.55, y - r * 0.55, r * 1.1, r * 1.1))
        st = Layout::Style.new; st.solid_filled = true; st.fill_color = color(c); st.stroked = false; e.style = st; add(e, l)
      when 'R240'
        mep_circle(x, y, d, l, 0.6, c); lines.(3)
      when 'J', 'J240', 'LED'
        mep_circle(x, y, d, l, 0.6, c)
        text('J', x, y - 0.052, l, size: 6, font: MONO, c: c, align: :center)
      when 'S'
        # wall switch: the letter S (US plan practice)
        text('S', x, y - 0.075, l, size: 9, font: MONO, c: c, bold: true, align: :center)
      when 'LV'
        # low-voltage cable outlet: small circle with LV
        mep_circle(x, y, d, l, 0.5, c)
        text('LV', x, y - 0.04, l, size: 4.2, font: MONO, c: c, align: :center)
      when 'G'
        a = d * 0.6
        line(x - a, y - a / 2, x + a, y + a / 2, l, w: 0.6, c: c); line(x + a, y + a / 2, x + a, y - a / 2, l, w: 0.6, c: c)
        line(x + a, y - a / 2, x - a, y + a / 2, l, w: 0.6, c: c); line(x - a, y + a / 2, x - a, y - a / 2, l, w: 0.6, c: c)
      when 'DUCT'
        rect(x - r, y - r, d, d, l, stroke: c, sw: 0.75)
        line(x - r, y - r, x + r, y + r, l, w: 0.5, c: c); line(x - r, y + r, x + r, y - r, l, w: 0.5, c: c)
      else
        rect(x - r, y - r, d, d, l, stroke: c, sw: 0.75, fill: [255, 255, 255])
      end
    end

    # paper direction of a model direction at a point (the plan may be rotated on the sheet)
    def mep_paper_dir(vp, x, y, dir)
      a = vp.model_to_paper_point(P.(x, y)); b = vp.model_to_paper_point(P.(x + dir[0] * 100, y + dir[1] * 100))
      dx = b.x - a.x; dy = b.y - a.y; n = Math.sqrt(dx * dx + dy * dy)
      [dx / n, dy / n]
    end

    # symbols + IDs; labels that would land on top of each other step outward
    def mep_plan_marks(vp, pts)
      placed = []
      pts.select { |p| p['x'] }.each do |p|
        q = vp.model_to_paper_point(P.(p['x'], p['y']))
        dir = mep_paper_dir(vp, p['x'], p['y'], MEP_DIRS[p['lab'] || 'S'])
        if p['sym'] == 'DUCT' && (dd = p['req'].to_s[/(\d+)" round|(\d+)" rigid/] && p['req'].to_s[/(\d+)"/, 1].to_f * 25.4)
          # the duct to scale (Andriy 2026-10-15): its real diameter on the plan, crossed = going down
          rr = vp.model_to_paper_point(P.(p['x'] + dd / 2, p['y'])).distance(q)
          circle(q.x, q.y, 2 * rr, mep_layer, sw: 0.75)
          line(q.x - rr * 0.7, q.y - rr * 0.7, q.x + rr * 0.7, q.y + rr * 0.7, mep_layer, w: 0.4)
          line(q.x - rr * 0.7, q.y + rr * 0.7, q.x + rr * 0.7, q.y - rr * 0.7, mep_layer, w: 0.4)
        else
          mep_symbol(p['sys'], q.x, q.y, sym: p['sym'], dir: dir, c: mep_c(p))
        end
        next unless mep_on?(p)
        off = MEP_LAB_OFF * fk
        lx = ly = nil
        8.times do
          lx = q.x + dir[0] * off; ly = q.y + dir[1] * off
          break if placed.none? { |px, py| (px - lx).abs < 0.80 * fk && (py - ly).abs < 0.24 * fk }
          off += MEP_LAB_STEP * fk
        end
        placed << [lx, ly]
        line(q.x + dir[0] * MEP_SYM_D / 2, q.y + dir[1] * MEP_SYM_D / 2, lx - dir[0] * 0.06, ly - dir[1] * 0.06, mep_layer, w: 0.35, c: INK2) if off > MEP_LAB_OFF * fk
        text(p['id'], lx, ly - 0.09 * fk, mep_layer, size: 7, font: MONO, c: mep_c(p), align: :center)
        text(p['short'].to_s, lx, ly + 0.03 * fk, mep_layer, size: 5.5, font: MONO, c: INK2, align: :center) unless p['short'].to_s.empty?
      end
      placed.size
    end

    # ---------------------------------------------------------------- ordinate dimensions
    # Variant A (Andriy 2026-10-15): one base line, 0 at the reference (window CL, a wall, the floor), every feature its
    # CUMULATIVE distance from the reference, left and right separately (no sign). Paper inches throughout.
    # base: Point2d on the base line at the reference; u: unit along the base; n: unit normal away from the drawing
    # (the text side); feats: [[Point2d feature, mm, tag]] - an extension line runs from the feature to the base unless
    # ext: false; zero: [Point2d, tag] - the reference itself.
    MEP_ORD_GAP = 0.13   # in, min. distance between two texts along the base (0.105 -> 0.13, 1791 Powder 2026-11-04: P2 / PZ touched)
    MEP_ORD_SIZE = 6.5

    def mep_ord_text(str, x, y, n, layer)
      ft = Layout::FormattedText
      rot = n[0].abs < n[1].abs # base runs horizontally on paper: text turned 90 deg, read from the right
      anchor = if rot then (n[1] > 0 ? ft::ANCHOR_TYPE_CENTER_RIGHT : ft::ANCHOR_TYPE_CENTER_LEFT)
               else (n[0] > 0 ? ft::ANCHOR_TYPE_CENTER_LEFT : ft::ANCHOR_TYPE_CENTER_RIGHT) end
      t = ft.new(str, Geom::Point2d.new(x, y), anchor)
      t.style = st(size: MEP_ORD_SIZE, font: MONO, c: INK, align: (anchor == ft::ANCHOR_TYPE_CENTER_LEFT ? :left : :right))
      add(t, layer)
      return t unless rot
      pivot = Geom::Point2d.new(x, y)
      turn = lambda do |ang|
        tr = begin
          Geom::Transformation2d.rotation(pivot, ang)
        rescue StandardError
          c = Math.cos(ang); s = Math.sin(ang)
          Geom::Transformation2d.new([c, s, -s, c, x - c * x + s * y, y - s * x - c * y])
        end
        t.transform!(tr)
      end
      turn.(-Math::PI / 2)
      b = t.bounds
      @ord_rot_fail ||= "text not turned: #{b.width.round(3)} x #{b.height.round(3)}" if b.width > b.height
      cyb = b.upper_left.y + b.height / 2
      turn.(Math::PI) if (cyb - y) * n[1] < 0 # extends to the wrong side - turn it over
      t
    end

    def mep_ordinate(base, u, n, feats, zero: nil, ext: true)
      l = mep_layer
      fmt = ->(v) { @mep_in ? in_q(v.abs) : v.abs.round.to_s }
      s_of = ->(q) { (q.x - base.x) * u[0] + (q.y - base.y) * u[1] }
      at = ->(s, k = 0.0) { [base.x + u[0] * s + n[0] * k, base.y + u[1] * s + n[1] * k] }
      items = feats.map { |q, v, tag| { s: s_of.(q), q: q, v: v, tags: [tag].compact } }
      items << { s: 0.0, q: zero[0], v: 0.0, tags: [zero[1]].compact, zero: true } if zero
      # one tick per position; tags of features at the same position are joined
      merged = []
      items.sort_by { |i| i[:s] }.each do |i|
        if (m = merged.last) && (i[:s] - m[:s]).abs < 0.01 && (i[:v].abs - m[:v].abs).abs < 1.0
          m[:tags] |= i[:tags]; m[:qs] << i[:q]; m[:zero] ||= i[:zero]
        else
          merged << i.merge(qs: [i[:q]])
        end
      end
      return 0 if merged.empty?
      # base line, with a little run-out at both ends
      lo = [merged.first[:s], 0.0].min - 0.08; hi = [merged.last[:s], 0.0].max + 0.08
      line(*at.(lo), *at.(hi), l, w: 0.35, c: INK)
      # texts spread apart where they would touch, keeping their order
      ts = merged.map { |m| m[:s] }
      30.times do
        moved = false
        (0...ts.size - 1).each do |k|
          d = ts[k + 1] - ts[k]
          next if d >= MEP_ORD_GAP * fk - 1e-6
          push = (MEP_ORD_GAP * fk - d) / 2; ts[k] -= push; ts[k + 1] += push; moved = true
        end
        break unless moved
      end
      merged.each_with_index do |m, k|
        bx, by = at.(m[:s])
        if ext
          m[:qs].compact.each do |q|
            dn = (q.x - base.x) * n[0] + (q.y - base.y) * n[1] # negative: on the drawing side
            next if dn > -0.05
            line(q.x + n[0] * 0.05, q.y + n[1] * 0.05, *at.(s_of.(q), 0.04), l, w: 0.25, c: INK2)
          end
        end
        # tick: a short slash across the base
        dx = (u[0] + n[0]) * 0.035; dy = (u[1] + n[1]) * 0.035
        line(bx - dx, by - dy, bx + dx, by + dy, l, w: 0.6, c: INK)
        # jog out to the text when it had to move
        tx, ty = at.(ts[k], 0.13)
        if (ts[k] - m[:s]).abs > 0.005
          ex, ey = at.(m[:s], 0.05)
          line(bx, by, ex, ey, l, w: 0.25, c: INK2)
          line(ex, ey, *at.(ts[k], 0.10), l, w: 0.25, c: INK2)
        else
          line(bx, by, *at.(ts[k], 0.10), l, w: 0.25, c: INK2)
        end
        str = m[:zero] ? '0' : fmt.(m[:v])
        tg = m[:tags].sort_by { |t| t =~ /\A[A-Z]+\d+\z/ ? [0, t[/\A[A-Z]+/], t[/\d+/].to_i] : [1, t, 0] }
        str += "  #{tg.join(', ')}" unless tg.empty?
        mep_ord_text(str, tx, ty, n, l)
      end
      @ord_count = (@ord_count || 0) + merged.size
      merged.size
    end

    def mep_unit(a, b)
      dx = b.x - a.x; dy = b.y - a.y; d = Math.sqrt(dx * dx + dy * dy)
      [dx / d, dy / d]
    end

    # ---------------------------------------------------------------- cover: MEP axonometric
    # Andriy 2026-10-15: the cover of the MEP set shows the MEP, not the model. Scene '20 MEP ISO' (grey cabinets, raster -
    # vector ignores the grey) with every point projected from 3D: a coloured mark per system, its ID, a riser down
    # through the floor (all feeds come from below), electrical tails flagged, the duct to the tech room, blocking
    # bands on the walls, plumbing zones. blocks: [{ 'a0', 'a1', 'cl', 'along' => 'x'/'y', 'at' => wall mm }]
    MEP_SYS_C = { 'E' => [0xB7, 0x4B, 0x22], 'L' => [0xB7, 0x4B, 0x22], 'P' => [0x1F, 0x5F, 0x9E], 'W' => [0x1F, 0x5F, 0x9E],
                  'G' => [0xB8, 0x8A, 0x00], 'M' => [0x2E, 0x7D, 0x32], 'B' => [0x8A, 0x8A, 0x84] }.freeze

    def mep_dot(x, y, d, c, l)
      e = Layout::Ellipse.new(Geom::Bounds2d.new(x - d / 2, y - d / 2, d, d))
      s = Layout::Style.new; s.solid_filled = true; s.fill_color = color(c); s.stroked = true
      s.stroke_color = color([255, 255, 255]); s.stroke_width = 0.5; e.style = s
      add(e, l)
    end

    def mep_page_cover(skp, scene, pts, zones: [], blocks: [], ducts: [], floor_drop: 300, footprints: [], bars: [], routes: [])
      next_page('COVER', cover: true)
      cover(placeholder: false)
      vp = viewport(skp, scene, 0.965, 2.20, 16.229 - 0.965, 6.65, render: :raster)
      vp.render if vp.render_needed?
      l = mep_layer
      pp = ->(x, y, z) { vp.model_to_paper_point(P.(x, y, z)) }
      # where the cabinets will stand: their footprints on the floor, thin and light (the cabinets themselves are off)
      footprints.each do |x0, x1, y0, y1|
        q = [[x0, y0], [x1, y0], [x1, y1], [x0, y1]].map { |x, y| pp.(x, y, 0) }
        q.each_with_index { |a, i| b = q[(i + 1) % 4]; line(a.x, a.y, b.x, b.y, l, w: 0.35, c: [0xA8, 0xA8, 0xA4]) }
      end
      # blocking: a band on the wall at its axis
      blocks.each do |b|
        a = b['along'] == 'x' ? pp.(b['a0'], b['at'], b['cl']) : pp.(b['at'], b['a0'], b['cl'])
        z = b['along'] == 'x' ? pp.(b['a1'], b['at'], b['cl']) : pp.(b['at'], b['a1'], b['cl'])
        line(a.x, a.y, z.x, z.y, l, w: 3.0, c: MEP_SYS_C['B'])
        text("#{b['id']} 2x6", (a.x + z.x) / 2, (a.y + z.y) / 2 - 0.16, l, size: 5.5, font: MONO, c: INK2, align: :center)
      end
      # blocking by others (anti-tip 2x4): its axis, brown, with its id
      bars.each do |br|
        xm = (br[:x0] + br[:x1]) / 2.0; zm = (br[:z0] + br[:z1]) / 2.0
        a = pp.(xm, br[:y0], zm); z = pp.(xm, br[:y1], zm)
        line(a.x, a.y, z.x, z.y, l, w: 2.5, c: [0x8A, 0x5A, 0x2B])
        text("#{br[:id]} 2x4 BY CABINET INSTALLERS", (a.x + z.x) / 2, (a.y + z.y) / 2 - 0.16, l, size: 5.5, font: MONO, c: [0x8A, 0x5A, 0x2B], align: :center)
      end
      # routes in 3D: { pts: [[x, y, z], ...], c: rgb, label: } - dashed (ice maker line under the floor, LV cable)
      routes.each do |ro|
        q = ro[:pts].map { |x, y, z| pp.(x, y, z) }
        q.each_cons(2) { |u, v| line(u.x, u.y, v.x, v.y, l, w: 1.0, c: ro[:c], dash: true) }
        if ro[:label]
          k = ro[:at] || 0; u = q[k]; v = q[k + 1]
          text(ro[:label], (u.x + v.x) / 2, (u.y + v.y) / 2 + 0.04, l, size: 5.5, font: MONO, c: ro[:c], align: :center)
        end
      end
      # plumbing zones: the rectangle in the wall plane
      zones.each do |zn|
        xs = (zn['x1'] - zn['x0']) >= (zn['y1'] - zn['y0'])
        ym = (zn['y0'] + zn['y1']) / 2.0; xm = (zn['x0'] + zn['x1']) / 2.0
        cs = if xs then [[zn['x0'], ym], [zn['x1'], ym], [zn['x1'], ym], [zn['x0'], ym]]
             else [[xm, zn['y0']], [xm, zn['y1']], [xm, zn['y1']], [xm, zn['y0']]] end
        q = cs.zip([zn['z0'], zn['z0'], zn['z1'], zn['z1']]).map { |(x, y), z| pp.(x, y, z) }
        q.each_with_index { |a, i| b = q[(i + 1) % 4]; line(a.x, a.y, b.x, b.y, l, w: 0.6, c: MEP_SYS_C['P'], dash: true) }
      end
      # ducts: { x:, y:, z0:, z1: } a thick line down through the floor
      ducts.each do |du|
        a = pp.(du[:x], du[:y], du[:z1]); b = pp.(du[:x], du[:y], du[:z0])
        line(a.x, a.y, b.x, b.y, l, w: 4.0, c: MEP_SYS_C['M'])
      end
      placed = []
      n = 0
      vis = pts.select { |p| p['x'] && p['z'] }
      dots = vis.map { |p| q = pp.(p['x'], p['y'], p['z']); [q.x, q.y] }
      vis.each do |p|
        c = MEP_SYS_C[p['sys']] || INK
        q = pp.(p['x'], p['y'], p['z'])
        f = pp.(p['x'], p['y'], -floor_drop)
        line(q.x, q.y, f.x, f.y, l, w: 0.6, c: c) unless p['sys'] == 'M'
        mep_dot(q.x, q.y, 0.075, c, l)
        lab = p['id'] + (p['tail_ft'] ? "  #{p['tail_ft']}' TAIL" : '')
        lx = q.x + 0.06; ly = q.y - 0.17
        lw = lab.size * 0.055
        12.times do
          clear = placed.none? { |px, py, pw| ly > py - 0.12 && ly < py + 0.12 && lx < px + pw && lx + lw > px } &&
                  dots.none? { |dx, dy| (dx - q.x).abs + (dy - q.y).abs > 0.001 && dx > lx - 0.05 && dx < lx + lw + 0.05 && dy > ly - 0.05 && dy < ly + 0.15 }
          break if clear
          ly -= 0.12
        end
        placed << [lx, ly, lab.size * 0.055]
        line(q.x, q.y, lx, ly + 0.1, l, w: 0.3, c: c) if ly < q.y - 0.18
        text(lab, lx, ly, l, size: 6, font: MONO, c: c)
        n += 1
      end
      # key
      kx = 1.10; ky = 7.95
      [['E', 'ELECTRICAL / LIGHTING'], ['P', 'PLUMBING (dashed: PLUMBING ZONE)'], ['G', 'GAS'], ['M', 'DUCT / MAKE-UP AIR'], ['B', '2x6 BLOCKING']].each_with_index do |(k, t), i|
        y = ky + i * 0.16
        k == 'B' ? line(kx - 0.05, y + 0.06, kx + 0.05, y + 0.06, l, w: 3.0, c: MEP_SYS_C['B']) : mep_dot(kx, y + 0.06, 0.075, MEP_SYS_C[k], l)
        text(t, kx + 0.12, y, l, size: 6, font: MONO, c: INK2)
      end
      text('Lines down = feeds from BELOW (tech room). TAIL = coiled electrical tail out of the floor. Grey on the floor = cabinet footprints.', kx - 0.05, ky + 5 * 0.16 + 0.02, l, size: 6, font: MONO, c: INK2)
      @index << ['G-000', 'COVER - MEP AXONOMETRIC']
      @log << "G-000: MEP axonometric, #{n} points, #{blocks.size} blocking, #{zones.size} zones"
    end

    # M-101: the plan scene at 1/2", MEP symbols over it. extent [xa, xb, ya, yb] mm.
    # plan dimensions (Andriy 2026-10-15: the top view needs its tie-in dimensions). groups: { along: :x/:y, at: mm (the
    # line of the points), ref: mm, stops: [mm], toward: [x, y] model point on the side of the dimension line, off: in };
    # locate: [[a3, b3, toward3, off]] single dimensions.
    def mep_plan_dims(vp, groups, locate)
      # ABOVE the viewport: a raster view is opaque, dimensions on the start-up 'Dimensions' layer vanish under it
      @l_dims_top = nil if @l_dims_top && @l_dims_top.document != @doc rescue nil
      @l_dims_top ||= @doc.layers.add('Dimensions (over views)', false)
      keep = @l_dims; @l_dims = @l_dims_top
      # ordinate (variant A): 0 at the reference, each stop its distance from it; stops: mm or [mm, tag]
      groups.each do |g|
        pt = ->(a) { g[:along] == :x ? P.(a, g[:at]) : P.(g[:at], a) }
        o = vp.model_to_paper_point(pt.(g[:ref]))
        u = mep_unit(o, vp.model_to_paper_point(pt.(g[:ref] + 1000)))
        tw = vp.model_to_paper_point(P.(*g[:toward]))
        n = [-u[1], u[0]]
        n = [u[1], -u[0]] if (tw.x - o.x) * n[0] + (tw.y - o.y) * n[1] < 0
        base = Geom::Point2d.new(o.x + n[0] * g[:off], o.y + n[1] * g[:off])
        # a stop: mm, or [mm, tag], or [mm, tag, the other coordinate of the feature] when it is off the line `at`
        feats = g[:stops].map do |st|
          a, tag, oc = Array(st)
          q = oc ? (g[:along] == :x ? P.(a, oc) : P.(oc, a)) : pt.(a)
          [vp.model_to_paper_point(q), a - g[:ref], tag]
        end
        k = mep_ordinate(base, u, n, feats, zero: [o, g[:zero]])
        @log << "plan ordinate #{g[:along]} @#{g[:at].round} from #{g[:ref].round}: #{k} ticks"
      end
      locate.each { |a3, b3, t3, off, du| dim_toward(vp, a3, b3, off, t3, dual: du) }
    ensure
      @l_dims = keep if keep
    end

    def mep_page_plan(skp, code, title, scene, extent, pts, notes, render: :vector, dims: nil, after: nil, scale: nil, view_key: :half, cts: [])
      next_page(title); header(@mep_scale || SCALE_HALF); sheet_code(code)
      zx, zy, zw, zh = work_zone
      xa, xb, ya, yb = extent
      # scale: (1791 Powder 2026-11-04) a small room reads better at 1" = 1'-0"; default 1/2"
      vp = viewport(skp, scene, zx, zy, zw, zh, scale: scale || 1.0 / 24, render: render)
      a = vp.model_to_paper_point(P.(xa, ya)); b = vp.model_to_paper_point(P.(xb, yb))
      w = (b.x - a.x).abs; h = (b.y - a.y).abs
      raise "STOP: MEP plan does not fit at #{scale ? "1/#{(1 / scale).round}" : '1/2"'}: #{w.round(2)} x #{h.round(2)} in, window #{zw.round(2)} x #{zh.round(2)}" if w > zw || h > zh
      vp.transform!(Geom::Transformation2d.new([1, 0, 0, 1, zx + (zw - w) / 2 - [a.x, b.x].min, zy + (zh - h) / 2 - [a.y, b.y].min]))
      vp.render if vp.render_needed?
      n = mep_plan_marks(vp, pts)
      mep_ct_plan(vp, cts) unless cts.empty?
      mep_plan_dims(vp, dims[:groups], dims[:locate]) if dims
      after.call(vp) if after
      notes.each { |txt, x, y| q = vp.model_to_paper_point(P.(x, y)); note_text(txt, q.x, q.y) }
      view(WX, WY, WW, WH, 1, code, title, view_key, placeholder: false)
      @index << [code, title]
      @log << "#{code}: #{n} symbols, #{notes.size} notes, plan #{w.round(2)} x #{h.round(2)} in"
    end

    # ---------------------------------------------------------------- elevations
    # One MEP elevation: the scene at 1/2" (raster - LayOut vector ignores the grey edge colour), blocking bands,
    # plumbing zones (a dimensioned rectangle per fixture, Andriy 2026-10-15), the points with ID + type / power,
    # a reference line, ordinate dimensions from it along the floor and heights from the floor at the right.
    # c: { scene:, axis: :x/:y, depth:, a0:, a1:, zmax:, pts: [], blocks: [], zones: [], ref: { at:, text: } }
    def mep_elevation(skp, c, zone)
      axis = c[:axis]; depth = c[:depth]
      # FRAME (2026-11-16, Inessa diagonal wall): c[:frame] = { o: [x, y] mm, u: [ux, uy] unit along the wall } - a wall at any
      # angle; 'along' = distance from o along u. Without it the wall runs along X or Y as before.
      fr = c[:frame]
      p3 = lambda do |am, zm|
        if fr then Geom::Point3d.new((fr[:o][0] + fr[:u][0] * am) / 25.4, (fr[:o][1] + fr[:u][1] * am) / 25.4, zm / 25.4)
        else axis == :x ? Geom::Point3d.new(am / 25.4, depth / 25.4, zm / 25.4) : Geom::Point3d.new(depth / 25.4, am / 25.4, zm / 25.4) end
      end
      along_xy = ->(x, y) { (x - fr[:o][0]) * fr[:u][0] + (y - fr[:o][1]) * fr[:u][1] }
      zone_span = lambda do |zn|
        next [zn['a0'], zn['a1']] if zn['a0'] # a zone may give its own span along the wall
        next (axis == :x ? [zn['x0'], zn['x1']] : [zn['y0'], zn['y1']]) unless fr
        [along_xy.(zn['x0'], zn['y0']), along_xy.(zn['x1'], zn['y1'])].minmax
      end
      zx, zy, zw, zh = zone
      # c[:scale] (1791 Powder 2026-11-04): a narrow wall reads better at 1" = 1'-0"; default 1/2"
      vp = viewport(skp, c[:scene], zx, zy, zw, zh, scale: c[:scale] || 1.0 / 24, render: :raster)
      @cur_vp = vp
      # CABINETS IN FRONT OF THE BLOCKING (Andriy 2026-11-04, 1791 v0.6): with @blk_under_view the bands go on a layer
      # UNDER the view and the view has no background, so the cabinet lines (wireframe scene) sit on top of the bands.
      vp.display_background = false if @blk_under_view
      lb = @blk_under_view && @l_blk ? @l_blk : nil
      a0 = c[:a0].to_f; a1 = c[:a1].to_f; zmax = c[:zmax].to_f
      pa = vp.model_to_paper_point(p3.(a0, 0)); pb = vp.model_to_paper_point(p3.(a1, zmax))
      right_end = vp.model_to_paper_point(p3.(a1, 0)).x > pa.x ? a1 : a0
      cw = (pb.x - pa.x).abs; ch = (pb.y - pa.y).abs
      need_w = cw + 3 * ROW + 2 * TEXT_ROOM + 0.6
      top_x = c[:top_from] ? ROW + 0.75 : 0 # room for the top ordinate row (1791 Powder)
      need_h = ch + 3 * ROW + 2 * TEXT_ROOM + top_x
      raise "STOP: #{c[:scene]} does not fit at #{c[:scale] ? "1/#{(1 / c[:scale]).round}" : "1/2\""}: #{need_w.round(2)} x #{need_h.round(2)} in, window #{zw.round(2)} x #{zh.round(2)}" if need_w > zw || need_h > zh
      left = [pa.x, pb.x].min; top = [pa.y, pb.y].min
      vp.transform!(Geom::Transformation2d.new([1, 0, 0, 1, zx + (zw - need_w) / 2 + TEXT_ROOM + 0.3 - left, zy + (zh - need_h) / 2 + TEXT_ROOM + top_x - top]))
      q1 = vp.model_to_paper_point(p3.(a0 - 60, (c[:zmin] || 0) - 20)); q2 = vp.model_to_paper_point(p3.(a1 + 60, zmax + 60))
      vp.clip_mask = Layout::Rectangle.new(Geom::Bounds2d.new([q1.x, q2.x].min, [q1.y, q2.y].min, (q2.x - q1.x).abs, (q2.y - q1.y).abs))
      vp.render if vp.render_needed?
      l = mep_layer
      # ducts to scale: { a: centre along, d: diameter, z0:, z1:, label: }
      Array(c[:ducts]).each do |du|
        u = vp.model_to_paper_point(p3.(du[:a] - du[:d] / 2.0, du[:z1])); v = vp.model_to_paper_point(p3.(du[:a] + du[:d] / 2.0, du[:z0]))
        on = mep_on?('M')
        rect([u.x, v.x].min, [u.y, v.y].min, (u.x - v.x).abs, (u.y - v.y).abs, l, stroke: on ? INK : MEP_OFF_C, sw: on ? 0.75 : 0.5)
        text(du[:label].sub(' DOWN TO ', " DOWN\nTO "), [u.x, v.x].max + 0.06, [u.y, v.y].max - 0.24, l, size: 6, font: MONO, c: INK2) if on
      end
      Array(c[:notes]).each { |txt, am, zm| q = vp.model_to_paper_point(p3.(am, zm)); note_text(txt, q.x, q.y) }
      am_of = ->(p) { fr ? along_xy.(p['x'], p['y']) : (axis == :x ? p['x'] : p['y']) }
      # blocking bands (off the M / Framing sheet: a pale band, no id, no note, no height)
      blk_on = mep_on?('B')
      c[:blocks].each do |b|
        unless blk_on
          u = vp.model_to_paper_point(p3.(b['a0'], b['cl'] + b['h'] / 2.0)); v = vp.model_to_paper_point(p3.(b['a1'], b['cl'] - b['h'] / 2.0))
          rect([u.x, v.x].min, [u.y, v.y].min, (u.x - v.x).abs, (u.y - v.y).abs, lb || l, stroke: MEP_OFF_C, sw: 0.35, fill: [0xF2, 0xF2, 0xF0])
          next
        end
        u = vp.model_to_paper_point(p3.(b['a0'], b['cl'] + b['h'] / 2.0)); v = vp.model_to_paper_point(p3.(b['a1'], b['cl'] - b['h'] / 2.0))
        x = [u.x, v.x].min; y = [u.y, v.y].min; w = (u.x - v.x).abs; h = (u.y - v.y).abs
        rect(x, y, w, h, lb || l, stroke: INK2, sw: 0.5, fill: [0xE4, 0xE4, 0xE0])
        line(x, y + h / 2, x + w, y + h / 2, lb || l, w: 0.35, c: INK2, dash: true)
        # to the next stud past each end (Andriy 2026-10-26): dashed, no fill - the GC lands it on the real studs
        if b['ext'].to_i > 0
          e = (vp.model_to_paper_point(p3.(b['a0'] + b['ext'], 0)).x - vp.model_to_paper_point(p3.(b['a0'], 0)).x).abs
          rect(x - e, y, e, h, lb || l, stroke: INK2, sw: 0.5, dash: true)
          rect(x + w, y, e, h, lb || l, stroke: INK2, sw: 0.5, dash: true)
        end
        # ONLY THE ID on the band, inside its left extension (1791 v0.2c): a full label lands on the points above the
        # vanity or on the height column at the right. What it is goes into one note per elevation, its height into
        # the height column ("B1 CL").
        ex = b['ext'].to_i > 0 ? (vp.model_to_paper_point(p3.(b['a0'] + b['ext'], 0)).x - vp.model_to_paper_point(p3.(b['a0'], 0)).x).abs : 0
        text(b['id'], ex > 0 ? x - ex / 2 : x + 0.12, y + h / 2 - 0.06, l, size: 6.5, font: MONO, c: INK, align: :center)
      end
      if !c[:blocks].empty? && blk_on
        bn = c[:blk_note_at] || [a0 + (a1 - a0) * 0.3, zmax - 250] # [along, z]: a cell may move it off the points
        q = vp.model_to_paper_point(p3.(bn[0], bn[1]))
        tail = c[:blocks].any? { |b| b['ext'].to_i > 0 } ? 'SOLID = BEHIND THE CABINET, DASHED = TO THE NEXT STUD' : 'WALL TO WALL (NICHE) - NO EXTENSION'
        tail = c[:blk_tail] if c[:blk_tail] # a cell may say its own end rule (Bath 1: from wall 4, extend right only)
        note_text("#{c[:blocks].map { |b| b['id'] }.join(' / ')}: 2x6 BLOCKING, FLAT IN THE STUD WALL - SEE #{@detail_code || 'D-501'}\n#{tail}", q.x, q.y)
      end
      # CABINET OUTLINE ON TOP OF THE BANDS (Andriy 2026-11-04, 1791 v0.4 M-201): the grey bands hid the top and bottom
      # edges of the vanity, so the axis line read as the cabinet edge. outlines: [{ a0:, a1:, z0:, z1:, label: }] are
      # drawn after the bands, dashed accent, as on D-501 - the band axis then visibly sits ON the cabinet edge.
      Array(c[:outlines]).each do |o|
        u = vp.model_to_paper_point(p3.(o[:a0], o[:z1])); v = vp.model_to_paper_point(p3.(o[:a1], o[:z0]))
        x = [u.x, v.x].min; y = [u.y, v.y].min; w = (u.x - v.x).abs; h = (u.y - v.y).abs
        rect(x, y, w, h, l, stroke: ACCENT, sw: 0.9, dash: true)
        text(o[:label].to_s, x + 0.05, y + h / 2 - 0.05, l, size: 6, font: MONO, c: ACCENT) if o[:label]
      end
      # other blocking shown for information, by others (Andriy 2026-10-15: the anti-tip 2x4 over the tall wall stays
      # on our drawings, marked BY CABINET INSTALLERS): { id:, a0:, a1:, z0:, z1:, label:, hidden: } - dashed when it
      # sits behind what the view shows
      Array(c[:bars]).each do |br|
        u = vp.model_to_paper_point(p3.(br[:a0], br[:z1])); v = vp.model_to_paper_point(p3.(br[:a1], br[:z0]))
        x = [u.x, v.x].min; y = [u.y, v.y].min
        rect(x, y, (u.x - v.x).abs, [(u.y - v.y).abs, 0.03].max, l, stroke: [0x8A, 0x5A, 0x2B], sw: 0.75, fill: [0xEF, 0xE3, 0xD3], dash: br[:hidden])
        text("#{br[:id]}  #{br[:label]}", x + (u.x - v.x).abs / 2, y + [(u.y - v.y).abs, 0.03].max + 0.05, l, size: 6, font: MONO, c: [0x8A, 0x5A, 0x2B], align: :center)
      end
      # routes: { pts: [[along, z], ...], c: rgb, label:, at: index of the segment to label } - dashed polylines
      # (LV cable from the driver, the ice maker line)
      Array(c[:routes]).each do |ro|
        q = ro[:pts].map { |am, zm| vp.model_to_paper_point(p3.(am, zm)) }
        ron = mep_on?(ro[:sys] || 'L')
        q.each_cons(2) { |u, v| line(u.x, u.y, v.x, v.y, l, w: ron ? 0.6 : 0.35, c: ron ? ro[:c] : MEP_OFF_C, dash: true) }
        if ro[:label] && ron
          k = ro[:at] || 0; u = q[k]; v = q[k + 1]
          text(ro[:label], (u.x + v.x) / 2 + 0.05, (u.y + v.y) / 2 - 0.12, l, size: 5.5, font: MONO, c: ro[:c])
        end
      end
      # plumbing zones - and, since 2026-11-08 (Andriy, 1791 Bar), ELECTRICAL zones: the boxes inside a sink base are
      # mostly not ours (builder / client needs) and their exact place does not matter to us, so one rectangle with its
      # four edges dimensioned replaces a dimension per box. A zone may carry 'label' / 'tag' / 'color'; default = plumbing.
      all_zones = Array(c[:zones])
      all_zones.each do |zn|
        za0, za1 = zone_span.(zn)
        u = vp.model_to_paper_point(p3.(za0, zn['z1'])); v = vp.model_to_paper_point(p3.(za1, zn['z0']))
        x = [u.x, v.x].min; y = [u.y, v.y].min
        on = zone_on?(zn)
        zc = on ? (zn['color'] || [0x1F, 0x5F, 0x9E]) : MEP_OFF_C
        rect(x, y, (u.x - v.x).abs, (u.y - v.y).abs, l, stroke: zc, sw: on ? 0.75 : 0.4, dash: true)
        text(zn['label'] || 'PLUMBING ZONE', x + 0.03, y + (u.y - v.y).abs + 0.02, l, size: 5.5, font: MONO, c: zc) if on
      end
      zones = all_zones.select { |zn| zone_on?(zn) }
      # critical zones (CT-#), standard v1.1 p. 7: on every sheet, they are about the substrate, not a trade
      Array(c[:cts]).each { |ct| mep_ct_box(vp.model_to_paper_point(p3.(ct['a0'], ct['z1'])), vp.model_to_paper_point(p3.(ct['a1'], ct['z0'])), ct, l) }
      # reference line
      if (r = c[:ref])
        f = vp.model_to_paper_point(p3.(r[:at], 0)); t = vp.model_to_paper_point(p3.(r[:at], zmax))
        line(f.x, f.y, t.x, t.y, l, w: 0.35, c: ACCENT, dash: true)
        text(r[:text].upcase, t.x, t.y - 0.14, l, size: 6.5, font: MONO, c: ACCENT, align: :center)
      end
      fl = vp.model_to_paper_point(p3.(a0, 0))
      text('FIN. FLOOR 0', [fl.x, vp.model_to_paper_point(p3.(a1, 0)).x].min - 0.08, fl.y - 0.06, l, size: 6.5, font: MONO, c: INK2, align: :right)
      # points: symbol, then ID + type / power above it (two lines), stepped up when they would collide
      placed = []
      pts = c[:pts].select { |p| p['x'] }
      ez_ids = zones.select { |zn| zn['tag'] }.flat_map { |zn| zn['ids'] } # electrical zones (Andriy 2026-11-08)
      pts.each do |p|
        q = vp.model_to_paper_point(p3.(am_of.(p), p['z']))
        mep_symbol(p['sys'], q.x, q.y, sym: p['sym'], dir: [0, -1], c: mep_c(p))
        next unless mep_on?(p)
        # a box inside an electrical zone: the symbol and its ID beside it - no leader, no type line, no dimension
        if ez_ids.include?(p['id'])
          text(p['id'], q.x + MEP_SYM_D / 2 + 0.03, q.y - 0.05, l, size: 5.5, font: MONO, c: mep_c(p))
          next
        end
        off = 0.27 * fk; lx = q.x; ly = nil
        8.times do
          ly = q.y - off
          break if placed.none? { |px, py| (px - lx).abs < 0.80 * fk && (py - ly).abs < 0.22 * fk }
          off += 0.23 * fk
        end
        placed << [lx, ly]
        line(q.x, q.y - MEP_SYM_D / 2, lx, ly + 0.17 * fk, l, w: 0.35, c: INK2) if off > 0.27 * fk
        text(p['id'], lx, ly - 0.06 * fk, l, size: 6.5, font: MONO, c: mep_c(p), align: :center)
        text(p['short'].to_s, lx, ly + 0.05 * fk, l, size: 5.5, font: MONO, c: INK2, align: :center) unless p['short'].to_s.empty?
      end
      # dimensions, ordinate (variant A, Andriy 2026-10-15): plumbing inside a zone is dimensioned by the zone,
      # everything else by itself. Along the wall: 0 at the reference line, cumulative to each side. Heights: 0 at the
      # finished floor, straight to the centre of each box / stub, zone edges and blocking axes - no cabinet heights.
      in_zone = zones.flat_map { |zn| zn['ids'] }
      free = pts.reject { |p| in_zone.include?(p['id']) || !mep_on?(p) }
      zb = (c[:zmin] || 0).to_f
      ra = c[:ref] ? c[:ref][:at].to_f : a0
      o = vp.model_to_paper_point(p3.(ra, zb))
      u = mep_unit(o, vp.model_to_paper_point(p3.(ra + 1000, zb)))
      hf = free.map { |p| q = vp.model_to_paper_point(p3.(am_of.(p), p['z'])); [Geom::Point2d.new(q.x, q.y + MEP_SYM_D / 2), am_of.(p) - ra, p['id']] }
      zones.each do |zn|
        zone_span.(zn).each { |za| hf << [vp.model_to_paper_point(p3.(za, zn['z0'])), za - ra, zn['tag'] || 'PZ'] }
      end
      # SPLIT BY HEIGHT (Andriy 2026-11-04, 1791 Powder): with c[:top_from] (mm AFF, e.g. the countertop) every free point at
      # or above it is dimensioned on a second ordinate ABOVE the elevation (faucet spout, wall boxes over the top); the
      # bottom row keeps what sits under it (drain, zone, test line). Same zero, the reference line.
      top_ids = c[:top_from] ? free.select { |p| p['z'].to_f >= c[:top_from].to_f }.map { |p| p['id'] } : []
      hf_top = hf.select { |_, _, id| top_ids.include?(id) }
      hf -= hf_top
      nh = mep_ordinate(Geom::Point2d.new(o.x, o.y + ROW), u, [0.0, 1.0], hf,
                        zero: [vp.model_to_paper_point(p3.(ra, 0)), c[:ref] ? c[:ref][:text].upcase : nil])
      unless hf_top.empty?
        ot = vp.model_to_paper_point(p3.(ra, zmax))
        hf_top = hf_top.map { |q, v, id| [Geom::Point2d.new(q.x, q.y - MEP_SYM_D), v, id] }
        nh += mep_ordinate(Geom::Point2d.new(ot.x, ot.y - ROW), u, [0.0, -1.0], hf_top, zero: [ot, nil])
      end
      # CONFLICT DIMENSIONS (Andriy 2026-11-04): an important mismatch gets its own RED dimension AT the point, not a place
      # in the ordinate row. conflicts: [{ a0:, a1:, z:, label:, t0:, t1: }] - a0 / a1 along the wall (t0 / t1 = names of
      # the two lines, e.g. CAB CL / SPOUT CL), z the height of the dimension line.
      Array(c[:conflicts]).each do |cf|
        next unless mep_on?(cf[:sys] || (@mep_disc ? @mep_disc.first : 'E'))
        pa = vp.model_to_paper_point(p3.(cf[:a0], cf[:z])); pb = vp.model_to_paper_point(p3.(cf[:a1], cf[:z]))
        [[pa, cf[:t0]], [pb, cf[:t1]]].each_with_index do |(pp, tt), i|
          line(pp.x, pp.y - 0.22, pp.x, pp.y + 0.10, l, w: 0.5, c: RED, dash: true)
          text(tt.to_s, pp.x + (i.zero? ? -0.04 : 0.04), pp.y + 0.14, l, size: 6, font: MONO, c: RED, align: i.zero? ? :right : :left) if tt
        end
        line(pa.x, pa.y, pb.x, pb.y, l, w: 0.6, c: RED)
        [pa, pb].each { |pp| line(pp.x - 0.035, pp.y + 0.035, pp.x + 0.035, pp.y - 0.035, l, w: 0.8, c: RED) }
        str = "#{in_q((cf[:a1] - cf[:a0]).abs)}#{cf[:label] ? '  ' + cf[:label] : ''}"
        text(str, [pa.x, pb.x].max + 0.08, pa.y - 0.06, l, size: 7, font: MONO, c: RED)
      end
      re = vp.model_to_paper_point(p3.(right_end, 0))
      uv = mep_unit(re, vp.model_to_paper_point(p3.(right_end, 1000)))
      vf = free.reject { |p| p['sys'] == 'M' }.map { |p| [vp.model_to_paper_point(p3.(right_end, p['z'])), p['z'], p['id']] }
      zones.each { |zn| [zn['z0'], zn['z1']].each { |zz| vf << [vp.model_to_paper_point(p3.(right_end, zz)), zz, zn['tag'] || 'PZ'] } }
      c[:blocks].each { |b| vf << [vp.model_to_paper_point(p3.(right_end, b['cl'])), b['cl'], "#{b['id']} CL"] } if blk_on
      # levels (2026-11-16, Inessa): [[z, tag]] - soffit bottom, required top of the wall units, ceiling
      Array(c[:levels]).each { |zz, tg| vf << [vp.model_to_paper_point(p3.(right_end, zz)), zz, tg] }
      Array(c[:bars]).each { |br| zc = (br[:z0] + br[:z1]) / 2.0; vf << [vp.model_to_paper_point(p3.(right_end, zc)), zc, "#{br[:id]} CL"] }
      nv = mep_ordinate(Geom::Point2d.new(re.x + ROW, re.y), uv, [1.0, 0.0], vf, zero: [re, 'FIN. FLOOR'])
      @log << "#{c[:scene]}: #{pts.size} points, #{zones.size} zones, #{c[:blocks].size} blocking; ordinate along #{nh}, heights #{nv}#{@ord_rot_fail ? ' / ' + @ord_rot_fail : ''}"
      vp
    end

    def mep_page_elevations(skp, code, title, cells)
      next_page(title); header(@mep_scale || SCALE_HALF); sheet_code(code)
      cells.each_with_index do |(c, vtitle, x, y, w, h), i|
        begin
          mep_elevation(c[:skp] || skp, c, [x, y, w, h - LABEL_GAP - LABEL_H])
        rescue RuntimeError => e
          raise unless e.message.start_with?('STOP')
          (@doc.remove_entity(@cur_vp) rescue nil)
          text(e.message, x + w / 2, y + h / 2, @l_sheet, size: 9, font: MONO, c: ACCENT, align: :center)
          @log << e.message; @stops << e.message
        end
        view(x, y, w, h, i + 1, code, vtitle, c[:view_key] || :half, placeholder: false)
      end
      @index << [code, title]
    end

    # ---------------------------------------------------------------- critical zones (standard v1.1 p. 7)
    # Cabinet critical zones CT-#: where the substrate (floor, wall, ceiling, soffit, window, niche) has to be truer than
    # the building trades' tolerances. Teal, dash-dot outline, a tag box with the id. Neutral wording, no company name.
    MEP_CT_C = [0x00, 0x7C, 0x89].freeze

    def mep_ct_tag(x, y, id, l)
      w = 0.10 + id.size * 0.062 * fk; h = 0.16 * fk
      rect(x, y - h, w, h, l, stroke: MEP_CT_C, sw: 0.75, fill: [255, 255, 255])
      text(id, x + w / 2, y - h + 0.02, l, size: 6.5, font: MONO, c: MEP_CT_C, bold: true, align: :center)
    end

    # u / v: paper corners (any order); ct: { 'id' => 'CT1', ... }
    def mep_ct_box(u, v, ct, l)
      x = [u.x, v.x].min; y = [u.y, v.y].min; w = (u.x - v.x).abs; h = (u.y - v.y).abs
      rect(x, y, w, h, l, stroke: MEP_CT_C, sw: 0.75, dash: true) if w > 0.02 || h > 0.02
      mep_ct_tag(x, y, ct['id'], l)
    end

    # plan: cts [{ 'id', 'x0', 'x1', 'y0', 'y1' }] model mm
    def mep_ct_plan(vp, cts)
      cts.each { |ct| mep_ct_box(vp.model_to_paper_point(P.(ct['x0'], ct['y1'])), vp.model_to_paper_point(P.(ct['x1'], ct['y0'])), ct, mep_layer) }
    end

    # the table of critical zones + the drawing notes (new / existing construction, floor level, references).
    # rows: [[id, where, when critical, requirement, check]]; notes: [text]
    def mep_page_ct(code, title, rows, notes)
      next_page(title); header(NTS); sheet_code(code)
      cols = [['ZONE', 0.7], ['WHERE', 2.4], ['WHY CRITICAL', 2.8], ['REQUIREMENT / TOLERANCE', 4.6], ['CHECK', 1.2]]
      k = WW / cols.sum { |_, w| w }
      widths = cols.map { |_, w| w * k }
      xs = widths.each_with_index.map { |_, i| WX + widths[0, i].sum }
      y = WY
      label('CABINET CRITICAL ZONES (CT-#) - SUBSTRATE TOLERANCES', WX, y, @l_sheet)
      y += 0.26
      cols.each_with_index { |(h, _), i| text(h, xs[i] + 0.04, y, @l_sheet, size: 7, font: MONO, c: HEAD) }
      y += 0.2 * fk
      line(WX, y, WX + WW, y, @l_sheet, w: 1.0)
      rh = 0.50 * fk
      rows.each do |r|
        r.each_with_index do |cell, i|
          box_text(cell.to_s, xs[i] + 0.04, y + 0.04, widths[i] - 0.08, rh - 0.06, @l_sheet, size: 7, font: i.zero? ? MONO : SANS,
                   c: i.zero? ? MEP_CT_C : INK_C)
        end
        y += rh
        line(WX, y, WX + WW, y, @l_sheet, w: 0.5, c: ROWLINE)
      end
      y += 0.25
      label('NOTES', WX, y, @l_sheet)
      y += 0.22
      line(WX, y, WX + WW, y, @l_sheet, w: 1.0)
      y += 0.1
      nh = [(WY + WH - y) / [notes.size, 1].max, 0.62 * fk].min
      notes.each_with_index do |n, i|
        text("#{i + 1}.", WX, y, @l_sheet, size: 7.5, font: MONO)
        box_text(n, WX + 0.3, y, WW - 0.3, nh - 0.04, @l_sheet, size: 7.5)
        y += nh
      end
      raise "STOP: #{code} does not fit - #{(y - WY - WH).round(2)} in over" if y > WY + WH + 0.01
      @index << [code, title]
    end

    # ---------------------------------------------------------------- tables
    # cols [[label, width]], rows [[cell, ...]]; cells wrap inside their column (FormattedText box), row_h fixed.
    # Pages are numbered from code0 ('M-601' -> 'M-602' ...). Returns the codes used.
    def mep_table(title, code0, cols, rows, note, row_h: 0.46, size: 6.8)
      k = WW / cols.sum { |_, w| w }
      widths = cols.map { |_, w| w * k }
      xs = widths.each_with_index.map { |_, i| WX + widths[0, i].sum }
      per = ((WH - 0.55 - 0.24) / row_h).floor
      pages = rows.each_slice(per).to_a
      pages = [[]] if pages.empty?
      # split at the LAST dash: 'M-601' and set-prefixed 'RI-E-601' both number on (2026-12-13)
      pre, num_s = code0.split(/-(?=[^-]*\z)/); num = num_s.to_i
      pages.each_with_index.map do |chunk, pi|
        code = format("%s-%0#{num_s.size}d", pre, num + pi)
        name = pages.size > 1 ? "#{title} #{pi + 1}/#{pages.size}" : title
        next_page(name); header(NTS); sheet_code(code)
        y = WY
        cols.each_with_index { |(h, _), i| text(h, xs[i] + 0.04, y + 0.02, @l_sheet, size: 7, font: MONO, c: HEAD) }
        y += 0.24
        line(WX, y, WX + WW, y, @l_sheet, w: 1.0)
        chunk.each do |r|
          ink = r.last == :red ? RED : INK_C
          r.each_with_index do |cell, i|
            next if cell.is_a?(Symbol)
            str = cell.to_s.strip
            next if str.empty?
            box_text(str, xs[i] + 0.04, y + 0.04, widths[i] - 0.08, row_h - 0.06, @l_sheet, size: size, font: i.zero? ? MONO : SANS, c: ink)
          end
          y += row_h
          line(WX, y, WX + WW, y, @l_sheet, w: 0.5, c: ROWLINE)
        end
        box_text(note, WX, WY + WH - 0.42, WW, 0.40, @l_sheet, size: 7.5, c: INK2)
        @index << [code, name]
        code
      end
    end

    # symbol legend block at (x, y), width w
    def mep_symbol_legend(x, y, w)
      label('MEP SYMBOLS', x, y, @l_sheet)
      line(x, y + 0.22, x + w, y + 0.22, @l_sheet, w: 1.0)
      rows = [['DUP', 'Duplex receptacle 120 V (amps next to the symbol)'],
              ['GFCI', 'GFCI receptacle 120 V - "GFCI" next to the symbol'],
              ['SPLIT', 'Split-wired receptacle: one half switched (disposal), one always on'],
              ['R240', '240 V receptacle (e.g. dryer 14-30R)'],
              ['J', 'Junction box: hardwired appliance / provision'],
              ['S', 'Wall switch'],
              ['LV', 'Low-voltage (Class 2) cable outlet - LED, from the driver; dashed violet = its route'],
              ['HW', 'Plumbing stub-out / box: HW / CW / DRAIN / ice maker box + line / washer box'],
              ['G', 'Gas stub-out with accessible shut-off valve'],
              ['DUCT', 'Exhaust duct (drawn to scale on the plan)'],
              ['B', 'Blocking 2x6, band = 5 1/2" high, dashed line = its axis'],
              ['Z', 'PLUMBING ZONE: stub-outs anywhere inside the dashed blue rectangle'],
              ['CT', 'CABINET CRITICAL ZONE: substrate tolerance tighter than the trade standard - see the CT table']]
      yy = y + 0.40
      rows.each do |sym, txt|
        if sym == 'B'
          rect(x + 0.02, yy - 0.05, 0.36, 0.10, mep_layer, stroke: INK2, sw: 0.5, fill: [0xE4, 0xE4, 0xE0])
        elsif sym == 'Z'
          rect(x + 0.02, yy - 0.07, 0.36, 0.14, mep_layer, stroke: [0x1F, 0x5F, 0x9E], sw: 0.75, dash: true)
        elsif sym == 'CT'
          mep_ct_tag(x + 0.02, yy + 0.08, 'CT1', mep_layer)
        else
          mep_symbol(sym == 'HW' ? 'P' : 'E', x + 0.2, yy, sym: sym, dir: [0, -1])
        end
        text(txt, x + 0.5, yy - 0.07, @l_sheet, size: 8)
        yy += 0.27 * fk
      end
      if @mep_colors
        label('COLOUR = TRADE', x, yy, @l_sheet)
        yy += 0.22
        MEP_TRADE_WHO.each_with_index do |(k, who), i|
          cx = x + (i % 3) * (w / 3.0); cy = yy + (i / 3) * 0.2
          rect(cx, cy, 0.22, 0.1, @l_sheet, fill: MEP_TRADE_C[k], stroke: MEP_TRADE_C[k])
          text("#{k}  #{who}", cx + 0.3, cy - 0.02, @l_sheet, size: 7, font: MONO, c: MEP_TRADE_C[k])
        end
        text('RED = conflict / to confirm', x, yy + 0.42, @l_sheet, size: 7, font: MONO, c: RED)
        yy += 0.66
      end
      text("Heights to the CENTRE of the box / stub above finished floor (AFF), #{@mep_in ? 'inches' : 'mm'}.", x, yy, @l_sheet, size: 7.5, c: INK2)
      text(@mep_colors ? 'Status: REQUIRED = derived from the ordered cabinets; TYPICAL = generic appliance (none specified) - verify with its manual.' : 'Status: SOURCE = manufacturer document; PLANNING = our default, to verify; DECISION = owner / designer decision.', x, yy + 0.18, @l_sheet, size: 7.5, c: INK2)
      yy + 0.4
    end

    # G-002: symbols (left) + questions for the client / open items (right)
    def mep_page_legend_questions(code, questions, title: 'SYMBOLS & OPEN QUESTIONS', notes: [])
      next_page(title); header(NTS); sheet_code(code)
      lw = 4.6
      ny = mep_symbol_legend(WX, WY, lw) + 0.15
      unless notes.empty?
        label('NOTES', WX, ny, @l_sheet)
        line(WX, ny + 0.22, WX + lw, ny + 0.22, @l_sheet, w: 1.0)
        ny += 0.32
        notes.each_with_index do |n, i|
          text("#{i + 1}.", WX, ny, @l_sheet, size: 7.5, font: MONO)
          box_text(n, WX + 0.25, ny, lw - 0.25, 0.55, @l_sheet, size: 7.5)
          ny += 0.56
        end
      end
      x = WX + lw + 0.5; w = WW - lw - 0.5
      label('OPEN QUESTIONS - FOR THE CLIENT / GC / FACTORY', x, WY, @l_sheet)
      line(x, WY + 0.22, x + w, WY + 0.22, @l_sheet, w: 1.0)
      y = WY + 0.32
      rh = [(WH - 0.5) / [questions.size, 1].max, 0.55].min
      questions.each_with_index do |(topic, q, pts), i|
        text("#{i + 1}.", x, y, @l_sheet, size: 8, font: MONO)
        text(topic, x + 0.3, y, @l_sheet, size: 8, bold: true)
        text(pts, x + w, y, @l_sheet, size: 7, font: MONO, c: INK2, align: :right)
        box_text(q, x + 0.3, y + 0.15, w - 0.3, rh - 0.17, @l_sheet, size: 7.5, c: INK2)
        y += rh
        line(x, y - 0.03, x + w, y - 0.03, @l_sheet, w: 0.5, c: ROWLINE)
      end
      @index << [code, title]
    end
  end
end

# PROBE OVERRIDES RESET (2026-11-04, 1791 Powder): probes redefine sheet methods on DrawingSet's singleton
# (define_singleton_method: label_view, place, note_text, view ...). They live for the whole SketchUp session, so a
# second probe found the first one's versions - an alias of `view` then pointed at the probe's own view: endless
# recursion, SystemStackError, the bridge timer died ("bridge stalls"). Every probe loads this file first, so here
# every singleton method defined in a probe_inbox file is removed and the engine versions are back.
module UCON
  module DrawingSet
    singleton_class.instance_methods(false).each do |mn|
      loc = singleton_class.instance_method(mn).source_location
      singleton_class.send(:remove_method, mn) if loc && loc[0].to_s.include?('probe_inbox')
    end
  end
end
