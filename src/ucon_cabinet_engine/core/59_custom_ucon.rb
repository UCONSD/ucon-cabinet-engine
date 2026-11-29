# frozen_string_literal: true
#
# UCON Cabinet Engine — core/59_custom_ucon.rb
#
# CUSTOM ELEMENTS BY UCON (spec 2026-11-27 S6). Our repeated made-to-drawing
# elements, assembled from Cesar PANELS and proposed to Cesar for USA Elements.
# The first is the hood box for a custom insert (UCON-CUSTOM-HOOD).
#
# PURE RUBY, NO SKETCHUP. Every refusal, every part and every order line is
# decided here; Generator.build_custom only draws the parts this returns.
#
# THE SPLIT, AND WHY IT IS THREE FILES:
#   custom_ucon/catalog.json   - the ELEMENT: range, panels by role, front rules.
#                                Data. A new element is a record + a template.
#   registry/cesar/...         - the PANELS it is made of (DZAK22, DZAC00): printed
#                                articles, resolved from the registry and never
#                                retyped - thickness, sheet limits, surcharges.
#   src/ucon_appliances/...    - the INSERT it holds (VCIN36GWS): the appliance
#                                catalog, every number with its printed page.
# A template is code, deliberately: how a hood box is put together is a rule,
# and the spec forbids a general constructor (S6 NOT) - one template per element.
#
# NOTHING NEW IN THE CONTRACT. What S6 row 6 calls section, custom_id, a_disegno
# and estimate are DERIVED (describe), exactly as S5 derived source_kind: the
# code says which element, the registry says it is not printed, the source_ref
# says which estimate - or that there is none yet. Points are never on the
# object (Contract v2 §1.2); the order lines carry m² and the registry carries
# the rate.

require 'json'

