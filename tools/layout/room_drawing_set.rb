# UCON::RoomSet - THE wall-panel drawing set writer (standard 2026-10-17, claude/spec-2026-10-17-drawing-standard.md).
# Tabloid 11x17, mm. One writer for every room: the room is data (a snapshot JSON made by
# tools/wallpanels/room_snapshot.rb, or the Main Kitchen snapshot read from its model), the look is
# tools/layout/drawing_style.json (palette, sheet titles, key plan). Sheet texts come from the snapshot's 'sheets'
# (questions, notes, page_notes, details) with {{expr}} tokens resolved against the data - no number typed by hand.
# Built from UCON::FoyerSet (foyer_drawing_set.rb, ML Foyer v1.0) + the kitchen parts of UCON::MKSet as options.
# Never writes the model. Refuses to overwrite.
require 'json'
require 'csv'
load File.join(__dir__, 'ucon_drawing_set.rb')

module UCON
  module RoomSet
    include UCON::SheetTemplate
    include UCON::DrawingSet
    extend UCON::SheetTemplate
    extend UCON::DrawingSet

    MM = 1 / 25.4
    DTXT = 6.5
    STYLE = JSON.parse(File.read(File.join(__dir__, 'drawing_style.json'))).freeze
    STC = STYLE['colors']
    PAN_FILL = STC['panel'].freeze
    WOOD = STC['frame'].freeze
    WOOD6 = STC['frame_wide'].freeze
    STONE = STC['stone'].freeze
    GLASS = STC['window'].freeze
    DOORF = STC['door'].freeze
    NICHEF = STC['niche'].freeze
    CLADF = STC['cladding'].freeze
    LINERF = STC['liner'].freeze
    FASTMOUNT = { 'Pull-out kg' => 10, 'box' => 100, 'spare' => 0.10 }.freeze # catalogue 2023 p. 6; Sugatsune US box
    SHEET = { 'w' => 1219.2, 'l' => 2438.4, 'kerf' => 3.0 }.freeze               # plywood 4 x 8

    def self.fmt(v) = ((v - v.round).abs < 0.05 ? v.round.to_s : format('%.1f', v))
    def self.f1(v) = fmt(v)
    def self.f2(v) = format('%.2f', v).sub(/\.?0+\z/, '')
    # 2026-11-17 (v2.4): as RoomSnapshot#num - 2 decimals only when they are there (19.05, 44.35, 1.3, 22)
    def self.fn(v) = (r = v.to_f.round(2); (r - r.round(1)).abs < 0.005 ? f1(r) : format('%.2f', r))   # levels: 57.15, 82.15, 67.15 must not round
    def self.pt2(x, y) = Geom::Point2d.new(x, y)
    # 2026-10-20 (AP Master Bedroom): on the door pages of a door whose wall does not run along +x the points are
    # DOOR-LOCAL (snapshot doors[].tf = [origin, t, n]: x along the wall, y = 0 at its face, negative into the room) and
    # are mapped to the model here; @dtf is set only while such a door's pages are drawn
    def self.P(x, y, z)
      if @dtf
        (ox, oy), (tx, ty), (nx, ny) = @dtf['o'], @dtf['t'], @dtf['n']
        return Geom::Point3d.new((ox + x * tx - y * nx) * MM, (oy + x * ty - y * ny) * MM, z * MM)
      end
      Geom::Point3d.new(x * MM, y * MM, z * MM)
    end
    def self.wall(id) = @s['walls'].find { |w| w['id'] == id }
    def self.panels_of(id) = @s['panels'].select { |p| p['wall'] == id }
    def self.top_of(w) = w['ceil'].map { |a| a[2] }.max
    def self.lev = @s['levels']
    def self.sh = @s['sheets']
    # 2026-10-19 (AP Office): sheets.group_names {first wall id => short name} for multi-wall sheet titles (NICHE N1)
    def self.gname(ids) = (sh['group_names'] || {})[ids.first] || ids.map(&:upcase).join(', ')
    def self.bu = @s['build_up']
    def self.cl = @s['clips']
    # 2026-11-17 (AP ML Foyer v2.4): Wurth Minifitlock - female ring in the panel, male plate screwed on the frame face
    def self.mfl? = cl['kind'] == 'minifitlock'
    def self.frame_holes_txt = cl['frame_depth'].to_f.positive? ? "frame holes D#{f1(cl['hole_d'])} x #{f1(cl['frame_depth'])} by UCON CNC" : "male plates D#{f1(cl['male_d'])} screwed on the frame face by UCON (positions marked, no hole)"
    def self.shims? = !bu['shims'].nil? && bu['recess'].to_f.negative?
    def self.all_frames = @s['frames'].flat_map { |wid, v| v['frames'].map { |f| f.merge('wall' => wid) } }
    def self.all_clips = @s['frames'].flat_map { |wid, v| v['clips'].map { |c| c.merge('wall' => wid) } }
    # room-specific note lines of a page kind ('A-1', 'A-2:B', 'A-3:A', 'A-5:OB2', 'A-701', 'A-100') from the snapshot
    def self.pnotes(key) = ((sh['page_notes'] || {})[key] || []).map { |n| n.is_a?(Array) ? n : [n, false] }
    def self.title(key, **v) = v.reduce(STYLE['titles'][key]) { |s, (k, x)| s.gsub("{#{k}}", x.to_s) }
    # the horizontal joint of a wall: per wall (snapshot by RoomSnapshot) or one for the room (Main Kitchen)
    def self.seam_of(wid) = lev['seam'].is_a?(Hash) ? lev['seam'][wid] : lev['seam']
    # question numbers the writer itself places (door, opening heads, stone, panel size, drilling) - per room, from
    # sheets.qref; the defaults are the ML Foyer numbers
    QREF = { 'drill' => 'Q5', 'door' => 'Q4', 'heads' => 'Q6', 'stone' => 'Q8', 'panel_size' => 'Q1', 'mitre' => 'Q11' }.freeze
    # a room's qref may set a key to null: no bubble for it (REC-LAU has no stone / panel-size / mitre question)
    def self.qref(k) = (sh['qref'] || {}).key?(k) ? sh['qref'][k] : QREF[k]
    # what Z is measured from (header and A-702 note): top of the subfloor unless the room says otherwise
    def self.zfrom = sh['z_from'] || (@s['levels']['ffl'].to_f.zero? ? 'FINISHED FLOOR' : 'TOP OF THE SUBFLOOR')
    def self.qtext(no) = (sh['questions'].find { |q| q[0] == no } || [])[3]

    # wall-local (s along the wall, d into the room, z) -> model mm
    def self.wpt(w, s, d, z)
      (ox, oy), (tx, ty), (nx, ny) = w['wf']
      P(ox + s * tx + d * nx, oy + s * ty + d * ny, z)
    end

    # ------------------------------------------------------------------ paper helpers (as WallSet)
    def self.dstyle
      return @dsty if @dsty
      s = Layout::Style.new
      t = Layout::Style.new; t.font_family = SANS; t.font_size = DTXT; t.text_color = color(INK)
      s.set_sub_style(Layout::Style::DIMENSION_TEXT, t)
      [Layout::Style::DIMENSION_START_EXTENSION_LINE, Layout::Style::DIMENSION_END_EXTENSION_LINE].each do |k|
        l = Layout::Style.new; l.stroke_width = 0.25; l.stroke_color = color(INK); s.set_sub_style(k, l)
      end
      l = Layout::Style.new; l.stroke_width = 0.25; l.stroke_color = color(INK)
      l.start_arrow_type = Layout::Style::ARROW_SLASH_RIGHT; l.end_arrow_type = Layout::Style::ARROW_SLASH_RIGHT
      s.set_sub_style(Layout::Style::DIMENSION_LINE, l)
      @dsty = s
    end

    # paper dimension a->b, offset `off` toward paper point t; with vp: also connected to the model points a3 / b3
    def self.pdim(a, b, off, t, label, vp: nil, a3: nil, b3: nil)
      @l_dm ||= @doc.layers.add('Dimensions mm', false)
      d = Layout::LinearDimension.new(a, b, off); add(d, @l_dm)
      c = d.bounds; cxp = c.upper_left.x + c.width / 2; cyp = c.upper_left.y + c.height / 2
      pmx = (a.x + b.x) / 2; pmy = (a.y + b.y) / 2
      if (cxp - pmx) * (t.x - pmx) + (cyp - pmy) * (t.y - pmy) < 0
        @doc.remove_entity(d); d = Layout::LinearDimension.new(a, b, -off); add(d, @l_dm)
      end
      d.style = dstyle
      (d.connect(Layout::ConnectionPoint.new(vp, a3), Layout::ConnectionPoint.new(vp, b3)) rescue nil) if vp
      d.custom_text = true
      tx = d.text; tx.plain_text = label
      (tx.style = dstyle.get_sub_style(Layout::Style::DIMENSION_TEXT) rescue nil)
      d.text = tx; d.style = dstyle
      @ndim += 1
    end

    # dimension on a viewport between model points (mm numbers already in a3 / b3), text = the number given
    def self.vdim(vp, a3, b3, off, t3, val, label: nil)
      a = vp.model_to_paper_point(a3); b = vp.model_to_paper_point(b3); t = vp.model_to_paper_point(t3)
      pdim(a, b, off, t, label || fn(val), vp: vp, a3: a3, b3: b3)
    end

    def self.bub(q, label, red: true, d: 0.30, size: 7)
      return if label.nil?
      @l_q ||= @doc.layers.add('Bubbles', false)
      col = red ? RED : INK
      e = Layout::Ellipse.new(Geom::Bounds2d.new(q.x - d / 2, q.y - d / 2, d, d))
      st = Layout::Style.new; st.stroked = true; st.stroke_width = 0.75; st.stroke_color = color(col)
      st.solid_filled = true; st.fill_color = Sketchup::Color.new(255, 255, 255)
      e.style = st; add(e, @l_q)
      text(label, q.x, q.y - 0.07, @l_q, size: size, font: MONO, c: col, align: :center)
    end

    def self.vlabel(x, ly, w, no, code, name, scale_txt)
      d = LABEL_H
      circle(x + d / 2, ly + d / 2, d, @l_sheet)
      line(x + 0.06, ly + d / 2, x + d - 0.06, ly + d / 2, @l_sheet, w: 0.5)
      text(no.to_s, x + d / 2, ly + 0.035, @l_sheet, size: 8, font: MONO, align: :center)
      text(code, x + d / 2, ly + d / 2 + 0.03, @l_sheet, size: 6, font: MONO, align: :center)
      nx = x + d + 0.139
      text(name, nx, ly + 0.10, @l_sheet, size: 13.5, font: SANS_MED)
      line(nx, ly + d, x + w, ly + d, @l_sheet, w: 1.5)
      text(scale_txt, x + w, ly + 0.13, @l_sheet, size: 8, font: MONO, c: INK2, align: :right)
    end

    # notes; a note may be [text, true] = red (open question / TBD)
    def self.notes(x, y, w, list, size: 7, step: 0.165)
      label('NOTES', x, y, @l_sheet)
      line(x, y + 0.17, x + w, y + 0.17, @l_sheet, w: 1.0)
      yy = y + 0.25
      list.each_with_index do |t, i|
        t, red = t.is_a?(Array) ? t : [t, false]
        c = red ? RED : INK
        text("#{i + 1}.", x, yy, @l_sheet, size: size, font: MONO, c: c)
        lines = (t.size * size * 0.0075 / (w - 0.25)).ceil.clamp(1, 5)
        box_text(t, x + 0.22, yy, w - 0.22, step * lines + 0.04, @l_sheet, size: size, c: c)
        yy += step * lines + 0.02
      end
      yy
    end

    def self.poly(pts, layer, stroke: INK, sw: 0.5, fill: nil, dash: false)
      p = Layout::Path.new(pt2(*pts[0]), pt2(*pts[1]))
      pts[2..].each { |x, y| p.append_point(pt2(x, y)) }
      p.close
      s = Layout::Style.new
      s.stroked = true; s.stroke_width = sw; s.stroke_color = color(stroke)
      if fill then s.solid_filled = true; s.fill_color = color(fill) else s.solid_filled = false end
      s.stroke_pattern = Layout::Style::STROKE_PATTERN_DASH if dash
      p.style = s
      add(p, layer)
    end

    def self.cols_x(x0, total_w, cols)
      k = total_w / cols.sum { |_, w| w }
      ws = cols.map { |_, w| w * k }
      [ws, ws.each_with_index.map { |_, i| x0 + ws[0, i].sum }]
    end

    def self.table(x0, y, total_w, cols, rows, row_h: 0.27, red: nil, size: 7)
      ws, xs = cols_x(x0, total_w, cols)
      cols.each_with_index { |(h, _), i| text(h, xs[i] + 0.04, y + 0.02, @l_sheet, size: 6.5, font: MONO, c: HEAD) }
      y += 0.22
      line(x0, y, x0 + total_w, y, @l_sheet, w: 1.0)
      rows.each do |r|
        ink = red && red.(r) ? RED : INK
        bold_row = r.first.to_s == 'TOTAL'
        r.each_with_index do |cell, i|
          next if cell.nil? || cell.to_s.empty?
          text(cell.to_s, xs[i] + 0.04, y + 0.06, @l_sheet, size: size, font: i.zero? ? MONO : SANS, c: ink, bold: bold_row)
        end
        y += row_h
        line(x0, y, x0 + total_w, y, @l_sheet, w: 0.5, c: ROWLINE)
      end
      y
    end

    # viewport whose model point `c3mm` lands on paper point q, cropped (clip mask) to cw x ch paper inches around q.
    # target = the scene camera target (mm); proj maps a model mm vector to the paper (right, down) mm vector.
    def self.cropped(skp, scene, target, c3mm, q, cw, ch, scale, proj)
      dx, dy = proj.(c3mm.zip(target).map { |a, b| a - b })
      tx = q.x - dx * scale * MM; ty = q.y - dy * scale * MM
      hw = (tx - q.x).abs + cw / 2 + 0.3; hh = (ty - q.y).abs + ch / 2 + 0.3
      vp = viewport(skp, scene, tx - hw, ty - hh, 2 * hw, 2 * hh, scale: scale)
      begin
        vp.clip_mask = Layout::Rectangle.new(Geom::Bounds2d.new(q.x - cw / 2, q.y - ch / 2, cw, ch))
      rescue StandardError => e
        @log << "#{scene}: clip mask FAILED #{e.class}: #{e.message}"
      end
      vp.render if vp.render_needed?
      vp
    end
    SIDE = ->(d) { [d[1], -d[2]] }   # looking -x: y right, z up
    PLAN = ->(d) { [d[0], -d[1]] }   # from above, up = +y
    FRONT = ->(d) { [d[0], -d[2]] }  # 2026-10-19 (AP Office): looking +y: x right, z up
    SIDE_PX = ->(d) { [-d[1], -d[2]] }   # looking +x: -y right, z up
    PROJ = { 'plan' => PLAN, 'side' => SIDE, 'front' => FRONT, 'side_px' => SIDE_PX }.freeze

    # ------------------------------------------------------------------ the elevation frame of a wall on paper
    # scale: the largest of 1:20 / 25 / 30 / 40 / 50 / 60 / 75 that fits 10.6 x 5.0 in (room for the dimension chains)
    def self.escale(w)
      [20, 25, 30, 40, 50, 60, 75].find { |s| (w['L'] + 200) / s * MM <= 10.6 && top_of(w) / s * MM <= 5.0 } || 75
    end

    # 2026-10-19 (AP Office): one scale for a GROUP of walls drawn side by side (the whole row must fit the drawing area)
    GROUP_GAP = 1.5
    def self.gscale(ws)
      return escale(ws[0]) if ws.size == 1
      [20, 25, 30, 40, 50, 60, 75].find do |s|
        (ws.sum { |w| w['L'] } + 200) / s * MM + GROUP_GAP * (ws.size - 1) <= WW - 0.6 && ws.map { |w| top_of(w) }.max / s * MM <= 5.0
      end || 75
    end

    def self.frame_of(w, y_floor, s: nil, ox: nil)
      s ||= escale(w); k = MM / s
      ox ||= WX + WW / 2 - w['L'] * k / 2
      [->(v) { ox + v * k }, ->(z) { y_floor - z * k }, k, s]
    end

    def self.soffit?(w) = w['kind'] == 'soffit'

    def self.draw_wall(w, px, pz, k)
      lv = lev
      pts = [[px.(0), pz.(0)]]
      w['ceil'].each { |a, b, h| pts << [px.(a), pz.(h)] << [px.(b), pz.(h)] }
      pts << [px.(w['L']), pz.(0)]
      poly(pts, @l_sheet, stroke: MINOR, sw: 0.5)
      # 2026-10-19 (AP Office): a niche soffit is drawn as seen from below - its z is the depth from the wall A face, no floor
      if soffit?(w)
        text('WALL A FACE', px.(-130), pz.(0) - 0.02, @l_sheet, size: 6, font: MONO, c: INK2, align: :right)
        return
      end
      line(px.(-120), pz.(0), px.(w['L'] + 120), pz.(0), @l_sheet, w: 0.75, c: INK)
      line(px.(-120), pz.(lv['ffl']), px.(w['L'] + 120), pz.(lv['ffl']), @l_sheet, w: 0.5, c: INK, dash: true)
      if lv['ffl'].to_f.zero?   # REC-LAU: the survey is from the finished floor - no subfloor line
        text('±0 FFL', px.(-130), pz.(0) - 0.02, @l_sheet, size: 6, font: MONO, c: INK2, align: :right)
      else
        text("FFL +#{f2(lv['ffl'])}", px.(-130), pz.(lv['ffl']) - 0.07, @l_sheet, size: 6, font: MONO, c: RED, align: :right)
        text('±0 SUBFLOOR', px.(-130), pz.(0) - 0.02, @l_sheet, size: 6, font: MONO, c: INK2, align: :right)
      end
    end

    def self.draw_openings(w, px, pz, k, label: true)
      w['openings'].each do |o|
        z0 = o['kind'] == 'window' ? o['z0'] : lev['ffl']
        fill = { 'window' => GLASS, 'door' => DOORF, 'niche' => NICHEF, 'closet' => NICHEF, 'opening' => [255, 255, 255] }[o['kind']]
        rect(px.(o['s0']), pz.(o['z1']), (o['s1'] - o['s0']) * k, (o['z1'] - z0) * k, @l_sheet, stroke: MINOR, sw: 0.5, fill: fill)
        if o['clad']
          a, b, c0, c1 = o['clad']
          rect(px.(a), pz.(c1), (b - a) * k, (c1 - c0) * k, @l_sheet, stroke: INK, sw: 0.5, fill: CLADF)
        end
        next unless label
        cz = o['kind'] == 'window' ? (o['z0'] + o['z1']) / 2 : 1500
        txt = o['short'] || (sh['opening_labels'] || {})[o['kind']] || { 'window' => "#{o['id']} OPENING", 'door' => "#{o['id']} (TM door)", 'niche' => 'NICHE', 'closet' => 'CLOSET', 'opening' => 'OPENING' }[o['kind']]
        text(txt, px.((o['s0'] + o['s1']) / 2), pz.(cz), @l_sheet, size: 6.5, font: MONO, c: INK2, align: :center)
      end
    end

    def self.draw_stone(w, px, pz, k)
      (@s['stone'][w['id']] || []).each do |a, b|
        rect(px.(a), pz.(lev['stone_top']), (b - a) * k, (lev['stone_top'] - lev['ffl']) * k, @l_sheet, stroke: MINOR, sw: 0.4, fill: STONE)
      end
    end

    # FOYER L-liner (UCON proposal, Q2): the leg against the reveal shows as a 6 strip on each jamb that is not a wall end
    # and on the head; the flange behind the panel is dashed.
    def self.draw_liners(w, px, pz, k)
      w['openings'].each do |o|
        ln = o['liner'] or next
        # leg = [from, to] into the opening from the jamb line (ML Foyer [0, 6] against the reveal; Main Kitchen windows
        # [23, 29] on the 3rd step of the window trim); flange = from the jamb line out to the backing frame
        t = ln['t'].to_f; fl = ln['flange'].to_f; la, lb = (ln['leg'] || [0, t]).map(&:to_f)
        sill = o['kind'] == 'window' && o['z0'].to_f > 0.5
        z0 = sill ? o['z0'] + la : lev['ffl']; h = o['z1'] - la; zf0 = sill ? o['z0'] - fl : lev['ffl']
        sides = []
        sides << [o['s0'] + la, o['s0'] + lb, o['s0'] - fl, o['s0'] + la] if o['s0'] > 0.5
        sides << [o['s1'] - lb, o['s1'] - la, o['s1'] - la, o['s1'] + fl] if o['s1'] < w['L'] - 0.5
        sides.each do |a, b, fa, fb|
          rect(px.(a), pz.(h), (b - a) * k, (h - z0) * k, @l_sheet, stroke: INK, sw: 0.4, fill: LINERF)
          poly([[px.(fa), pz.(zf0)], [px.(fa), pz.(o['z1'] + fl)], [px.(fb), pz.(o['z1'] + fl)], [px.(fb), pz.(zf0)]], @l_sheet, stroke: INK2, sw: 0.25, dash: true)
        end
        a = o['s0'] > 0.5 ? o['s0'] - fl : o['s0']; b = o['s1'] < w['L'] - 0.5 ? o['s1'] + fl : o['s1']
        rect(px.(o['s0'] + la), pz.(h), (o['s1'] - o['s0'] - 2 * la) * k, (lb - la) * k, @l_sheet, stroke: INK, sw: 0.4, fill: LINERF)
        line(px.(a), pz.(o['z1'] + fl), px.(b), pz.(o['z1'] + fl), @l_sheet, w: 0.25, c: INK2, dash: true)
        next unless sill
        rect(px.(o['s0'] + la), pz.(o['z0'] + lb), (o['s1'] - o['s0'] - 2 * la) * k, (lb - la) * k, @l_sheet, stroke: INK, sw: 0.4, fill: LINERF)
        line(px.(a), pz.(o['z0'] - fl), px.(b), pz.(o['z0'] - fl), @l_sheet, w: 0.25, c: INK2, dash: true)
      end
      return unless @s['liner']
      w['openings'].each do |o|
        next unless %w[window niche].include?(o['kind'])
        lg = @s['liner'][o['kind']]['leg']
        a = lg[0]; b = lg[1]
        bottom = o['kind'] == 'window'
        z0i = bottom ? o['z0'] - b : lev['ffl']; z0o = bottom ? o['z0'] - a : lev['ffl']
        outer = [[o['s0'] - b, z0i], [o['s1'] + b, z0i], [o['s1'] + b, o['z1'] + b], [o['s0'] - b, o['z1'] + b]]
        inner = [[o['s0'] - a, z0o], [o['s1'] + a, z0o], [o['s1'] + a, o['z1'] + a], [o['s0'] - a, o['z1'] + a]]
        poly(outer.map { |s, z| [px.(s), pz.(z)] }, @l_sheet, stroke: INK, sw: 0.4)
        poly(inner.map { |s, z| [px.(s), pz.(z)] }, @l_sheet, stroke: INK, sw: 0.25)
      end
    end

    # cabinet in a closet / niche (by the factory): dashed outline + its height above FFL and width, red
    def self.draw_cabinets(w, px, pz, k)
      w['openings'].each do |o|
        c = o['cab'] or next
        poly([[px.(c['x0']), pz.(lev['ffl'])], [px.(c['x0']), pz.(c['top'])], [px.(c['x1']), pz.(c['top'])], [px.(c['x1']), pz.(lev['ffl'])]],
             @l_sheet, stroke: RED, sw: 0.4, dash: true)
        x = px.((c['x0'] + c['x1']) / 2)
        zt = 1500
        text(sh['cabinet_label'] || 'CABINET', x, pz.(zt), @l_sheet, size: 6, font: MONO, c: RED, align: :center)
        text("H #{f2(c['top'] - lev['ffl'])}", x, pz.(zt) + 0.11, @l_sheet, size: 6, font: MONO, c: RED, align: :center)
        text("FFL", x, pz.(zt) + 0.22, @l_sheet, size: 6, font: MONO, c: RED, align: :center)
        text("W #{f1(c['x1'] - c['x0'])}", x, pz.(zt) + 0.33, @l_sheet, size: 6, font: MONO, c: RED, align: :center)
      end
    end

    # 2026-10-19 (AP Office): TM furniture and the countertop by others (wall JSON tm_boxes) - thin SOLID outlines over the
    # elevation (Andriy: no dashed outlines); the opening of every hinged door DASHED, European convention: the triangle's
    # base on the hinge side, its apex at the handle side (name '... hinge L' / '... hinge R'). Carcasses, LEDs, gola hidden.
    def self.draw_tm(w, px, pz, k)
      bs = (w['tm'] || [])
      return if bs.empty?
      bs.each do |b|
        next if b['name'] =~ /carcass|LED|gola channel/
        col = b['tag'] == 'counter' ? [120, 120, 120] : [150, 110, 70]
        poly([[px.(b['s0']), pz.(b['z0'])], [px.(b['s1']), pz.(b['z0'])], [px.(b['s1']), pz.(b['z1'])], [px.(b['s0']), pz.(b['z1'])]],
             @l_sheet, stroke: col, sw: 0.3)
        if b['name'] =~ /drawer/ && b['name'] =~ /front/   # a drawer: one dashed diagonal (Andriy 2026-10-19)
          line(px.(b['s0']), pz.(b['z0']), px.(b['s1']), pz.(b['z1']), @l_sheet, w: 0.3, c: INK2, dash: true)
          next
        end
        hg = b['name'][/hinge ([LR])/, 1] or next
        hx, ax = hg == 'L' ? [b['s0'], b['s1']] : [b['s1'], b['s0']]
        poly([[px.(hx), pz.(b['z0'])], [px.(ax), pz.((b['z0'] + b['z1']) / 2)], [px.(hx), pz.(b['z1'])]], @l_sheet, stroke: INK2, sw: 0.3, dash: true)
      end
      bs.select { |b| b['tag'] == 'counter' }.each { |b| text('COUNTERTOP 60 BY OTHERS', px.((b['s0'] + b['s1']) / 2), pz.(b['z1']) - 0.05, @l_sheet, size: 5.5, font: MONO, c: [120, 120, 120], align: :center) }
      bs.select { |b| b['name'] =~ /front|door unit|- door / }.group_by { |b| b['z0'].round }.each_value do |g|
        b = g.first
        text('TM', px.((b['s0'] + b['s1']) / 2), pz.((b['z0'] + b['z1']) / 2) + 0.12, @l_sheet, size: 6, font: MONO, c: [150, 110, 70], align: :center)
      end
    end

    def self.draw_panels(w, px, pz, k, ids: true, fill: PAN_FILL, sw: 0.75)
      panels_of(w['id']).each do |p|
        rect(px.(p['s0']), pz.(p['z1']), (p['s1'] - p['s0']) * k, (p['z1'] - p['z0']) * k, @l_sheet, stroke: INK, sw: sw, fill: fill)
        next unless ids
        cx = px.((p['s0'] + p['s1']) / 2); cz = pz.((p['z0'] + p['z1']) / 2)
        big = (p['z1'] - p['z0']) * k > 0.45 && (p['s1'] - p['s0']) * k > 0.55
        text(p['id'], cx, cz - (big ? 0.12 : 0.06), @l_sheet, size: big ? 8 : 6.5, font: MONO, c: RED, align: :center)
        text("#{f1(p['s1'] - p['s0'])} x #{f1(p['z1'] - p['z0'])}", cx, cz + 0.02, @l_sheet, size: 5.5, font: MONO, c: INK2, align: :center) if big
      end
    end

    def self.members(f)
      out = []
      f['stiles'].each_with_index { |(a, b), i| out << { name: "#{f['id']} stile #{'LR'[i]}", s0: a, s1: b, z0: f['z0'], z1: f['z1'], w: (b - a).round } }
      ia = f['stiles'].empty? ? f['x0'] : f['stiles'][0][1]; ib = f['stiles'].size < 2 ? f['x1'] : f['stiles'][1][0]
      f['rails'].each_with_index { |(c, d), i| out << { name: "#{f['id']} rail #{i + 1}", s0: ia, s1: ib, z0: c, z1: d, w: (d - c).round } }
      out
    end

    def self.draw_frames(w, px, pz, k)
      fr = @s['frames'][w['id']]['frames']
      fr.each do |f|
        members(f).each do |m|
          rect(px.(m[:s0]), pz.(m[:z1]), (m[:s1] - m[:s0]) * k, (m[:z1] - m[:z0]) * k, @l_sheet, stroke: STC['frame_line'], sw: 0.3,
               fill: m[:w] == 152 ? WOOD6 : WOOD)
        end
      end
      fr
    end

    def self.draw_clips(w, px, pz, k)
      @s['frames'][w['id']]['clips'].each do |c|
        d = (cl['male_d'] || 28).to_f * k
        e = Layout::Ellipse.new(Geom::Bounds2d.new(px.(c['x']) - d / 2, pz.(c['z']) - d / 2, d, d))
        st = Layout::Style.new; st.stroked = true; st.stroke_width = 0.3; st.stroke_color = color(c['ok'] ? INK : RED)
        st.solid_filled = true; st.fill_color = color(c['ok'] ? [60, 60, 60] : RED); e.style = st; add(e, @l_sheet)
      end
    end

    # 2026-11-17 (AP ML Foyer v2.4, Andriy: "draw the shims selectively"): blue U = a horseshoe shim at the TYPICAL
    # positions the model has (outer stiles of the tallest + the widest frame, bottom + top, WallModel.build_shims)
    def self.draw_shims(w, px, pz, k)
      b = w['build_up'] || bu; sm = b['shims']
      return unless sm && b['recess'].to_f.negative?
      sw = 0.085; shh = 0.125; ins = (sm['inset'] || 100).to_f; hh = sm['h'].to_f
      first = true
      fs = @s['frames'][w['id']]['frames']
      fs = fs.select { |f| members(f).count { |m| (m[:z1] - m[:z0]) > (m[:s1] - m[:s0]) } >= 2 }
      sel = [fs.max_by { |f| [f['z1'] - f['z0'], -f['x0']] }, fs.max_by { |f| [f['x1'] - f['x0'], -f['x0']] }].compact.uniq
      sel.each do |f|
        vs = members(f).select { |m| (m[:z1] - m[:z0]) > (m[:s1] - m[:s0]) }
        next if vs.empty?
        [vs.min_by { |m| m[:s0] }, vs.max_by { |m| m[:s1] }].uniq.each do |m|
          cx = px.((m[:s0] + m[:s1]) / 2.0)
          [m[:z0] + ins + hh / 2, m[:z1] - ins - hh / 2].each do |zc|
            next if zc - hh / 2 < m[:z0] || zc + hh / 2 > m[:z1]
            cy = pz.(zc); y0 = cy - shh / 2; y1 = cy + shh / 2
            poly([[cx - sw / 2, y1], [cx + sw / 2, y1], [cx + sw / 2, y0], [cx + sw * 0.21, y0], [cx + sw * 0.21, y1 - shh * 0.2],
                  [cx - sw * 0.21, y1 - shh * 0.2], [cx - sw * 0.21, y0], [cx - sw / 2, y0]], @l_sheet, stroke: [40, 90, 200], sw: 0.3, fill: [150, 180, 235])
            if first
              text('SHIM TYP.', cx - sw / 2 - 0.05, cy - 0.05, @l_sheet, size: 5.5, font: MONO, c: [40, 90, 200], align: :right)
              first = false
            end
          end
        end
      end
    end

    def self.hchain(xs_mm, px, y_ref, off, toward_y)
      xs_mm.each_cons(2) { |a, b| pdim(pt2(px.(a), y_ref), pt2(px.(b), y_ref), off, pt2((px.(a) + px.(b)) / 2, toward_y), f1(b - a)) }
    end

    def self.vchain(zs_mm, pz, x_ref, off, toward_x)
      zs_mm.each_cons(2) { |a, b| pdim(pt2(x_ref, pz.(a)), pt2(x_ref, pz.(b)), off, pt2(toward_x, (pz.(a) + pz.(b)) / 2), f1(b - a)) }
    end

    # question bubbles of a wall page: [label, s, z] from the JSON (sheets.bubbles."A-1|A-2|A-3:<wall id>")
    # 2026-10-20 (AP Master Bedroom, Andriy: "circle this place in red and add it to the questions"): an entry
    # [label, s0, z0, s1, z1] draws a RED RECTANGLE around s0..s1 x z0..z1 (wall-local mm) with the bubble at its top
    # right corner; [label, s, z] stays a bubble only. Also used on the door elevations ("A-5:<door id>").
    def self.wall_bubbles(kind, w, px, pz, key = nil)
      (sh['bubbles'][key || "#{kind}:#{w['id']}"] || []).each do |l, s, z, s1, z1|
        if s1
          a, b = [px.(s), px.(s1)].minmax; c, d = [pz.(z), pz.(z1)].minmax
          @l_q ||= @doc.layers.add('Bubbles', false)
          rect(a - 0.04, c - 0.04, b - a + 0.08, d - c + 0.08, @l_q, stroke: RED, sw: 1.25)
          bub(pt2(b + 0.10, c - 0.12), l)
        else
          bub(pt2(px.(s), pz.(z)), l)
        end
      end
    end

    # ------------------------------------------------------------------ wall pages
    # one wall, or several short walls side by side at one scale (B, C, D - Andriy 2026-10-09)
    def self.page_existing(code, name, ws)
      ws = [ws] unless ws.is_a?(Array)
      next_page(name); sheet_code(code)
      yf = WY + 5.75
      s = gscale(ws); k = MM / s
      gap = ws.size > 1 ? GROUP_GAP : 2.2
      total = ws.sum { |w| w['L'] * k } + gap * (ws.size - 1)
      x0 = WX + WW / 2 - total / 2
      header("SCALE 1:#{s} · DIMENSIONS IN MM · Z FROM #{zfrom == 'TOP OF THE SUBFLOOR' ? 'T.O. SUBFLOOR' : zfrom}")
      ws.each do |w|
        px, pz, = frame_of(w, yf, s: s, ox: x0)
        draw_wall(w, px, pz, k); draw_stone(w, px, pz, k); draw_openings(w, px, pz, k)
        top = top_of(w)
        hchain([0, w['L']], px, pz.(top), 0.55, pz.(top) - 3)
        hchain(w['ceil'].flat_map { |a, b, _| [a, b] }.uniq, px, pz.(top), 0.28, pz.(top) - 3) if w['ceil'].size > 1
        xs = ([0, w['L']] + w['openings'].flat_map { |o| [o['s0'], o['s1']] }).uniq.sort
        hchain(xs, px, pz.(0), 0.40, pz.(0) + 3) if xs.size > 2
        vchain(soffit?(w) ? [0, top] : [0, lev['ffl'], lev['stone_top'], top].compact.uniq, pz, px.(0), 0.75, px.(0) - 3)
        w['openings'].each do |o|
          x = px.(o['s1'])
          vchain(o['kind'] == 'window' ? [0, o['z0'], o['z1']] : [0, o['z1']], pz, x, 0.22, x + 3)
        end
        w['ceil'].each_cons(2) { |_, (a2, _, h2)| vchain([0, h2], pz, px.(a2), 0.30, px.(a2) - 3) }
        wall_bubbles('A-1', w, px, pz)
        text(w['id'].upcase, px.(w['L'] / 2), pz.(0) + 0.62, @l_sheet, size: 11, font: SANS_MED, align: :center) if ws.size > 1
        x0 += w['L'] * k + gap
      end
      ids = ws.map { |w| w['id'].upcase }
      vlabel(WX, yf + 0.95, WW, 1, code, "ELEVATION#{ws.size > 1 ? 'S' : ''} #{gname(ws.map { |w| w['id'] })} — FROM THE ROOM", "SCALE 1:#{s}")
      notes(WX, yf + 1.55, WW, pnotes('A-1') + [ws.map { |w| "#{w['id']}: left #{w['ends'][0]}, right #{w['ends'][1]}" }.join('; ') + '.'])
    end

    # 2026-10-19 (AP Office): the frame / panel pages take one wall OR a group of walls side by side at one scale (the
    # niche linings: two returns, back, soffit); a single wall is laid out exactly as before
    def self.each_in_row(ws, yf)
      s = gscale(ws); k = MM / s
      gap = ws.size > 1 ? GROUP_GAP : 2.2
      total = ws.sum { |w| w['L'] * k } + gap * (ws.size - 1)
      x0 = WX + WW / 2 - total / 2
      ws.each do |w|
        px, pz, = frame_of(w, yf, s: s, ox: x0)
        yield w, px, pz, k
        text(w['name'].upcase, px.(w['L'] / 2), pz.(0) + 0.62, @l_sheet, size: 9, font: SANS_MED, align: :center) if ws.size > 1
        x0 += w['L'] * k + gap
      end
      s
    end

    def self.page_frames(code, name, ws)
      ws = [ws] unless ws.is_a?(Array)
      next_page(name); sheet_code(code)
      yf = WY + 5.75
      s = gscale(ws)
      header("SCALE 1:#{s} · DIMENSIONS IN MM · Z FROM #{zfrom == 'TOP OF THE SUBFLOOR' ? 'T.O. SUBFLOOR' : zfrom}")
      nc = 0; glued = []
      each_in_row(ws, yf) do |w, px, pz, k|
        draw_wall(w, px, pz, k); draw_stone(w, px, pz, k); draw_openings(w, px, pz, k, label: false)
        draw_panels(w, px, pz, k, ids: false, fill: nil, sw: 0.25)
        fr = draw_frames(w, px, pz, k); draw_clips(w, px, pz, k); draw_shims(w, px, pz, k)
        glued << w['name'] if fr.empty?
        text('NO BACKING FRAME - PANELS GLUED / PART OF THE TM UNIT', px.(w['L'] / 2), pz.(top_of(w) / 2), @l_sheet, size: 6.5, font: MONO, c: RED, align: :center) if fr.empty?
        fr.each { |f| bub(pt2(px.((f['x0'] + f['x1']) / 2), pz.((f['z0'] + f['z1']) / 2)), f['id'], red: false, d: 0.30, size: 6) }
        top = top_of(w)
        ups = fr.reject { |f| f['kind'] == 'LOW' }.flat_map { |f| [f['x0'], f['x1']] }.uniq.sort
        lows = fr.select { |f| f['kind'] == 'LOW' }.flat_map { |f| [f['x0'], f['x1']] }.uniq.sort
        hchain(ups, px, pz.(top), 0.30, pz.(top) - 3) if ups.size > 1
        hchain(lows, px, pz.(0), 0.40, pz.(0) + 3) if lows.size > 1
        zs = fr.flat_map { |f| [f['z0'], f['z1']] }
        vchain(([fr.empty? ? nil : (lev['floor_gap'] || lev['stone_top']), lev['tier_joint'], (fr.any? { |f| f['kind'] == 'BAND' } ? fr.select { |f| f['kind'] == 'BAND' }.map { |f| f['z0'] }.min : nil), top].compact.select { |z| zs.empty? || (z >= zs.min - 0.05 && z <= [zs.max, top].max + 0.05) } + (zs.empty? ? [] : [zs.min])).uniq.sort, pz, px.(0), 0.60, px.(0) - 3) unless fr.empty?
        nc += @s['frames'][w['id']]['clips'].size
      end
      ids = ws.map { |w| w['name'].upcase }
      vlabel(WX, yf + 0.95, WW, 1, code, "BACKING FRAMES + #{nc} CLIPS #{gname(ws.map { |w| w['id'] })} — FROM THE ROOM, PANELS OUTLINED", "SCALE 1:#{s}")
      bus = ws.reject { |w| @s['frames'][w['id']]['frames'].empty? }.map { |w| w['build_up'] || bu }.uniq
      bnote = bus.map { |b| "frame #{fn(b['frame_t'])}#{b['recess'].to_f > 0 ? " (sunk #{f1(b['recess'])} into the wall - the installer removes the drywall there or fixes on the drywall)" : ''}#{b['recess'].to_f.negative? && b['shims'] ? " standing #{f1(-b['recess'])} off the wall (reserve for the wall curvature: horseshoe shims AS REQUIRED, blue U = typical, A-210)" : ''} + clip gap #{f1(b['clip_gap'])} + panel #{f1(b['panel_t'])} -> panel face #{fn(b['face'])} from the wall" }.join('; ')
      notes(WX, yf + 1.55, WW, [
        "Plywood 3/4\" strips 4\" = 98 (light) and 6\" = 152 (dark) on the wall face; #{bnote}. Schedule A-702, cut list A-703.",
        *ws.flat_map { |w| pnotes("A-2:#{w['id']}") },
        *(glued.empty? ? [] : [["#{glued.join(', ')}: no backing frame - see the panel sheet.", true]]),
        "Dots = #{cl['make']} clips (#{nc} on this sheet): #{frame_holes_txt}, panel #{mfl? ? 'holes' : 'recesses'} D#{f1(cl['hole_d'])} x #{f1(cl['panel_depth'])} by the factory (D-sheets). Detail A-210."
      ].uniq)
    end

    def self.page_panels(code, name, ws)
      ws = [ws] unless ws.is_a?(Array)
      next_page(name); sheet_code(code)
      yf = WY + 5.75
      s = gscale(ws)
      header("SCALE 1:#{s} · DIMENSIONS IN MM · Z FROM #{zfrom == 'TOP OF THE SUBFLOOR' ? 'T.O. SUBFLOOR' : zfrom}")
      each_in_row(ws, yf) do |w, px, pz, k|
        draw_wall(w, px, pz, k); draw_stone(w, px, pz, k); draw_openings(w, px, pz, k, label: false)
        draw_panels(w, px, pz, k); draw_liners(w, px, pz, k); draw_cabinets(w, px, pz, k); draw_tm(w, px, pz, k)
        top = top_of(w)
        ps = panels_of(w['id'])
        next if ps.empty?
        hi = ps.map { |p| p['z1'] }.max; lo_z = ps.map { |p| p['z0'] }.min
        upper = ps.select { |p| p['z1'] > [3000, hi - 1].min }.flat_map { |p| [p['s0'], p['s1']] }.uniq.sort
        lower = ps.select { |p| p['z0'] < [400, lo_z + 1].max }.flat_map { |p| [p['s0'], p['s1']] }.uniq.sort
        hchain(upper, px, pz.(top), 0.30, pz.(top) - 3)
        hchain([upper.first, upper.last], px, pz.(top), 0.60, pz.(top) - 3) if upper.size > 2
        hchain(lower, px, pz.(0), 0.40, pz.(0) + 3) unless lower == upper && ws.size > 1
        s_first = ps.map { |p| p['s0'] }.min
        zl = ps.select { |p| (p['s0'] - s_first).abs < 1 }.flat_map { |p| [p['z0'], p['z1']] }.uniq.sort
        vchain(zl, pz, px.(s_first), 0.60, px.(s_first) - 3)
        lo = ps.select { |p| p['kind'] == 'L' }.min_by { |p| p['s0'] }
        vchain([0, lev['ffl'], lo['z0'], lo['z1']], pz, px.(lo['s0']), 0.45, px.(lo['s0']) - 3) if lo && (lo['s0'] - s_first).abs > 1 && !soffit?(w)
        w['openings'].each do |o|
          col = ps.select { |p| p['s0'] > o['s0'] - 30 && p['s1'] < o['s1'] + 30 }
          next if col.empty? || o['kind'] != 'window'
          x = px.(o['s1'] + 120)
          vchain(col.flat_map { |p| [p['z0'], p['z1']] }.uniq.sort, pz, x, 0.05, x + 3)
        end
        wall_bubbles('A-3', w, px, pz)
      end
      ids = ws.map { |w| w['name'].upcase }
      vlabel(WX, yf + 0.95, WW, 1, code, "PANEL LAYOUT #{gname(ws.map { |w| w['id'] })} — #{ws.any? { |w| soffit?(w) } ? 'FROM THE ROOM / SOFFIT FROM BELOW' : 'FROM THE ROOM'}", "SCALE 1:#{s}")
      notes(WX, yf + 1.55, WW, ws.flat_map { |w| pnotes("A-3:#{w['id']}") }.uniq)
    end

    # ------------------------------------------------------------------ key plan, cover, 3D
    def self.page_cover(skp)
      next_page('COVER', cover: true)
      cover(placeholder: false)
      begin
        v = viewport(skp, sh['scenes']['cover'], 0.965, 2.20, 15.264, 6.65, scale: 1.0 / (sh['cover_scale'] || 50), render: :hybrid); v.render if v.render_needed?
      rescue StandardError => e
        @log << "cover viewport: #{e.class}: #{e.message}"
      end
      text(sh['cover_title'], 0.965, 1.98, @l_sheet, size: 11, font: MONO, c: INK2)
    end

    # A-100: top view drawn from the data - walls, panel zone, openings, wall lengths; no distances between walls
    def self.page_key(code, name, skp = nil)
      next_page(name)
      kp = STYLE['key_plan']; wt = (sh['key_wall_t'] || kp['wall_t']).to_f; fc = bu['face']
      xy = lambda do |w, s_, d|
        (ox, oy), (tx, ty), (nx, ny) = w['plan_wf'] || w['wf']
        [ox + s_ * tx + d * nx, oy + s_ * ty + d * ny]
      end
      kw = @s['walls'].reject { |w| soffit?(w) }   # 2026-10-19 (AP Office): a niche soffit is not a wall in plan
      pts = kw.flat_map { |w| [0, w['L']].product([-wt - 1400, fc + 1400]).map { |s_, d| xy.(w, s_, d) } }
      x0, x1 = pts.map(&:first).minmax; y0, y1 = pts.map(&:last).minmax
      img = @s['files'] && @s['files']['key_plan'] && File.join(@data_dir, @s['files']['key_plan'])
      img = nil unless img && File.exist?(img)
      aw = img ? WW * 0.62 : WW   # the architect's plan, if any, as a reference inset on the right
      sc = [kp['scale'], 50, 75, 100].find { |s| (x1 - x0) / s * MM <= aw + 0.01 && (y1 - y0) / s * MM <= WH - LABEL_H - 0.6 } || 100
      k = MM / sc
      header("SCALE 1:#{sc} · DIMENSIONS IN MM"); sheet_code(code)
      ox = WX + aw / 2 - (x1 - x0) * k / 2; oy = WY + (WH - LABEL_H - 1.2) / 2 - (y1 - y0) * k / 2
      pp = ->(x, y) { [ox + (x - x0) * k, oy + (y1 - y) * k] }
      q = ->(w, s_, d) { pp.(*xy.(w, s_, d)) }
      quad = ->(w, a, b, d0, d1) { [q.(w, a, d0), q.(w, b, d0), q.(w, b, d1), q.(w, a, d1)] }
      # 2026-12-14 (AP Main Kitchen v1.3, Andriy: "the key plan must be the model"): sheets.scenes.key = a top view
      # scene (parallel, section plane on) whose camera target is sheets.key_cam = the centre of this sheet's extent;
      # the model view replaces the drawn wall / opening / panel slabs, dimensions and labels stay drawn on top
      kvp = nil
      if skp && sh['scenes'] && sh['scenes']['key'] && sh['key_cam']
        cx = (x0 + x1) / 2.0; cy = (y0 + y1) / 2.0; kc = sh['key_cam'].map(&:to_f)
        @log << "key plan: key_cam #{kc.inspect} vs extent centre #{[cx.round(1), cy.round(1)].inspect}" if (kc[0] - cx).abs > 1 || (kc[1] - cy).abs > 1
        begin
          # clip to the walls + 600 (not the 1400 label margin): beyond that the model shows its background colour
          cp = kw.flat_map { |w| [0, w['L']].product([-wt - 600, fc + 600]).map { |s_, d| xy.(w, s_, d) } }
          ca, cb = cp.map(&:first).minmax; cc, cd = cp.map(&:last).minmax
          kvp = cropped(skp, sh['scenes']['key'], kc, [(ca + cb) / 2.0, (cc + cd) / 2.0, kc[2]], pt2(*pp.((ca + cb) / 2.0, (cc + cd) / 2.0)),
                        (cb - ca) * k, (cd - cc) * k, 1.0 / sc, PLAN)
        rescue StandardError => e
          @log << "key plan viewport #{sh['scenes']['key']}: #{e.class}: #{e.message} - drawn from the data instead"
          kvp = nil
        end
      end
      # 2026-10-19 (AP Office): sheets.key_outline = the existing walls as ONE plan polygon (world mm: every surveyed face with the
      # wall wt behind it, niches as pockets) - drawn instead of one slab per wall, which overlapped at the niches
      ko = sh['key_outline']
      poly(ko.map { |x, y| pp.(x.to_f, y.to_f) }, @l_sheet, stroke: INK, sw: 0.5, fill: STC['wall_plan']) if ko && !kvp
      kw.each do |w|
        poly(quad.(w, 0, w['L'], -wt, 0), @l_sheet, stroke: INK, sw: 0.5, fill: STC['wall_plan']) unless ko || kvp
        w['openings'].each do |o|
          next if kvp
          next if ko && o['kind'] == 'niche'   # the pocket is already in the outline
          poly(quad.(w, o['s0'], o['s1'], -wt, 0), @l_sheet, stroke: INK, sw: 0.35, fill: o['kind'] == 'window' ? GLASS : [255, 255, 255])
        end
        wfc = (w['build_up'] || bu)['face'].to_f
        panels_of(w['id']).select { |p| !kvp && (p['z0'] < 400 || w['kind'] == 'wall' && p['z0'] < 1100) }.each do |p|
          poly(quad.(w, p['s0'], p['s1'], wfc - bu['panel_t'].to_f, wfc), @l_sheet, stroke: INK2, sw: 0.25, fill: PAN_FILL)
        end
        next if w['kind'] && w['kind'] != 'wall'   # 2026-10-19 (AP Office): niche linings drawn, not dimensioned / labelled
        a = pt2(*q.(w, 0, -wt)); b = pt2(*q.(w, w['L'], -wt)); t = pt2(*q.(w, w['L'] / 2, -5000))
        xs = ([0, w['L']] + w['openings'].flat_map { |o| [o['s0'], o['s1']] }).uniq.sort
        xs.each_cons(2) { |s0, s1| pdim(pt2(*q.(w, s0, -wt)), pt2(*q.(w, s1, -wt)), 0.22, t, f1(s1 - s0)) } if xs.size > 2
        pdim(a, b, xs.size > 2 ? 0.50 : 0.25, t, f1(w['L']))
        no = @wall_no[w['id']]
        side = (sh['key_label_side'] || {})[w['id']] == 'behind' ? -wt - 1150 : fc + kp['label_offset']   # room side, or behind the wall past its dimensions
        lx, ly = q.(w, w['L'] / 2, side)
        # over a model viewport the labels go on a layer made AFTER 'Views' (later layer = on top); on 'Sheet' the viewport hid them
        ll = kvp ? (@l_ov ||= @doc.layers.add('Labels over views', false)) : @l_sheet
        text(w['id'].upcase, lx, ly - 0.10, ll, size: 10, font: SANS_MED, c: RED, align: :center)
        text(@sheet_of[w['id']], lx, ly + 0.08, ll, size: 6, font: MONO, c: INK2, align: :center)
      end
      if img
        asp = (@s['files']['key_plan_aspect'] || 1.0).to_f
        iw = WW - aw - GUT; ih = [iw / asp, WH - LABEL_H - 1.4].min; iw = ih * asp
        add(Layout::Image.new(img, Geom::Bounds2d.new(WX + WW - iw, WY, iw, ih)), @l_sheet)
        text("REFERENCE - ARCHITECT'S PLAN, NTS, NOTHING MEASURED FROM IT", WX + WW - iw, WY + ih + 0.08, @l_sheet, size: 6.5, font: MONO, c: INK2)
      end
      vlabel(WX, WY + WH - LABEL_H, WW, 1, code, 'KEY PLAN — WALLS, PANEL ZONE, WALL LENGTHS', "SCALE 1:#{sc}")
      ktxt = kvp ? "Top view of the model, section at #{sh['key_section'] || 'the plan cut'}. Wall lengths along the wall face (survey). Red = wall name as on the sheets, below it the sheet numbers. " :
                   "Wall lengths along the wall face (survey). Grey = existing wall #{f1(wt)}, light band = panels #{f1(fc)} from the wall face, " \
                   'blue = windows, white = doors, openings and niches. Red = wall name as on the sheets, below it the sheet numbers. '
      box_text(ktxt + pnotes('A-100').map(&:first).join(' '),
               WX, WY + WH - LABEL_H - 0.55, WW, 0.4, @l_sheet, size: 8, c: INK2)
    end

    def self.page_3d(skp, code, name)
      next_page(name); header('NOT TO SCALE'); sheet_code(code)
      ch = (WH - GUT) / 2; h = ch - LABEL_H - 0.12
      [[sh['scenes']['iso'], sh['iso_title'] || 'FINISHED PANELS'], [sh['scenes']['iso_frames'], 'BACKING FRAMES + CLIPS (PANELS HIDDEN)']].each_with_index do |(sc, t), i|
        y = WY + i * (ch + GUT)
        begin
          v = viewport(skp, sc, WX, y, WW, h, scale: 1.0 / (sh['iso_scale'] || 75), render: :hybrid); v.render if v.render_needed?
        rescue StandardError => e
          @log << "3D viewport #{sc}: #{e.class}: #{e.message}"
        end
        vlabel(WX, y + ch - LABEL_H, WW, i + 1, code, "3D — #{t}", 'NTS')
      end
    end

    # ------------------------------------------------------------------ G-001 / G-002
    def self.page_g001(code, name, idx)
      next_page(name); header('NOT TO SCALE'); sheet_code(code)
      w = (WW - GUT) / 2; x2 = WX + w + GUT
      label('SHEET INDEX', WX, WY, @l_sheet)
      y = WY + 0.22; line(WX, y, WX + w, y, @l_sheet, w: 1.0)
      rh = [0.175, (WH - 0.4) / idx.size].min
      idx.each_with_index do |(c, n), i|
        text("#{i + 1} / #{idx.size}", WX, y + 0.03, @l_sheet, size: 6.5, font: MONO)
        text(c, WX + 0.65, y + 0.03, @l_sheet, size: 6.5, font: MONO, c: INK2)
        text(n, WX + 1.35, y + 0.03, @l_sheet, size: 6.5)
        text(sh['tags']['Revision'], WX + w, y + 0.03, @l_sheet, size: 6.5, font: MONO, c: INK2, align: :right)
        y += rh; line(WX, y, WX + w, y, @l_sheet, w: 0.25, c: ROWLINE)
      end
      y = WY
      label('LEGEND', x2, y, @l_sheet); y += 0.22; line(x2, y, x2 + w, y, @l_sheet, w: 1.0); y += 0.10
      bub(pt2(x2 + 0.2, y + 0.15), 'Q1'); text('Open question - see G-002 (red = open / TBD)', x2 + 0.6, y + 0.08, @l_sheet, size: 8); y += 0.38
      bub(pt2(x2 + 0.2, y + 0.15), all_frames.first['id'], red: false, d: 0.32, size: 6); text('Backing frame number (A-20x, A-702)', x2 + 0.6, y + 0.08, @l_sheet, size: 8); y += 0.38
      text(@s['panels'].first['id'], x2 + 0.2, y + 0.05, @l_sheet, size: 8, font: MONO, c: RED, align: :center); text('Panel number (A-30x, A-701, D-sheets)', x2 + 0.6, y + 0.08, @l_sheet, size: 8); y += 0.32
      rect(x2 + 0.08, y + 0.04, 0.25, 0.18, @l_sheet, stroke: STC['frame_line'], sw: 0.3, fill: WOOD6); text('Frame strip 6" = 152 (light 4" = 98)', x2 + 0.6, y + 0.06, @l_sheet, size: 8); y += 0.30
      circle(x2 + 0.2, y + 0.13, 0.08, @l_sheet, sw: 0.5); text(mfl? ? "Clip #{cl['make']}: male D#{f1(cl['male_d'])} on the frame / hole D#{f1(cl['hole_d'])} (D-sheets, red)" : "Clip #{cl['make']} (frames) / recess D#{f1(cl['hole_d'])} (D-sheets, red)", x2 + 0.6, y + 0.06, @l_sheet, size: 8); y += 0.30
      if shims?
        sx = x2 + 0.2; sy = y + 0.13
        poly([[sx - 0.045, sy + 0.065], [sx + 0.045, sy + 0.065], [sx + 0.045, sy - 0.065], [sx + 0.018, sy - 0.065], [sx + 0.018, sy + 0.04], [sx - 0.018, sy + 0.04], [sx - 0.018, sy - 0.065], [sx - 0.045, sy - 0.065]],
             @l_sheet, stroke: [40, 90, 200], sw: 0.3, fill: [150, 180, 235])
        text("Horseshoe shim, typical - AS REQUIRED (A-20x, A-210)", x2 + 0.6, y + 0.06, @l_sheet, size: 8); y += 0.30
      end
      ops = @s['walls'].flat_map { |x| x['openings'] }
      if @s['panels'].any? { |p| !p['rebates'].empty? }
        rect(x2 + 0.08, y + 0.04, 0.25, 0.18, @l_sheet, stroke: MINOR, sw: 0.25, fill: [222, 222, 222]); text("Rear #{f1(bu['rebate'])} rebate at a door frame (back view, D-sheets)", x2 + 0.6, y + 0.06, @l_sheet, size: 8); y += 0.30
      end
      if ops.any? { |o| o['kind'] == 'window' }
        rect(x2 + 0.08, y + 0.04, 0.25, 0.18, @l_sheet, stroke: MINOR, sw: 0.25, fill: GLASS); text('Window opening', x2 + 0.6, y + 0.06, @l_sheet, size: 8); y += 0.30
      end
      if ops.any? { |o| %w[closet niche].include?(o['kind']) }
        rect(x2 + 0.08, y + 0.04, 0.25, 0.18, @l_sheet, stroke: MINOR, sw: 0.25, fill: NICHEF); text(sh['legend_niche'] || 'Niche / closet (reference)', x2 + 0.6, y + 0.06, @l_sheet, size: 8); y += 0.30
      end
      if (@s['stone'] || {}).values.any? { |v| !v.empty? }
        rect(x2 + 0.08, y + 0.04, 0.25, 0.18, @l_sheet, stroke: MINOR, sw: 0.4, fill: STONE); text('Stone plinth - by others (reference)', x2 + 0.6, y + 0.06, @l_sheet, size: 8); y += 0.30
      end
      if ops.any? { |o| o['liner'] } || @s['liner']
        rect(x2 + 0.08, y + 0.04, 0.06, 0.18, @l_sheet, stroke: INK, sw: 0.4, fill: LINERF)
        poly([[x2 + 0.14, y + 0.22], [x2 + 0.14, y + 0.04], [x2 + 0.33, y + 0.04]], @l_sheet, stroke: INK2, sw: 0.25, dash: true)
        text('L-liner MDF 6: leg (strip) + flange behind the panel (dashed)', x2 + 0.6, y + 0.06, @l_sheet, size: 8); y += 0.30
      end
      unless (@s['doors'] || []).empty?
        rect(x2 + 0.08, y + 0.04, 0.25, 0.18, @l_sheet, stroke: INK, sw: 0.5, fill: CLADF); text("#{@s['doors'].all? { |d| d['profile'] == 'tm_pull' } ? 'Door leaf (TM, flush with the panels)' : 'Door cladding'}; swing on elevation - base on the hinges, apex at the handle", x2 + 0.6, y + 0.06, @l_sheet, size: 8); y += 0.30
      end
      y += 0.12
      label('GENERAL NOTES', x2, y, @l_sheet); y += 0.22
      line(x2, y, x2 + w, y, @l_sheet, w: 1.0); y += 0.10
      (sh['notes']['G-001'] || []).each_with_index do |(n, red), i|
        c = red ? RED : INK
        text("#{i + 1}.", x2, y, @l_sheet, size: 7.5, font: MONO, c: c)
        lines = (n.size / 82.0).ceil
        box_text(n, x2 + 0.28, y, w - 0.28, 0.15 * lines + 0.08, @l_sheet, size: 7.5, c: c)
        y += 0.15 * lines + 0.10
      end
    end

    def self.page_g002(code, name)
      next_page(name); header((sh['tags']['Status'] || 'FOR REVIEW').upcase); sheet_code(code)
      cols = [['NO.', 0.45], ['SHEET', 1.05], ['TO', 0.65], ['QUESTION', 6.7], ['ANSWER (FACTORY / SITE)', 3.0], ['DATE', 0.6]]
      ws, xs = cols_x(WX, WW, cols)
      y = WY
      cols.each_with_index { |(h, _), i| text(h, xs[i] + 0.04, y + 0.02, @l_sheet, size: 7, font: MONO, c: HEAD) }
      y += 0.22; line(WX, y, WX + WW, y, @l_sheet, w: 1.0)
      # 2026-10-20 (AP Master Bedroom, 14 questions ran past the sheet frame): row heights from the line count, tightened
      # until the table + the note fit the drawing area; 'TO' wraps ('TM / Client' ran into the question)
      rows = sh['questions'].map { |r| (r[3].size / 112.0).ceil }
      room = WH - 0.22 - 0.55
      lh, pad, mn = [[0.145, 0.14, 0.36], [0.135, 0.10, 0.32], [0.125, 0.07, 0.28], [0.118, 0.05, 0.26]].find do |a, b, c|
        rows.sum { |n| [a * n + b, c].max } <= room
      end || [0.118, 0.05, 0.26]
      sh['questions'].each_with_index do |(no, shc, to, q), i|
        rh = [lh * rows[i] + pad, mn].max
        text(no, xs[0] + 0.04, y + 0.05, @l_sheet, size: 8, font: MONO, c: RED)
        box_text(shc, xs[1] + 0.04, y + 0.05, ws[1] - 0.08, rh - 0.06, @l_sheet, size: 6.5, font: MONO, c: INK2)
        box_text(to.sub(' / ', "/\n"), xs[2] + 0.04, y + 0.05, ws[2] - 0.06, rh - 0.06, @l_sheet, size: 6.5, font: MONO)
        box_text(q, xs[3] + 0.04, y + 0.05, ws[3] - 0.10, rh - 0.05, @l_sheet, size: 7, c: RED)
        y += rh
        line(WX, y, WX + WW, y, @l_sheet, w: 0.5, c: ROWLINE)
      end
      [xs[4], xs[5]].each { |x| line(x, WY + 0.22, x, y, @l_sheet, w: 0.5, c: ROWLINE) }
      box_text(sh['questions_note'], WX, y + 0.15, WW, 0.5, @l_sheet, size: 8, c: INK2)
    end

    # ------------------------------------------------------------------ A-210 clip detail + order
    def self.page_clips(code, name)
      return page_clips_mfl(code, name) if mfl?
      next_page(name); header('SCALE 2:1 · DIMENSIONS IN MM'); sheet_code(code)
      k = 2.0 * MM
      dx0 = WX + 0.9; dyc = WY + 2.6
      xf = ->(mm) { dx0 + (mm + 16) * k }
      yf = ->(mm) { dyc - mm * k }
      fr = lambda do |x0, x1, y0, y1, fill, sw: 0.5, dash: false|
        rect(xf.(x0), yf.(y1), (x1 - x0) * k, (y1 - y0) * k, @l_sheet, stroke: INK, sw: sw, fill: fill, dash: dash)
      end
      gap = bu['clip_gap'].to_f; pt = bu['panel_t'].to_f; ft = bu['frame_t'].to_f
      pd = cl['panel_depth'].to_f; fd = cl['frame_depth'].to_f; hr = cl['hole_d'] / 2.0
      fr.(-16, 0, -13, 13, [214, 214, 214])
      fr.(0, ft, -13, 13, [236, 226, 204])
      fr.(ft + gap, ft + gap + pt, -13, 13, [246, 246, 242])
      fr.(ft - fd, ft, -hr, hr, [255, 255, 255], dash: true)
      fr.(ft + gap, ft + gap + pd, -hr, hr, [255, 255, 255], dash: true)
      fr.(11.4, ft, -12.25, 12.25, [70, 70, 72], sw: 0.25)
      fr.(ft + gap, ft + gap + 7.1, -12, 12, [120, 120, 124], sw: 0.25)
      fr.(ft, ft + gap, -6, 6, [95, 95, 98], sw: 0.25)
      far = pt2(xf.(80), yf.(0)); top = pt2(xf.(20), yf.(80)); bot = pt2(xf.(20), yf.(-80)); dt = 13
      pdim(pt2(xf.(0), yf.(dt)), pt2(xf.(ft), yf.(dt)), 0.22, top, f1(ft))
      pdim(pt2(xf.(ft), yf.(dt)), pt2(xf.(ft + gap), yf.(dt)), 0.42, top, f1(gap))
      pdim(pt2(xf.(ft + gap), yf.(dt)), pt2(xf.(ft + gap + pt), yf.(dt)), 0.22, top, f1(pt))
      pdim(pt2(xf.(0), yf.(dt)), pt2(xf.(ft + gap + pt), yf.(dt)), 0.70, top, fn(bu['face']))
      pdim(pt2(xf.(ft - fd), yf.(-hr)), pt2(xf.(ft), yf.(-hr)), 0.30, bot, f1(fd))
      pdim(pt2(xf.(ft + gap), yf.(-hr)), pt2(xf.(ft + gap + pd), yf.(-hr)), 0.30, bot, f1(pd))
      pdim(pt2(xf.(ft + gap + pt), yf.(-hr)), pt2(xf.(ft + gap + pt), yf.(hr)), 0.30, far, "D#{f1(cl['hole_d'])}")
      [['WALL', -8, 11], ["FRAME S #{f1(ft)}", ft / 2, 11], ["PANEL P #{f1(pt)}", ft + gap + pt / 2, 11]].each do |t, xm, ym|
        text(t, xf.(xm), yf.(ym) - 0.02, @l_sheet, size: 6, font: MONO, align: :center)
      end
      text('ROOM →', xf.(ft + gap + pt) + 0.15, yf.(0) - 0.06, @l_sheet, size: 7, font: MONO, c: INK2)
      vlabel(WX, WY + 4.9, 6.0, 1, code, "CLIP DETAIL — #{cl['mount'].upcase} MOUNT", 'SCALE 2:1')
      # clips per wall
      yy = WY + 5.6
      cols = [['WALL', 1.0], ['CLIPS', 0.8], ['FRAMES', 0.8], ['PANELS WITH CLIPS', 1.5], ['NOT ON A FRAME', 1.3]]
      rows = @s['walls'].map do |w|
        c = @s['frames'][w['id']]['clips']
        [w['id'], c.size.to_s, @s['frames'][w['id']]['frames'].size.to_s, c.map { |x| x['panel'] }.uniq.size.to_s, c.count { |x| !x['ok'] }.to_s]
      end
      n = all_clips.size
      rows << ['TOTAL', n.to_s, all_frames.size.to_s, all_clips.map { |x| x['panel'] }.uniq.size.to_s, all_clips.count { |x| !x['ok'] }.to_s]
      tx0 = WX + 6.45; tw = WX + WW - tx0
      # 2026-10-19 (AP Office, 14 walls): a long per-wall table goes to the right column under the catalogue data
      if rows.size > 10
        table(tx0, WY + 0.27 + 8 * 0.30 + 0.45, tw, cols, rows, row_h: 0.22)
      else
        table(WX, yy, 6.0, cols, rows, row_h: 0.25)
      end
      label("#{cl['make'].upcase} - CATALOGUE DATA AND ORDER", tx0, WY, @l_sheet)
      line(tx0, WY + 0.17, tx0 + tw, WY + 0.17, @l_sheet, w: 1.0)
      order = ((n * (1 + FASTMOUNT['spare'])) / 5.0).ceil * 5
      boxes = (order / FASTMOUNT['box'].to_f).ceil
      [['Female clip', 'in frame S: D24.5 body, flange D28, height 7.6, screw VL-SS3'], ['Male clip', 'in panel back: D24 body, height 7.1'],
       ['Recess mount', "holes D#{f1(cl['hole_d'])}: #{f1(fd)} deep (female, frame) / #{f1(pd)} deep (male, panel), gap #{f1(gap)}"],
       ['Pull-out', "#{FASTMOUNT['Pull-out kg']} kg (22 lbs) per clip"],
       ['Placement', "on the frame members, clip centre >= #{f1(cl['edge'])} mm from the panel edge"],
       ['Drilling', 'panel recesses: factory per the D-sheets (BACK VIEW); frame holes: UCON CNC'],
       ['Quantity', "#{n} clips on #{@s['walls'].size} walls, all on a frame member"],
       ['Order', "#{order} sets (#{n} + 10%, to the next 5) -> #{boxes} boxes x #{FASTMOUNT['box']} = #{boxes * FASTMOUNT['box']} sets, Sugatsune US, item VL-03H"]].each_with_index do |(a, b), i|
        y = WY + 0.27 + i * 0.30
        text(a, tx0, y, @l_sheet, size: 7.5, font: MONO, c: INK2)
        box_text(b, tx0 + 1.25, y, tw - 1.25, 0.28, @l_sheet, size: 7.5)
        line(tx0, y + 0.25, tx0 + tw, y + 0.25, @l_sheet, w: 0.5, c: ROWLINE)
      end
      text('Clip shapes on the detail are schematic - dimensions per Fastmount catalogue 2023, p. 6.', tx0, WY + 0.27 + 8 * 0.30 + 0.05, @l_sheet, size: 7, c: INK2)
    end

    # 2026-11-17 (AP ML Foyer v2.4, Andriy): A-210 for the Wurth Minifitlock COLPO - two build-ups to the same panel face:
    # OPTION A horseshoe shims under the frame in the 1.3 wall reserve (drawn in the model / A-20x), OPTION B the frame on
    # the wall and Wurth spacers under the male; the horseshoe shim 1:1; catalogue data and order. Shapes schematic.
    def self.page_clips_mfl(code, name)
      next_page(name); header('SCALE 3:2 / 1:1 · DIMENSIONS IN MM'); sheet_code(code)
      k = 1.5 * MM
      ft = bu['frame_t'].to_f; gap = bu['clip_gap'].to_f; pt = bu['panel_t'].to_f; rv = -bu['recess'].to_f
      hd = cl['hole_d'].to_f; hr = hd / 2; pd = cl['panel_depth'].to_f; md = (cl['male_d'] || 40).to_f; mr = md / 2
      mt = (cl['male_t'] || gap).to_f; sm = bu['shims'] || {}
      blue = [40, 90, 200]; lblue = [150, 180, 235]
      hy = 24.0; dyc = WY + 0.95 + hy * k
      detail = lambda do |dx0, opt|
        xf = ->(mm) { dx0 + (mm + 12) * k }
        yf = ->(mm) { dyc - mm * k }
        fr = lambda do |x0, x1, y0, y1, fill, sw: 0.5, dash: false, st: INK|
          rect(xf.(x0), yf.(y1), (x1 - x0) * k, (y1 - y0) * k, @l_sheet, stroke: st, sw: sw, fill: fill, dash: dash)
        end
        f0 = opt == :a ? rv : 0.0
        mb = ft + rv; pb = mb + gap; face = pb + pt
        fr.(-12, 0, -hy, hy, [214, 214, 214])
        fr.(f0, f0 + ft, -hy, hy, [236, 226, 204])
        if opt == :a
          fr.(0, rv, -hy + 3, hy - 3, lblue, sw: 0.3, st: blue)
        else
          fr.(ft, mb, -mr, mr, lblue, sw: 0.3, st: blue)
        end
        fr.(pb, face, -hy, hy, [246, 246, 242])
        fr.(pb, pb + pd, -hr, hr, [255, 255, 255], dash: true)
        fr.(pb, pb + pd, -hr, -hr + 2.5, [120, 120, 124], sw: 0.25)
        fr.(pb, pb + pd, hr - 2.5, hr, [120, 120, 124], sw: 0.25)
        fr.(mb, mb + mt, -mr, mr, [70, 70, 72], sw: 0.25)
        fr.(mb + mt, mb + 10, -11, 11, [95, 95, 98], sw: 0.25)
        fr.(f0 + 4, mb + mt, 13.25, 16.75, nil, sw: 0.3, dash: true)
        top = pt2(xf.(20), yf.(90)); dt = hy
        if opt == :a
          pdim(pt2(xf.(0), yf.(dt)), pt2(xf.(rv), yf.(dt)), 0.42, top, fn(rv))
          pdim(pt2(xf.(rv), yf.(dt)), pt2(xf.(mb), yf.(dt)), 0.22, top, fn(ft))
        else
          pdim(pt2(xf.(0), yf.(dt)), pt2(xf.(ft), yf.(dt)), 0.22, top, fn(ft))
          pdim(pt2(xf.(ft), yf.(dt)), pt2(xf.(mb), yf.(dt)), 0.42, top, fn(rv))
        end
        pdim(pt2(xf.(mb), yf.(dt)), pt2(xf.(pb), yf.(dt)), opt == :a ? 0.42 : 0.30, top, fn(gap))
        pdim(pt2(xf.(pb), yf.(dt)), pt2(xf.(face), yf.(dt)), 0.22, top, fn(pt))
        pdim(pt2(xf.(0), yf.(dt)), pt2(xf.(face), yf.(dt)), 0.66, top, fn(bu['face']))
        pdim(pt2(xf.(pb), yf.(-hr)), pt2(xf.(pb + pd), yf.(-hr)), 0.22, pt2(xf.(30), yf.(-90)), fn(pd))
        pdim(pt2(xf.(face), yf.(-hr)), pt2(xf.(face), yf.(hr)), 0.22, pt2(xf.(90), yf.(0)), "D#{fn(hd)}")
        lab = opt == :a ? [['WALL', -6], ['SHIM', rv / 2], ["FRAME #{fn(ft)}", f0 + ft / 2], ["PANEL #{fn(pt)}", pb + pt / 2]] :
                          [['WALL', -6], ["FRAME #{fn(ft)}", ft / 2], ['SPACER', ft + rv / 2], ["PANEL #{fn(pt)}", pb + pt / 2]]
        lab.each_with_index { |(t, xm), i| text(t, xf.(xm), yf.(-hy) + 0.06 + (t == 'SHIM' || t == 'SPACER' ? 0.14 : 0), @l_sheet, size: 6, font: MONO, align: :center, c: t == 'SHIM' || t == 'SPACER' ? blue : INK) }
        text('ROOM →', xf.(face) + 0.38, yf.(0) - 0.06, @l_sheet, size: 7, font: MONO, c: INK2)
        ty = yf.(-hy) + 0.36
        (opt == :a ? ["Frame #{fn(rv)} off the wall: shims under the frame at the", 'screws, AS REQUIRED where the wall falls away.', 'As drawn in the model and on A-201 / A-202.'] :
                     ['Frame on the wall; the reserve is taken under', "each male with Würth spacers 1 / 2 / 3 / 5 mm.", 'Same panel face; per clip, not per frame.']).each_with_index do |t, i|
          text(t, dx0 + 0.05, ty + i * 0.13, @l_sheet, size: 7, c: INK2)
        end
      end
      detail.(WX + 0.15, :a)
      detail.(WX + 4.45, :b)
      lw = 4.1; ly = WY + 4.62
      vlabel(WX, ly, lw, 1, code, 'OPTION A — SHIMS', 'SCALE 3:2')
      vlabel(WX + 4.3, ly, lw, 2, code, 'OPTION B — SPACERS', 'SCALE 3:2')
      # horseshoe shim, plan 1:1
      k1 = MM; w = (sm['w'] || 33).to_f; h = (sm['h'] || 50).to_f; sw_ = (sm['slot_w'] || 14).to_f; sl = (sm['slot_h'] || 40).to_f
      cx = WX + 10.25; y0 = WY + 0.55
      sx = ->(mm) { cx + mm * k1 }; sy = ->(mm) { y0 + mm * k1 }
      poly([[sx.(-w / 2), sy.(0)], [sx.(-sw_ / 2), sy.(0)], [sx.(-sw_ / 2), sy.(sl)], [sx.(sw_ / 2), sy.(sl)], [sx.(sw_ / 2), sy.(0)], [sx.(w / 2), sy.(0)],
            [sx.(w / 2), sy.(h)], [sx.(-w / 2), sy.(h)]], @l_sheet, stroke: blue, sw: 0.5, fill: lblue)
      pdim(pt2(sx.(-w / 2), sy.(h)), pt2(sx.(w / 2), sy.(h)), 0.25, pt2(cx, sy.(h) + 1), fn(w))
      pdim(pt2(sx.(w / 2), sy.(0)), pt2(sx.(w / 2), sy.(h)), 0.30, pt2(sx.(w / 2) + 1, sy.(h / 2)), fn(h))
      pdim(pt2(sx.(-sw_ / 2), sy.(0)), pt2(sx.(sw_ / 2), sy.(0)), 0.22, pt2(cx, sy.(0) - 1), "#{fn(sw_)} SLOT")
      pdim(pt2(sx.(-w / 2), sy.(0)), pt2(sx.(-w / 2), sy.(sl)), 0.30, pt2(sx.(-w / 2) - 1, sy.(sl / 2)), fn(sl))
      cols = [['SHIM', 0.9], ['MM', 0.6], ['COLOUR', 0.9]]
      rows = [['1/16"', '1.6', 'blue'], ['1/8"', '3.2', 'red'], ['3/16"', '4.8', 'yellow'], ['1/4"', '6.4', 'black']]
      table(WX + 8.75, WY + 2.95, 3.0, cols, rows, row_h: 0.20, size: 6.5)
      text('Amazon B0BGL1RH5F (SZSYD, 400 pcs) or equal', WX + 8.75, WY + 4.22, @l_sheet, size: 6.5, c: INK2)
      vlabel(WX + 8.6, ly, WW - 8.6, 3, code, 'HORSESHOE SHIM — PLAN', 'SCALE 1:1')
      # clips per wall
      yy = ly + 0.65
      cols = [['WALL', 1.0], ['CLIPS', 0.8], ['FRAMES', 0.8], ['PANELS WITH CLIPS', 1.5], ['NOT ON A FRAME', 1.3]]
      rows = @s['walls'].map do |wl|
        c = @s['frames'][wl['id']]['clips']
        [wl['id'], c.size.to_s, @s['frames'][wl['id']]['frames'].size.to_s, c.map { |x| x['panel'] }.uniq.size.to_s, c.count { |x| !x['ok'] }.to_s]
      end
      n = all_clips.size
      rows << ['TOTAL', n.to_s, all_frames.size.to_s, all_clips.map { |x| x['panel'] }.uniq.size.to_s, all_clips.count { |x| !x['ok'] }.to_s]
      y2 = table(WX, yy, 5.6, cols, rows, row_h: 0.22)
      box_text("WALL RESERVE #{fn(rv)}: the frame face is set to one plane #{fn(rv + ft)} from the surveyed wall face; the #{fn(rv)} between the wall and the frame " \
               "takes the wall's curvature. The thinnest shim (1.6) is thicker than the reserve - shims go only where the wall falls away, stacked to the plane " \
               '(A-201 / A-202 show TYPICAL positions). Where the wall stands proud, the frame is planed / the reserve is used up.',
               WX, [y2, yy + 1.1].max + 0.1, 5.6, 0.8, @l_sheet, size: 7.5, c: INK2)
      # catalogue data and order
      tx0 = WX + 6.0; tw = WX + WW - tx0
      label("#{cl['make'].upcase} - DATA AND ORDER", tx0, yy - 0.02, @l_sheet)
      line(tx0, yy + 0.15, tx0 + tw, yy + 0.15, @l_sheet, w: 1.0)
      order = ((n * 1.10) / 5.0).ceil * 5
      [['Female', "ring D#{fn(hd)} (Würth 9501 016 970) in a hole D#{fn(hd)} x #{fn(pd)} in the panel back - drilled by TM per the D-sheets / CSV"],
       ['Male', "plate D#{fn(md)} x #{fn(mt)}, 3 screws D3.5 at 120° on the frame face - UCON. HARD 120 N (0683 245 022)"],
       ['Build-up', "#{fn(rv)} reserve + #{fn(ft)} frame + #{fn(gap)} male plate + #{fn(pt)} panel = face #{fn(bu['face'])} (door jambs unchanged)"],
       ['Adjust', 'Würth spacers 1 / 2 / 3 / 5 mm under the male (0683 245 031..034); clip adjustment up to 3 mm'],
       ['Load', 'pull-out HARD 120 N per clip (Würth); shear (panel weight) not published - asked TM / Würth'],
       ['Placement', "the whole male D#{fn(md)} on one frame member; clip centre >= #{fn(cl['edge'])} from the panel edge (min #{fn(cl['edge_min'])})"],
       ['Frames', 'no holes in the frames: male positions MARKED from the frames CSV (MARK D40), marker 0683 245 030'],
       ['Quantity', "#{n} clips on #{@s['walls'].size} walls, all on a frame member"],
       ['Order', "#{order} sets (#{n} + 10%, to the next 5) + spacers as required"]].each_with_index do |(a, b), i|
        y = yy + 0.22 + i * 0.27
        text(a, tx0, y, @l_sheet, size: 7, font: MONO, c: INK2)
        box_text(b, tx0 + 0.95, y, tw - 0.95, 0.26, @l_sheet, size: 7)
        line(tx0, y + 0.235, tx0 + tw, y + 0.235, @l_sheet, w: 0.5, c: ROWLINE)
      end
      text('Clip shapes schematic - sizes per the Würth Minifitlock data (TM, 11/17/26); stud size not to scale.', tx0, yy + 0.22 + 9 * 0.27 + 0.03, @l_sheet, size: 6.5, c: INK2)
    end

    # ------------------------------------------------------------------ doors
    def self.door(id) = @s['doors'].find { |d| d['id'] == id }
    def self.opening(w, id) = w['openings'].find { |o| o['id'] == id }

    # A-501 / A-503: elevation 1:20 (vector) + plan section 1:10 (scene)
    def self.page_door(skp, code, name, dr)
      @dtf = dr['tf']
      # scales picked by size (Main Kitchen DK1 1:20 / 1:10; ML Foyer OB2, 2219 wide on a 4000 wall, 1:30 / 1:20)
      es = [20, 25, 30, 40].find { |s| top_of(wall(dr['wall'])) / s * MM <= 5.3 } || 40
      ps = [10, 20, 25].find { |s| (dr['open_x'][1] - dr['open_x'][0] + 600) / s * MM <= 6.4 } || 25
      next_page(name); header("SCALE 1:#{es} / 1:#{ps} · DIMENSIONS IN MM"); sheet_code(code)
      w = wall(dr['wall']); o = opening(w, dr['id'])
      ca, cb, cz0, cz1 = o['clad']
      lo = o['s0'] - 300; hi = o['s1'] + 300
      k = MM / es; ox = WX + 0.75; yf = WY + 0.35 + top_of(w) * k
      px = ->(s) { ox + (s - lo) * k }; pz = ->(z) { yf - z * k }
      clip = ->(a, b) { [[a, lo].max, [b, hi].min] }
      # wall, stone, panels (clipped to the window lo..hi), opening, cladding
      ztop = w['ceil'].select { |a, b, _| a < hi && b > lo }.map { |c| c[2] }.max
      rect(px.(lo), pz.(ztop), (hi - lo) * k, ztop * k, @l_sheet, stroke: MINOR, sw: 0.5)
      line(px.(lo) - 0.1, pz.(0), px.(hi) + 0.1, pz.(0), @l_sheet, w: 0.75)
      line(px.(lo) - 0.1, pz.(lev['ffl']), px.(hi) + 0.1, pz.(lev['ffl']), @l_sheet, w: 0.5, dash: true)
      (@s['stone'][w['id']] || []).each do |a, b|
        a, b = clip.(a, b); next if b <= a
        rect(px.(a), pz.(lev['stone_top']), (b - a) * k, (lev['stone_top'] - lev['ffl']) * k, @l_sheet, stroke: MINOR, sw: 0.4, fill: STONE)
      end
      near = panels_of(w['id']).select { |p| p['s1'] > lo && p['s0'] < hi }
      near.each do |p|
        a, b = clip.(p['s0'], p['s1'])
        rect(px.(a), pz.(p['z1']), (b - a) * k, (p['z1'] - p['z0']) * k, @l_sheet, stroke: INK, sw: 0.75, fill: PAN_FILL)
        text(p['id'], px.((a + b) / 2), pz.((p['z0'] + p['z1']) / 2), @l_sheet, size: 7, font: MONO, c: RED, align: :center)
      end
      cm = (ca + cb) / 2.0; jn = dr['leaf_joint'].to_f / 2
      leaves = dr['leaves'].to_i == 2 ? [[ca, cm - jn, ca], [cm + jn, cb, cb]] : [[ca, cb, dr['hinge'] == 'right' ? cb : ca]]
      leaves.each do |a, b, hs|
        rect(px.(a), pz.(cz1), (b - a) * k, (cz1 - cz0) * k, @l_sheet, stroke: INK, sw: 0.75, fill: CLADF)
        sl = hs == a ? b : a
        # swing (Andriy 2026-10-17, one rule with the cabinet engine, docs/Drawing_Spec_v0.1.md - the European reading
        # TM / Cesar use): the BASE of the V on the hinge edge, the APEX at the handle edge, mid-height; HINGES written
        # at the hinge edge so a US reader cannot take it the other way
        line(px.(sl), pz.((cz0 + cz1) / 2), px.(hs), pz.(cz1), @l_sheet, w: 0.5, dash: true)
        line(px.(sl), pz.((cz0 + cz1) / 2), px.(hs), pz.(cz0), @l_sheet, w: 0.5, dash: true)
        text('HINGES', px.(hs) + (hs == a ? 0.05 : -0.05), pz.((cz0 + cz1) / 2) - 0.03, @l_sheet, size: 6, font: MONO, c: INK2, align: hs == a ? :left : :right)
        text("#{f1(b - a)}", px.((a + b) / 2), pz.(1700), @l_sheet, size: 6.5, font: MONO, c: INK2, align: :center)
      end
      pull = dr['profile'] == 'tm_pull'   # AP SAFE / AV 2026-10-17: veneered TM leaf flush with the panels, no cladding
      text(pull ? "#{dr['id']} LEAF (TM)" : "#{dr['id']} CLADDING#{leaves.size > 1 ? 'S' : ''}", px.(cm), pz.(1900), @l_sheet, size: 7, font: MONO, c: INK2, align: :center)
      # chains: top = panel edges + cladding, bottom = opening, left = levels, right = opening height
      lp = near.select { |p| p['s1'] <= ca + 1 && p['z0'] < 1000 }.map { |p| p['s1'] }.max
      rp = near.select { |p| p['s0'] >= cb - 1 && p['z0'] < 1000 }.map { |p| p['s0'] }.min
      # 2026-10-20 (AP Master Bedroom D01 in the stone wall): no panel beside the door - the neighbour is the stone by
      # others (tm box tag 'stonewall'); the joints are given to it
      sw = (w['tm'] || []).select { |b| b['tag'] == 'stonewall' }
      pl, pr = lp, rp
      lp = ([lp] + sw.select { |b| b['s1'] <= ca + 1 }.map { |b| b['s1'] }).compact.max   # the NEAREST of panel / stone
      rp = ([rp] + sw.select { |b| b['s0'] >= cb - 1 }.map { |b| b['s0'] }).compact.min
      nbk = lp == pl && rp == pr ? 'panels' : 'stone'
      hchain([lp, ca, cb, rp].compact, px, pz.(ztop), 0.30, pz.(ztop) - 3)
      hchain([o['s0'], o['s1']], px, pz.(0), 0.30, pz.(0) + 3)
      hchain(leaves.flat_map { |a, b, _| [a, b] }, px, pz.(0), 0.60, pz.(0) + 3)
      hchain([ca, cb], px, pz.(0), 0.90, pz.(0) + 3) if leaves.size > 1
      above = near.select { |p| p['s0'] < cb && p['s1'] > ca && p['z0'] > cz1 }.flat_map { |p| [p['z0'], p['z1']] }
      vchain(([0, lev['ffl'], cz0, cz1] + above).uniq.sort, pz, px.(lo), 0.35, px.(lo) - 3)
      vchain([0, o['z1']], pz, px.(hi), 0.30, px.(hi) + 3)
      bub(pt2(px.(cm), pz.(1300)), qref('door'))
      wall_bubbles('A-5', w, px, pz, "A-5:#{dr['id']}")
      bub(pt2(px.(o['s0']) - 0.05, pz.(o['z1']) - 0.25), qref('heads'))
      bub(pt2(px.(lo + 150), pz.(lev['stone_top']) - 0.25), qref('stone')) if lev['stone_top']
      vlabel(WX, yf + 1.15, 4.6, 1, code, "#{dr['id']} ELEVATION — FROM #{sh['room_side'] || 'THE ROOM'}", "1:#{es}")   # below the 3 chains
      # plan section 1:10
      xc = dr['section_x']; yw = dr['wall_face_y']; zc = dr['plan_z']
      qp = pt2(WX + WW - 3.55, WY + 0.25 + 2.3)
      xm = (dr['open_x'][0] + dr['open_x'][1]) / 2.0
      # a door opening TOWARD the panels (tm_pull, AP SAFE / AV 2026-10-17): centre the view so the swing fits in front
      rsw = dr['clad_x'][1] - dr['clad_x'][0]
      # 2026-10-20 (AP Bedroom 3, Andriy: "the swing is not drawn on the plan section"): a door opening AWAY from the
      # panels (DK1 / D01 profile) swings into the room behind the wall - the view is centred so that swing fits too
      jt = dr['head_z'][1] - dr['head_z'][0]
      hst = dr['stops'] == 'hinge' ? [dr['hinge'] == 'left' ? 'left' : 'right'] : %w[left right]   # sides with a stop (RoomExtras.door)
      lla = dr['frame_x'][0] + jt + (hst.include?('left') ? 35 : 3); llb = dr['frame_x'][1] - jt - (hst.include?('right') ? 35 : 3)   # leaf edges
      lback = yw + 13.7                                                     # leaf back face (RoomExtras.door: y -29.3..13.7)
      yc = pull ? yw + (dr['wall_t'].to_f - bu['face'] - rsw) / 2.0 : (lback + (llb - lla) - bu['face']) / 2.0
      pv = cropped(skp, dr['scenes']['plan'], dr['cams']['plan'], [xm, yc, zc], qp, 6.6, 4.6, 1.0 / ps, PLAN)
      # swing on the plan (Andriy 2026-10-17): the leaf open at 90 degrees, dashed, and its arc from the latch edge;
      # pivot = the hinge edge of the leaf face; tm_pull opens into the room the panels face (-y)
      if pull
        hx = dr['hinge'] == 'right' ? dr['clad_x'][1] : dr['clad_x'][0]; ux = dr['hinge'] == 'right' ? -1 : 1
        py = yw - bu['face']; pp = ->(x, y) { pv.model_to_paper_point(P(x, y, zc)) }
        a0 = pp.(hx, py); a1 = pp.(hx, py - rsw)
        line(a0.x, a0.y, a1.x, a1.y, @l_sheet, w: 0.5, c: INK2, dash: true)
        arc = (0..18).map { |i| t = Math::PI / 2 * i / 18; pp.(hx + ux * rsw * Math.cos(t), py - rsw * Math.sin(t)) }
        arc.each_cons(2) { |m, n| line(m.x, m.y, n.x, n.y, @l_sheet, w: 0.35, c: INK2, dash: true) }
        text('SWING', a1.x + (ux.positive? ? 0.08 : -0.08), a1.y - 0.04, @l_sheet, size: 6, font: MONO, c: INK2, align: ux.positive? ? :left : :right)
      else
        # opens AWAY from the panels: pivot = the hinge edge of the leaf back, the leaf open at 90 degrees into +y
        # (behind the wall), dashed, and its arc from the latch edge - the same drawing as the pull door, mirrored in y
        rl = llb - lla
        hx = dr['hinge'] == 'right' ? llb : lla; ux = dr['hinge'] == 'right' ? -1 : 1
        pp = ->(x, y) { pv.model_to_paper_point(P(x, y, zc)) }
        a0 = pp.(hx, lback); a1 = pp.(hx, lback + rl)
        line(a0.x, a0.y, a1.x, a1.y, @l_sheet, w: 0.5, c: INK2, dash: true)
        arc = (0..18).map { |i| t = Math::PI / 2 * i / 18; pp.(hx + ux * rl * Math.cos(t), lback + rl * Math.sin(t)) }
        arc.each_cons(2) { |m, n| line(m.x, m.y, n.x, n.y, @l_sheet, w: 0.35, c: INK2, dash: true) }
        text('SWING', a1.x + (ux.positive? ? 0.08 : -0.08), a1.y + 0.10, @l_sheet, size: 6, font: MONO, c: INK2, align: ux.positive? ? :left : :right)
      end
      x0 = dr['open_x'][0]; x1 = dr['open_x'][1]; yf0 = yw - bu['face']; yb = yw + dr['wall_t']
      kit = P(xc, -9000, zc)
      vdim(pv, P(dr['clad_x'][0], yf0, zc), P(dr['clad_x'][1], yf0, zc), 0.25, kit, dr['clad_x'][1] - dr['clad_x'][0])
      vdim(pv, P(x0, yw, zc), P(x1, yw, zc), 0.75, kit, x1 - x0)
      xl = x0 - 110; lft = P(-90_000, yw, zc); rgt = P(90_000, yw, zc)
      vdim(pv, P(xl, yw, zc), P(xl, yb, zc), 0.25, lft, dr['wall_t'])
      vdim(pv, P(xl, yf0, zc), P(xl, yw, zc), 0.25, lft, bu['face'])
      vdim(pv, P(x1 + 70, dr['jamb_y'][0], zc), P(x1 + 70, dr['jamb_y'][1], zc), 0.30, rgt, 0,
           label: "#{f1(dr['jamb_y'][1] - dr['jamb_y'][0])} JAMB")
      bub(pv.model_to_paper_point(pull ? P(xm, yw - bu['face'] - rsw * 0.3, zc) : P(xc, yw + 450, zc)), qref('door'))
      vlabel(WX + 5.0, WY + 5.05, WW - 5.0, 2, code, "#{dr['id']} PLAN SECTION AT #{f1(zc)}", "1:#{ps}")
      notes(WX + 5.0, WY + 5.65, WW - 5.0, [
        *pnotes("A-5:#{dr['id']}"),
        if pull
          st = dr['leaf_step'] || {}
          ["Leaf #{f1(cb - ca)} x #{f1(cz1 - cz0)} x #{f1(dr['leaf_t'])} (face #{f1(dr['leaf_t'].to_f - st['t'].to_f)} + back step #{f1(st['t'])} x #{f1(st['inset'])}), veneered, no applied panel, face = panel face; #{f1(cz0 - lev['ffl'])} above FFL, top #{f1(cz1)}; joints to the #{nbk} #{lp ? f1(ca - lp) : '-'} / #{rp ? f1(rp - cb) : '-'}. Opens toward the panels.", false]
        else
          [(leaves.size > 1 ? "#{leaves.size} claddings " : 'Cladding ') + "#{leaves.map { |a, b, _| f1(b - a) }.uniq.join(' / ')} x #{f1(cz1 - cz0)}#{leaves.size > 1 ? ", joint #{f1(dr['leaf_joint'])}" : ''}, #{f1(cz0 - lev['ffl'])} above FFL, top at the panel joint #{f1(cz1)}; joints to the #{nbk} #{lp ? f1(ca - lp) : '-'} / #{rp ? f1(rp - cb) : '-'}.", false]
        end,
        ["Door face = panel face #{fn(bu['face'])} from the wall; wall #{f1(dr['wall_t'])}#{sh['wall_t_note'] || ' (not surveyed)'}, jamb #{f1(dr['jamb_y'][1] - dr['jamb_y'][0])}. Panels in front of the frame rebated #{f1(bu['rebate'])} at the back (A-701, D-sheets).", true],
        'Details 1:5 on the next sheet.'
      ], size: 7, step: 0.165)
    ensure
      @dtf = nil
    end

    # A-502 / A-504: head + floor (vertical section), both jambs (plan section), 1:5
    def self.page_door_details(skp, code, name, dr)
      @dtf = dr['tf']
      next_page(name); header('SCALE 1:5 · DIMENSIONS IN MM'); sheet_code(code)
      w = wall(dr['wall']); o = opening(w, dr['id'])
      cw = (WW - GUT) / 2; chh = (WH - GUT) / 2
      cells = [[WX, WY], [WX + cw + GUT, WY], [WX, WY + chh + GUT], [WX + cw + GUT, WY + chh + GUT]]
      s5 = 1.0 / 5
      xc = dr['section_x']; yw = dr['wall_face_y']; zc = dr['plan_z']
      # 2026-11-17 (v2.4): recess < 0 - the frame stands off the wall (1.3 reserve): frame front yw - (frame_t - recess)
      yrc = yw + bu['recess'].to_f.clamp(-1e9, 0)
      yf0 = yw - bu['face']; ypb = yf0 + bu['panel_t']; yfr = yrc - bu['frame_t']; yb = yw + dr['wall_t']
      ca, cb, cz0, cz1 = o['clad']
      kit = ->(z) { P(xc, -90_000, z) }; but = ->(z) { P(xc, 90_000, z) }
      # 1 head
      x0, y0 = cells[0]; q = pt2(x0 + cw / 2, y0 + 0.15 + 1.4)
      hz = (cz1 + o['z1']) / 2
      hv = cropped(skp, dr['scenes']['section'], dr['cams']['section'], [xc, yw + 60, hz], q, cw - 1.0, 2.8, s5, SIDE)
      # 2026-10-20 (AP Bedroom 3): a wall with full-height panels has no row seam - the joint over the door is the cladding
      # top + the leaf joint (P06 starts there)
      sm = seam_of(w['id']) || [cz1, cz1 + dr['leaf_joint'].to_f]
      vdim(hv, P(xc, yf0, cz1), P(xc, yf0, sm[1]), 0.30, kit.(cz1), sm[1] - cz1)
      vdim(hv, P(xc, yw + 76, dr['head_z'][1]), P(xc, yw + 76, o['z1']), 0.30, but.(o['z1']), o['z1'] - dr['head_z'][1])
      zt = hz + 120
      up = P(xc, yw, 90_000)
      vdim(hv, P(xc, yf0, zt), P(xc, ypb, zt), 0.20, up, bu['panel_t'])
      vdim(hv, P(xc, yfr, zt), P(xc, yrc, zt), 0.20, up, bu['frame_t'])
      vdim(hv, P(xc, yrc, zt), P(xc, yw, zt), 0.32, up, yw - yrc, label: "#{f1(yw - yrc)} SHIMS") if yrc < yw - 0.01
      vdim(hv, P(xc, yf0, zt), P(xc, yw, zt), 0.45, up, bu['face'])
      bub(hv.model_to_paper_point(P(xc, yw + 100, dr['head_z'][0])), qref('door'))
      vlabel(x0, y0 + chh - LABEL_H, cw, 1, code, "#{dr['id']} HEAD — SECTION", '1:5')
      # 2 floor
      x0, y0 = cells[1]; q = pt2(x0 + cw / 2, y0 + 0.15 + 1.4)
      bv = cropped(skp, dr['scenes']['section'], dr['cams']['section'], [xc, yw + 60, 130], q, cw - 1.0, 2.8, s5, SIDE)
      vdim(bv, P(xc, yf0, lev['ffl']), P(xc, yf0, cz0), 0.30, kit.(lev['ffl']), cz0 - lev['ffl'])
      vdim(bv, P(xc, yf0, 0), P(xc, yf0, lev['ffl']), 0.30, kit.(0), lev['ffl'])
      dn = P(xc, yw, -90_000)
      vdim(bv, P(xc, yf0, lev['ffl']), P(xc, yw, lev['ffl']), 0.25, dn, bu['face'])
      vdim(bv, P(xc, dr['jamb_y'][0], lev['ffl']), P(xc, dr['jamb_y'][1], lev['ffl']), 0.50, dn, 0,
           label: "#{f1(dr['jamb_y'][1] - dr['jamb_y'][0])} JAMB")
      bub(bv.model_to_paper_point(P(xc, yw + 60, 200)), qref('stone'))
      vlabel(x0, y0 + chh - LABEL_H, cw, 2, code, "#{dr['id']} FLOOR — SECTION", '1:5')
      # 3 / 4 jambs
      hinge_r = dr['hinge'] == 'right'
      x_open = dr['open_x']; fx = dr['frame_x']
      lp = panels_of(w['id']).select { |p| p['s1'] <= ca + 1 && p['z0'] < 1000 }.map { |p| p['s1'] }.max
      rp = panels_of(w['id']).select { |p| p['s0'] >= cb - 1 && p['z0'] < 1000 }.map { |p| p['s0'] }.min
      sw = (w['tm'] || []).select { |b| b['tag'] == 'stonewall' }   # 2026-10-20 (AP Master Bedroom): stone beside the door
      lp = ([lp] + sw.select { |b| b['s1'] <= ca + 1 }.map { |b| b['s1'] }).compact.max   # the NEAREST of panel / stone
      rp = ([rp] + sw.select { |b| b['s0'] >= cb - 1 }.map { |b| b['s0'] }).compact.min
      s2x = ->(s) { dr['clad_x'][0] + (s - ca) }   # Wall 2 runs along +x
      both = dr['hinge'] == 'both'
      [[2, x_open[0] + 50, hinge_r && !both ? 'LATCH' : 'HINGE', [[x_open[0], fx[0], yw + 76], lp && [s2x.(lp), dr['clad_x'][0], yf0]].compact, -1],
       [3, x_open[1] - 50, hinge_r || both ? 'HINGE' : 'LATCH', [[fx[1], x_open[1], yw + 76], rp && [dr['clad_x'][1], s2x.(rp), yf0]].compact, 1]].each do |ci, xj, side, gaps, sg|
        x0, y0 = cells[ci]; q = pt2(x0 + cw / 2, y0 + 0.15 + 1.4)
        jv = cropped(skp, dr['scenes']['plan'], dr['cams']['plan'], [xj, yw + 80, zc], q, cw - 1.0, 2.8, s5, PLAN)
        gaps.each { |a, b, yy| vdim(jv, P(a, yy, zc), P(b, yy, zc), 0.30, P((a + b) / 2, -90_000, zc), b - a) }
        xe = xj + sg * 150; far = P(sg * 90_000, yw, zc)
        vdim(jv, P(xe, yw, zc), P(xe, yb, zc), 0.25, far, dr['wall_t'])
        vdim(jv, P(xe, yf0, zc), P(xe, yw, zc), 0.25, far, bu['face'])
        bub(jv.model_to_paper_point(P(xj, yw + 260, zc)), qref('door'))
        vlabel(x0, y0 + chh - LABEL_H, cw, ci + 1, code, "#{dr['id']} JAMB #{sg.negative? ? 'LEFT' : 'RIGHT'} (#{side} SIDE) — PLAN SECTION", '1:5')
      end
    ensure
      @dtf = nil
    end

    # ------------------------------------------------------------------ A-511.. details (images, for approval)
    # ------------------------------------------------------------------ external 45° mitre corner
    # 2026-12-14 (AP MK v1.3, Andriy): plan section of a 90° external corner with two mitred panels, drawn from the build-up
    # and the clips of the snapshot; d['corners'] = [[wall, 'start'|'end', wall, 'start'|'end'], ...] for the table.
    def self.mitre_side(wid, at)
      w = wall(wid); ids = panels_of(wid).select { |p| at == 'start' ? p['mitre_start'] : p['mitre_end'] }.map { |p| p['id'] }
      cs = @s['frames'][wid]['clips'].select { |c| ids.include?(c['panel']) }
      dist = cs.empty? ? nil : (at == 'start' ? cs.map { |c| c['x'] }.min : w['L'] - cs.map { |c| c['x'] }.max)
      [ids, dist]
    end

    def self.page_mitre(code, name, d)
      next_page(name); header('SCALE 1:1 / 1:4 · DIMENSIONS IN MM'); sheet_code(code)
      ft = bu['frame_t'].to_f; gap = bu['clip_gap'].to_f; pt = bu['panel_t'].to_f; rv = [-bu['recess'].to_f, 0].max
      face = bu['face'].to_f; pb = face - pt; mb = pb - gap
      hd = cl['hole_d'].to_f; pd = cl['panel_depth'].to_f; md = (cl['male_d'] || 40).to_f
      rows = (d['corners'] || []).map do |wa, aa, wb, ab|
        ia, da = mitre_side(wa, aa); ib, db = mitre_side(wb, ab)
        [wa, wb, ia, ib, da, db]
      end
      cd = (rows.flat_map { |r| [r[4], r[5]] }.compact.min || cl['edge'].to_f).round(1)
      blue = [40, 90, 200]; lblue = [150, 180, 235]; glue = RED
      # ---- view 1: plan section 1:1; wall mass in the -x / -y quadrant, the corner at the origin
      k = MM; lo = -95.0
      ox = WX + 0.9 - lo * k; oy = WY + 1.75 + face * k
      px = ->(x) { ox + x * k }; py = ->(y) { oy - y * k }
      pp = ->(x, y) { [px.(x), py.(y)] }
      pl = ->(pts, **o) { poly(pts.map { |x, y| pp.(x, y) }, @l_sheet, **o) }
      pl.([[lo, 0], [0, 0], [0, lo], [lo, lo]], stroke: INK, sw: 0.75, fill: [214, 214, 214])
      if rv.positive?
        pl.([[lo, 0], [0, 0], [0, rv], [lo, rv]], stroke: blue, sw: 0.25, fill: lblue)
        pl.([[0, lo], [0, 0], [rv, 0], [rv, lo]], stroke: blue, sw: 0.25, fill: lblue)
      end
      pl.([[lo, rv], [0, rv], [0, mb], [lo, mb]], fill: [236, 226, 204])
      pl.([[rv, lo], [mb, lo], [mb, 0], [rv, 0]], fill: [236, 226, 204])
      pl.([[lo, pb], [pb, pb], [face, face], [lo, face]], sw: 0.75, fill: [246, 246, 242])
      pl.([[pb, lo], [face, lo], [face, face], [pb, pb]], sw: 0.75, fill: [246, 246, 242])
      line(px.(pb), py.(pb), px.(face), py.(face), @l_sheet, w: 1.5, c: glue)
      # nearest clip on each wall: male plate on the frame, female ring hole in the panel
      pl.([[-cd - md / 2, mb], [-cd + md / 2, mb], [-cd + md / 2, pb], [-cd - md / 2, pb]], sw: 0.25, fill: [70, 70, 72])
      pl.([[mb, -cd - md / 2], [pb, -cd - md / 2], [pb, -cd + md / 2], [mb, -cd + md / 2]], sw: 0.25, fill: [70, 70, 72])
      pl.([[-cd - hd / 2, pb], [-cd + hd / 2, pb], [-cd + hd / 2, pb + pd], [-cd - hd / 2, pb + pd]], sw: 0.4, dash: true)
      pl.([[pb, -cd - hd / 2], [pb + pd, -cd - hd / 2], [pb + pd, -cd + hd / 2], [pb, -cd + hd / 2]], sw: 0.4, dash: true)
      # in-place labels
      tx = ->(t, x, y, **o) { text(t, px.(x), py.(y) - 0.05, @l_sheet, size: 6.5, **o) }
      tx.("PANEL MDF #{fn(pt)}, finish per TM", lo + 4, pb + pt * 0.72)
      tx.("FRAME #{fn(ft)} - ends at the wall corner", lo + 4, rv + ft * 0.55)
      tx.(rv.positive? ? "reserve #{fn(rv)} - shims AS REQUIRED (A-210)" : '', lo + 4, rv / 2 - 2.2, size: 5.5, c: blue)
      tx.('WALL - surveyed corner', lo + 6, -30, size: 7, font: MONO, c: INK2)
      tx.('the two frame planes must meet', lo + 6, -35, c: INK2)
      tx.('at 90° - check on site (VIF)', lo + 6, -39, c: INK2)
      tx.('VOID', 11, 13, size: 5.5, font: MONO, c: INK2, align: :center)
      tx.('ROOM', lo + 4, face + 34, size: 7, font: MONO, c: INK2)
      tx.('ROOM', face + 14, lo + 12, size: 7, font: MONO, c: INK2)
      # dimensions
      up = pt2(px.(0), py.(300)); rt = pt2(px.(300), py.(0)); lf = pt2(px.(-300), py.(0)); dn = pt2(px.(0), py.(-300))
      pdim(pt2(*pp.(0, face)), pt2(*pp.(face, face)), 0.25, up, fn(face))
      pdim(pt2(*pp.(-cd, face)), pt2(*pp.(0, face)), 0.25, up, fn(cd))
      pdim(pt2(*pp.(-cd, face)), pt2(*pp.(face, face)), 0.55, up, "#{fn(cd + face)} = X on the D-sheets")
      pdim(pt2(*pp.(face, 0)), pt2(*pp.(face, face)), 0.25, rt, fn(face))
      pdim(pt2(*pp.(face, -cd)), pt2(*pp.(face, 0)), 0.25, rt, fn(cd))
      pdim(pt2(*pp.(lo, 0)), pt2(*pp.(lo, face)), 0.5, lf, fn(face))
      pdim(pt2(*pp.(lo, pb)), pt2(*pp.(lo, face)), 0.22, lf, fn(pt))
      pdim(pt2(*pp.(0, lo)), pt2(*pp.(face, lo)), 0.45, dn, fn(face))
      pdim(pt2(*pp.(pb, lo)), pt2(*pp.(face, lo)), 0.22, dn, fn(pt))
      # callouts with a leader: label anchored at paper (bx, by)
      lead = lambda do |t, x, y, bx, by, c = INK, right: false|
        a = pp.(x, y)
        line(a[0], a[1], bx, by, @l_sheet, w: 0.4, c: c)
        circle(a[0], a[1], 0.035, @l_sheet)
        Array(t).each_with_index { |s_, i| text(s_, bx + (right ? -0.04 : 0.04), by - 0.06 + i * 0.12, @l_sheet, size: 6.5, c: c, align: right ? :right : :left) }
      end
      cx_ = WX + 7.75
      lead.(['45° MITRE - glued on site, no gap, no step;', 'no spline / biscuit / Clamex (see 2)'], (pb + face) / 2, (pb + face) / 2, cx_, WY + 0.55, glue)
      lead.(['LONG POINT: edge eased ~1 x 45° by TM (Q11);', "#{fn(face)} past each surveyed wall face"], face, face, cx_, WY + 1.0, glue)
      lead.("MALE D#{fn(md)} x #{fn(gap)} - nearest clip", -cd - 8, mb + gap / 2, px.(-62), py.(face) - 0.62, right: true)
      lead.("FEMALE D#{fn(hd)} x #{fn(pd)} (A-210)", -cd - 12, pb + pd / 2, px.(-66), py.(face) - 0.36, right: true)
      ly1 = py.(lo) + 0.62
      vlabel(WX, ly1, 7.25, 1, code, 'EXTERNAL CORNER — PLAN SECTION', 'SCALE 1:1')
      # ---- view 2: installation sequence, 1:4
      k2 = MM / 4; x0 = WX + 8.6 + 80 * k2; y0 = WY + 1.55 + (face + 40) * k2
      qx = ->(x) { x0 + x * k2 }; qy = ->(y) { y0 - y * k2 }
      ql = ->(pts, **o) { poly(pts.map { |x, y| [qx.(x), qy.(y)] }, @l_sheet, **o) }
      ql.([[-80, 0], [0, 0], [0, -80], [-80, -80]], fill: [214, 214, 214])
      ql.([[-80, mb], [0, mb], [0, rv], [-80, rv]], fill: [236, 226, 204])
      ql.([[rv, -80], [mb, -80], [mb, 0], [rv, 0]], fill: [236, 226, 204])
      ql.([[-80, pb], [pb, pb], [face, face], [-80, face]], sw: 0.5, fill: [246, 246, 242])
      sh_ = 34.0
      ql.([[pb + sh_, -80], [face + sh_, -80], [face + sh_, face], [pb + sh_, pb]], sw: 0.5, dash: true)
      arrow = lambda do |x1, y1, x2, y2, c = INK|
        a = [qx.(x1), qy.(y1)]; b = [qx.(x2), qy.(y2)]
        line(a[0], a[1], b[0], b[1], @l_sheet, w: 0.75, c: c)
        dx = b[0] - a[0]; dy = b[1] - a[1]; l = Math.hypot(dx, dy); ux = dx / l; uy = dy / l; h = 0.07
        poly([b, [b[0] - h * ux + h * 0.45 * uy, b[1] - h * uy - h * 0.45 * ux], [b[0] - h * ux - h * 0.45 * uy, b[1] - h * uy + h * 0.45 * ux]], @l_sheet, stroke: c, sw: 0.3, fill: c)
      end
      arrow.(-45, face + 38, -45, face + 4)
      arrow.(face + sh_ + 30, -45, face + 6, -45)
      bub(pt2(qx.(-45) + 0.2, qy.(face + 28)), '1', red: false, d: 0.24, size: 6.5)
      bub(pt2(qx.(face + sh_ + 20), qy.(-45) - 0.2), '2', red: false, d: 0.24, size: 6.5)
      text('panel 1 on its clips', qx.(-45) + 0.38, qy.(face + 28) - 0.07, @l_sheet, size: 6, c: INK2)
      text('panel 2 pushed onto its clips -', qx.(face + sh_ + 30) + 0.08, qy.(-45) - 0.3, @l_sheet, size: 6, c: INK2)
      text('the mitre closes at 45° to the push', qx.(face + sh_ + 30) + 0.08, qy.(-45) - 0.18, @l_sheet, size: 6, c: glue)
      ly2 = qy.(-80) + 0.2
      vlabel(WX + 7.6, ly2, WW - 7.6, 2, code, 'INSTALLATION SEQUENCE', 'SCALE 1:4')
      seq = ['Frames set to the plane, male plates on (A-20x). Check that the two frame planes meet at 90°.',
             'Panel 1: push straight onto its clips; set the face with the Würth spacers (A-210).',
             'Panel 2: dry-fit, adjust the spacers until the mitre closes with no gap and no step; take it off.',
             'Glue on both mitre faces (glue per TM for the finish); push panel 2 straight onto its clips - the mitre closes as it goes home; tape the corner until set, clean the squeeze-out.',
             'No spline / biscuit: panel 2 moves at 45° to the joint and would hit it. No factory-glued L: its two clip sets push on at 90° to each other - it cannot be hung.']
      ny = notes(WX + 7.6, ly2 + 0.55, WW - 7.6, seq, size: 6.8, step: 0.15)
      # ---- corners on this job
      ty = ny + 0.15
      label('MITRED CORNERS ON THIS JOB', WX + 7.6, ty, @l_sheet)
      line(WX + 7.6, ty + 0.17, WX + WW, ty + 0.17, @l_sheet, w: 1.0)
      cols = [['CORNER', 1.15], ['PANELS', 1.45], ['CLIP FROM CORNER', 1.2], ['FROM LONG POINT', 1.065]]
      trs = rows.map do |wa, wb, ia, ib, da, db|
        ["#{wa} / #{wb}", "#{ia.join(' ')} / #{ib.join(' ')}", [da, db].map { |v| v ? fn(v) : '-' }.join(' / '), [da, db].map { |v| v ? fn(v + face) : '-' }.join(' / ')]
      end
      y3 = table(WX + 7.6, ty + 0.25, WW - 7.6, cols, trs, row_h: 0.22, size: 6.5)
      notes(WX + 7.6, y3 + 0.15, WW - 7.6, (d['notes'] || []).map { |n| n.is_a?(Array) ? n : [n, false] }, size: 6.8, step: 0.15)
    end

    # ------------------------------------------------------------------ stone plinth schedule
    # 2026-12-14 (AP MK v1.3, Andriy): the stone plinth (by others - the GC's / client's stone fabricator) as one schedule:
    # every run per wall from @s['stone'] (= levels.stone_runs), what each end meets, the back cut in front of the door
    # frames, and a strip elevation per wall with the panel joints (preferred stone joints). Data only, no viewport.
    def self.stone_end(w, s, at)
      l = w['L'].to_f
      return 'mitre 45° - long point' if s < -1 || s > l + 1
      ends = w['ends'] || []
      return(ends[0].to_s =~ /free/ ? 'free end, 10 short = panel edge' : 'to the wall (inside corner)') if s.abs < 15
      return(ends[1].to_s =~ /free/ ? 'free end, 10 short = panel edge' : 'to the wall (inside corner)') if (s - l).abs < 15
      o = w['openings'].min_by { |x| [(x['s0'] - s).abs, (x['s1'] - s).abs].min }
      return 'cut' unless o && [(o['s0'] - s).abs, (o['s1'] - s).abs].min < 80
      case o['kind']
      when 'door' then "10 from the #{o['id']} cladding"
      when 'niche' then 'to the niche liner'
      else "at #{o['id']}"
      end
    end

    def self.wall_s(w, x, y)
      (ox, oy), (tx, ty), = w['wf']
      (x - ox) * tx + (y - oy) * ty
    end

    def self.page_stone(code, name, d)
      next_page(name); header('SCHEDULE · DIMENSIONS IN MM'); sheet_code(code)
      sl = lev['stone'] || {}; t = (sl['t'] || 20).to_f; nt = (sl['notch'] || 10).to_f; bc = (sl['back_cut'] || 9.5).to_f
      top = lev['stone_top'].to_f; ffl = lev['ffl'].to_f; face = bu['face'].to_f
      rows = []; n = 0; tot = 0.0
      @s['walls'].each do |w|
        (@s['stone'][w['id']] || []).each do |a, b|
          n += 1
          sa = stone_end(w, a, :start); sb = stone_end(w, b, :end)
          back = (b - a) - [sa, sb].count { |e| e.start_with?('mitre') } * t
          cuts = @s['doors'].select { |dr| dr['wall'] == w['id'] && dr['frame_x'] }.map do |dr|
            f0, f1 = dr['frame_x'].map { |x| wall_s(w, x, dr['wall_face_y'].to_f) }.minmax
            c0 = [a, f0].max; c1 = [b, f1].min
            c1 > c0 + 0.5 ? "#{fn(c0 - a)}..#{fn(c1 - a)}" : nil
          end.compact
          tot += b - a
          rows << [format('ST%02d', n), w['id'], "#{fn(a)} .. #{fn(b)}", fn(b - a), fn(back), sa, sb, cuts.empty? ? '-' : cuts.join(', ')]
        end
      end
      rows << ['TOTAL', "#{n} runs", nil, "#{fn(tot)}", nil, nil, nil, nil]
      cols = [['RUN', 0.55], ['WALL', 0.6], ['S ALONG THE WALL', 1.35], ['AT FACE', 0.75], ['AT BACK', 0.75], ['START', 2.2], ['END', 2.2], ['BACK CUT 9.5 (FROM START)', 1.9]]
      label('STONE RUNS', WX, WY + 0.05, @l_sheet)
      y = table(WX, WY + 0.3, 10.3, cols, rows, row_h: 0.25, size: 6.8)
      # strip elevations: each wall's stone with the panel joints above it (preferred stone joints)
      y += 0.35
      label('STRIP ELEVATIONS - STONE (grey) AND THE PANEL JOINTS ABOVE (ticks = preferred stone joints)', WX, y, @l_sheet)
      y += 0.3
      kx = 10.3 / ([@s['walls'].map { |w| w['L'].to_f + 100 }.max, 1].max)
      @s['walls'].each do |w|
        x0 = WX + 0.6
        text(w['id'], WX, y + 0.02, @l_sheet, size: 7, font: MONO)
        line(x0 + 44.3 * kx, y + 0.18, x0 + (44.3 + w['L'].to_f) * kx, y + 0.18, @l_sheet, w: 0.35, c: INK2)
        (@s['stone'][w['id']] || []).each { |a, b| rect(x0 + (a + 44.3) * kx, y + 0.08, (b - a) * kx, 0.1, @l_sheet, stroke: MINOR, sw: 0.4, fill: STONE) }
        js = panels_of(w['id']).select { |p| (p['z0'] - top).abs < 0.5 }.flat_map { |p| [p['s0'], p['s1']] }.sort
        js.each_cons(2).select { |p, q| q - p > 0.5 && q - p < 15 }.each do |p, q|
          xm = x0 + ((p + q) / 2 + 44.3) * kx
          line(xm, y + 0.02, xm, y + 0.08, @l_sheet, w: 0.5, c: RED)
        end
        y += 0.32
      end
      # notes
      nl = ["Stone by others (GC / client stone fabricator) - Q12. Thickness #{fn(t)}; height FFL .. #{fn(top)} above the subfloor (#{fn(top - ffl)} above the finished floor at FFL +#{fn(ffl)} - VIF); face = panel face, #{fn(face)} from the surveyed wall face.",
            "Notch #{fn(nt)} x #{fn(nt)} along the top front edge (shadow line under the panels), A-512. In front of the DK1 / DK2 door frames the stone back is cut to #{fn(bc)} (column BACK CUT, measured from the run start).",
            'External corners mitred 45° on the same line as the panel mitre: length AT FACE to the long point, AT BACK = face - 20 per mitre (A-514). Free ends 10 short of the wall end, flush with the panel edge.',
            'Lengths are survey values: the fabricator measures on site before cutting. Joints within a run are the fabricator\'s choice; where needed, put them under a panel joint (red ticks).'] + (d['notes'] || [])
      notes(WX, y + 0.15, 10.3, nl.map { |x| x.is_a?(Array) ? x : [x, false] }, size: 7, step: 0.16)
    end

    def self.page_detail(code, name, d)
      next_page(name); header('SCALE ~2:1 · DIMENSIONS IN MM · FOR APPROVAL'); sheet_code(code)
      fw = 8.3; fh = fw / d['aspect'][0]
      iw = WW - fw - GUT; ih = iw / d['aspect'][1]
      [[d['flat'], WX, WY, fw, fh], [d['iso'], WX + fw + GUT, WY, iw, ih]].each do |f, x, y, ww, hh|
        path = File.join(@data_dir, f)
        if File.exist?(path)
          img = Layout::Image.new(path, Geom::Bounds2d.new(x, y, ww, hh)); add(img, @l_sheet)
        else
          @log << "detail image missing: #{path}"
          rect(x, y, ww, hh, @l_sheet, stroke: RED, sw: 0.5); text("MISSING #{f}", x + 0.2, y + 0.2, @l_sheet, size: 8, c: RED)
        end
      end
      vlabel(WX, WY + fh + 0.15, fw, 1, code, d['title'], '~2:1')
      vlabel(WX + fw + GUT, WY + ih + 0.15, iw, 2, code, 'ISO', 'NTS')
      notes(WX + fw + GUT, WY + ih + 0.8, iw, d['notes'].map { |t| t.is_a?(Array) ? t : [t, false] }, size: 7, step: 0.16)
    end

    # A-511..: two sections cut from the model's detail scenes, 1:5, side by side; notes from the room JSON
    def self.page_sections(skp, code, name, d)
      next_page(name); header('SCALE 1:5 · DIMENSIONS IN MM · FOR APPROVAL'); sheet_code(code)
      n = d['cells'].size; cw = (WW - GUT * (n - 1)) / n
      tab = d['table']; th = tab ? 0.25 + 0.24 * tab['rows'].size : 0
      ch = WH - LABEL_H - 1.15 - th
      d['cells'].each_with_index do |c, i|
        x0 = WX + i * (cw + GUT)
        q = pt2(x0 + cw / 2, WY + ch / 2)
        begin
          fl = ->(a) { a && a.map { |v| Float(v) } }  # tokens resolve to strings
          vp = cropped(skp, c['scene'], fl.(c['cam']), fl.(c['at']), q, cw - 0.2, ch - 0.1, 1.0 / 5, PROJ[c['proj']] || SIDE)
          # dims [a, b, offset, toward] - model mm points, resolved from the snapshot ({{tokens}}); value = |b - a|
          (c['dims'] || []).each do |da, db, off, tw|
            fa = da.map { |v| Float(v) }; fb = db.map { |v| Float(v) }; ft = tw.map { |v| Float(v) }
            vdim(vp, P(*fa), P(*fb), off.to_f, P(*ft), Math.sqrt(fa.zip(fb).sum { |m, n| (n - m)**2 }))
          end
          # 2026-10-19 (AP Office): callouts [text, [x, y, z] model mm, red?, [dx, dy] paper inches of the text from the point]
          # - drawn ABOVE the viewports (Dimensions mm layer), the text on a white box, a leader from the point to the box
          (c['labels'] || []).each do |t, pnt, red, off|
            @l_dm ||= @doc.layers.add('Dimensions mm', false)
            q3 = vp.model_to_paper_point(P(*pnt.map { |v| Float(v) }))
            dx, dy = (off || [0.45, 0]).map { |v| Float(v) }
            bw = 2.0; lines = [(t.size * 0.052 / bw).ceil, 1].max; bh = 0.04 + lines * 0.115
            tx = [[q3.x + dx, x0 + 0.08].max, x0 + cw - bw - 0.08].min; ty = q3.y + dy - bh / 2
            col = red ? RED : INK
            ex = tx + bw / 2 < q3.x ? tx + bw : tx
            line(q3.x, q3.y, ex, ty + bh / 2, @l_dm, w: 0.5, c: col)
            circle(q3.x, q3.y, 0.05, @l_dm, sw: 0.75)
            rect(tx, ty, bw, bh, @l_dm, stroke: col, sw: 0.4, fill: [255, 255, 255])
            box_text(t, tx + 0.04, ty + 0.02, bw - 0.08, bh, @l_dm, size: 6.5, c: col)
          end
        rescue StandardError => e
          @log << "#{code} #{c['scene']}: #{e.class}: #{e.message}"
          rect(x0, WY, cw, ch, @l_sheet, stroke: RED, sw: 0.5); text("MISSING SCENE #{c['scene']}", x0 + 0.2, WY + 0.2, @l_sheet, size: 8, c: RED)
        end
        rect(x0, WY, cw, ch, @l_sheet, stroke: ROWLINE, sw: 0.25)
        vlabel(x0, WY + ch + 0.05, cw, i + 1, code, c['title'], '1:5')
      end
      if tab
        ws_ = tab['cols'].map { |c| c[1] }; sc = WW / ws_.sum
        table(WX, WY + ch + LABEL_H + 0.15, WW, tab['cols'].map { |h, wd| [h, wd * sc] }, tab['rows'], row_h: 0.24, red: tab['red'] ? ->(_) { true } : nil, size: 7)
      end
      notes(WX, WY + ch + LABEL_H + 0.2 + th, WW, d['notes'].map { |t| t.is_a?(Array) ? t : [t, false] }, size: 7, step: 0.16)
      (d['bubbles'] || []).each { |l, ci, x, y| bub(pt2(WX + ci * (cw + GUT) + x, WY + y), l) }
    end

    # ------------------------------------------------------------------ schedules
    def self.page_a701(code, name)
      next_page(name); header("DIMENSIONS IN MM · MDF #{f1(bu['panel_t'])}, FINISH PER #{sh['finish_by'] || 'FACTORY'}"); sheet_code(code)
      ps = @s['panels']
      cols = [['PANEL', 0.55], ['WALL', 0.65], ['W', 0.65], ['H', 0.65], ['ENDS', 0.95], ['BACK', 0.85], ['CLIPS', 0.5], ['M2', 0.5]]
      row = lambda do |p|
        ends = [p['mitre_start'] ? 'L 45°' : nil, p['mitre_end'] ? 'R 45°' : nil].compact.join(' / ')
        reb = p['rebates'].empty? ? '-' : "#{f1(bu['rebate'])} #{p['rebates'].map { |r| r['door'] }.uniq.join('/')}"
        [p['id'], p['wall'], f1(p['s1'] - p['s0']), f1(p['z1'] - p['z0']), ends.empty? ? '-' : ends, reb, p['holes'].to_s,
         format('%.2f', (p['s1'] - p['s0']) * (p['z1'] - p['z0']) / 1e6)]
      end
      half = (ps.size + 1) / 2
      tw = (WW - GUT) / 2
      y1 = table(WX, WY, tw, cols, ps[0, half].map(&row), row_h: 0.255)
      rest = ps[half..].map(&row)
      area = ps.sum { |p| (p['s1'] - p['s0']) * (p['z1'] - p['z0']) } / 1e6
      rest << ['TOTAL', "#{ps.size} pcs", nil, nil, "#{ps.count { |p| p['mitre_start'] || p['mitre_end'] }} mitred",
               "#{ps.count { |p| !p['rebates'].empty? }} rebated", ps.sum { |p| p['holes'] }.to_s, format('%.2f', area)]
      y2 = table(WX + tw + GUT, WY, tw, cols, rest, row_h: 0.255)
      box_text("W = width as seen from the room (on a mitred end: to the long point at the face), H = height. ENDS: 45° mitre at the left / right end. " \
               "BACK = rear #{f1(bu['rebate'])} rebate where the panel passes in front of a door frame (D-sheets). " \
               "CLIPS: #{mfl? ? 'holes' : 'recesses'} D#{f1(cl['hole_d'])} x #{f1(cl['panel_depth'])} on the back, D-sheets. " + pnotes('A-701').map(&:first).join(' '),
               WX, [y1, y2].max + 0.18, WW, 0.6, @l_sheet, size: 8, c: INK2)
      bub(pt2(WX + WW - 0.2, [y1, y2].max + 0.9), qref('panel_size'))
    end

    def self.frame_clips(f)
      @s['frames'][f['wall']]['clips'].count { |c| c['x'] >= f['x0'] - 0.1 && c['x'] <= f['x1'] + 0.1 && c['z'] >= f['z0'] - 0.1 && c['z'] <= f['z1'] + 0.1 }
    end

    def self.page_a702(code, name)
      next_page(name); header('DIMENSIONS IN MM · PLYWOOD 3/4" (19)'); sheet_code(code)
      fr = all_frames
      cols = [['FRAME', 0.5], ['WALL', 0.6], ['TIER', 1.2], ['S', 1.15], ['Z', 1.15], ['W x H', 1.0], ['PARTS', 0.45], ['CLIPS', 0.45]]
      row = lambda do |f|
        [f['id'], f['wall'], f['kind'].downcase, "#{f1(f['x0'])} - #{f1(f['x1'])}", "#{f1(f['z0'])} - #{f1(f['z1'])}",
         "#{f1(f['x1'] - f['x0'])} x #{f1(f['z1'] - f['z0'])}", members(f).size.to_s, frame_clips(f).to_s]
      end
      half = (fr.size + 1) / 2
      tw = (WW - GUT) / 2
      y1 = table(WX, WY, tw, cols, fr[0, half].map(&row), row_h: 0.25, size: 6.5)
      rest = fr[half..].map(&row)
      rest << ['TOTAL', "#{fr.size} frames", nil, nil, nil, nil, fr.sum { |f| members(f).size }.to_s, fr.sum { |f| frame_clips(f) }.to_s]
      y2 = table(WX + tw + GUT, WY, tw, cols, rest, row_h: 0.25, size: 6.5)
      box_text("S = along the wall from its left end as seen from the room, Z = from the #{zfrom.downcase}. Stiles 4\" = 98 / 6\" = 152, rails on the clip rows. " \
               "Frames built, #{mfl? ? "marked for the male plates (D#{f1(cl['male_d'])}, no holes)" : "drilled (D#{f1(cl['hole_d'])} x #{f1(cl['frame_depth'])}, UCON CNC)"} and fixed by UCON - for information, nothing to make at the factory.",
               WX, [y1, y2].max + 0.15, WW, 0.5, @l_sheet, size: 8, c: INK2)
    end

    # cut list -> 96" strips (first fit decreasing) -> 4 x 8 sheets
    def self.cut_plan
      path = File.join(@data_dir, @s['files']['cut_list'].to_s)
      rows = if File.file?(path)
               CSV.read(path, headers: true).map { |r| [r[0].to_f, r[1].to_f, r[2].to_i] }
             else
               # no cut list next to the snapshot (Main Kitchen: written on the office Mac) - the same list from the frames
               parts = Hash.new(0)   # widths from the geometry (stile b - a, rail d - c); a frame may have no stiles
               all_frames.each do |f|
                 f['stiles'].each { |a, b, _| parts[[(b - a).round, (f['z1'] - f['z0']).round(1)]] += 1 }
                 ia = f['stiles'].empty? ? f['x0'] : f['stiles'].first[1]; ib = f['stiles'].size < 2 ? f['x1'] : f['stiles'].last[0]
                 f['rails'].each { |c, d, _| parts[[(d - c).round, (ib - ia).round(1)]] += 1 }
               end
               @log << "cut list #{path} not found - built from the frames (#{parts.size} rows)"
               parts.map { |(w, l), q| [w, l, q] }
             end
      kerf = SHEET['kerf']
      strips = []
      rows.group_by(&:first).sort_by { |w, _| -w }.each do |wd, list|
        parts = list.flat_map { |_, l, q| [l] * q }.sort.reverse
        bins = []
        parts.each do |l|
          b = bins.find { |x| x[:used] + l <= SHEET['l'] + 0.01 }
          b ||= (bins << { w: wd, used: 0.0, parts: [] }).last
          b[:parts] << l; b[:used] += l + kerf
        end
        strips.concat(bins)
      end
      sheets = []
      strips.sort_by { |s| -s[:w] }.each do |st|
        sh_ = sheets.find { |x| x[:used] + st[:w] <= SHEET['w'] + 0.01 }
        sh_ ||= (sheets << { used: 0.0, strips: [] }).last
        sh_[:strips] << st; sh_[:used] += st[:w] + kerf
      end
      [rows, strips, sheets]
    end

    def self.page_a703(code, name)
      next_page(name); header('DIMENSIONS IN MM · PLYWOOD 3/4" 4 x 8'); sheet_code(code)
      rows, strips, sheets = cut_plan
      cols = [['STRIP', 0.6], ['LENGTH', 0.8], ['QTY', 0.5]]
      lines = rows.map { |w, l, q| [f1(w), f1(l), q.to_s] }
      lines << ['TOTAL', nil, rows.sum { |r| r[2] }.to_s]
      half = (lines.size + 1) / 2
      tw = 1.95
      table(WX, WY, tw, cols, lines[0, half], row_h: 0.15, size: 6)
      table(WX + tw + 0.15, WY, tw, cols, lines[half..], row_h: 0.15, size: 6)
      # sheets portrait at 1:40, smaller (1:50 / 1:60 / 1:80) when the rows would run into the note at the bottom
      sx0 = WX + 2 * tw + 0.55; gap = 0.35; k = per_row = nil
      [40, 50, 60, 80].each do |dn|
        k = MM / dn.to_f
        per_row = ((WX + WW - sx0 + gap) / (SHEET['w'] * k + gap)).floor
        break if 0.30 + (sheets.size.to_f / per_row).ceil * (SHEET['l'] * k + 0.65) <= WH - 0.60
      end
      sheets.each_with_index do |s, i|
        r, c = i.divmod(per_row)
        x = sx0 + c * (SHEET['w'] * k + gap); y = WY + 0.30 + r * (SHEET['l'] * k + 0.65)
        rect(x, y, SHEET['w'] * k, SHEET['l'] * k, @l_sheet, stroke: INK, sw: 0.5)
        text("SHEET #{i + 1}", x, y - 0.20, @l_sheet, size: 7, font: MONO)
        xx = x
        s[:strips].each do |st|
          yy = y
          st[:parts].each do |l|
            rect(xx, yy, st[:w] * k, l * k, @l_sheet, stroke: STC['frame_line'], sw: 0.25, fill: st[:w] == 152 ? WOOD6 : WOOD)
            yy += (l + SHEET['kerf']) * k
          end
          xx += (st[:w] + SHEET['kerf']) * k
        end
        text(s[:strips].group_by { |st| st[:w] }.map { |wd, l| "#{l.size}x#{f1(wd)}" }.join(' '), x, y + SHEET['l'] * k + 0.05, @l_sheet, size: 5.5, font: MONO, c: INK2)
      end
      byw = strips.group_by { |s| s[:w] }.sort_by { |w, _| -w }.map do |wd, l|
        "#{f1(wd)}: #{l.sum { |s| s[:parts].size }} parts, #{format('%.1f', l.sum { |s| s[:parts].sum } / 1000.0)} m, #{l.size} strips of 96\""
      end
      box_text("#{byw.join(' · ')}. #{sheets.size} sheets 4 x 8, kerf #{f1(SHEET['kerf'])}. Parts in the strips from the top of each sheet, longest first. " \
               "UCON shop - not for the factory.", WX, WY + WH - 0.55, WW, 0.5, @l_sheet, size: 8, c: INK2)
      sheets.size
    end

    # ------------------------------------------------------------------ D-sheets (panel backs)
    # drilling scale: 1:15 (Main Kitchen) unless the tallest panel then runs off the sheet (ML Foyer: ~2.9 m -> 1:20)
    def self.dk = @dk ||= ([15, 20, 25].find { |s| @s['panels'].map { |p| p['z1'] - p['z0'] }.max / s * MM <= 6.6 } || 25).to_f
    def self.drill_panel(p, ox, oy, k)
      w = p['s1'] - p['s0']; h = p['z1'] - p['z0']
      px = ->(xb) { ox + xb * k }; pz = ->(z) { oy - z * k }
      p['rebates'].each do |r|
        a = p['s1'] - r['s1']; b = p['s1'] - r['s0']
        rect(px.(a), pz.(r['z1'] - p['z0']), (b - a) * k, (r['z1'] - r['z0']) * k, @l_sheet, stroke: MINOR, sw: 0.25, fill: [222, 222, 222])
      end
      # 2026-10-19 (AP Dining v2.0): liner slot strips B / A on the back, glued by the factory (A-511) - B shown, A dashed under it
      (p['strips'] || []).sort_by { |x| x['kind'] == 'B' ? 0 : 1 }.each do |x|
        a = p['s1'] - x['s1']; b = p['s1'] - x['s0']
        if x['kind'] == 'B'
          rect(px.(a), pz.(x['z1'] - p['z0']), (b - a) * k, (x['z1'] - x['z0']) * k, @l_sheet, stroke: [120, 95, 55], sw: 0.3, fill: [232, 214, 178])
        else
          rect(px.(a), pz.(x['z1'] - p['z0']), (b - a) * k, (x['z1'] - x['z0']) * k, @l_sheet, stroke: [120, 95, 55], sw: 0.25, dash: true)
        end
      end
      rect(ox, pz.(h), w * k, h * k, @l_sheet, stroke: INK, sw: 0.75)
      hs = @s['holes'].select { |x| x['panel'] == p['id'] }
      mit = p['mitre_start'] || p['mitre_end']
      text("#{p['id']} — BACK VIEW", ox + w * k / 2, pz.(h) - 0.52, @l_sheet, size: 9, font: SANS_MED, align: :center)
      text("#{f1(w)} x #{f1(h)} x #{f1(bu['panel_t'])}#{mit ? ' · mitre 45' : ''}", ox + w * k / 2, pz.(h) - 0.33, @l_sheet, size: 6.5, font: MONO, c: mit ? RED : INK2, align: :center)
      text("#{hs.size} x D#{f1(cl['hole_d'])} x #{f1(cl['panel_depth'])} · top up", ox + w * k / 2, pz.(h) - 0.19, @l_sheet, size: 6.5, font: MONO, c: INK2, align: :center)
      r = cl['hole_d'] / 2.0 * k; cc = 0.09
      hs.each do |hh|
        cx = px.(hh['xb']); cy = pz.(hh['zb'])
        e2 = Layout::Ellipse.new(Geom::Bounds2d.new(cx - r, cy - r, 2 * r, 2 * r))
        st = Layout::Style.new; st.stroked = true; st.stroke_width = 0.5; st.stroke_color = color(RED); st.solid_filled = false
        e2.style = st; add(e2, @l_sheet)
        line(cx - cc, cy, cx + cc, cy, @l_sheet, w: 0.25, c: RED); line(cx, cy - cc, cx, cy + cc, @l_sheet, w: 0.25, c: RED)
        text(hh['id'][-3..], cx + 0.05, cy - 0.17, @l_sheet, size: 5, font: MONO, c: RED)
      end
      last = -9
      hs.map { |x| x['xb'] }.uniq.sort.each do |xb|
        q = px.(xb); row = (q - last) < 0.32 ? 1 : 0; last = q
        line(q, oy + 0.04, q, oy + 0.14 + row * 0.13, @l_sheet, w: 0.25)
        text(f1(xb), q, oy + 0.15 + row * 0.13, @l_sheet, size: 6, font: MONO, align: :center)
      end
      hs.map { |x| x['zb'] }.uniq.sort.each do |z|
        q = pz.(z); line(ox - 0.14, q, ox - 0.03, q, @l_sheet, w: 0.25)
        text(f1(z), ox - 0.16, q - 0.06, @l_sheet, size: 6, font: MONO, align: :right)
      end
      pdim(pt2(ox, oy), pt2(ox + w * k, oy), 0.55, pt2(ox + w * k / 2, oy + 5), f1(w))
      text('strips B / A', ox + w * k / 2, oy + 0.72, @l_sheet, size: 6.5, font: MONO, c: [120, 95, 55], align: :center) unless (p['strips'] || []).empty?
      pdim(pt2(ox, oy), pt2(ox, pz.(h)), 0.62, pt2(ox - 5, oy), f1(h))
      bub(pt2(ox + w * k - 0.1, pz.(h) - 0.55), qref('mitre')) if mit
    end

    def self.drill_sheets
      k = MM / dk; gap = 0.85; avail = WW - 0.9; hmax = WH - 1.75
      all = @s['panels'].select { |p| p['holes'].positive? }
      tall, short = all.partition { |p| p['z1'] - p['z0'] > 1500 }
      pack(tall, k, gap, avail, hmax) + pack(short, k, gap, avail, hmax)
    end

    # panels in id order -> rows across the work width -> sheets (rows stacked while they fit)
    def self.pack(ps, k, gap, avail, hmax)
      sheets = []; cur = []; row = []; x = 0.0; used = 0.0; rh = 0.0
      flush = lambda do
        next if row.empty?
        if used + rh + (cur.empty? ? 0 : 1.45) > hmax && !cur.empty?
          sheets << cur; cur = []; used = 0.0
        end
        used += rh + (cur.empty? ? 0 : 1.45); cur << row; row = []; x = 0.0; rh = 0.0
      end
      ps.each do |p|
        w = (p['s1'] - p['s0']) * k
        flush.call if !row.empty? && x + w > avail
        row << p; x += w + gap; rh = [rh, (p['z1'] - p['z0']) * k].max
      end
      flush.call
      sheets << cur unless cur.empty?
      sheets
    end

    def self.page_drill(code, name, rows)
      next_page(name); header("SCALE 1:#{dk.round} · BACK VIEW · DIMENSIONS IN MM"); sheet_code(code)
      k = MM / dk; gap = 0.85; ytop = WY + 0.55
      rows.each do |row|
        hm = row.map { |p| p['z1'] - p['z0'] }.max * k
        ox = WX + 0.6
        row.each { |p| drill_panel(p, ox, ytop + hm, k); ox += (p['s1'] - p['s0']) * k + gap }
        ytop += hm + 1.45
      end
      box_text('BACK VIEW - the panel seen from the WALL side. X from the LEFT edge as seen from the back, Z from the BOTTOM edge. ' \
               "#{mfl? ? 'Holes' : 'Recesses'} D#{f1(cl['hole_d'])} x #{f1(cl['panel_depth'])} for the #{cl['make']} #{mfl? ? 'FEMALE ring' : 'male clip'}, made by the factory#{qref('drill') ? " (#{qref('drill')})" : ''}. " \
               "Coordinates also in #{@s['files']['panels_csv'].sub('{rev}', sh['tags']['Revision'])}." \
               "#{rows.flatten.any? { |p| !(p['strips'] || []).empty? } ? ' STRIPS B / A (tan, A dashed under B) glued to the back by the factory at the liner edges, as Main Kitchen v1.0: A MDF 6 x 17 at 25.7..42.7 from the panel edge, B MDF 6 x 34 on it at 8.7..42.7, full length of the edge (A-511, A-512).' : ''}",
               WX + 0.45, WY + WH - 0.55, WW - 0.45, 0.5, @l_sheet, size: 8, c: RED)
    end

    # ------------------------------------------------------------------ run
    # spec_path: the JSON; skp: the SAVED model; out: new .layout (refused if it exists); logo; data_dir: cut list + detail images
    def self.run(spec_path, skp, out, logo, data_dir)
      raise "exists, not overwriting: #{out}" if File.exist?(out)
      raise "exists, not overwriting: #{out.sub(/\.layout\z/, '.pdf')}" if File.exist?(out.sub(/\.layout\z/, '.pdf'))
      @s = JSON.parse(File.read(spec_path))
      @dk = nil
      # a snapshot written by hand / read from a model may still carry {{tokens}} - resolve them here (Main Kitchen)
      if JSON.generate(@s['sheets']).include?('{{') && defined?(UCON::RoomSnapshot)
        @s['sheets'] = UCON::RoomSnapshot.resolve(UCON::RoomSnapshot.expand(@s['sheets'], @s), UCON::RoomSnapshot::Ctx.new(@s))
      end
      @data_dir = data_dir
      @ndim = 0; @l_dm = nil; @l_q = nil; @dsty = nil; @l_vp = nil; @l_ov = nil
      @wall_no = @s['walls'].each_with_index.to_h { |w, i| [w['id'], i + 1] }
      ws = @s['walls']
      ds = drill_sheets
      plan = [['G-000', 'COVER', -> { page_cover(skp) }],
              ['G-001', title('G-001'), nil],
              ['G-002', title('G-002'), -> { page_g002('G-002', title('G-002')) }],
              ['A-100', title('A-100'), -> { page_key('A-100', title('A-100'), skp) }]]
      groups = sh['existing_groups'] || ws.map { |w| [w['id']] }
      @sheet_of = {}
      groups.each_with_index do |ids, gi|
        gw = ids.map { |i| wall(i) }
        c = "A-10#{gi + 1}"; n = title('existing', s: ids.size > 1 ? 'S' : '', ids: gname(ids))
        ids.each { |i| @sheet_of[i] = "#{c} / A-20#{@wall_no[i]} / A-30#{@wall_no[i]}" }
        plan << [c, n, -> { page_existing(c, n, gw) }]
      end
      if sh['sheet_groups']
        # 2026-10-19 (AP Office): A-20x / A-30x per GROUP of walls (sheets.sheet_groups); a group with no frames has no A-20x
        sg = sh['sheet_groups']
        sg.each_with_index do |ids, gi|
          gw = ids.map { |i| wall(i) }
          ids.each { |i| @sheet_of[i] = "A-10#{(groups.index { |g| g.include?(i) } || gi) + 1} / #{gw.any? { |w| !@s['frames'][w['id']]['frames'].empty? } ? "A-20#{gi + 1} / " : ''}A-30#{gi + 1}" }
          next if gw.all? { |w| @s['frames'][w['id']]['frames'].empty? }
          c = "A-20#{gi + 1}"; n = title('frames', id: gname(ids)); plan << [c, n, -> { page_frames(c, n, gw) }]
        end
        plan << ['A-210', title('A-210'), -> { page_clips('A-210', title('A-210')) }]
        sg.each_with_index { |ids, gi| gw = ids.map { |i| wall(i) }; c = "A-30#{gi + 1}"; n = title('panels', id: gname(ids)); plan << [c, n, -> { page_panels(c, n, gw) }] }
      else
        ws.each { |w| c = "A-20#{@wall_no[w['id']]}"; n = title('frames', id: w['id'].upcase); plan << [c, n, -> { page_frames(c, n, w) }] }
        plan << ['A-210', title('A-210'), -> { page_clips('A-210', title('A-210')) }]
        ws.each { |w| c = "A-30#{@wall_no[w['id']]}"; n = title('panels', id: w['id'].upcase); plan << [c, n, -> { page_panels(c, n, w) }] }
      end
      @s['doors'].each_with_index do |dr, i|
        c1 = format('A-5%02d', 2 * i + 1); c2 = format('A-5%02d', 2 * i + 2)
        plan << [c1, title('door', id: dr['id']), -> { page_door(skp, c1, title('door', id: dr['id']), dr) }]
        plan << [c2, title('door_details', id: dr['id']), -> { page_door_details(skp, c2, title('door_details', id: dr['id']), dr) }]
      end
      (sh['details'] || []).each do |d|
        f = case d['kind']
            when 'sections' then -> { page_sections(skp, d['code'], d['name'], d) }
            when 'mitre' then -> { page_mitre(d['code'], d['name'], d) }
            when 'stone' then -> { page_stone(d['code'], d['name'], d) }
            else -> { page_detail(d['code'], d['name'], d) }
            end
        plan << [d['code'], d['name'], f]
      end
      plan << ['A-601', title('A-601'), -> { page_3d(skp, 'A-601', title('A-601')) }]
      plan << ['A-701', title('A-701'), -> { page_a701('A-701', title('A-701')) }]
      plan << ['A-702', title('A-702'), -> { page_a702('A-702', title('A-702')) }]
      plan << ['A-703', title('A-703'), -> { page_a703('A-703', title('A-703')) }]
      ds.each_with_index do |rows, i|
        c = format('D-%02d', i + 1); ids = rows.flatten.map { |p| p['id'] }.sort; n = title('drill', first: ids.first, last: ids.last, n: ids.size); n = n.sub("#{ids.first}…#{ids.first}", ids.first) if ids.size == 1
        plan << [c, n, -> { page_drill(c, n, rows) }]
      end
      idx = plan.map { |c, n, _| [c, n] }
      start([logo], sh['tags'])
      plan.each do |c, n, f|
        begin
          c == 'G-001' ? page_g001(c, n, idx) : f.call
        rescue StandardError => e
          @log << "PAGE #{c} FAILED: #{e.class}: #{e.message} @ #{e.backtrace.first(3).join(' | ')}"
        end
      end
      @log << "pages #{idx.size}: #{idx.map(&:first).join(' ')}; dimensions #{@ndim}"
      finish(out)
    end
  end
end
