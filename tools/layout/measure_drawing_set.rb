# UCON::DrawingSet - SITE MEASURE additions (Andriy 2026-11-23, 7612 site-measure set v0.1).
# A site-measure sheet = the cabinet drawing (black: our cabinet chains, heights, depths) + the building to verify
# on site (RED, numbered M1..Mn: wall to wall, openings, sills / heads, ceiling, chases). Every red dimension is a row
# in the FIELD MEASUREMENTS table (model mm | field mm | difference) so the measurer writes the real value.
# Layout of one elevation: BELOW = cabinet floor chain (wall points included) + red wall-to-wall overall;
# ABOVE = upper cabinet chain + red openings chain; RIGHT = cabinet heights (black); LEFT = red building heights.
# Runs inside SketchUp. Reads the model, never writes it.
load File.join(__dir__, 'ucon_drawing_set.rb')

module UCON
  module DrawingSet
    def m_reset
      @field = []
      @mn = 0
    end

    def red_style
      return @rst if @rst
      s = Layout::Style.new
      t = Layout::Style.new; t.font_family = SANS; t.font_size = 9.0; t.text_color = color(RED)
      s.set_sub_style(Layout::Style::DIMENSION_TEXT, t)
      [Layout::Style::DIMENSION_START_EXTENSION_LINE, Layout::Style::DIMENSION_END_EXTENSION_LINE].each do |k|
        l = Layout::Style.new; l.stroke_width = DIM_LINE; l.stroke_color = color(RED); s.set_sub_style(k, l)
      end
      l = Layout::Style.new; l.stroke_width = DIM_LINE * 2; l.stroke_color = color(RED)
      l.start_arrow_type = Layout::Style::ARROW_SLASH_RIGHT; l.end_arrow_type = Layout::Style::ARROW_SLASH_RIGHT
      s.set_sub_style(Layout::Style::DIMENSION_LINE, l)
      @rst = s
    end

    # a dimension on any of four sides; returns it
    def dim4(vp, p3, q1, q2, off, side, mmv)
      a = vp.model_to_paper_point(p3.(*q1)); b = vp.model_to_paper_point(p3.(*q2))
      d = Layout::LinearDimension.new(a, b, off); add(d, @l_dims)
      ok = ->(dd) do
        bb = dd.bounds
        case side
        when :below then bb.lower_right.y > [a.y, b.y].max + 0.01
        when :above then bb.upper_left.y < [a.y, b.y].min - 0.01
        when :right then bb.lower_right.x > [a.x, b.x].max + 0.01
        when :left then bb.upper_left.x < [a.x, b.x].min - 0.01
        end
      end
      unless ok.(d)
        @doc.remove_entity(d)
        d = Layout::LinearDimension.new(a, b, -off); add(d, @l_dims)
      end
      finish_dim(d, vp, p3.(*q1), p3.(*q2), mmv)
    end

    # red: paint the dimension, put a numbered tag next to it and log a field row
    def mtag(d, side, what, mmv)
      # FINAL ROOM DIMENSIONS sheets (set mode :final): the same building dimensions, black, no field tags
      if @final_mode
        @field << [nil, @cur_code, what, mmv.round]
        return d
      end
      t = d.text; t.style = red_style.get_sub_style(Layout::Style::DIMENSION_TEXT) rescue nil
      d.text = t
      d.style = red_style
      @mn += 1
      lab = "M#{@mn}"
      bb = d.bounds
      x, y = case side
             when :below, :above then [bb.upper_left.x + bb.width / 2 + 0.30, side == :below ? bb.lower_right.y + 0.13 : bb.upper_left.y - 0.13]
             when :left then [bb.upper_left.x - 0.14, bb.upper_left.y + bb.height / 2 + 0.30]
             else [bb.lower_right.x + 0.14, bb.upper_left.y + bb.height / 2 + 0.30]
             end
      @l_field = nil if @l_field && @l_field.document != @doc rescue nil
      @l_field ||= @doc.layers.add('Field checks', false)
      dd = 0.24
      e = Layout::Ellipse.new(Geom::Bounds2d.new(x - dd / 2, y - dd / 2, dd, dd))
      st = Layout::Style.new; st.stroked = true; st.stroke_width = 0.75; st.stroke_color = color(RED)
      st.solid_filled = true; st.fill_color = Sketchup::Color.new(255, 255, 255)
      e.style = st; add(e, @l_field)
      text(lab, x, y - 0.055, @l_field, size: 6.0, font: MONO, c: RED, align: :center)
      @field << [lab, @cur_code, what, mmv.round]
      d
    end

    # merge points closer than tol; points in keep win
    def mbreaks(vals, keep = [], tol = 6.0)
      out = []
      (vals.map { |v| v.round(1) } + keep.map { |v| v.round(1) }).uniq.sort.each do |v|
        if out.empty? || v - out.last > tol then out << v
        elsif keep.any? { |k| (k - v).abs < 0.05 } then out[-1] = v
        end
      end
      out
    end

    # room: { axis:, a0:, a1: (wall faces along the sheet), depth: (plane for the dimension points), ceiling:,
    #         wall_names: [left, right] (what the end walls are, for the table), openings: [{ name:, a0:, a1:, z0:, z1: }] }
    def measure_elevation(skp, scene, objs, room, zone, tops)
      axis = room[:axis]
      a0k, a1k = axis == :x ? %i[x0 x1] : %i[y0 y1]
      depth = room[:depth]
      p3 = ->(am, zm) { axis == :x ? Geom::Point3d.new(am / 25.4, depth / 25.4, zm / 25.4) : Geom::Point3d.new(depth / 25.4, am / 25.4, zm / 25.4) }
      zx, zy, zw, zh = zone
      vp = viewport(skp, scene, zx, zy, zw, zh, scale: 1.0 / 24)
      @cur_vp = vp
      amin = room[:a0].to_f; amax = room[:a1].to_f; ceil = room[:ceiling].to_f
      ops = Array(room[:openings])
      floor = objs.select { |b| b[:z0] < 1000 && b[:cls] != 'accessory' }
      walls = objs.select { |b| b[:z0] > 1200 }
      mode = ->(vals) { vals.empty? ? nil : vals.map(&:round).group_by { |v| v }.max_by { |_, v| v.size }.first.to_f }
      cab = floor.select { |b| b[:z1] < 1000 && b[:cls] == 'cabinet' }
      tall = floor.select { |b| b[:z1] > 1500 }
      wcab = walls.select { |b| %w[cabinet filler panel].include?(b[:cls]) }
      hung = floor.select { |b| b[:z0] > 50 }
      acc = objs.select { |b| b[:cls] == 'accessory' }
      levels = breaks([0.0, mode.(hung.map { |b| b[:z0] }), *acc.flat_map { |b| [b[:z0], b[:z1]] }, mode.(cab.map { |b| b[:z1] }), *tops.map { |t| t[:z1] }, mode.(tall.map { |b| b[:z1] }),
                       wcab.map { |b| b[:z0] }.min, wcab.map { |b| b[:z1] }.max, objs.map { |b| b[:z1] }.max].compact)
      pa = vp.model_to_paper_point(p3.(amin, 0)); pb = vp.model_to_paper_point(p3.(amax, ceil))
      right_end = vp.model_to_paper_point(p3.(amax, 0)).x > pa.x ? amax : amin
      left_end = right_end == amax ? amin : amax
      cw = (pb.x - pa.x).abs; ch = (pb.y - pa.y).abs
      plen = ->(u, v) { (vp.model_to_paper_point(p3.(u, 0)).x - vp.model_to_paper_point(p3.(v, 0)).x).abs }
      hlen = ->(u, v) { (vp.model_to_paper_point(p3.(0, u)).y - vp.model_to_paper_point(p3.(0, v)).y).abs }
      fpts = mbreaks(floor.flat_map { |b| [b[a0k], b[a1k]] }.select { |v| v.between?(amin - 1, amax + 1) }, [amin, amax])
      wpts = wcab.empty? ? [] : breaks(wcab.flat_map { |b| [b[a0k], b[a1k]] })
      opts = ops.empty? ? [] : mbreaks(ops.flat_map { |o| [o[:a0], o[:a1]] }, [amin, amax])
      shorts_f = fpts.each_cons(2).any? { |u, v| plen.(u, v) < SHORT_IN }
      sflag = fpts.each_cons(2).map { |u, v| plen.(u, v) < SHORT_IN }
      shorts_f2 = sflag.each_cons(2).any? { |p1, p2| p1 && p2 }
      shorts_h = levels.each_cons(2).any? { |u, v| hlen.(u, v) < SHORT_IN }
      lcols = 1 + ops.sum { |o| (o[:z0] > 1 ? 1 : 0) + (o[:z1] < ceil - 1 ? 1 : 0) }
      rows_b = (fpts.size > 1 ? 1 : 0) + (shorts_f ? 1 : 0) + (shorts_f2 ? 1 : 0) + 1
      rows_t = (wpts.size > 1 ? 1 : 0) + (opts.size > 1 ? 1 : 0)
      cols_r = 1 + (shorts_h ? 1 : 0) + 1
      need_w = cw + (cols_r + lcols) * ROW + 2 * TEXT_ROOM + 0.5
      need_h = ch + (rows_b + rows_t) * ROW + 2 * TEXT_ROOM
      if need_w > zw || need_h > zh
        raise "STOP: #{scene} does not fit at 1/2\": #{need_w.round(2)} x #{need_h.round(2)} in, window #{zw.round(2)} x #{zh.round(2)}"
      end
      left = [pa.x, pb.x].min; top = [pa.y, pb.y].min
      tx = zx + (zw - need_w) / 2 + lcols * ROW + TEXT_ROOM + 0.25 - left
      ty = zy + (zh - need_h) / 2 + rows_t * ROW + TEXT_ROOM - top
      vp.transform!(Geom::Transformation2d.new([1, 0, 0, 1, tx, ty]))
      c1 = vp.model_to_paper_point(p3.(amin - 150, -20)); c2 = vp.model_to_paper_point(p3.(amax + 150, ceil + 80))
      vp.clip_mask = Layout::Rectangle.new(Geom::Bounds2d.new([c1.x, c2.x].min, [c1.y, c2.y].min, (c2.x - c1.x).abs, (c2.y - c1.y).abs))
      vp.render if vp.render_needed?
      tops.each { |t| hatch(c4(vp, p3, t[a0k], t[a1k], t[:z0], t[:z1])) }
      # BELOW: cabinet chain incl. the wall points (black), then the red wall-to-wall
      used = 0
      if fpts.size > 1
        used = 1; prev_row = 0
        fpts.each_cons(2).with_index do |(u, v), i|
          if sflag[i]
            row = (i.positive? && sflag[i - 1] && prev_row == 2) ? 3 : 2
            prev_row = row; used = [used, row].max
          else
            row = 1; prev_row = 1
          end
          dim4(vp, p3, [u, 0], [v, 0], ROW * row, :below, v - u)
        end
      end
      d = dim4(vp, p3, [amin, 0], [amax, 0], ROW * (used + 1), :below, amax - amin)
      mtag(d, :below, "Wall to wall at floor: #{room[:wall_names].join(' -> ')} (check also at 900 and at the ceiling)", amax - amin)
      # ABOVE: upper cabinets (black), then openings (red, every span)
      urow = 0
      if wpts.size > 1
        top_z = ceil
        wpts.each_cons(2) { |u, v| dim4(vp, p3, [u, top_z], [v, top_z], ROW, :above, v - u) }
        urow = 1
      end
      if opts.size > 1
        opts.each_cons(2) do |u, v|
          o = ops.find { |q| (q[:a0] - u).abs < 7 && (q[:a1] - v).abs < 7 }
          what = o ? "#{o[:name]}: width (opening, finished jamb to jamb)" : "#{u == opts.first ? room[:wall_names][0] : 'opening'} to #{v == opts.last ? room[:wall_names][1] : 'opening'}"
          dd = dim4(vp, p3, [u, ceil], [v, ceil], ROW * (urow + 1), :above, v - u)
          mtag(dd, :above, what, v - u)
        end
      end
      # RIGHT: cabinet heights (black)
      long, short = levels.each_cons(2).partition { |u, v| hlen.(u, v) >= SHORT_IN }
      long.each { |u, v| dim4(vp, p3, [right_end, u], [right_end, v], ROW, :right, v - u) }
      short.each { |u, v| dim4(vp, p3, [right_end, u], [right_end, v], ROW * 2, :right, v - u) }
      dim4(vp, p3, [right_end, levels.first], [right_end, levels.last], ROW * (short.empty? ? 2 : 3), :right, levels.last - levels.first)
      # LEFT: building heights (red): sills, heads, ceiling
      col = 0
      ops.each do |o|
        am = (o[:a0] + o[:a1]) / 2.0
        if o[:z0] > 1
          col += 1
          dd = dim4(vp, p3, [left_end, 0], [left_end, o[:z0]], ROW * col, :left, o[:z0])
          mtag(dd, :left, "#{o[:name]}: sill / bottom above finished floor", o[:z0])
        end
        next unless o[:z1] < ceil - 1
        col += 1
        dd = dim4(vp, p3, [left_end, 0], [left_end, o[:z1]], ROW * col, :left, o[:z1])
        mtag(dd, :left, "#{o[:name]}: head / top above finished floor", o[:z1])
      end
      dd = dim4(vp, p3, [left_end, 0], [left_end, ceil], ROW * (col + 1), :left, ceil)
      mtag(dd, :left, "Ceiling height (finished floor to ceiling), both ends of the wall", ceil)
      @log << "#{scene}: walls #{amin.round}..#{amax.round}, chain #{fpts.each_cons(2).map { |u, v| (v - u).round }.inspect}, upper #{wpts.each_cons(2).map { |u, v| (v - u).round }.inspect}, openings #{opts.each_cons(2).map { |u, v| (v - u).round }.inspect}, heights #{levels.map(&:round).inspect}"
      vp
    end

    def page_measure(skp, name, code, title, scene, objs, room, tops)
      next_page(name); header(SCALE_HALF); sheet_code(code)
      @cur_code = code
      begin
        measure_elevation(skp, scene, objs, room, work_zone, tops)
      rescue RuntimeError => e
        raise unless e.message.start_with?('STOP')
        (@doc.remove_entity(@cur_vp) rescue nil)
        zx, zy, zw, zh = work_zone
        text(e.message, zx + zw / 2, zy + zh / 2, @l_sheet, size: 10, font: MONO, c: ACCENT, align: :center)
        @log << e.message; @stops << e.message
      end
      view(WX, WY, WW, WH, 1, code, title, :half, placeholder: false)
      @index << [code, name]
    end
  end
end