module UCON
  module CabinetEngine
    module CustomUcon
      module_function

      SECTION = 'custom_ucon'
      PENDING = :pending
      # Spelled here and checked in Export (85) by the same constant, so the
      # marker the order reads is the marker this file writes.
      def pending_marker
        Export::AWAITING_ESTIMATE
      end

      def catalog_path
        File.join(Registry.repo_root, 'custom_ucon', 'catalog.json')
      end

      def brands_dir
        File.join(Registry.repo_root, 'src', 'ucon_appliances', 'data', 'brands')
      end

      def catalog
        path = catalog_path
        raise "Custom catalog missing: #{path}" unless File.exist?(path)

        stamp = File.mtime(path).to_f
        if @catalog.nil? || @catalog_stamp != stamp
          @catalog = JSON.parse(File.read(path))
          @catalog_stamp = stamp
        end
        @catalog
      end

      def ids
        (catalog['items'] || {}).keys.sort
      end

      def item(id)
        (catalog['items'] || {})[id.to_s]
      end

      def custom?(code)
        !item(code).nil?
      end

      # THE INSERT IS READ FROM THE APPLIANCE CATALOG'S OWN FILES, not through
      # UCON::Appliances: the engine runs without that extension loaded, and
      # the data is the catalog. Only a hood_insert with an `insert` block counts.
      def insert(model)
        Dir.glob(File.join(brands_dir, '*.json')).sort.each do |f|
          (JSON.parse(File.read(f))['appliances'] || []).each do |a|
            next unless a['model'] == model.to_s && a['install_class'] == 'hood_insert' && a['insert']

            return a
          end
        end
        nil
      end

      # Every catalogued hood insert - what the palette offers by name.
      def insert_models
        Dir.glob(File.join(brands_dir, '*.json')).sort.flat_map do |f|
          (JSON.parse(File.read(f))['appliances'] || [])
            .select { |a| a['install_class'] == 'hood_insert' && a['insert'] }.map { |a| a['model'] }
        end
      end

      def panel(code)
        Registry.lookup(code)
      end

      def fmt(v)
        f = v.to_f.round(1)
        f == f.round ? f.round.to_s : format('%.1f', f)
      end

      def r1(v)
        f = v.to_f.round(1)
        f == f.round ? f.round : f
      end

      # ---- the entry point --------------------------------------------------
      def unit_for(id, width_mm: nil, height_mm: nil, depth_mm: nil, insert: nil,
                   insert_h_mm: nil, duct_mm: nil, front: nil, estimate: nil,
                   rows: nil, mount_bottom_mm: nil, duct_exit: nil)
        it = item(id)
        unless it
          raise ArgumentError,
                "#{id.inspect} is not a Custom element by UCON. The catalog " \
                "(custom_ucon/catalog.json) holds: #{ids.join(', ')}."
        end
        est = estimate_mode!(id, estimate)
        dims = dimensions!(id, it, width_mm, height_mm, depth_mm)
        ins = insert_spec!(id, insert, insert_h_mm, duct_mm)
        fr = front_mode!(id, it, front)
        dx = duct_exit_mode!(id, it, duct_exit)

        unit = {
          'code' => id.to_s, 'item' => it, 'template' => it['template'],
          'description' => it['description'], 'label' => it['label'],
          'width_mm' => dims['w'], 'height_mm' => dims['h'], 'depth_mm' => dims['d'],
          'object_class' => 'cabinet', 'manufacturer' => 'cesar', 'geometry_kind' => 'linear',
          'family' => catalog['section_label'],
          'mounting' => 'wall_hung',
          'mount_bottom_mm' => (mount_bottom_mm || Standards::WALL_MOUNT_BOTTOM_MM).to_f,
          'insert' => ins, 'front' => fr, 'estimate' => est, 'duct_exit' => dx
        }
        unit['parts'] = template_parts(unit)
        check_sheets!(unit)
        unit['lines'] = order_lines(unit, rows)
        unit['source_ref'] = source_ref(unit)
        unit
      end

      # PENDING ONLY WHEN SAID. nil and '' are the S5 refusal: a body that
      # forgot its estimate must not pass for one that is waiting for it.
      def estimate_mode!(id, estimate)
        return PENDING if estimate == PENDING

        e = estimate.to_s.strip
        if estimate.nil? || e.empty?
          raise ArgumentError,
                "#{id}: say where its codes come from - estimate: :pending until Elda " \
                'has quoted it, or estimate: "YYYY/NNNNN" with rows: once she has. A ' \
                'factory code needs the estimate it came from.'
        end
        unless e =~ FactoryCode::ESTIMATE_ARG
          raise ArgumentError,
                "#{id}: estimate #{e.inspect} is neither :pending nor a Metron estimate number (YYYY/NNNNN)."
        end
        e
      end

      def dimensions!(id, it, w, h, d)
        given = { 'w' => w, 'h' => h, 'd' => d }
        missing = given.select { |_k, v| v.nil? || v.to_s.strip.empty? }.keys
        unless missing.empty?
          raise ArgumentError,
                "#{id}: needs W, H and D - all three are the kitchen's " \
                "(missing: #{missing.map(&:upcase).join(', ')})."
        end
        out = {}
        given.each do |a, v|
          f = Float(v) rescue nil
          raise ArgumentError, "#{id}: #{a.upcase} #{v.inspect} is not a number." unless f && f > 0

          out[a] = r1(f)
        end
        range = it['range_mm'] || {}
        bad = out.reject { |a, v| range[a] && v >= range[a][0] && v <= range[a][1] }
        unless bad.empty?
          text = %w[w h d].map { |a| "#{a.upcase} #{range[a][0]}-#{range[a][1]}" }.join(', ')
          raise ArgumentError,
                "#{id} is made #{text} (#{it['range_status']}). " \
                "Asked: #{bad.map { |a, v| "#{a.upcase} #{fmt(v)}" }.join(', ')}."
        end
        out
      end

      # WHERE THE INSERT ZONE COMES FROM. A catalogued insert gives its body
      # height, cut-out and duct off its printed page. A stated insert_h_mm is a
      # person's number and is recorded as such - S6 row 5. An unknown model is
      # refused rather than guessed: the number it would have needed is exactly
      # the one nobody has read.
      def insert_spec!(id, model, insert_h_mm, duct_mm)
        rec = nil
        unless model.nil? || model.to_s.strip.empty?
          rec = insert(model)
          unless rec
            raise ArgumentError,
                  "#{id}: insert #{model.to_s.inspect} is not a hood insert in the appliance " \
                  'catalog (src/ucon_appliances/data/brands). Add it there from its guide, or ' \
                  'leave insert: out and state the zone height yourself with insert_h_mm:.'
          end
        end
        if rec.nil? && (insert_h_mm.nil? || insert_h_mm.to_s.strip.empty?)
          raise ArgumentError,
                "#{id}: name the insert (insert: 'VCIN36GWS') or state the height of its zone (insert_h_mm:)."
        end
        i = rec ? rec['insert'] : {}
        h_stated = !(insert_h_mm.nil? || insert_h_mm.to_s.strip.empty?)
        h = h_stated ? Float(insert_h_mm) : i['body_h_mm'].to_f
        duct_stated = !(duct_mm.nil? || duct_mm.to_s.strip.empty?)
        duct = duct_stated ? Float(duct_mm) : (i['duct_in'] ? (i['duct_in']['default'] * 25.4).round(1) : nil)
        {
          'model' => rec && rec['model'],
          'h_mm' => r1(h), 'h_source' => h_stated ? 'stated by the person building it' : i['source'],
          'cutout_w_mm' => i['cutout_w_mm'], 'cutout_d_mm' => i['cutout_d_mm'],
          'cutout_source' => i['source'],
          'transition_h_mm' => i['transition_h_mm'],
          # S7: where the transition comes up through the horizontal - all three
          # off the same printed page (p.136), carried so the hole is placed by
          # the insert and not by us.
          'transition_wd_mm' => i['duct_opening_mm'],
          'duct_axis_from_wall_mm' => i['duct_axis_from_wall_mm'],
          'trim_d_mm' => i['trim_d_mm'],
          'duct_mm' => duct && r1(duct),
          'duct_source' => duct_stated ? 'stated by the person building it' : i['duct_source']
        }
      end

      # WHERE THE DUCT LEAVES THE BOX (core 1.9.38, S7). 'top' cuts the top
      # panel, 'wall' cuts nothing there - the box has no back panel. Both are
      # stated as ASSUMED in the catalog; the default is its, not this file's.
      def duct_exit_mode!(id, it, duct_exit)
        dh = it['duct_holes'] || {}
        mode = (duct_exit.nil? || duct_exit.to_s.empty?) ? dh['exit_default'] : duct_exit.to_s
        unless Array(dh['exit_options']).include?(mode)
          raise ArgumentError, "#{id}: duct_exit #{duct_exit.inspect} - one of #{Array(dh['exit_options']).join(' / ')}."
        end
        mode
      end

      # THE TWO DUCT HOLES (core 1.9.38, spec S7; LA probe 1021: the horizontal
      # was named "hole for duct" and had none - six faces, no inner loop).
      # Placed by the insert's own page: across on the bottom cut-out's axis,
      # front to back on duct_axis_from_wall_mm from the back of the trim, the
      # trim centred on the cut-out - the same rule the appliance module's
      # planning body draws the transition with, so the two agree by
      # construction and not by coincidence. Without the insert's numbers
      # (insert_h_mm only) nothing is placed: the hole is requested in words.
      def duct_holes(unit, cut, mid, tf, tc)
        ins = unit['insert']
        it = unit['item']
        dh = it['duct_holes'] || {}
        wd = ins['transition_wd_mm']
        return {} unless cut && wd && ins['duct_axis_from_wall_mm'] && ins['trim_d_mm']

        id = unit['code']
        w = unit['width_mm'].to_f
        c = dh['clearance_mm'].to_f
        ax = w / 2.0
        trim_back = cut['y'] + cut['d'] / 2.0 + ins['trim_d_mm'].to_f / 2.0
        ay = trim_back - ins['duct_axis_from_wall_mm'].to_f
        tw = wd[0].to_f
        td = wd[1].to_f
        # A TRANSITION WIDER THAN THE MIDDLE COMPARTMENT is a conflict, said on
        # the hole and in the notes - NOT a refusal. It happens only on a middle
        # someone narrowed by hand (duct_mm: 152 gives 330 against VCIN36GWS's
        # 349): S6 AC-1 builds exactly that to reproduce the LA v0.31 prototype,
        # and the prototype really had this collision. The catalogue's own rule
        # (10 in duct + 100 = 354) clears it.
        conflict = if tw > mid
                     "the #{fmt(tw)} transition is wider than the #{fmt(mid)} middle compartment - " \
                       'it would stand on a divider; widen the middle (duct_mm) or check the insert'
                   end
        # Across: clipped to the middle compartment - a divider stands on the
        # horizontal and must keep its bearing. Front to back: the clearance.
        hw = [tw + 2 * c, mid].min
        hd = td + 2 * c
        src = "#{ins['cutout_source']} (#{ins['model']}: transition #{fmt(tw)} x #{fmt(td)}, axis " \
              "#{fmt(ins['duct_axis_from_wall_mm'])} from the trim back); clearance #{fmt(c)} ASSUMED"
        out = {
          'horizontal' => { 'shape' => 'rect', 'x' => r1(ax - hw / 2), 'y' => r1(ay - hd / 2),
                            'w' => r1(hw), 'd' => r1(hd), 'axis_y' => r1(ay), 'source' => src,
                            'what' => 'duct transition', 'conflict' => conflict }.reject { |_k, v| v.nil? }
        }
        if unit['duct_exit'] == 'top' && ins['duct_mm']
          dia = ins['duct_mm'].to_f + 2 * c
          if dia > mid
            raise ArgumentError,
                  "#{id}: a #{fmt(ins['duct_mm'])} duct with #{fmt(c)} clearance (#{fmt(dia)}) does not fit " \
                  "the middle compartment of #{fmt(mid)}."
          end
          out['top'] = { 'shape' => 'round', 'x' => r1(ax), 'y' => r1(ay), 'dia' => r1(dia),
                         'source' => "duct #{fmt(ins['duct_mm'])} (#{ins['duct_source']}); clearance #{fmt(c)} ASSUMED",
                         'what' => 'duct' }
        end
        [out['horizontal'], out['top']].compact.each do |h|
          y0 = h['shape'] == 'round' ? h['y'] - h['dia'] / 2.0 : h['y']
          y1 = h['shape'] == 'round' ? h['y'] + h['dia'] / 2.0 : h['y'] + h['d']
          next if y0 >= 0 && y1 <= unit['depth_mm'].to_f

          raise ArgumentError,
                "#{id}: the #{h['what']} hole (#{fmt(y0)}..#{fmt(y1)} from the front) does not fit a depth of " \
                "#{fmt(unit['depth_mm'])}."
        end
        out
      end

      # THE HOLES OF ONE PART AS POLYGONS, in the box frame (core 1.9.39, S7b).
      # What Geometry.slab_with_holes draws as inner loops - pure, so the shape
      # and the order of the drawing can be checked without SketchUp. A round
      # hole is a regular polygon with its vertices ON the circle: never a curve
      # (see slab_with_holes for why), and never smaller than the stated D at
      # a vertex - between vertices it is short by r(1 - cos(pi/n)), 0,3 mm at
      # D 274 and 48 sides.
      ROUND_SEGMENTS = 48

      def hole_polygon_mm(h, segments = ROUND_SEGMENTS)
        if h['shape'] == 'round'
          r = h['dia'].to_f / 2.0
          (0...segments).map do |i|
            a = 2 * Math::PI * i / segments
            [(h['x'].to_f + r * Math.cos(a)).round(3), (h['y'].to_f + r * Math.sin(a)).round(3)]
          end
        else
          x = h['x'].to_f
          y = h['y'].to_f
          [[x, y], [x + h['w'].to_f, y], [x + h['w'].to_f, y + h['d'].to_f], [x, y + h['d'].to_f]]
        end
      end

      # S7c (core 1.9.40): WHICH HOLE WALLS ARE SOFT. A hole with more than four
      # sides is a polygon standing in for a curve (the round duct hole is a
      # 48-gon, hole_polygon_mm): its vertical wall edges are soft + smooth in
      # Geometry.slab_with_holes. A rectangle (the insert's cut-out) keeps its
      # four corners drawn - they are corners.
      def soft_hole_wall?(pts)
        pts.to_a.length > 4
      end

      # How many edges of a slab with these holes stay DRAWN after
      # slab_with_holes: the box 12; a soft-walled hole only its top and
      # bottom outlines (2n); a rectangle 4 + 4 + its 4 corners. Probe 1033
      # compares the hood top with this number.
      def visible_slab_edges(holes)
        12 + holes.sum { |h| soft_hole_wall?(h) ? 2 * h.length : 3 * h.length }
      end

      # Every hole a part is drawn with: the insert's cut-out in the bottom and
      # the duct hole of S7. A 'none' record is a sentence, not a hole.
      def part_holes(p)
        out = []
        out << hole_polygon_mm(p['cutout'].merge('shape' => 'rect')) if p['cutout']
        dh = p['duct_hole']
        out << hole_polygon_mm(dh) if dh && !dh['none']
        out
      end

      def front_mode!(id, it, front)
        f = it['front'] || {}
        mode = (front.nil? || front.to_s.empty?) ? f['default'] : front.to_s
        unless Array(f['options']).include?(mode)
          raise ArgumentError, "#{id}: front #{front.inspect} - one of #{Array(f['options']).join(' / ')}."
        end
        mode
      end

      # ---- the template -----------------------------------------------------
      #
      # LOCAL FRAME, the engine's own: x 0..W left to right looking at the
      # front, y 0 at the carcass front plane growing towards the wall, z 0 at
      # the box bottom. A part is an axis-aligned slab; sx/sy/sz are its sizes.
      def template_parts(unit)
        case unit['template']
        when 'hood_box' then hood_box_parts(unit)
        else raise ArgumentError, "#{unit['code']}: template #{unit['template'].inspect} is not written"
        end
      end

      def hood_box_parts(unit)
        it = unit['item']
        id = unit['code']
        w = unit['width_mm'].to_f
        h = unit['height_mm'].to_f
        d = unit['depth_mm'].to_f
        fin = it['panels']['finish']['code']
        car = it['panels']['carcass']['code']
        tf = panel(fin)['depth_mm'].to_f   # a sheet's thickness lives in depth_mm (registry note)
        tc = panel(car)['depth_mm'].to_f
        ins = unit['insert']
        inner = w - 2 * tf

        cut = nil
        if ins['cutout_w_mm']
          cw = ins['cutout_w_mm'].to_f
          cd = ins['cutout_d_mm'].to_f
          back = it['bottom_cutout_from_back_mm'].to_f
          if cw > inner || cd + back > d
            raise ArgumentError,
                  "#{id}: the #{ins['model']} cut-out #{fmt(cw)} x #{fmt(cd)} (#{ins['cutout_source']}) " \
                  "does not fit a bottom #{fmt(inner)} x #{fmt(d)} with #{fmt(back)} kept at the back."
          end
          cut = { 'x' => r1((w - cw) / 2), 'y' => r1(d - back - cd), 'w' => r1(cw), 'd' => r1(cd),
                  'source' => ins['cutout_source'] }
        end

        hz = tf + ins['h_mm'].to_f                    # horizontal sits on the insert body
        top_z = h - tc
        comp_z = hz + tc
        comp_h = top_z - comp_z
        need = ins['transition_h_mm'] ? ins['transition_h_mm'].to_f - tc : 1.0
        if comp_h < need
          why = ins['transition_h_mm'] ? "the #{fmt(ins['transition_h_mm'])} duct transition of #{ins['model']} " \
                                          "(#{ins['cutout_source']}) needs #{fmt(need)} above the horizontal" :
                                         'nothing is left above the horizontal'
          raise ArgumentError,
                "#{id}: H #{fmt(h)} is too low - bottom #{fmt(tf)} + insert zone #{fmt(ins['h_mm'])} + " \
                "horizontal #{fmt(tc)} + top #{fmt(tc)} leaves #{fmt(comp_h)} for the compartments, and #{why}."
        end

        c = it['compartments']
        mid = [c['middle_min_mm'].to_f, ins['duct_mm'] ? ins['duct_mm'] + c['duct_clearance_mm'].to_f : 0].max
        side_c = (inner - mid - 2 * tc) / 2.0
        if side_c <= 0
          raise ArgumentError,
                "#{id}: W #{fmt(w)} leaves no side compartments around a middle one of #{fmt(mid)}."
        end
        d1 = tf + side_c
        d2 = d1 + tc + mid
        holes = duct_holes(unit, cut, mid, tf, tc)
        top_hole = holes['top']
        top_hole ||= { 'none' => if unit['duct_exit'] == 'wall'
                                   'no hole: the duct leaves through the wall behind the box, which has no back panel'
                                 elsif holes.empty?
                                   'no hole drawn: the insert is not named, so its duct axis is not known - requested'
                                 else
                                   'no hole drawn: the duct size is not known - requested'
                                 end }

        parts = [
          part('side_w', 'side W finished', fin, 'finish', 0, 0, 0, tf, d, h),
          part('side_e', 'side E finished', fin, 'finish', w - tf, 0, 0, tf, d, h),
          part('bottom', 'bottom finished, cut-out for the insert', fin, 'finish', tf, 0, 0, inner, d, tf)
            .merge('cutout' => cut),
          part('horizontal', 'horizontal segment over the insert, hole for duct and wire', car, 'carcass',
               tf, 0, hz, inner, d, tc).merge('hole' => true, 'duct_hole' => holes['horizontal']),
          part('top', 'top', car, 'carcass', tf, 0, top_z, inner, d, tc).merge('duct_hole' => top_hole),
          part('divider_1', 'divider 1', car, 'carcass', d1, 0, comp_z, tc, d, comp_h),
          part('divider_2', 'divider 2', car, 'carcass', d2, 0, comp_z, tc, d, comp_h)
        ]
        parts + front_parts(unit, tf)
      end

      # THE FRONT. One fixed panel on clips by default (Andriy, LA v0.31); two
      # hinged doors on request (Alta Vista); and over 1200 never one panel,
      # whatever was asked (Elda's rule) - the joint is at the centre.
      def front_parts(unit, tf)
        f = unit['item']['front']
        w = unit['width_mm'].to_f
        h = unit['height_mm'].to_f
        t = Standards::FRONT_T_MM.to_f
        side = f['reveal_side_mm'].to_f
        fh = h - f['reveal_top_mm'].to_f
        clip = f['clip_inset_mm'].to_f
        two = unit['front'] == 'hinged_2' || (w - 2 * side) > f['max_width_mm'].to_f
        clips_on_sides = unit['front'] == 'clips'
        if two
          fw = (w - 2 * side - f['centre_gap_mm'].to_f) / 2.0
          xs = [side, w - side - fw]
        else
          fw = w - 2 * side
          xs = [side]
        end
        xs.each_with_index.map do |x, i|
          name = if unit['front'] == 'hinged_2' then "front #{i.zero? ? 'L' : 'R'} hinged"
                 elsif two then "front panel #{i + 1} of 2, fixed on clips"
                 else 'front panel fixed on clips'
                 end
          pt = part(xs.length == 1 ? 'front' : "front_#{i + 1}", name, nil, 'front', x, -t, 0, fw, t, fh)
          if clips_on_sides
            # ONTO THE FINISHED SIDES, at their centre line - 1017b moved them
            # there from 75 in off the panel edge, which put them in the open
            # compartments. A panel at the centre joint has no side behind its
            # inner edge: that edge is recorded as unsupported, not invented.
            cx = []
            cx << r1(tf / 2) if i.zero?
            cx << r1(w - tf / 2) if i == xs.length - 1
            pt['clips_xz_mm'] = cx.product([r1(clip), r1(fh - clip)])
            pt['clip_note'] = two ? 'the centre edge has no finished side behind it - its fixing is open (Elda)' : nil
          end
          pt
        end
      end

      def part(key, name, code, role, x, y, z, sx, sy, sz)
        { 'key' => key, 'name' => name, 'code' => code, 'role' => role,
          'x' => r1(x), 'y' => r1(y), 'z' => r1(z), 'sx' => r1(sx), 'sy' => r1(sy), 'sz' => r1(sz) }
      end

      # The face of a slab: the two sizes that are not its thickness.
      def face_mm(p)
        dims = [p['sx'], p['sy'], p['sz']]
        thin = dims.index(dims.min)
        dims.each_with_index.reject { |_v, i| i == thin }.map(&:first)
      end

      # A PANEL MUST FIT ITS SHEET. The limits are the printed article's
      # (registry width_range / height_range), so a 1300-tall side in DZAK22
      # passes and a box nobody can cut is refused before it is drawn.
      def check_sheets!(unit)
        unit['parts'].each do |p|
          next unless p['code']

          pan = panel(p['code'])
          a, b = face_mm(p).sort
          wmax = pan['width_range_mm'][1]
          hmax = pan['height_range_mm'][1]
          next if a <= wmax && b <= hmax

          raise ArgumentError,
                "#{unit['code']}: #{p['name']} #{fmt(a)} x #{fmt(b)} is larger than a #{p['code']} " \
                "sheet (#{wmax} x #{hmax}, registry #{pan['family']})."
        end
      end

      # ---- the order --------------------------------------------------------
      #
      # ONE LINE PER PIECE, the way Elda quoted Alta Vista (a row per panel).
      # Panels in MQ, area of the piece; fronts in PZ. The rate and the 0,5 m²
      # minimum are the registry's and Elda's, never written here.
      def order_lines(unit, rows)
        est = unit['estimate']
        map = rows.is_a?(Hash) ? rows.each_with_object({}) { |(k, v), o| o[k.to_s] = v } : {}
        if est != PENDING && !rows.is_a?(Hash)
          raise ArgumentError,
                "#{unit['code']}: estimate #{est} needs rows: - which row of it each part is " \
                "(#{unit['parts'].map { |p| p['key'] }.join(', ')})."
        end
        unit['parts'].map do |p|
          front = p['role'] == 'front'
          code = p['code']
          src = "#{pending_marker} - #{catalog['section_label']}, #{unit['code']}, part #{p['key']}"
          if est != PENDING
            r = map[p['key']]
            if r.nil?
              raise ArgumentError,
                    "#{unit['code']}: part #{p['key']} has no row in estimate #{est}. If Elda left it " \
                    'out, her composition differs from ours and must be compared before it is built ' \
                    '(decisions 2026-09-03), not built around.'
            end
            r = r.is_a?(Hash) ? r.each_with_object({}) { |(k, v), o| o[k.to_s] = v } : { 'row' => r }
            src = FactoryCode.estimate_source!(unit['code'], est, r['row'])
            if front
              code = r['code'].to_s.strip
              unless code =~ FactoryCode::FRN_RE
                raise ArgumentError,
                      "#{unit['code']}: part #{p['key']} needs its FRN code off estimate #{est} " \
                      "(got #{r['code'].inspect})."
              end
            end
          end
          fa, fb = face_mm(p)
          variants = [{ 'key' => 'PIECE',
                        'value' => "#{p['name']}: #{fmt(fa)} x #{fmt(fb)} x #{fmt([p['sx'], p['sy'], p['sz']].min)} mm",
                        'label' => "#{fmt(fa)}x#{fmt(fb)}" }]
          if p['cutout']
            c = p['cutout']
            variants << { 'key' => 'CUT-OUT FOR THE INSERT',
                          'value' => "#{fmt(c['w'])} x #{fmt(c['d'])} mm, #{fmt(unit['item']['bottom_cutout_from_back_mm'])} " \
                                     "from the back, centred - #{unit['insert']['model']}",
                          'source_ref' => c['source'] }
          elsif p['key'] == 'bottom'
            variants << { 'key' => 'CUT-OUT FOR THE INSERT', 'value' => 'REQUESTED - size per the insert template, not known here' }
          end
          if p['hole']
            variants << { 'key' => 'CUTOUT FOR ELECTRICAL SOCKET', 'value' => 'Foro per presa luce - for duct and wire',
                          'source_ref' => 'estimate 2026/30830 row 74; registry panels_linear_elements surcharges' }
          end
          # WITH A CUT-OUT (S7). The piece is ordered cut; what Cesar charges for
          # the cut is Elda's to say and is not chosen here (S6 findings, open 5).
          if (hh = p['duct_hole']) && !hh['none']
            size = hh['shape'] == 'round' ? "round D #{fmt(hh['dia'])}" : "#{fmt(hh['w'])} x #{fmt(hh['d'])}"
            variants << { 'key' => 'WITH CUT-OUT FOR THE DUCT',
                          'value' => "#{hh['what']}: #{size} mm, centre #{fmt(hh['shape'] == 'round' ? hh['x'] : hh['x'] + hh['w'] / 2)} " \
                                     "from the box left / #{fmt(unit['depth_mm'].to_f - (hh['shape'] == 'round' ? hh['y'] : hh['axis_y']))} " \
                                     'from the back - surcharge open (Elda)',
                          'source_ref' => hh['source'] }
          elsif p['key'] == 'horizontal'
            variants << { 'key' => 'WITH CUT-OUT FOR THE DUCT', 'value' => 'REQUESTED - size per the insert, not known here' }
          end
          {
            'code' => front ? (code.to_s.empty? ? nil : code) : code,
            'qty' => front ? 1 : (fa * fb / 1_000_000.0).round(3),
            'um' => front ? 'PZ' : 'MQ',
            'origin' => front ? 'chosen' : 'implied',
            'source_ref' => src,
            'variants' => variants
          }
        end
      end

      def source_ref(unit)
        if unit['estimate'] == PENDING
          "#{pending_marker} - #{catalog['section_label']}, #{unit['code']} (custom_ucon/catalog.json); " \
            'no Metron estimate yet'
        else
          rows = unit['lines'].map { |l| l['source_ref'][/row (\d+)/, 1] }.compact.uniq
          "Metron estimate #{unit['estimate']} rows #{rows.join(', ')}"
        end
      end

      # ---- the contract record ------------------------------------------------
      def attributes_for(unit)
        u = unit
        fronts = u['parts'].select { |p| p['role'] == 'front' }
        ins = u['insert']
        variants = [
          { 'key' => 'COMPOSITION',
            'value' => "#{u['label']}: #{u['parts'].length - fronts.length} panels " \
                       "(#{u['item']['panels']['finish']['code']} finish, #{u['item']['panels']['carcass']['code']} carcass) " \
                       "+ #{fronts.length} FRN front#{fronts.length > 1 ? 's' : ''}, one order line per piece",
            'source_ref' => 'custom_ucon/catalog.json' },
          { 'key' => 'FRONT',
            'value' => u['front'] == 'hinged_2' ? '2 hinged doors' :
                       "#{fronts.length} fixed panel#{fronts.length > 1 ? 's' : ''} on clips, removable for hood service" },
          { 'key' => 'INSERT',
            'value' => "#{ins['model'] || 'not named'} - zone #{fmt(ins['h_mm'])} high" \
                       "#{ins['duct_mm'] ? ", duct #{fmt(ins['duct_mm'])}" : ', duct not known'}",
            'source_ref' => [ins['h_source'], ins['duct_source']].compact.uniq.join('; ') }
        ]
        clips = fronts.flat_map { |p| Array(p['clips_xz_mm']) }
        unless clips.empty?
          variants << { 'key' => 'CLIPS',
                        'value' => "#{clips.length} clips onto the finished sides (centre line), x/z from the box " \
                                   "left/bottom: #{clips.map { |x, z| "#{fmt(x)}/#{fmt(z)}" }.join('; ')} - " \
                                   "installer's hardware, not drawn" }
        end
        attrs = {
          'schema_version'  => Contract::SCHEMA_VERSION,
          'object_class'    => u['object_class'],
          'manufacturer'    => u['manufacturer'],
          'family'          => u['family'],
          'unit_type'       => "#{u['description']} - ELEMENTO A DISEGNO",
          'geometry_kind'   => 'linear',
          'width_mm'        => u['width_mm'],
          'height_mm'       => u['height_mm'],
          'depth_mm'        => u['depth_mm'],
          'mounting'        => 'wall_hung',
          'mount_bottom_mm' => u['mount_bottom_mm'],
          'opening'         => u['front'] == 'hinged_2' ? 'doors' : 'fixed',
          'front_height_mm' => fronts.first && fronts.first['sz'],
          'code'            => u['code'],
          'code_status'     => 'PRELIMINARY',
          'status'          => 'PLANNING',
          'source_ref'      => u['source_ref'],
          'variants'        => variants,
          'companion_refs'  => u['lines'],
          'notes'           => notes_for(u)
        }
        attrs.reject { |_k, v| v.nil? }
      end

      def notes_for(u)
        parts = []
        parts << if u['estimate'] == PENDING
                   "#{pending_marker}: drawn and NOT ordered - it waits for Elda's estimate, and " \
                     'the order lists it apart until then.'
                 else
                   "ELEMENTO A DISEGNO, quoted in Metron estimate #{u['estimate']}: her codes and rows, " \
                     'our dimensions - compare her drawing with this one (decisions 2026-09-03).'
                 end
        parts << "#{catalog['section_label']} #{u['code']}, a UCON element and not a Cesar article: " \
                 'the panels it is made of are printed articles, the element is not.'
        parts << "Range #{u['item']['range_status']}."
        parts << "Front adds #{Standards::FRONT_T_MM} mm in front of the #{fmt(u['depth_mm'])} carcass."
        if (cut = u['parts'].find { |p| p['cutout'] })
          parts << "Bottom cut-out #{fmt(cut['cutout']['w'])} x #{fmt(cut['cutout']['d'])} from #{cut['cutout']['source']}; " \
                   "its position (#{fmt(u['item']['bottom_cutout_from_back_mm'])} from the back) is ASSUMED."
        end
        u['parts'].each do |p|
          hh = p['duct_hole']
          next unless hh

          parts << if hh['none']
                     "Top: #{hh['none']}."
                   else
                     "#{p['key'].capitalize}: cut-out for the #{hh['what']} on the insert's duct axis; " \
                       "clearance #{fmt(u['item']['duct_holes']['clearance_mm'])} ASSUMED." \
                       "#{hh['conflict'] ? " CONFLICT: #{hh['conflict']}." : ''}"
                   end
        end
        parts << 'Panels are invoiced at a 0,5 m2 minimum each (registry) - Elda prices it.'
        parts << 'Hangs; no plinth. code_status PRELIMINARY until Elda or Giorgio confirm in writing (domain rule 2).'
        parts.join(' ')
      end

      # WHAT S6 ROW 6 LISTS, derived and never stored - see the header.
      def describe(attrs)
        a = attrs || {}
        code = a['code'].to_s
        src = a['source_ref'].to_s
        m = src.match(FactoryCode::ESTIMATE_RE)
        pending = src.start_with?(pending_marker)
        {
          'section'     => custom?(code) ? SECTION : nil,
          'custom_id'   => custom?(code) ? code : nil,
          'a_disegno'   => !code.empty? && !FactoryCode.catalog_article?(code),
          'source_kind' => pending ? 'factory_pending' : (m ? 'factory_order' : nil),
          'estimate'    => pending ? PENDING : (m && m[1])
        }
      end
    end
  end
end
