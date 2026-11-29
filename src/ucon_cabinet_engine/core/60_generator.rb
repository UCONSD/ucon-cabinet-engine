# frozen_string_literal: true
#
# UCON Cabinet Engine — core/60_generator.rb
#
# The forward generator (Roadmap M1.4): article code in, coded placeholder
# component out. All catalog facts come from the registry; all working
# standards from 10_standards.rb; the attribute schema from 20_contract.rb.
#
# Representation (settled on B80601 and inherited here):
#   * carcass = one volume, exterior envelope only (§6.2)
#   * front   = one slab drawn flush with the carcass outline; the 1.5 mm
#     reveal per side is recorded data, deliberately not drawn
#   * plinth  = recessed, vertical end edges hidden
#
# The front is a single slab even for drawer units — front splits are interior
# configuration by our standards and stay undrawn until a drawing needs them.
# attributes_for is pure (no SketchUp) so the whole mapping is headless-testable.

module UCON
  module CabinetEngine
    module Generator
      module_function

      # Placement: a new unit lands on the floor (z = 0). If a UCON unit is
      # selected when building, the new one continues the run - flush to the
      # selected unit's right edge, inheriting its orientation (a rotated run
      # keeps its direction); the visual joint comes from the reveal, so no
      # gap. Nothing selected -> origin.
      def placement_transform(model, new_unit = nil)
        @last_joint = nil
        sel = selected_unit(model)
        return Geom::Transformation.new unless sel

        sel_attrs = Contract.read(sel.definition)
        # A CURVED UNIT ON EITHER SIDE OF THE QUESTION takes the curved path:
        # the same side rule, laid out in views (Placement.seat_beside).
        curved_new = new_unit && new_unit['placement_desc']
        if sel_attrs['geometry_kind'].to_s == 'curved' || curved_new
          return curved_placement(model, sel, sel_attrs, new_unit)
        end
        span = span_for_attrs(sel_attrs)
        # Nothing we can measure: land at the origin, where it is obvious the
        # run was not continued. The old code read the missing width as 0.0 and
        # dropped the new unit exactly on top of the selected one - a lie that
        # looked like a placement.
        return Geom::Transformation.new unless span

        # ---- BEHIND, NOT BESIDE ------------------------------------------
        #
        # A sheet is the first element in this engine that does not continue a
        # run. Everything below asks WHICH SIDE - left, right, or the turn at a
        # corner - because every element so far stood in the row. A panel behind
        # base units stands across the BACK of the row, and the question "which
        # side" has no answer for it.
        #
        # So it seats at the selected unit's own origin - no x offset at all,
        # because the panel starts where the person said it starts - and steps
        # back along that unit's OWN y by that unit's depth. Its own thickness
        # then grows further back from there, which is what the box does. Two
        # 1200 panels across four 600 units means selecting the first unit and
        # then the third: the person places the joints, because the catalog
        # prices the area and says nothing about where a board is cut.
        #
        # The selected unit's depth, NOT the panel's: the same trap that was
        # caught at the corner on 2026-08-24, where the new element's depth
        # turned a filler onto the wall. What the panel must clear is the run.
        if new_unit && Registry.sheet_panel?(new_unit)
          back = (sel_attrs['depth_mm'] || 0).to_f
          if back <= 0
            raise ArgumentError,
                  "#{sel_attrs['code']} states no depth, so there is no back to " \
                  'stand behind. Select a unit that carries one.'
          end

          behind = sel.transformation *
                   Geom::Transformation.translation(Geom::Vector3d.new(0, back.mm, 0))
          o = behind.origin
          return Geom::Transformation.translation(Geom::Vector3d.new(0, 0, -o.z)) * behind
        end

        # ---- ON THE SAME WALL, NOT BESIDE --------------------------------
        #
        # ANDRIY'S RULE, and it fixes a bug the run logic could only ever get
        # right by luck: "Я выделяю кабинет. Полка генерируется по задней стене,
        # к которой этот кабинет приторочен."
        #
        # A shelf is not a run element. It butts against nothing, it is cut to
        # any length, and it hangs wherever a person wants it - so "which side
        # of the selected unit" is the wrong question, exactly as it was for the
        # sheet panel above. What a shelf actually needs from the selection is
        # THE WALL: the plane the cabinet's back is against, and the direction
        # that cabinet faces.
        #
        # What went wrong without this: a shelf built off an ISLAND unit
        # inherited the island's facing, and was then dragged to the north wall,
        # where everything faces the other way. It ended up back-to-front - its
        # front symbols, the light and its label pointing into the plaster. The
        # placement was never checked because it looked right in plan.
        #
        # Its BACK lands on the selected unit's back, which is where the wall is;
        # its own depth then comes forward from there into the room. x is zero
        # for the sheet panel's reason - the person places it, and the catalog
        # prices a length without an opinion about where it starts.
        if new_unit && new_unit['object_class'].to_s == 'shelf'
          back = (sel_attrs['depth_mm'] || 0).to_f
          if back <= 0
            raise ArgumentError,
                  "#{sel_attrs['code']} states no depth, so there is no wall behind it to " \
                  'hang a shelf on. Select a unit that carries one.'
          end

          y = back - (new_unit['depth_mm'] || 0).to_f
          on_wall = sel.transformation *
                    Geom::Transformation.translation(Geom::Vector3d.new(0, y.mm, 0))
          o = on_wall.origin
          return Geom::Transformation.translation(Geom::Vector3d.new(0, 0, -o.z)) * on_wall
        end

        # ON TOP OF, so the x offset is zero: it starts where the run it stands
        # on starts. The lift itself is in base_z_mm and not here - the box is
        # drawn from z0 upward, exactly as a wall unit's is.
        if new_unit && new_unit['stands_on_top_mm']
          on = sel.transformation
          o  = on.origin
          return Geom::Transformation.translation(Geom::Vector3d.new(0, 0, -o.z)) * on
        end

        new_span = new_span_mm(new_unit)
        side = placement_side(model, sel, span, new_unit, new_span)
        forced = new_unit && new_unit['force_side'].to_s
        side = forced.to_sym if %w[left right].include?(forced)
        new_width_mm = new_unit && new_unit['width_mm']
        new_depth_mm = new_unit && new_unit['depth_mm']
        if side == :blocked
          # A corner continues round its turn, which is not a side of this row.
          if sel_attrs['geometry_kind'].to_s == 'corner'
            side = :right
          else
            raise ArgumentError,
                  "Both sides of #{sel_attrs['code']} are taken.\n\n" \
                  "The rule is right first, then left - and a #{(new_span[1] - new_span[0]).round} mm " \
                  'unit fits on neither side without overlapping a neighbour in the same row. ' \
                  'Select the unit at the end of the run, or make room. Nothing was drawn.'
          end
        end

        # THE TURN. If the selected unit is a corner and the side the rule chose
        # is the corner's WASTED end - the one facing the perpendicular wall -
        # the run does not continue, it turns. Everything about where it lands
        # is in Placement.corner_turn_seat, pinned by a check against the turn
        # Andriy placed by hand in Avenida Primavera.
        turn = corner_turn_for(sel_attrs, span, side, new_width_mm, new_depth_mm)
        if turn
          x, y, angle = turn
          shifted = sel.transformation *
                    Geom::Transformation.translation(Geom::Vector3d.new(x.mm, y.mm, 0)) *
                    Geom::Transformation.rotation(Geom::Point3d.new(0, 0, 0),
                                                  Geom::Vector3d.new(0, 0, 1),
                                                  angle.degrees)
          o = shifted.origin
          return Geom::Transformation.translation(Geom::Vector3d.new(0, 0, -o.z)) * shifted
        end

        # RIGHT steps past this unit's high end. LEFT steps back by the NEW
        # element's own width, because a unit is drawn from its origin forwards
        # - so to sit on the left its origin must land that much before this
        # one's low end. Without the new width there is nothing to step back by
        # and the run continues right, which is what it always did.
        #
        # :blocked - both sides attached - ALSO BUILDS, on the right. Andriy,
        # 2026-08-24: "if it lands on the wrong side I can always move it with
        # the mouse; what matters is that the run continues." So the rule still
        # STATES that both sides are taken, because that is a fact and a check
        # holds it, and the policy of what to do about it lives here, in the
        # caller, where a person decided it. Never blocking beats never being
        # wrong: a unit in the wrong place can be dragged, a unit that was not
        # built has to be asked for twice.
        # Seated by the NEW unit's own span, so a corner - whose span starts
        # below 0 and has no width - lands on the left as well (core 1.9.11).
        offset =
          if side == :left
            span[0] - new_span[1]
          else
            span[1] - new_span[0]
          end

        t = sel.transformation
        shifted = t * Geom::Transformation.translation(Geom::Vector3d.new(offset.mm, 0, 0))
        # pin to the floor regardless of where the selected unit sits
        o = shifted.origin
        Geom::Transformation.translation(Geom::Vector3d.new(0, 0, -o.z)) * shifted
      end

      # ---- mirrors (core 1.9.30, 7612 bathrooms, Andriy 2026-10-14) -----------
      #
      # Bathroom Collection printed p.182-185. THE BOOK PRINTS NO CODE ('specchiera'
      # in the Code column), so the registry rows carry UCON keys (UCON-MIR-...) and
      # say so; and it prints no frame width, no depth and no fixing - the family
      # holds 20 / 35 as drawing assumptions (BL-19). What the order needs from a
      # mirror is its MODEL + SIZE (the key) and three choices the page prints
      # outside any code: the frame, the light and anti-fog. Those are VARIANTS
      # (Contract v2 §1.4) - order lines with no article code of their own - and
      # never carry the points, which stay in the registry for reference.
      #
      # Drawn the way the drawings draw glass (probe 684, Andriy): the frame in its
      # finish, the pane white and opaque, and the reading on the hatch - pairs of
      # 45 degree lines on the elevation tag, Symbols.glass_hatch.
      MIRROR_FRAMES = { 'Black' => [25, 25, 25], 'White' => [245, 245, 245],
                        'Champagne' => [201, 174, 128] }.freeze
      MIRROR_LIGHTS = { 'front' => 'Front light', 'front+back' => 'Front light + backlight' }.freeze
      MIRROR_FRAME_KEY = 'FRAME'
      MIRROR_LIGHT_KEY = 'LIGHT'
      MIRROR_ANTIFOG_KEY = 'ANTI-FOG'

      def mirror_frames(unit)
        Array((unit['mirror'] || {})['versions']).flat_map { |v| Array(v['frame']) }.uniq
      end

      def mirror_lights(unit)
        Array((unit['mirror'] || {})['versions']).map { |v| v['light'] }.compact.uniq
      end

      # The three choices as variants. PURE, so the suite can hold it.
      def mirror_variants(unit, frame, light, anti_fog)
        frames = mirror_frames(unit)
        lights = mirror_lights(unit)
        src = unit['source_ref']
        out = []
        unless frames.empty?
          raise ArgumentError, "Frame #{frame.inspect}: this mirror is printed in #{frames.join(' / ')}" unless frames.include?(frame)
          out << { 'key' => MIRROR_FRAME_KEY, 'value' => frame, 'label' => "Frame: #{frame}", 'source_ref' => src }
        end
        raise ArgumentError, "Light #{light.inspect}: this mirror is printed with #{lights.join(' / ')}" unless lights.include?(light)
        out << { 'key' => MIRROR_LIGHT_KEY, 'value' => MIRROR_LIGHTS[light] || light,
                 'label' => "#{MIRROR_LIGHTS[light] || light}, #{(unit['mirror'] || {})['light']}", 'source_ref' => src }
        out << { 'key' => MIRROR_ANTIFOG_KEY, 'value' => 'Yes', 'label' => 'Anti-fog', 'source_ref' => src } if anti_fog
        out
      end

      def mirror_choice(attrs)
        v = Array((attrs || {})['variants'])
        light_v = (v.find { |x| x['key'] == MIRROR_LIGHT_KEY } || {})['value']
        { 'frame' => (v.find { |x| x['key'] == MIRROR_FRAME_KEY } || {})['value'],
          'light' => MIRROR_LIGHTS.key(light_v) || 'front',
          'anti_fog' => v.any? { |x| x['key'] == MIRROR_ANTIFOG_KEY } }
      end

      def mirror_attributes(unit, variants, bottom_mm)
        a = attributes_for(unit)
        a.delete('opening_method')
        a.delete('front_height_mm')
        a['opening']         = 'none'
        a['mounting']        = 'wall_hung'
        a['mount_bottom_mm'] = bottom_mm
        a['variants']        = variants
        a['notes'] = [a['notes'], (unit['mirror'] || {})['code_note']].compact.join(' ')
        a
      end

      # Geometry in the definition: back on y 0, face toward -y (the way every
      # unit here faces), x 0..W, bottom at bottom_mm.
      def draw_mirror(model, definition, unit, frame, bottom_mm)
        e = definition.entities
        e.erase_entities(e.to_a) unless e.length.zero?
        m = unit['mirror'] || {}
        w = unit['width_mm'].to_f; h = unit['height_mm'].to_f; d = unit['depth_mm'].to_f
        f = (m['frame_mm'] || 20).to_f; z0 = bottom_mm.to_f
        black = Geometry.material(model, 'UCON_Edge_Black', [0, 0, 0])
        rgb = MIRROR_FRAMES[frame] || MIRROR_FRAMES['Black']
        frame_mat = Geometry.material(model, "UCON_Mirror_Frame_#{frame || 'none'}", rgb)
        white = Geometry.material(model, 'UCON CAD White', [255, 255, 255])
        g = Geometry.box(e, 'MIRROR_FRAME', 0, -d, z0, w, d, h, frame_mat)
        g.entities.grep(Sketchup::Edge).each { |x| x.material = black }
        glass = e.add_group; glass.name = 'MIRROR_GLASS'
        inset = frame.nil? ? 0.0 : f
        y = -d - 1.0
        pts = [[inset, y, z0 + inset], [w - inset, y, z0 + inset], [w - inset, y, z0 + h - inset], [inset, y, z0 + h - inset]]
        face = glass.entities.add_face(pts.map { |px, py, pz| Geom::Point3d.new(px.mm, py.mm, pz.mm) })
        face.material = white; face.back_material = white
        glass.entities.grep(Sketchup::Edge).each { |x| x.material = black }
        sym = e.add_group; sym.name = 'SYM_FRONT_GLASS_1'
        gw = w - 2 * inset; gh = h - 2 * inset; ys = y - 0.5
        rect = [[inset, z0 + inset], [inset + gw, z0 + inset], [inset + gw, z0 + inset + gh], [inset, z0 + inset + gh]]
        rect.each_index { |j| a = rect[j]; b = rect[(j + 1) % 4]; sym.entities.add_line([a[0].mm, ys.mm, a[1].mm], [b[0].mm, ys.mm, b[1].mm]) }
        Symbols.glass_hatch(inset, z0 + inset, gw, gh).each do |a, b|
          sym.entities.add_line([a[0].mm, ys.mm, a[1].mm], [b[0].mm, ys.mm, b[1].mm])
        end
        Symbols.finalize(sym, Symbols.tag(model, Symbols::TAG_FRONT), Symbols.symbol_material(model))
        definition
      end

      # Placement: over the selected unit, centred on it and on its back face;
      # with nothing selected, at the origin.
      def mirror_placement(model, unit)
        sel = selected_unit(model)
        return Geom::Transformation.new unless sel

        c = sel.definition.entities.grep(Sketchup::Group).find { |g| g.name == 'CARCASS' }
        b = c ? c.bounds : sel.definition.bounds
        xc = (b.min.x + b.max.x) / 2.0
        sel.transformation * Geom::Transformation.translation(Geom::Vector3d.new(xc - unit['width_mm'].mm / 2.0, b.max.y, 0))
      end

      def build_mirror(model, code, unit)
        m = unit['mirror'] || {}
        frame = mirror_frames(unit).include?('Black') ? 'Black' : mirror_frames(unit).first
        variants = mirror_variants(unit, frame, mirror_lights(unit).first, false)
        bottom = (m['bottom_mm'] || 1250).to_i
        placement = mirror_placement(model, unit)
        model.start_operation("UCON: build #{code}", true)
        begin
          definition = model.definitions.add("CESAR_#{code}_#{Time.now.strftime('%Y%m%d_%H%M%S')}")
          draw_mirror(model, definition, unit, frame, bottom)
          Contract.write!(definition, mirror_attributes(unit, variants, bottom))
          instance = model.active_entities.add_instance(definition, placement)
          instance.name = "Cesar #{code} — #{unit['description']}"
          model.selection.clear
          model.selection.add(instance)
          model.commit_operation
          instance
        rescue StandardError
          model.abort_operation
          raise
        end
      end

      # ---- integrated washbasins (core 1.9.31, 7612 bathrooms, Andriy 2026-10-16)
      #
      # Bathroom Collection printed p.132: LVBP04 (central waste) and LVBF05 (slot
      # drain), integrated in a 1.2 / 2.2 cm MDi or ceramic top. UNLIKE A MIRROR
      # THE BOWL HAS A REAL CODE, so it is a numbered row of its own; the waste of
      # the central-waste basin is a second article (PLT008IX / PLT008, 'Excluding
      # waste') and rides as a COMPANION line, chosen, never a variant.
      #
      # Where it sits is read off the page: front edge 80 behind the top's front,
      # 100 deep. It is drawn INSIDE the stone and the stone is NOT cut (decision
      # 2026-08-28: cutting Andriy's geometry is not this engine's business) - so
      # what the drawings read is the rim, one millimetre above the top, and the
      # drain; the bowl body is there for a section and for the MEP points.
      WASHBASIN_LIFT_MM   = 1.0
      WASHBASIN_DRAIN_MM  = 40.0   # drawing only: the waste is not dimensioned on p.132
      WASHBASIN_SIDE_MIN_MM = 30.0 # stone or carcass left either side of the bowl
      WASHBASIN_TOP_T_MM  = 22.0   # assumed when no top is found over the unit (7612: 828 -> 850)
      WASHBASIN_NO_WASTE  = 'none'

      def washbasin_wastes(unit)
        Array((unit['washbasin'] || {})['wastes'])
      end

      def washbasin_default_waste(unit)
        w = washbasin_wastes(unit)
        (w.find { |x| x['default'] } || w.first || {})['code']
      end

      # The waste as a companion line. PURE, so the suite can hold it.
      def washbasin_companions(unit, waste_code)
        return [] if waste_code.nil? || waste_code.to_s.empty? || waste_code.to_s == WASHBASIN_NO_WASTE

        w = washbasin_wastes(unit).find { |x| x['code'] == waste_code }
        unless w
          printed = washbasin_wastes(unit).map { |x| x['code'] }
          raise ArgumentError,
                "Waste #{waste_code.inspect}: #{printed.empty? ? 'this basin prints no waste of its own' : "this basin is printed with #{printed.join(' / ')}"}"
        end
        [{ 'code' => w['code'], 'qty' => 1, 'um' => 'PZ', 'origin' => 'chosen', 'source_ref' => unit['source_ref'] }]
      end

      def washbasin_choice(attrs)
        line = Array((attrs || {})['companion_refs']).find { |l| l['code'].to_s.start_with?('PLT') }
        { 'waste' => line ? line['code'] : WASHBASIN_NO_WASTE }
      end

      # Does this bowl belong in that unit? A row is printed for ONE carcass depth
      # (x28 for D.47, x38 for D.62) and has to leave carcass either side. PURE:
      # nil when it fits, else the reason.
      def washbasin_refusal(unit, unit_depth_mm, unit_width_mm)
        wb = unit['washbasin'] || {}
        want = wb['for_unit_depth_mm'].to_f
        if want.positive? && unit_depth_mm.to_f.positive? && (unit_depth_mm.to_f - want).abs > 20
          return "#{unit['code']} is printed for D.#{(want / 10).round} units and this unit is " \
                 "#{unit_depth_mm.round} deep - take the D.#{(unit_depth_mm.to_f / 10).round} row of the same width"
        end
        if unit_width_mm.to_f.positive? && unit['width_mm'].to_f + 2 * WASHBASIN_SIDE_MIN_MM > unit_width_mm.to_f
          return "#{unit['code']} is #{unit['width_mm']} wide and the unit #{unit_width_mm.round} - " \
                 "less than #{WASHBASIN_SIDE_MIN_MM.round} mm would be left either side"
        end
        nil
      end

      # The bowl in the basin's own frame: y 0 = the back of the top (the wall),
      # toward -y the front. PURE.
      def washbasin_rect(unit, top_depth_mm)
        wb = unit['washbasin'] || {}
        d = unit['depth_mm'].to_f
        y_front = -(top_depth_mm.to_f - (wb['front_setback_mm'] || 80).to_f)
        y_back = y_front + d
        if y_back > -10.0
          raise ArgumentError,
                "#{unit['code']} is #{d.round} deep with its front #{(wb['front_setback_mm'] || 80)} behind the " \
                "top's edge, and the top is only #{top_depth_mm.round} deep - the bowl would run into the wall"
        end
        { 'x0' => 0.0, 'x1' => unit['width_mm'].to_f, 'y_front' => y_front, 'y_back' => y_back }
      end

      def washbasin_attributes(unit, companions, top_z_mm, top_depth_mm, found_top)
        a = attributes_for(unit)
        a.delete('opening_method')
        a.delete('front_height_mm')
        a['opening']         = 'none'
        a['mounting']        = 'wall_hung'
        a['mount_bottom_mm'] = (top_z_mm.to_f - unit['height_mm'].to_f).round
        if companions.empty? then a.delete('companion_refs') else a['companion_refs'] = companions end
        wb = unit['washbasin'] || {}
        where = "Integrated in the top: top surface #{top_z_mm.round} mm, top #{top_depth_mm.round} deep, " \
                "bowl front #{(wb['front_setback_mm'] || 80)} behind the top's front edge" \
                "#{found_top ? '' : ' (NO TOP FOUND over the unit - top level and depth assumed)'}."
        a['notes'] = [a['notes'], where, wb['waste_note']].compact.reject(&:empty?).join(' ')
        a
      end

      def draw_washbasin(model, definition, unit, top_depth_mm, top_z_mm)
        e = definition.entities
        e.erase_entities(e.to_a) unless e.length.zero?
        r = washbasin_rect(unit, top_depth_mm)
        w = unit['width_mm'].to_f; d = unit['depth_mm'].to_f; h = unit['height_mm'].to_f
        z_top = top_z_mm.to_f
        black = Geometry.material(model, 'UCON_Edge_Black', [0, 0, 0])
        white = Geometry.material(model, 'UCON CAD White', [255, 255, 255])
        # the body stops 1 mm under the stone surface, so nothing z-fights
        g = Geometry.box(e, 'WASHBASIN_BOWL', 0, r['y_front'], z_top - h, w, d, h - 1.0, white)
        g.entities.grep(Sketchup::Edge).each { |x| x.material = black }
        rim = e.add_group; rim.name = 'WASHBASIN_RIM'
        z = (z_top + WASHBASIN_LIFT_MM).mm
        pts = [[0, r['y_front']], [w, r['y_front']], [w, r['y_back']], [0, r['y_back']]].map { |x, y| Geom::Point3d.new(x.mm, y.mm, z) }
        rim.entities.add_edges(pts + [pts.first])
        if (unit['washbasin'] || {})['drain'].to_s == 'slot'
          ys = (r['y_front'] + 15.0).mm
          rim.entities.add_line(Geom::Point3d.new(25.mm, ys, z), Geom::Point3d.new((w - 25).mm, ys, z))
        else
          c = Geom::Point3d.new((w / 2).mm, ((r['y_front'] + r['y_back']) / 2).mm, z)
          rim.entities.add_circle(c, Z_AXIS, (WASHBASIN_DRAIN_MM / 2).mm, 24)
        end
        rim.entities.grep(Sketchup::Edge).each { |x| x.material = black }
        definition
      end

      # The cabinet the basin goes in: one selected unit, a cabinet.
      def selected_vanity(model)
        model.selection.grep(Sketchup::ComponentInstance).find do |i|
          a = (Contract.read(i.definition) rescue nil)
          a && a['code'] && %w[cabinet corner_unit].include?(a['object_class'].to_s)
        end
      end

      # The top over a unit: a stamped worktop first (SinkMark's rule), else any
      # group on a Worktop tag (the bathroom tops are drawn, not stamped). Its
      # plan must hold the unit's centre and it must start at or above the
      # carcass top. nil when there is none.
      def top_over(model, inst)
        c = inst.bounds.center
        zmin = inst.bounds.max.z - 5.mm
        over = lambda do |e|
          b = e.bounds
          b.min.x <= c.x && c.x <= b.max.x && b.min.y <= c.y && c.y <= b.max.y && b.min.z >= zmin
        end
        ents = model.active_entities.select { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }
        stamped = ents.select do |e|
          a = (Contract.read(e) rescue nil)
          a = (Contract.read(e.definition) rescue nil) if a.nil? || a['object_class'].nil?
          a && a['object_class'].to_s == 'worktop' && over.call(e)
        end
        tagged = ents.select { |e| e.layer.name =~ /worktop/i && over.call(e) }
        (stamped.empty? ? tagged : stamped).min_by { |e| e.bounds.min.z }
      end

      # Placement over the selected unit, centred on its carcass, back on its
      # back face; and the top's level and depth in that frame.
      def washbasin_placement(model, unit)
        sel = selected_vanity(model)
        raise ArgumentError, 'Select the vanity unit the basin sits in, then build the basin - it is centred on that unit.' unless sel

        cg = sel.definition.entities.grep(Sketchup::Group).find { |g| g.name == 'CARCASS' }
        b = cg ? cg.bounds : sel.definition.bounds
        sattr = Contract.read(sel.definition)
        # the unit's own stated size, not its carcass box (the box leaves out the front)
        why = washbasin_refusal(unit, (sattr['depth_mm'] || (b.max.y - b.min.y).to_mm).to_f,
                                (sattr['width_mm'] || (b.max.x - b.min.x).to_mm).to_f)
        raise ArgumentError, why if why

        inv = sel.transformation.inverse
        top = top_over(model, sel)
        if top
          tb = top.bounds
          corners = (0..7).map { |i| tb.corner(i).transform(inv) }
          top_z = corners.map(&:z).max.to_mm
          top_front = corners.map(&:y).min.to_mm
        else
          top_z = b.max.z.to_mm + WASHBASIN_TOP_T_MM
          top_front = b.min.y.to_mm - 30.0
        end
        top_depth = b.max.y.to_mm - top_front
        xc = (b.min.x + b.max.x) / 2.0
        tr = sel.transformation * Geom::Transformation.translation(Geom::Vector3d.new(xc - unit['width_mm'].mm / 2.0, b.max.y, 0))
        { tr: tr, top_z: top_z, top_depth: top_depth, found_top: !top.nil?, over: sattr['code'] }
      end

      def build_washbasin(model, code, unit)
        pl = washbasin_placement(model, unit)
        companions = washbasin_companions(unit, washbasin_default_waste(unit))
        model.start_operation("UCON: build #{code}", true)
        begin
          definition = model.definitions.add("CESAR_#{code}_#{Time.now.strftime('%Y%m%d_%H%M%S')}")
          draw_washbasin(model, definition, unit, pl[:top_depth], pl[:top_z])
          Contract.write!(definition, washbasin_attributes(unit, companions, pl[:top_z], pl[:top_depth], pl[:found_top]))
          instance = model.active_entities.add_instance(definition, pl[:tr])
          instance.name = "Cesar #{code} — #{unit['description']} (in #{pl[:over]})"
          model.selection.clear
          model.selection.add(instance)
          model.commit_operation
          instance
        rescue StandardError
          model.abort_operation
          raise
        end
      end

      def selected_unit(model)
        model.selection.grep(Sketchup::ComponentInstance).find do |i|
          # a Tangram F has no code (none is printed) and is a unit all the same
          i.definition.get_attribute(Contract::DICTIONARY, 'code') ||
            i.definition.get_attribute(Contract::DICTIONARY, 'geometry_kind') == 'curved'
        end
      end

      # ---- a curved unit beside the run (2026-09-27) ----------------------
      # The rule is Andriy's and unchanged - right, or left when the right is
      # taken - and every number is decided in Placement (seat_beside, the
      # views, joint_verdict), where the headless suite can reach it. What is
      # here is only the reading of the model and the Geom arithmetic.
      attr_reader :last_joint

      # How placement sees an instance: box, curved or fixed, its width, its
      # two ends. nil for what it cannot measure (a corner stays on its path).
      def placement_desc_of(inst)
        a = Contract.read(inst.definition)
        return nil unless a['width_mm']

        if a['geometry_kind'].to_s == 'curved'
          mirrored = inst.definition.get_attribute('UCON_TANGRAM', 'hand').to_s == 'mirrored'
          if a['code'].to_s.empty?
            return { kind: :fixed, width: a['width_mm'].to_f,
                     ends: Placement.fixed_ends(a['depth_mm'].to_f, mirrored) }
          end
          plan = (Registry.lookup(a['code'])['plan_geometry'] || {})['ends']
          return nil unless plan

          { kind: :curved, width: a['width_mm'].to_f, ends: Placement.curved_ends(plan, mirrored) }
        else
          return nil if a['geometry_kind'].to_s == 'corner'

          { kind: :box, width: a['width_mm'].to_f, ends: Placement.box_ends(a['depth_mm'].to_f) }
        end
      rescue StandardError
        nil
      end

      def geom_motion(m)
        Geom::Transformation.translation(Geom::Vector3d.new(m[1].mm, m[2].mm, 0)) *
          Geom::Transformation.rotation(Geom::Point3d.new(0, 0, 0), Geom::Vector3d.new(0, 0, 1), m[0].degrees)
      end

      # The box frame of an instance at one of its ends, in world coordinates.
      def view_transform(inst, desc, side)
        inst.transformation * geom_motion(Placement.view(desc, side))
      end

      # Which side is free, measured in views: the selected unit's view at
      # that end, against each neighbour's view at the end that would touch.
      def curved_side(model, sel, desc)
        attached = { right: false, left: false }
        mine = Contract.read(sel.definition)
        %i[right left].each do |side|
          vs = view_transform(sel, desc, side)
          xv = Geom::Vector3d.new(1, 0, 0).transform(vs); xv.normalize!
          yv = Geom::Vector3d.new(0, 1, 0).transform(vs); yv.normalize!
          model.entities.grep(Sketchup::ComponentInstance).each do |other|
            next if other == sel

            od = placement_desc_of(other) or next
            a  = Contract.read(other.definition)
            vo = view_transform(other, od, side == :right ? :left : :right)
            oy = Geom::Vector3d.new(0, 1, 0).transform(vo); oy.normalize!
            offset = (vo.origin - vs.origin).dot(yv).to_mm
            next unless Placement.same_row?(mine['mounting'], a['mounting'], oy.dot(yv), offset)

            lo, hi = [0.0, od[:width]].map do |x|
              (Geom::Point3d.new(x.mm, 0, 0).transform(vo) - vs.origin).dot(xv).to_mm
            end.minmax
            w = desc[:width]
            hit = side == :right ? (hi > w && (lo - w).abs <= Placement::SNAP_MM) : (lo < 0 && hi.abs <= Placement::SNAP_MM)
            attached[side] ||= hit
          end
        end
        return :left if attached[:right] && !attached[:left]

        :right
      end

      def curved_placement(model, sel, sel_attrs, new_unit)
        sdesc = placement_desc_of(sel)
        unless sdesc
          raise ArgumentError, "#{sel_attrs['code'] || 'this unit'} cannot be measured for a curved " \
                               'neighbour - select a straight or a Tangram unit.'
        end
        if new_unit && (Registry.sheet_panel?(new_unit) || new_unit['object_class'].to_s == 'shelf' ||
                        new_unit['stands_on_top_mm'])
          raise ArgumentError, 'A panel, a shelf or a top element is placed off a STRAIGHT unit; ' \
                               'select one beside the Tangram.'
        end
        ndesc = (new_unit && new_unit['placement_desc']) ||
                { kind: :box, width: (new_unit && new_unit['width_mm']).to_f,
                  ends: Placement.box_ends((new_unit && new_unit['depth_mm']).to_f) }
        side = curved_side(model, sel, sdesc)
        seat = Placement.seat_beside(sdesc, ndesc, side)
        @last_joint = Placement.joint_verdict(*seat[:ends])
        unless @last_joint[:clean]
          # WOULD THE OTHER HAND JOIN? A Tangram module is one code for both
          # hands, so the most useful thing a warning can say is often that.
          if %i[curved fixed].include?(ndesc[:kind])
            other = ndesc.merge(ends: { left: ndesc[:ends][:right], right: ndesc[:ends][:left] })
            if Placement.joint_verdict(*Placement.seat_beside(sdesc, other, side)[:ends])[:clean]
              @last_joint = @last_joint.merge(text: "#{@last_joint[:text]}; the other hand joins clean - " \
                                                    'switch Hand in the Unit Properties panel')
            end
          end
          warn_joint(@last_joint)
        end
        shifted = sel.transformation * geom_motion(seat[:motion])
        o = shifted.origin
        Geom::Transformation.translation(Geom::Vector3d.new(0, 0, -o.z)) * shifted
      end

      # A WARNING, NOT A REFUSAL - Andriy, 2026-09-27. The unit is built; the
      # message comes after, off the timer, so it never blocks the operation.
      def warn_joint(verdict)
        msg = "Placed, with a warning: #{verdict[:text]}."
        puts "UCON: #{msg}"
        UI.start_timer(0, false) { UI.messagebox(msg) } if defined?(UI) && UI.respond_to?(:start_timer)
      rescue StandardError
        nil
      end

      # What a unit occupies along its own x, as [lo, hi]. ONE implementation:
      # run_extent_mm reads its high end and the place tool asks the same
      # question when it snaps a joint. It used to be written twice.
      def span_for_attrs(attrs)
        return Placement.span_mm(width_mm: attrs['width_mm'].to_f) if attrs['width_mm']
        return nil unless attrs['corner_geometry'] && attrs['code']

        unit = begin
          Registry.lookup(attrs['code'])
        rescue StandardError
          nil
        end
        return nil unless unit

        Placement.span_mm(carcass_mm: unit['carcass_length_mm'],
                          nominal_mm: attrs['corner_geometry'].to_s.split('x').first.to_i,
                          execution:  unit['execution'])
      end

      # nil unless the selected unit is a corner AND the chosen side is its
      # wasted end. The execution letter is what says which end that is, and it
      # lives in the registry rather than on the object, so it is looked up.
      def corner_turn_for(sel_attrs, span, side, new_width_mm, _new_depth_mm)
        return nil unless sel_attrs['geometry_kind'].to_s == 'corner'
        return nil unless new_width_mm && sel_attrs['depth_mm']

        unit = begin
          Registry.lookup(sel_attrs['code'])
        rescue StandardError
          nil
        end
        return nil unless unit

        turn_end = Placement.corner_turn_end(unit['execution'])
        return nil unless Placement.turning?(side, turn_end)

        # THE RUN'S depth, which at a corner is the corner's own - not the new
        # element's. A shallow filler joins the run at its FRONT, exactly as
        # B70501 does at d.350 in the 620 run of Avenida Primavera.
        Placement.corner_turn_seat(span, turn_end, new_width_mm,
                                   sel_attrs['depth_mm'].to_f,
                                   FILLER_MM, Standards::FRONT_GAP_MM)
      end

      # The SketchUp half of the side rule: gather what already touches the
      # selected unit, in ITS frame, and let the pure rule decide. Everything
      # that can be got wrong about geometry is here; everything that can be
      # got wrong about the decision is in Placement.side_beside, where a
      # headless check can reach it.
      # ---- THE GAP BESIDE THE SELECTED UNIT, MEASURED (core 1.9.14) ---------
      # Rays out of each end of the selected unit's CARCASS along its own x,
      # on a 3 x 2 grid (low / middle / high, front / back), first visible
      # face hit within REACH that is not the unit's own. Placement.filler_side picks the side and the
      # smallest reading. Returns a hash for the picker, or raises in a sentence.
      MEASURE_REACH_MM = 2000

      def measure_filler_gap(model, max_mm = Placement::FILLER_REACH_MM)
        sel = selected_unit(model)
        raise ArgumentError, 'Select the unit the filler goes beside, then measure.' unless sel

        attrs = Contract.read(sel.definition) || {}
        span = span_for_attrs(attrs)
        raise ArgumentError, "#{attrs['code']} cannot be measured along a run." unless span

        world = model.respond_to?(:edit_transform) && model.active_path ? model.edit_transform * sel.transformation : sel.transformation
        body = sel.definition.entities.grep(Sketchup::Group).find { |g| g.name == 'CARCASS' }
        bb = body ? body.bounds : sel.definition.bounds
        y0 = bb.min.y.to_mm + 20; y1 = bb.max.y.to_mm - 20
        z0 = bb.min.z.to_mm; z1 = bb.max.z.to_mm
        zs = [z0 + 30, (z0 + z1) / 2.0, z1 - 30]
        ys = [y0, y1]
        xv = Geom::Vector3d.new(1, 0, 0).transform(world); xv.normalize!
        # Each ray starts 5 mm INSIDE the unit's own end and skips the unit's own
        # faces: started outside, a neighbour standing flush would put the start
        # inside the neighbour and read its FAR face (live run 214, 2026-09-30).
        shoot = lambda do |x_end, dir|
          ys.product(zs).map do |y, z|
            face = Geom::Point3d.new(x_end.mm, y.mm, z.mm).transform(world)
            pt   = Geom::Point3d.new((x_end - dir * 5).mm, y.mm, z.mm).transform(world)
            v    = dir.positive? ? xv : xv.reverse
            hit = nil
            8.times do
              hit = model.raytest([pt, v], true)
              break unless hit && hit[1].include?(sel)

              pt = hit[0].offset(v, 0.1.mm)
              hit = nil
            end
            next nil unless hit

            d = (hit[0] - face).dot(v).to_mm
            d.between?(-1.0, MEASURE_REACH_MM) ? [d, 0.0].max : nil
          end
        end
        right = shoot.call(span[1], 1)
        left  = shoot.call(span[0], -1)
        side, reading = Placement.filler_side(right, left, max_mm)
        { 'side' => side, 'code' => attrs['code'], 'reading' => reading,
          'width_mm' => reading && side ? reading['min_mm'].floor : nil,
          'right' => Placement.gap_reading(right), 'left' => Placement.gap_reading(left) }
      end

      # The new unit's span along its own x: [0, width] for a straight one, the
      # corner's node span for a corner (Placement.span_mm), nil-safe.
      def new_span_mm(unit)
        u = unit || {}
        w = u['width_clear_mm'] || u['width_mm']
        return [0.0, w.to_f] if w
        if u['corner_geometry'] && u['carcass_length_mm'] && u['execution']
          sp = Placement.span_mm(carcass_mm: u['carcass_length_mm'],
                                 nominal_mm: u['corner_geometry'].to_s.split('x').first.to_i,
                                 execution:  u['execution'])
          return sp if sp
        end
        [0.0, 0.0]
      end

      # THE SIDE RULE, READ OFF THE MODEL (core 1.9.11). Every unit in the model
      # - nested in groups too, and the drawn passage door - that stands in the
      # new unit's row: parallel, coplanar at the front, overlapping in HEIGHT.
      # Then Placement.side_for: right if the new unit fits there, else left,
      # else :blocked. See 22_placement.rb for the rule and why it changed.
      def placement_side(model, sel, span, new_unit = nil, new_span = nil)
        world = ->(tr) { model.respond_to?(:edit_transform) && model.active_path ? model.edit_transform * tr : tr }
        t    = world.call(sel.transformation)
        xv   = Geom::Vector3d.new(1, 0, 0).transform(t); xv.normalize!
        yv   = Geom::Vector3d.new(0, 1, 0).transform(t); yv.normalize!
        z0   = (base_z_mm(new_unit) rescue 0.0).to_f
        h    = (new_unit && new_unit['height_mm']).to_f
        new_z = h.positive? ? [z0, z0 + h] : [-1.0e6, 1.0e6]

        spans = []
        row_candidates(model.entities, Geom::Transformation.new, sel, 0).each do |other, ot, other_span|
          axis = Geom::Vector3d.new(0, 1, 0).transform(ot); axis.normalize!
          offset = (ot.origin - t.origin).dot(yv).to_mm
          zs = world_z_range(other, ot)
          next unless Placement.same_row_3d?(axis.dot(yv), offset, new_z[0], new_z[1], zs[0], zs[1])

          ends = other_span.map do |x|
            (Geom::Point3d.new(x.mm, 0, 0).transform(ot) - t.origin).dot(xv).to_mm
          end
          spans << ends.minmax
        end

        ns = new_span || new_span_mm(new_unit)
        Placement.side_for(span[0], span[1], ns[0], ns[1], spans)
      end

      # [instance, world transformation, span along its x] for everything that
      # can occupy a place in a row. UCON units are not entered; plain groups
      # and components are, three levels deep, because a run can be grouped.
      def row_candidates(entities, tr, sel, depth, out = [])
        entities.each do |e|
          next unless e.is_a?(Sketchup::ComponentInstance) || e.is_a?(Sketchup::Group)
          next if e == sel

          et = tr * e.transformation
          defn = e.respond_to?(:definition) ? e.definition : e.entities.parent
          a = e.is_a?(Sketchup::ComponentInstance) ? (Contract.read(defn) rescue {}) : {}
          if a && a['code'] && a['depth_mm']
            sp = span_for_attrs(a)
            out << [e, et, sp] if sp
            next
          end
          w = defn.get_attribute('UCON_CUSTOM', 'width_mm') rescue nil
          if w
            out << [e, et, [0.0, w.to_f]]
            next
          end
          row_candidates(e.respond_to?(:definition) ? e.definition.entities : e.entities, et, sel, depth + 1, out) if depth < 3
        end
        out
      end

      def world_z_range(inst, world_tr)
        bb = inst.respond_to?(:definition) ? inst.definition.bounds : inst.entities.parent.bounds
        zs = (0..7).map { |k| bb.corner(k).transform(world_tr).z.to_mm }
        zs.minmax
      end

      # ---- corner units ---------------------------------------------------
      #
      # A corner unit is not a wider cabinet: its carcass is not symmetric and
      # its footprint is not its box. Decoded from printed p.42 with Andriy,
      # 2026-08-17:
      #
      #   * the LETTER in the code is the EXECUTION — which end carries the
      #     door and the 8x8 filler. S = door at the left end, D = mirrored.
      #     Turning a corner unit round would put its front against the wall,
      #     so the mirror is a different article, and a U-shaped kitchen needs
      #     both. The door's own hand (LH/RH) is the ordinary per-order
      #     hinge_side and changes nothing in the code.
      #   * the 8x8 is ONE solid L: front leg 80 along the wall, return 80
      #     projecting FORWARD of the front plane, both 22 thick, inner faces
      #     flush. Door and filler share the front height, so door 75 shortens
      #     both.
      #   * the printed W notation is the NODE, not the box: second number =
      #     depth + 80, first = nominal length along the door wall. Nominal
      #     minus carcass = WASTED SPACE, the unreachable corner depth. It is
      #     drawn as edges only on its own tag, because it is space that must
      #     stay free, not something we sell.
      WASTED_TAG = 'UCON — Wasted space'
      FILLER_MM  = 80

      # Said once, in the group name and in the notes, spelled the same both
      # times so a search for it finds every place the claim is made.
      CUTOUT_LABEL = '(cutout: INDICATIVE)'
      # AND ITS SIBLING, 2026-08-26. A glass DOOR is not an appliance APERTURE
      # and the two must not wear one label: an aperture's rails come from a
      # machine's published specification and are INDICATIVE of it, while a
      # glass door's frame is a number UCON declared because the catalog prints
      # none. Andriy read the glass chapter, the Unit-structure pages, the
      # technical pages and the filler table himself and confirmed the absence -
      # then set 25 and said to draw it CAD-style. So the label says DECLARED,
      # which is a different claim from INDICATIVE and has to look different in
      # an outliner.
      GLASS_FRAME_LABEL = '(frame: DECLARED)'

      # GLASS_RGB WAS HERE AND IS DELETED, 2026-08-26 (Andriy). It was a cool
      # grey chosen on 2026-08-22 to be "plainly not the front's white" - and
      # 205,214,218 sat close enough to the 164,178,187 SketchUp paints on an
      # unpainted BACK face that the drawing read as a modelling error. He
      # looked at the west wall and asked whether he was seeing the reverse of
      # a surface. He was not; he was seeing our own decision. A colour that
      # makes a correct drawing look wrong has failed at the only job it had.
      #
      # The pane now takes its own door's material and the glass is said by the
      # hatch - see draw_front_slab, and HATCH_ANGLE_DEG in 70_symbols.
      # A reservation reads as a warning, not as a material. Same red the
      # appliance module already uses for the void above a housing, so the two
      # halves of one concept look like one concept in the model.
      VOID_RGB  = [214, 69, 65].freeze
      # A niche is decided, so it does not shout. Grey, not red.
      OPENING_RGB = [150, 156, 160].freeze

      # Reach of the selected unit along its own +x, in millimetres, or nil.
      # A corner carries no width by contract, so its reach comes from the
      # registry: the node it occupies, read through the execution letter.
      def run_extent_mm(definition)
        span = span_for_attrs(Contract.read(definition))
        span && span[1]
      end

      def corner_parts(unit, front_height_mm = nil)
        s        = Standards
        carcass  = unit['carcass_length_mm']
        door     = unit['door_width_mm']
        depth    = unit['depth_mm']
        nominal  = unit['corner_geometry'].to_s.split('x').first.to_i
        front_h  = front_height_mm || unit['height_mm']
        front_y  = front_y_mm
        back_y   = front_y + s::FRONT_T_MM
        out_y    = back_y - FILLER_MM
        wasted   = nominal - carcass
        left     = unit['execution'] == 'left'

        if left
          door_x = 0
          fill_l = door
          # 77, NOT 80, AND THE 3 MM IS THE FRONT GAP. The catalog prints this
          # panel as 8x8 and that is the NOMINAL. The leg that runs along the
          # width is the one the neighbouring run meets, and the run's FRONT
          # stands FRONT_GAP_MM proud of its carcass - so a leg of a full 80
          # overshoots the front it is supposed to meet by exactly that gap.
          # Measured in Avenida Primavera 2026-08-24; the return leg, which
          # meets nothing, keeps its 80. (A UCON decision, its scope recorded - learned rule 4.)
          out_x  = fill_l + FILLER_MM - s::FRONT_GAP_MM
          in_x   = out_x - s::FRONT_T_MM
          plan   = [[fill_l, back_y], [out_x, back_y], [out_x, out_y],
                    [in_x, out_y], [in_x, front_y], [fill_l, front_y]]
          wasted_x = carcass
        else
          door_x = carcass - door
          fill_l = door_x - FILLER_MM
          out_x  = fill_l + s::FRONT_GAP_MM
          in_x   = out_x + s::FRONT_T_MM
          plan   = [[fill_l + FILLER_MM, back_y], [out_x, back_y], [out_x, out_y],
                    [in_x, out_y], [in_x, front_y], [fill_l + FILLER_MM, front_y]]
          wasted_x = -wasted
        end

        { carcass: carcass, depth: depth, door: door, door_x: door_x,
          front_h: front_h, front_y: front_y, filler_plan: plan,
          wasted: wasted, wasted_x: wasted_x, nominal: nominal }
      end

      # Every part of a corner unit, drawn into a definition. Extracted from
      # build so that CHANGING the execution redraws it by the same path -
      # a second copy of this would be a second chance to update only one.
      def draw_corner(definition, unit, model)
        s = Standards
        e = definition.entities
        p = corner_parts(unit)
        z0 = base_z_mm(unit)

        draw_plinth(e, unit, model)

        front_mat = Geometry.material(model, 'UCON_Front_White', [245, 245, 245])
        Geometry.box(e, 'CARCASS', 0, 0, z0, p[:carcass], p[:depth],
                     unit['height_mm'],
                     Geometry.material(model, 'UCON_Carcass_Light_Gray', [220, 220, 216]))
        Geometry.box(e, 'FRONT', p[:door_x], p[:front_y], z0,
                     p[:door], s::FRONT_T_MM, p[:front_h], front_mat)
        Geometry.prism(e, 'FILLER_8X8', p[:filler_plan], z0, p[:front_h], front_mat)

        return unless p[:wasted].positive?

        g = Geometry.wire_box(
          e, 'WASTED_SPACE', p[:wasted_x], 0, z0,
          p[:wasted], p[:depth], unit['height_mm'],
          Geometry.material(model, 'UCON_Placeholder_Gray', [138, 138, 138])
        )
        tag = model.layers[WASTED_TAG] || model.layers.add(WASTED_TAG)
        g.layer = tag
        g.entities.grep(Sketchup::Edge).each { |ed| ed.layer = tag }
      end

      # Turn a corner unit into its sibling article - the same node with the
      # door and the 8x8 at the other end.
      #
      # The letter belongs to the WALL, so placement decides it and does not
      # ask (Andriy, 2026-08-20). Silent applies to the GESTURE only: the code,
      # the name and the notes are all rewritten, so nothing reaches an order
      # that the model does not state plainly. A mirror of the instance would
      # not do - the carcass is not symmetric, and it is a different article.
      def swap_corner_execution!(instance, model = Sketchup.active_model)
        attrs   = Contract.read(instance.definition)
        sibling = Registry.sibling_execution_code(attrs['code'].to_s)
        return nil unless sibling

        # Attributes live on the DEFINITION. If two instances share it, editing
        # in place would silently re-article the other one too.
        instance.make_unique if instance.definition.count_instances > 1

        unit = Registry.lookup(sibling)
        definition = instance.definition
        definition.entities.clear!
        draw_corner(definition, unit, model)

        new_attrs = attributes_for(unit)
        new_attrs['notes'] = "#{new_attrs['notes']} Execution chosen by placement " \
                             "from the wall, not by the picker: #{attrs['code']} -> #{sibling}."
        # THE HAND SURVIVES THE SWAP, and now it survives on purpose. The line
        # below draws the symbol with the OLD hinge_side, so the record has to
        # agree with it; attributes_for deliberately never carries a hand, so
        # without this the two would disagree the moment Contract.write!
        # started reconciling (it used to leave the stale value behind, which
        # made them agree by accident). Everything else on this object IS
        # rebuilt from the article a few lines up - draw_corner has just
        # redrawn the geometry - so a panel choice that is not re-applied
        # reverts in the drawing and in the record together. That is the
        # honest outcome; it is not the same as silently keeping it.
        new_attrs['hinge_side'] = attrs['hinge_side'] if
          attrs['hinge_side'] && !attrs['hinge_side'].to_s.empty?
        Contract.write!(definition, new_attrs)
        Symbols.draw(model, definition, unit, attrs['hinge_side'])
        instance.name = "Cesar #{sibling} — #{unit['description']}"
        sibling
      end

      # width_mm is the ORDERED width, and it is nil for almost everything.
      # A filler is priced by height alone and its width is stated per order
      # (printed p.434); with_ordered_width refuses a width for an article that
      # names its own, and refuses to build one that does not without it. See
      # _manifest.json -> order_axes_outside_code.filler_width_mm.
      # height_mm joined width_mm 2026-08-25, and for the same reason: the
      # kitchen asked for a size the page does not print and the answer is a
      # DRAWING, not a refusal. Both go through the registry, which decides
      # whether the change is a printed modification or an unprinted request -
      # this method never decides that and must not learn how.
      def build(code, model = Sketchup.active_model, width_mm: nil, height_mm: nil,
                depth_mm: nil, appliance: nil, installation: nil, side: nil)
        # THREE DIMENSIONS CAN COME FROM THE ORDER, and until 2026-08-28 this
        # line ordered two. The third arrived with the ceramic tops and was
        # found by the picker rather than by the suite: printed p.110 prices one
        # code at eight depths, so a top has no depth until a band is chosen,
        # and this method handed the nil straight to the geometry. Andriy pressed
        # the new Worktops button and got
        #
        #     Non-positive dimension for CARCASS: w=847 d= h=40
        #
        # which is the right refusal in the wrong voice, three layers below the
        # question. with_ordered_depth refuses in a sentence that names the eight
        # bands; it is called HERE so that the refusal reaches the person who
        # pressed the button.
        #
        # THE SUITE HAD MISSED IT because its whole-registry sweep ORDERS a
        # depth before validating - "valid once ordered" is the honest claim and
        # it stayed true. What nothing asked was whether an unordered one could
        # still reach the geometry. It could. That check now exists.
        # AND A TOP IS NOT BUILT FROM A LIST OF CODES AT ALL. Refused before the
        # dimensions are ordered, because the depth refusal below - true, and
        # about bands - would answer a question nobody asked. Every other article
        # here is a thing you choose and then place. A worktop is the opposite:
        # it has no length, no position and no height of its own, it is as long
        # as what it covers and it starts on top of it, and all three come off
        # the RUN. The picker knows nothing about a selection.
        #
        # Same shape as an end panel without a ground, and found the same way -
        # in the model, 2026-08-28, the moment the tops chapter put a Worktops
        # button in the picker. It read as an offer, and the offer bottomed out
        # three layers down in Geometry.box.
        if Registry.lookup(code)['object_class'].to_s == 'worktop'
          raise ArgumentError,
                "#{code} is a worktop, and a worktop is not built from the picker.\n\n" \
                "It has no length, no depth and no height of its own: it is as long as " \
                "the run it covers, it starts on top of that run, and its depth is a band " \
                "chosen against it. Nothing in a list of codes knows which run you mean.\n\n" \
                "Select the run and press Worktop. The article is asked for there."
        end

        unit = Registry.with_ordered_depth(
          Registry.with_ordered_height(
            Registry.with_ordered_width(Registry.lookup(code), width_mm), height_mm
          ), depth_mm
        )
        # A side chosen by a MEASUREMENT (core 1.9.14): the gap was read on that
        # side, so the filler goes there even if the other side is free too.
        unit = unit.merge('force_side' => side.to_s) if %w[left right].include?(side.to_s)
        # WHAT THE NEIGHBOUR GAVE, collected as it is given and written onto the
        # definition below (remember_ground!), so that Apply in the panel - which
        # starts again from Registry.lookup - gets the same ground back.
        inherited = {}
        # BEFORE ANY DIMENSION IS READ. base_z_mm, plinth? and the placement
        # transform all ask the unit where it stands, and for a panel the unit
        # cannot answer until its neighbour has.
        if unit['object_class'] == 'panel'
          # TWO PANELS, TWO QUESTIONS, AND THEY ARE NOT THE SAME ONE.
          #
          # An END panel has no ground of its own and takes mounting and plinth
          # off the unit it finishes - that is panel_ground, and the long note
          # beside it says why.
          #
          # A SHEET's ground is never in doubt: printed p.214 says it stands on
          # the floor on 0,5 cm feet, whatever it is bolted to, so nothing is
          # inherited. It still REFUSES without a selection, and for the other
          # reason: a board behind a run has to know which run, and there is no
          # honest default for that either.
          ground = Registry.sheet_panel?(unit) ? sheet_ground(model) : panel_ground(model)
          raise ArgumentError, panel_needs_a_ground_message(code, unit) if ground.nil?

          unit = unit.merge(ground)
          inherited.merge!(ground)
        end

        # ---- AN ELEMENT WHOSE GROUND IS ANOTHER UNIT ------------------------
        # printed p.458, in the catalog's own words: 'Can only be fitted below a
        # top.' A Horizontal Thin stands on a base run and a top stands on it.
        # Like an end panel it has no ground of its own, and like an end panel it
        # takes one from the unit it is placed against - through that unit's CODE
        # and the registry, never off its geometry, so the answer is the one the
        # neighbour was built from rather than a measurement of whatever anybody
        # has since moved.
        if stands_on_unit_below?(unit)
          ground = unit_below_ground(model)
          raise ArgumentError, stands_on_needs_a_unit_message(code, unit) if ground.nil?

          unit = unit.merge(ground)
          inherited.merge!(ground)
        end

        # ---- A PANEL WHOSE PLINTH IS THE RUN'S (2026-09-28) -----------------
        # Andriy, 7612 Hillside Dr: the perimeter moved to H.84 on a 60 plinth,
        # and the US fridge panels of printed p.418 (CR9400-CR9901) are ONE set
        # of articles for every run - no H.84 copy exists, and a code lives in
        # one record. Their family draws a 100 plinth because it was born beside
        # H.78. So a family that says plinth_from_run takes the plinth off the
        # SELECTED neighbour, through its code, exactly as an end panel takes its
        # ground. Nothing selected: the family's own number, as before.
        if unit['plinth_from_run']
          ground = run_plinth_ground(model)
          if ground
            unit = unit.merge(ground)
            inherited.merge!(ground)
          end
        end

        # ---- A FILLER STANDS IN ITS NEIGHBOUR'S ROW (core 1.9.16) ------------
        # Andriy, 2026-09-30, v0.4: SE0700 (a top element on 2280) selected,
        # Measure, a filler built - and drawn from the floor, because a filler
        # knew only its own family's ground. Beside a unit that is off the floor
        # (hung, or standing on another) the filler hangs at THAT unit's bottom;
        # and a filler whose height is not the neighbour's is refused in a
        # sentence instead of drawn somewhere else.
        if unit['object_class'].to_s == 'filler' && !stands_on_unit_below?(unit)
          # A CUT NEIGHBOUR OF THE FILLER'S OWN FAMILY (core 1.9.35, spec
          # 2026-11-27 S1 row 4). Only when nobody asked for a height - an asked
          # one is the person's and goes through as it always did.
          if height_mm.nil? || height_mm.to_s.empty?
            follow = filler_height_from_neighbour(model, unit)
            unit = Registry.with_ordered_height(unit, follow) if follow
          end
          ground, why = filler_beside_ground(model, unit)
          raise ArgumentError, why if why
          if ground
            unit = unit.merge(ground)
            inherited.merge!(ground)
          end
        end

        unless unit.fetch('buildable', true)
          raise ArgumentError,
                "#{code} is in the registry but cannot be built yet.\n\n" \
                "#{unit['not_buildable_reason']}"
        end

        # A CUSTOM-SIZED DOOR IS FITTED TO THE NAMED APPLIANCE (core 1.9.38, S7)
        # before anything is drawn, so a door that would not exist is refused
        # here. The fit is remembered with the ground: Apply must not undo it.
        unit = column_fit(unit, appliance, installation)
        FIT_KEYS.each { |k| inherited[k] = unit[k] if unit[k] }

        # A MIRROR HAS NO CARCASS (core 1.9.30). Everything below this line is
        # a box builder - plinth, carcass, fronts - so a mirror leaves here.
        return build_mirror(model, code, unit) if unit['accessory_kind'].to_s == 'mirror'
        # core 1.9.31: an integrated washbasin - no carcass either; it sits in a top.
        return build_washbasin(model, code, unit) if unit['accessory_kind'].to_s == 'washbasin'

        s    = Standards
        # DRAWN, not ordered - see drawn_width_mm. For everything except a
        # scribed filler the two are the same number.
        w    = drawn_width_mm(unit)
        h    = unit['height_mm']
        d    = unit['depth_mm']
        # A base unit stands on its plinth; a wall unit hangs and has neither
        # plinth nor contact with the floor. Everything below is written in
        # terms of z0, so the difference is this one line and the skipped
        # plinth box - the front line, the symbols and build-next-to-selected
        # need no special case.
        #
        # There used to be a `wall` local here, read only by `unless wall`
        # around the plinth. Since 0.51 that question is `plinth?`, which
        # answers no for a hung unit AND for a shim-footed one, so the local
        # had one reader left and it was the wrong question.
        z0 = base_z_mm(unit)

        # WHICH SIDE OF THE SELECTED UNIT (2026-08-24). The new element's own
        # width goes in because stepping LEFT means stepping back by ITS width,
        # not by the selected one's - and a FILLER reaches this line with a
        # width like any cabinet, because with_ordered_width has already turned
        # its catalog range into a number at the top of this method. The rule
        # is the same for both and there is no second path.
        placement = placement_transform(model, unit)

        model.start_operation("UCON: build #{code}", true)
        begin
          carcass_mat = Geometry.material(model, 'UCON_Carcass_Light_Gray', [220, 220, 216])
          front_mat   = Geometry.material(model, 'UCON_Front_White',        [245, 245, 245])

          definition = model.definitions.add(
            "CESAR_#{code}_#{Time.now.strftime('%Y%m%d_%H%M%S')}"
          )
          e = definition.entities
          remember_ground!(definition, inherited)

          # An appliance front is a PANEL, not a cabinet: it bolts onto the
          # machine's own door. No carcass — the box behind it is the client's
          # appliance, not a Cesar object. The panel sits on the same front
          # line and at the same height as any other front in the run.
          #
          # A PLINTH only where the registry says the run's plinth carries on
          # under it. A dishwasher gets none: the plinth in front of that
          # machine really is cut away. A US fridge housing gets one, so the
          # plinth line does not break on the drawing where the fridge stands.
          #
          # CORRECTED 2026-08-24 (Andriy, off the Avenida Primavera kitchen).
          # THE SENTENCE ABOVE IS RIGHT ABOUT THE JOINERY AND WRONG ABOUT THE
          # DRAWING, because it answers one question with the other. Two facts
          # wear the word "plinth" here and they are not the same fact:
          #
          #   DRAWN   - what LayOut shows. The line has to run past the machine
          #             unbroken or the elevation reads as a hole. So the
          #             dishwasher panel now gets a plinth box like the fridge
          #             housing does, and that box is a REPRESENTATION. It
          #             claims nothing about what is built.
          #   ORDERED - what the warehouse is asked for. A plinth WITH A
          #             CUTOUT, because the real one in front of the machine
          #             is of course cut away. Today designers order plain
          #             linear plinth and the cutout is improvised on site;
          #             that side is not written yet and is not this method's
          #             business.
          #
          # Nothing in the geometry tells them apart, which is exactly why it
          # is written here: the box below is the DRAWING's answer.
          if unit['object_class'] == 'appliance_front'
            niche_depth = selected_depth_mm(model)

            draw_plinth(e, unit, model) if unit['plinth_continues']
            # Built through the ordinary front_slabs path and named FRONT…, so
            # the properties panel rebuilds it like any other front: choosing
            # door version 75 shortens the panel to 750 with no special case.
            front_slabs(unit).each do |slab|
              draw_front_slab(e, slab, unit, z0, front_mat)
            end
            Contract.write!(definition, attributes_for(unit))
            Symbols.draw(model, definition, unit, nil)

            instance = model.active_entities.add_instance(definition, placement)
            instance.name = "Cesar #{code} — #{unit['description']}"

            # The niche is a SEPARATE object, not part of the panel: opposite
            # natures. The panel is ordered and drawn; the niche is drawn and
            # never ordered. Keeping them apart is what lets the exporter emit
            # one and skip the other.
            niche_attrs = niche_attributes_for(unit, niche_depth, !niche_depth.nil?)
            niche_def = model.definitions.add(
              "UCON_APPLIANCE_NICHE_#{unit['width_mm']}_#{Time.now.strftime('%Y%m%d_%H%M%S')}"
            )
            # Edges only, no surfaces: a solid box would read as a cabinet we
            # are selling. See Geometry.wire_box.
            Geometry.wire_box(
              niche_def.entities, 'APPLIANCE_NICHE',
              0, 0, niche_bottom_mm(unit),
              niche_attrs['width_mm'], niche_attrs['depth_mm'], niche_attrs['height_mm'],
              Geometry.material(model, 'UCON_Placeholder_Gray', [138, 138, 138])
            )
            Contract.write!(niche_def, niche_attrs)
            niche = model.active_entities.add_instance(niche_def, placement)
            niche.name = "Appliance niche #{unit['width_mm']} — client-supplied machine"
            # Its own hideable tag, like the symbol tags: one switch takes every
            # placeholder off the sheet.
            niche.layer = model.layers[PLACEHOLDER_TAG] || model.layers.add(PLACEHOLDER_TAG)

            # And the remainder ABOVE it gets a body, when a machine has been
            # named. See draw_above_housing: without one the height cannot be
            # known, so nothing is drawn and the niche note still says why.
            draw_above_housing(model, unit, placement, appliance, carcass_mat, installation)

            model.selection.clear
            model.selection.add(instance)
            model.commit_operation
            model.active_view.zoom(instance)
            return instance
          end

          if unit['geometry_kind'] == 'corner'
            draw_corner(definition, unit, model)
            Contract.write!(definition, attributes_for(unit))
            Symbols.draw(model, definition, unit, nil)

            instance = model.active_entities.add_instance(definition, placement)
            instance.name = "Cesar #{code} — #{unit['description']}"
            model.selection.clear
            model.selection.add(instance)
            model.commit_operation
            model.active_view.zoom(instance)
            return instance
          end

          draw_plinth(e, unit, model)

          # The group keeps the name CARCASS even for a panel, which is not
          # what a panel is: selected_top_mm and the gap audits measure a box
          # by that name, and renaming it would make a panel invisible to them.
          # AN OPEN UNIT IS DRAWN AS ITS BOARDS (core 1.9.23, spec 7612-S8): it has
          # no door to hide a solid box, and BL0190 came out of the picker as a
          # block on 2026-10-03. Same CARCASS group, same envelope - only its
          # inside changes. See open_carcass_parts.
          if open_unit?(unit)
            draw_open_carcass(e, unit, z0, w, d, h, carcass_mat)
          else
            # A FINISH PANEL IS DRAWN IN THE FRONT'S COLOUR (core 1.9.26) - see
            # body_finish.
            body_mat = body_finish(unit) == :front ? front_mat : carcass_mat
            Geometry.box(e, 'CARCASS', 0, panel_front_y_mm(unit), z0, w, d, h, body_mat)
          end

          front_slabs(unit).each do |slab|
            draw_front_slab(e, slab, unit, z0, front_mat)
          end

          Contract.write!(definition, attributes_for(unit))
          # Symbols that need no user choice (drawer crosses) appear at build
          # time; door symbols wait for a hinge_side from the panel.
          Symbols.draw(model, definition, unit, nil)

          instance = model.active_entities.add_instance(definition, placement)
          instance.name = "Cesar #{code} — #{unit['description']}"

          model.selection.clear
          model.selection.add(instance)
          model.commit_operation
          model.active_view.zoom(instance)
          instance
        rescue StandardError
          model.abort_operation
          raise
        end
      end

      # ---- A CODE FROM THE FACTORY'S ORDER, "a disegno" (core 1.9.36) ---------
      # Spec 2026-11-27 S5. Every decision - is the code held, which estimate
      # row, what size, what is in it - is FactoryCode.unit_for, headless and
      # tested. This is only the drawing, and it is deliberately NOT a branch of
      # build: build starts from Registry.lookup, and a code the book does not
      # print must never reach the registry path (domain rule 1).
      #
      # It hangs and has no plinth (S5 row 8). The bottom cut-out for a hood
      # insert is a variant and a note, never geometry: no source sizes it.
      #
      # UNTESTED HEADLESS - it draws. Run it in the model before believing it.
      def build_factory_code(code, model = Sketchup.active_model, width_mm: nil, height_mm: nil,
                             depth_mm: nil, fronts: nil, estimate: nil, row: nil,
                             front_lines: nil, mount_bottom_mm: nil, bottom_cutout: nil)
        unit = FactoryCode.unit_for(code, width_mm: width_mm, height_mm: height_mm,
                                          depth_mm: depth_mm, fronts: fronts,
                                          estimate: estimate, row: row,
                                          front_lines: front_lines,
                                          mount_bottom_mm: mount_bottom_mm,
                                          bottom_cutout: bottom_cutout)
        attrs = FactoryCode.attributes_for(unit)
        # Validated BEFORE the operation opens, so a refusal leaves no empty
        # definition behind.
        Contract.validate!(attrs.dup)
        placement = placement_transform(model, unit)
        z0 = base_z_mm(unit)

        model.start_operation("UCON: build #{unit['code']} (a disegno)", true)
        begin
          carcass_mat = Geometry.material(model, 'UCON_Carcass_Light_Gray', [220, 220, 216])
          front_mat   = Geometry.material(model, 'UCON_Front_White',        [245, 245, 245])
          definition = model.definitions.add(
            "CESAR_#{unit['code']}_A_DISEGNO_#{Time.now.strftime('%Y%m%d_%H%M%S')}"
          )
          e = definition.entities
          Geometry.box(e, 'CARCASS', 0, 0, z0,
                       unit['width_mm'], unit['depth_mm'], unit['height_mm'], carcass_mat)
          front_slabs(unit).each { |slab| draw_front_slab(e, slab, unit, z0, front_mat) }
          Contract.write!(definition, attrs)
          Symbols.draw(model, definition, unit, nil)

          instance = model.active_entities.add_instance(definition, placement)
          instance.name = "Cesar #{unit['code']} — A DISEGNO, #{unit['source_ref']}"
          model.selection.clear
          model.selection.add(instance)
          model.commit_operation
          instance
        rescue StandardError
          model.abort_operation
          raise
        end
      end

      # ---- CUSTOM ELEMENTS BY UCON (core 1.9.37, spec 2026-11-27 S6) ----------
      # An element assembled from Cesar panels - the first is the hood box for a
      # custom insert. CustomUcon.unit_for decides every part, size, refusal and
      # order line headlessly; this only draws them, one named group per piece,
      # because the piece IS the order line (one row per panel, as Elda quoted
      # Alta Vista) and a sheet that hides the pieces hides the order.
      #
      # No symbols: the fronts are pieces, not a front_layout, and a fixed panel
      # on clips opens nothing. The insert and the clips are not drawn (S6 NOT):
      # the insert is the appliance catalog's, the clips are recorded positions.
      #
      # UNTESTED HEADLESS - it draws. Run it in the model before believing it.
      def build_custom(id, model = Sketchup.active_model, width_mm: nil, height_mm: nil,
                       depth_mm: nil, insert: nil, insert_h_mm: nil, duct_mm: nil, front: nil,
                       estimate: nil, rows: nil, mount_bottom_mm: nil, duct_exit: nil)
        unit = CustomUcon.unit_for(id, width_mm: width_mm, height_mm: height_mm, depth_mm: depth_mm,
                                       insert: insert, insert_h_mm: insert_h_mm, duct_mm: duct_mm,
                                       front: front, estimate: estimate, rows: rows,
                                       mount_bottom_mm: mount_bottom_mm, duct_exit: duct_exit)
        attrs = CustomUcon.attributes_for(unit)
        Contract.validate!(attrs.dup)
        placement = placement_transform(model, unit)
        z0 = unit['mount_bottom_mm'].to_f

        model.start_operation("UCON: build #{unit['code']} (Custom elements by UCON)", true)
        begin
          mats = {
            'finish'  => Geometry.material(model, 'UCON_Front_White',        [245, 245, 245]),
            'front'   => Geometry.material(model, 'UCON_Front_White',        [245, 245, 245]),
            'carcass' => Geometry.material(model, 'UCON_Carcass_Light_Gray', [220, 220, 216])
          }
          definition = model.definitions.add(
            "#{unit['code']}_#{CustomUcon.fmt(unit['width_mm'])}_#{Time.now.strftime('%Y%m%d_%H%M%S')}"
          )
          e = definition.entities
          unit['parts'].each do |p|
            g = Geometry.box(e, "#{p['name']} [#{p['code'] || 'FRN'}]", p['x'], p['y'], z0 + p['z'],
                             p['sx'], p['sy'], p['sz'], mats[p['role']])
            # THE DUCT HOLES (core 1.9.38, S7) - the same move as the bottom's
            # cut-out below, a face on the top pushed through; round for the
            # duct in the top. Probe 1021 is the check: an inner loop on the face.
            if (hh = p['duct_hole']) && !hh['none']
              zt = (z0 + p['z'] + p['sz']).mm
              face = if hh['shape'] == 'round'
                       edges = g.entities.add_circle(Geom::Point3d.new(hh['x'].mm, hh['y'].mm, zt),
                                                     Z_AXIS, (hh['dia'] / 2.0).mm, 48)
                       g.entities.add_face(edges)
                     else
                       g.entities.add_face([hh['x'].mm, hh['y'].mm, zt], [(hh['x'] + hh['w']).mm, hh['y'].mm, zt],
                                           [(hh['x'] + hh['w']).mm, (hh['y'] + hh['d']).mm, zt],
                                           [hh['x'].mm, (hh['y'] + hh['d']).mm, zt])
                     end
              face.pushpull(-p['sz'].mm) if face && face.valid?
            end
            next unless (c = p['cutout'])

            # THROUGH THE FINISHED BOTTOM: a face drawn on its top, pushed down
            # by the panel thickness - the same move probe 1016 made by hand.
            zt = (z0 + p['z'] + p['sz']).mm
            hole = g.entities.add_face([c['x'].mm, c['y'].mm, zt], [(c['x'] + c['w']).mm, c['y'].mm, zt],
                                       [(c['x'] + c['w']).mm, (c['y'] + c['d']).mm, zt],
                                       [c['x'].mm, (c['y'] + c['d']).mm, zt])
            hole.pushpull(-p['sz'].mm) if hole && hole.valid?
          end
          Contract.write!(definition, attrs)

          instance = model.active_entities.add_instance(definition, placement)
          instance.name = "#{unit['code']}-#{CustomUcon.fmt(unit['width_mm'])} — #{unit['label']}" \
                          "#{unit['estimate'] == CustomUcon::PENDING ? ' (awaiting factory estimate)' : ''}"
          model.selection.clear
          model.selection.add(instance)
          model.commit_operation
          instance
        rescue StandardError
          model.abort_operation
          raise
        end
      end

      # Front layout -> flat slab list, in mm, z measured from the carcass
      # bottom. Slabs butt together with no drawn gap, so each joint reads as
      # exactly one line — the same one-line-per-edge rule as the flush front.
      # Pure; tested headless.
      # THE WIDTH THAT IS DRAWN, WHICH IS NOT ALWAYS THE WIDTH THAT IS ORDERED.
      # A filler is ordered in whole millimetres and rounded UP by rule (owed 2,
      # closed 2026-08-26): a 109,3 clear space is ordered at 110 and 0,7 is
      # scribed off on site. The BODY has to fill 109,3, or the sheet shows a gap
      # that will not exist - so `width_clear_mm` is what gets drawn and
      # `width_mm` stays what gets ordered.
      #
      # ONE ASKER, three readers - build, front_slabs and plinth_width_mm - for
      # the same reason plinth_h_mm has one: three copies of a rule is three
      # chances to update two.
      def drawn_width_mm(unit)
        unit['width_clear_mm'] || unit['width_mm']
      end

      # The slabs as the catalog draws them, then the one per-object request
      # that moves a front OUTSIDE the carcass: DOOR TO FLOOR (core 1.9.18).
      # Applied here and not at each return below, so every layout kind -
      # single, split, stack - gets it from one place, the way FRONT SPLIT is
      # read in one place.
      def front_slabs(unit)
        lower_to_floor(front_slabs_as_printed(unit), unit)
      end

      def front_slabs_as_printed(unit)
        w = drawn_width_mm(unit)
        h = unit['height_mm']
        layout = fitted_front_layout(unit) # S7: a custom-sized door fitted to its appliance

        # A corner unit has no single width: its front is the door, sitting at
        # the end the execution letter decides. Returning it here means the
        # properties panel rebuilds a corner door through the ordinary path.
        if unit['geometry_kind'] == 'corner'
          p = corner_parts(unit, h)
          return [{ name: 'FRONT', x_mm: p[:door_x], z_mm: 0,
                    w_mm: p[:door], h_mm: h }]
        end

        # A single front split by request into n equal leaves (front_split_of).
        if (n = unit['front_split'].to_i) > 1 && (layout['kind'] || 'single') == 'single'
          sw = w / n.to_f
          return (0...n).map do |i|
            { name: "FRONT_#{i + 1}_OF_#{n}", x_mm: (i * sw).round(1), z_mm: 0,
              w_mm: sw.round(1), h_mm: h }
          end
        end

        case layout['kind']
        # A PANEL HAS NO FRONT, and the empty list is the whole answer. Stated
        # rather than reached by absence: the `else` below hands anything it
        # does not recognise a full-face slab, which for a 22 mm board beside a
        # run would draw a door on the end of the kitchen.
        when 'none'
          []
        when 'vertical_split'
          n = layout['count'].to_i
          slab_w = w / n.to_f
          (0...n).map do |i|
            { name: "FRONT_#{i + 1}_OF_#{n}",
              x_mm: (i * slab_w).round(1), z_mm: 0,
              w_mm: slab_w.round(1), h_mm: h }
          end
        when 'horizontal'
          slabs_from_stack(front_stack(layout, h), w)
        else
          [{ name: 'FRONT', x_mm: 0, z_mm: 0, w_mm: w, h_mm: h }]
        end
      end

      # THE STACK, IN ONE FORM. A horizontal layout states itself either as
      # `heights_mm_top_to_bottom` - the shorthand, and what 708 of 711 codes
      # use - or as `stack_top_to_bottom`, whose entries carry a kind. The
      # shorthand is the stack with every entry a front, so it is lifted rather
      # than special-cased.
      #
      # Kinds and their meanings: docs/Reserved_Void_Spec_v0.1.md §4.
      #
      # THE SUM CHECK IS THE INVARIANT, not bookkeeping. Printed p.121-125
      # satisfy it on 16 of 16 codes and it is what recovers every number that
      # section does not print - the 600 mm oven niche above all. A section that
      # fails here has been misread, and this raise is where that surfaces.
      # ONE PLACE THAT TURNS A STACK INTO SLABS, and it exists for the same
      # reason draw_front_slab does: 80_panel walked its own copy of this loop
      # for the gola version and dropped every entry that was not a front. That
      # was harmless while the only other kind was an empty 30 mm zone. It stops
      # being harmless the moment an entry is a RESERVATION, because the one
      # thing a reservation must never do is disappear quietly.
      def slabs_from_stack(stack, w)
        z = 0.0
        n = 0
        slabs = []
        stack.reverse_each do |entry|
          hh = entry['h_mm'].to_f
          case entry['kind']
          when 'front'
            n += 1
            slab = { name: "FRONT_#{n}_FROM_BOTTOM",
                     x_mm: 0, z_mm: z.round(1), w_mm: w, h_mm: hh.round(1) }
            # A hinged front in a stack (2026-09-28): the symbol reads it.
            slab[:leaf] = entry['leaf'] if entry['leaf']
            slabs << slab
          when 'remainder'
            # THE SPAN IS OWNED, THE BODY IS NOT. See §5 of
            # claude/findings-2026-08-25-tall-h210-appliance-columns.md: the
            # catalog prints the SUM of a custom-sized front and the appliance
            # opening below it, and refuses to divide it. Drawing nothing here
            # is what leaves 1125 mm of column unmarked, and in a real kitchen
            # that is what gets built over.
            slabs << { name: "VOID_REMAINDER_#{hh.round}",
                       x_mm: 0, z_mm: z.round(1), w_mm: w, h_mm: hh.round(1),
                       kind: :void, holds: entry['holds'],
                       appliance_class: entry['appliance_class'] }
          when 'appliance_opening'
            # A NICHE IS NOT A VOID, and the difference is the whole point of
            # the concept: a void's division is undecided, a niche's is decided
            # and the appliance is what decides it. printed p.121-125 never
            # print this number - 600 for an oven H.60 is MEASURED, five times
            # over, from what the front stacks leave. See §1 of
            # claude/findings-2026-08-25-tall-h210-appliance-columns.md.
            slabs << { name: "APPLIANCE_OPENING_#{hh.round}",
                       x_mm: 0, z_mm: z.round(1), w_mm: w, h_mm: hh.round(1),
                       kind: :opening, appliance_class: entry['appliance_class'],
                       fitted: entry['fitted'] ? true : nil }
          when 'zone'
            # The gola recess. Drawing_Spec: the 30 mm zone stays empty - it is
            # not a front, and it is not a reservation either, because what
            # fills it is decided and ordered as a GOL profile.
            nil
          else
            raise "front_layout stack: unknown kind #{entry['kind'].inspect}"
          end
          z += hh
        end
        slabs
      end

      # ---- A CUSTOM-SIZED DOOR TAKES WHAT THE APPLIANCE LEAVES (core 1.9.38) --
      # Spec S7, LA Demo Kitchen probe 1022r: CR7744 was drawn 480 / 600 / 600 /
      # 420 whatever machine was named, while the page says "1 custom-sized door"
      # and Thermador MEDMC301WS wants 1232 (standard) or 1248 (flush). Andriy,
      # 2026-11-28: the catalog rule is enough - the door is the remainder.
      #
      # The keys live on the UNIT, as scalars, and not as a rewritten
      # front_layout: they are written into GROUND_DICT at build (remember_ground!
      # stores scalars), so Apply in the panel - which starts again from
      # Registry.lookup - gets the fitted stack back instead of the nominal one.
      # A column built before 1.9.38 has none of them and stays nominal: nothing
      # already in a model is rebuilt by this (7612).
      FIT_KEYS = %w[fit_opening_mm fit_model fit_installation fit_source].freeze

      def custom_door_stack?(unit)
        layout = (unit || {})['front_layout'] || {}
        Array(layout['stack_top_to_bottom']).any? { |e| e['custom_sized'] }
      end

      # The ONE rewrite, both stacks go through it. The openings become one
      # opening of the appliance's height - its BOTTOM does not move (540 on
      # CR7744: the 480 front, or 450 + the 30 recess, is printed and fixed) -
      # and the custom-sized door above them absorbs the difference. The sum of
      # the stack is untouched, so front_stack's invariant still holds.
      #
      # ONE GROUP, NOT TWO: the appliance module (0.8.0, column_apertures) joins
      # adjacent APPLIANCE_OPENING_* groups into one aperture anyway, and a
      # combination oven fills the whole span - there is no line between the
      # two cavities to draw.
      def fit_stack(stack, opening_mm, code = nil)
        stack = Array(stack)
        door_i = stack.index { |e| e['custom_sized'] }
        open_i = stack.each_index.select { |i| stack[i]['kind'].to_s == 'appliance_opening' }
        return stack if door_i.nil? || open_i.empty?

        unless open_i.each_cons(2).all? { |a, b| b == a + 1 } && door_i < open_i.first
          raise ArgumentError,
                "#{code}: the custom-sized door must stand above one run of appliance openings " \
                'to be fitted to an appliance - this stack is not written that way.'
        end
        nominal = open_i.sum { |i| stack[i]['h_mm'].to_f }
        door = stack[door_i]['h_mm'].to_f + nominal - opening_mm.to_f
        # NO PRINTED MINIMUM to compare with: no door height floor is recorded in
        # the registry or the manifest (looked for 2026-11-28), and inventing one
        # would be domain rule 1. So the refusal is for a door that cannot exist.
        unless door > 0.5
          raise ArgumentError,
                "#{code}: an appliance opening of #{opening_mm.to_f.round(1)} leaves a door of " \
                "#{door.round(1)} mm - the column has #{(stack[door_i]['h_mm'].to_f + nominal).round(1)} " \
                'for the door and the opening together. Choose a smaller appliance or a taller column.'
        end
        first = stack[open_i.first]
        out = stack.each_with_index.map do |e, i|
          next e.merge('h_mm' => door.round(1)) if i == door_i
          next nil if open_i.include?(i) && i != open_i.first
          next e unless i == open_i.first

          { 'kind' => 'appliance_opening', 'h_mm' => opening_mm.to_f.round(1),
            'appliance_class' => first['appliance_class'], 'fitted' => true }
        end
        out.compact
      end

      # The layout this unit is drawn with: the registry's, or - once a build
      # fitted it to an appliance - the same layout with both stacks fitted.
      def fitted_front_layout(unit)
        layout = unit['front_layout'] || { 'kind' => 'single' }
        return layout unless unit['fit_opening_mm'] && custom_door_stack?(unit)

        out = layout.dup
        %w[stack_top_to_bottom gola_stack_top_to_bottom].each do |k|
          out[k] = fit_stack(layout[k], unit['fit_opening_mm'], unit['code']) if layout[k]
        end
        out
      end

      # The door as it will be ordered, and what decided it - for the contract.
      def custom_door_mm(unit)
        e = Array(fitted_front_layout(unit)['stack_top_to_bottom']).find { |x| x['custom_sized'] }
        e && e['h_mm'].to_f
      end

      # AT BUILD: ask the seam, and either fit the unit or say why not. Returns
      # the unit to draw, carrying the FIT_KEYS (to be remembered) or a
      # `fit_status` sentence (nominal). A unit with no custom-sized door is
      # returned as it came - `appliance:` keeps meaning what it meant before.
      def column_fit(unit, appliance, installation = nil)
        return unit unless custom_door_stack?(unit)

        if appliance.nil? || appliance.to_s.strip.empty?
          return unit.merge('fit_status' => 'door nominal, appliance unknown - no appliance named at build')
        end
        ans = if defined?(ApplianceCheck)
                ApplianceCheck.column_opening(appliance.to_s.strip, installation)
              else
                { 'known' => false, 'reason' => 'the appliance seam is not loaded' }
              end
        unless ans['known']
          return unit.merge('fit_status' => "door nominal, appliance unknown - #{ans['reason']}")
        end

        fit = { 'fit_opening_mm' => ans['h_mm'], 'fit_model' => ans['model'],
                'fit_installation' => ans['installation'], 'fit_source' => ans['source'] }
        fitted = unit.merge(fit)
        fitted_front_layout(fitted) # refuses here, before anything is drawn
        fitted
      end

      # The variant and the note the contract carries for a custom-sized door.
      # PRELIMINARY by construction: the height is the appliance's published
      # cut-out against the catalog's remainder, and neither Cesar nor the
      # client has confirmed it (domain rule 2).
      def custom_door_variant(unit)
        return nil unless custom_door_stack?(unit)

        door = custom_door_mm(unit)
        page = unit['source_ref']
        if unit['fit_opening_mm']
          { 'key' => 'CUSTOM-SIZED DOOR',
            'value' => "H #{fmt_mm(door)} mm, set at order time - from #{unit['fit_model']} " \
                       "#{unit['fit_installation']} cut-out #{fmt_mm(unit['fit_opening_mm'])} " \
                       "(#{unit['fit_source']}). PRELIMINARY",
            'label' => "H#{fmt_mm(door)}",
            'source_ref' => "#{page}: \"1 custom-sized door\" - door = remainder minus the appliance opening" }
        else
          { 'key' => 'CUSTOM-SIZED DOOR',
            'value' => "H #{fmt_mm(door)} mm NOMINAL - #{unit['fit_status'] || 'door nominal, appliance unknown'}. " \
                       'The real height is set by the appliance at order time',
            'label' => "H#{fmt_mm(door)} nominal",
            'source_ref' => "#{page}: \"1 custom-sized door\"" }
        end
      end

      def fmt_mm(v)
        f = v.to_f.round(1)
        f == f.round ? f.round.to_s : format('%.1f', f)
      end

      def front_stack(layout, h)
        stack = layout['stack_top_to_bottom']
        # leaves_top_to_bottom rides beside the shorthand (2026-09-28): what
        # each front IS - 'door', 'doors' or nil for a drawer.
        leaves = Array(layout['leaves_top_to_bottom'])
        stack ||= Array(layout['heights_mm_top_to_bottom']).each_with_index.map do |hh, i|
          e = { 'kind' => 'front', 'h_mm' => hh }
          e['leaf'] = leaves[i] if leaves[i]
          e
        end
        total = stack.sum { |e| e['h_mm'].to_f }
        unless (total - h).abs < 0.001
          raise "front_layout heights #{stack.map { |e| e['h_mm'] }.inspect} " \
                "do not sum to #{h}"
        end
        stack
      end

      # ONE PLACE THAT TURNS A SLAB INTO GEOMETRY. This loop stood written out
      # three times - twice in build and once in the properties panel - and a
      # front with a hole in it is exactly the change that gets made in two of
      # the three. Same lesson as front_y_mm, learned the same way.
      def draw_front_slab(entities, slab, unit, z0, material)
        t     = Standards::FRONT_T_MM
        if %i[void opening].include?(slab[:kind])
          return draw_void_slab(entities, slab, unit, z0, t)
        end

        rails = cutout_rails(unit, slab)
        unless rails
          return Geometry.box(
            entities, slab[:name],
            slab[:x_mm], front_y_mm, z0 + slab[:z_mm],
            slab[:w_mm], t, slab[:h_mm], material
          )
        end

        # THE NAME CARRIES THE WARNING. Whoever opens the outliner is the
        # person who can still catch this before it reaches a drawing, and the
        # notes on the definition are one click further away than the tree.
        label = (unit['front_layout'] || {})['glass_frame_mm'] ? GLASS_FRAME_LABEL : CUTOUT_LABEL
        frame = Geometry.framed_slab(
          entities, "#{slab[:name]} #{label}",
          slab[:x_mm], front_y_mm, z0 + slab[:z_mm],
          slab[:w_mm], t, slab[:h_mm], rails, material
        )

        # AND THE GLASS IS DRAWN, not left as a hole (Andriy, 2026-08-22). A
        # void reads as a missing part on an elevation - the pane reads as what
        # it is. Opaque and flat, the CAD convention: a transparent material
        # would show the room through a cabinet in every rendered view, and the
        # draftsman's diagonals live on the elevation tag in 70_symbols.
        #
        # Full front thickness, flush both faces. A thinner pane would be more
        # like the real thing and would need a number no source gives us; the
        # one thickness in play is already in dispute (Cesar 22 against the
        # appliance planning's 19), and inventing a third is how that argument
        # gets lost.
        #
        # THE PANE TAKES THE FRONT'S OWN MATERIAL, 2026-08-26 (Andriy, looking at
        # the west wall): "no need for it to be a different colour - maybe it is
        # the back side of a flat surface." It was not the back side; it was
        # OURS. UCON_Glass_Gray was 205,214,218 and SketchUp paints an unpainted
        # back face 164,178,187 - two grey-blues close enough that a correct
        # drawing looked like a modelling mistake, which is a good enough reason
        # on its own to stop using one of them.
        #
        # SO THE GLASS READING NOW RESTS ENTIRELY ON THE HATCH, and that is the
        # split 70_symbols already describes: the pane is the thing that is
        # really there, the diagonals are the convention that says what it is.
        # A pane the colour of its own door says nothing by itself and is not
        # meant to.
        Geometry.box(
          entities, "#{slab[:name]}_GLASS",
          slab[:x_mm] + rails[:left], front_y_mm,
          z0 + slab[:z_mm] + rails[:bottom],
          slab[:w_mm] - rails[:left] - rails[:right], t,
          slab[:h_mm] - rails[:bottom] - rails[:top],
          material
        )
        frame
      end

      # A RESERVATION, DRAWN. Same plane and same thickness as a front, because
      # that is where it has to appear on an elevation - a band that is missing
      # from the elevation is exactly the information nobody receives. The name
      # carries the number for whoever opens the outliner, the same reason
      # CUTOUT_LABEL is in a name and not only in a note.
      #
      # UNTESTED HEADLESS - it needs SketchUp, like everything that draws. Try
      # it in the model before believing it.
      TAG_APPLIANCE_OPENING = 'UCON — Appliance opening'

      def draw_void_slab(entities, slab, unit, z0, t)
        void = slab[:kind] == :void
        mat = Geometry.material(entities.model,
                                void ? 'UCON_Void_Red' : 'UCON_Opening_Gray',
                                void ? VOID_RGB : OPENING_RGB)
        mat.alpha = 0.35 if mat.respond_to?(:alpha=)
        box = Geometry.box(
          entities, slab[:name],
          slab[:x_mm], front_y_mm, z0 + slab[:z_mm],
          slab[:w_mm], t, slab[:h_mm], mat
        )
        return box unless box.respond_to?(:set_attribute)

        cls = slab[:appliance_class]
        if void
          holds = Array(slab[:holds])
          box.set_attribute(Contract::DICTIONARY, 'object_class', 'void')
          box.set_attribute(Contract::DICTIONARY, 'void_role', 'front_remainder')
          note = "TO BE FILLED - #{slab[:h_mm].round} mm. Holds: " \
                 "#{holds.empty? ? 'undecided' : holds.map { |x| x.tr('_', ' ') }.join(' + ')}" \
                 "#{cls ? " (#{cls})" : ''}. " \
                 'The catalog prints this span and not its division.'
        else
          # NO object_class HERE, and the absence is deliberate. A niche is part
          # of the cabinet, not a thing beside it; claiming a class for it would
          # put a second object in the order for one article. What it carries is
          # a measurement, and 88_appliance_check is what reads it.
          note = if slab[:fitted]
                   "APPLIANCE OPENING - KEEP CLEAR, #{slab[:h_mm].round} mm: the published " \
                   "#{unit['fit_installation']} cut-out of #{unit['fit_model']} " \
                   "(#{unit['fit_source']}). The custom-sized door above takes what is left. PRELIMINARY."
                 else
                   "APPLIANCE OPENING - KEEP CLEAR, #{slab[:h_mm].round} mm" \
                   "#{cls ? " (#{cls})" : ''}. Measured from the printed front " \
                   'stack, not printed as a number.'
                 end
        end
        box.set_attribute(Contract::DICTIONARY, 'height_mm', slab[:h_mm])
        box.set_attribute(Contract::DICTIONARY, 'width_mm', slab[:w_mm])
        box.set_attribute(Contract::DICTIONARY, 'notes', note)
        # A NICHE ON ITS OWN TAG (core 1.9.17, Andriy 2026-09-30: the oven's 3D
        # is in, the grey niche block is in front of it). Turn the tag off and
        # the appliance shows; the reservation is still there for the order.
        # A void stays untagged: TO BE FILLED is meant to be seen.
        unless void
          layers = entities.model.layers
          box.layer = layers[TAG_APPLIANCE_OPENING] || layers.add(TAG_APPLIANCE_OPENING)
        end
        box
      end

      # THE APERTURE, OR NOTHING.
      #
      # The wine cooler front is a solid panel with a rectangular hole in it.
      # Cesar never dimensions that hole - not on the unit page, not in the
      # mechanisms chapter, not in Modifications - and prices it as a flat
      # +50 % variant, which is a price for "this is the wine cooler front",
      # not for a piece of machining of a given size. So the numbers cannot
      # come from the catalog and come from the appliance instead.
      #
      # Three specifications (Miele KWT 6722 iS, Thermador T18IW100SP and
      # T24IW100SP) agree closely on two of the three rails and not at all on
      # the third; the registry records that, and this reads it. Nothing is
      # computed here - see registry/cesar/_manifest.json appliance_apertures.
      #
      # It applies to a WHOLE front only. A slab that is one of several is a
      # split front, and no aperture in this catalog crosses a joint, so a
      # split gets no hole rather than a guessed one.
      def cutout_rails(unit, slab)
        layout = unit['front_layout'] || {}

        # A GLASS DOOR IS A FRAME WITH A PANE IN IT, and every leaf of a glass
        # unit is glazed - so unlike an appliance aperture this does NOT wait
        # for a slab as wide as the whole unit. TF0940 has two glass doors and
        # both are glass; the aperture guard below would have glazed neither.
        frame = layout['glass_frame_mm']
        if frame
          f = frame.to_f
          return { left: f, right: f, bottom: f, top: f }
        end

        cutout = layout['cutout']
        return nil unless cutout
        return nil unless slab[:w_mm] == drawn_width_mm(unit)

        side = cutout['rail_side_mm'].to_f
        { left:   side,
          right:  side,
          bottom: cutout['rail_bottom_mm'].to_f,
          top:    cutout['rail_top_mm'].to_f }
      end

      # Largest LEGRABOX nominal length that fits a carcass depth, from the
      # user-provided Blum table in registry external_specs (overlay column).
      # Internal depth = carcass depth - back inset - back panel (UCON working
      # standards). Returns nil when nothing fits - callers draw nothing then.
      def runner_nl_for(depth_mm)
        spec = Registry.data['external_specs']
        return nil unless spec && spec['legrabox_runners']

        internal = depth_mm - Standards::BACK_INSET_MM - Standards::BACK_T_MM
        fitting = spec['legrabox_runners']['rows']
                  .select { |row| row['min_internal_depth_overlay_mm'] <= internal }
        fitting.max_by { |row| row['nl_mm'] }
      end

      # Travel (front displacement at full extension) for a carcass depth,
      # from the user-provided table (travel = NL - 2, values approximate).
      def runner_travel_for(depth_mm)
        row = runner_nl_for(depth_mm)
        row && row['travel_mm']
      end

      # Registry row -> Object Contract v2 attributes. Pure; tested headless
      # for every code in the registry.
      #
      # opening_method defaults to handle per the Q1 disposition (model the
      # full-height front; gola is a separate non-default option).
      # hinge_side is NOT set here even for handed units — it is a
      # per-placement order choice, and guessing it would violate §6.4.
      # Order lines the catalog obliges alongside this one (Contract v2 §4.2).
      # Resolved from the registry for THIS code's width — never typed by a
      # user, never guessed. Returns a list of LINES (§1.4), or nil when the
      # unit has no companions, so the key stays absent rather than empty.
      #
      # Every line here is origin = implied: the article obliges it, nobody
      # chose it, and it is therefore recomputed on every rebuild. A CHOSEN
      # companion cannot arise in this method at all — it needs an input from a
      # person, which the panel does not yet collect.
      #
      # qty 1 / um PZ is not a guess about the catalog: one companion RULE in
      # the registry resolves to one order line for one piece, which is exactly
      # what the v1 string could express. When registry/cesar/options/ exists,
      # quantity comes from the rule — including the printed calculation rules,
      # like the one that says how many Servo Drive kits a composition needs.
      # THE GOLA PROFILES ARE ORDER LINES, and since 0.49.0 they are companion
      # LINES rather than a single hardware_ref string. The reason is concrete:
      # a drawer stack needs TWO profiles, undercounter plus intermediate, and
      # one string cannot hold two codes. The panel used to join them into
      # "GOL001+GOL002", which reads fine in a dropdown and reaches an order as
      # an article that does not exist - the first real export run printed it.
      #
      # qty is nil ON PURPOSE (Contract v2.1). A profile is bought by the metre
      # along the RUN, which crosses joints between units, so no single cabinet
      # can state the number.
      def gola_profile_refs(unit, system)
        return [] if system.to_s.empty?

        rows = ((Registry.data['hardware'] || {})['gola_profiles'] || [])
               .select { |r| r['system'] == system }
        gola_positions_for(unit).map do |position|
          row = rows.find { |r| r['position'] == position }
          next nil unless row

          { 'code' => row['code'], 'qty' => nil, 'um' => row['um'] || 'ML',
            'origin' => 'implied', 'source_ref' => row['source_ref'] }
        end.compact
      end

      # An undercounter profile closes the front under the worktop; an
      # intermediate one joins stacked front zones, so only a horizontal stack
      # needs the second. Same rule the picker used to apply to its dropdown -
      # moved here, where companions are resolved, because a rule in the UI is
      # a rule the order cannot rely on.
      # AN INTERMEDIATE PROFILE JOINS TWO FRONTS, SO IT NEEDS TWO (core 1.9.24).
      # This asked only for a horizontal LAYOUT, and a horizontal layout with
      # ONE front exists: BL0665, the P-One waste pull-out - "one full-height
      # front carried by the waste pull-out", printed 84 / 81, and its own
      # gola_note says "undercounter profile only". 7612 v0.4, 2026-10-03: put
      # on gola, it ordered GOL002 for a joint it does not have (Andriy: "the
      # second one is not needed"). So the fronts are COUNTED, from whichever
      # form the stack is written in; a stack this cannot read keeps the old
      # answer rather than guessing a smaller order.
      def gola_positions_for(unit)
        layout = unit['front_layout'] || {}
        return %w[undercounter] unless layout['kind'] == 'horizontal'

        fronts =
          if layout['gola_stack_top_to_bottom']
            layout['gola_stack_top_to_bottom'].count { |z| z['kind'].to_s == 'front' }
          elsif layout['stack_top_to_bottom']
            layout['stack_top_to_bottom'].count { |z| z['kind'].to_s == 'front' }
          elsif layout['heights_mm_top_to_bottom']
            Array(layout['heights_mm_top_to_bottom']).size
          end
        fronts && fronts < 2 ? %w[undercounter] : %w[undercounter intermediate]
      end

      # THE DISHWASHER'S RECESS PIECE IS ITS OWN ARTICLE (core 1.9.24). Printed
      # p.56 (H.84) / p.47 (H.78): "Filler profile between the dishwasher and
      # the top", 995945 / 995946 by width, drawn spanning from cabinet side to
      # cabinet side under the worktop. Over an appliance there is no carcass
      # for a GOL profile to sit on - that piece is what closes the recess there.
      # So an object that carries a filler_profile companion takes NO GOL line
      # of its own: 7612 v0.4 ordered GOL001 over the dishwasher on 2026-10-03
      # and Andriy took it off ("not that one - the dishwasher has its own").
      def own_recess_piece?(unit)
        (unit['companions'] || []).any? { |c| c['role'].to_s == 'filler_profile' }
      end

      # And the piece is DRAWN when the front is gola, because otherwise the
      # 30 mm recess over the panel is a hole through to the machine - it read as
      # "transparent" on Elevation B. Over a cabinet the carcass fills that view
      # and the zone stays empty by the 2026-08-16 decision; over an appliance
      # nothing does. Representation: the full drawn width, the recess height
      # (full door - gola door), 20 deep behind the front plane - the section of
      # the profile is not printed, so no truer shape is claimed.
      GOLA_FILLER_PROFILE_DEPTH_MM = 20

      def gola_filler_profile_box(unit, gola)
        return nil unless gola && own_recess_piece?(unit)

        versions = unit['door_versions'] || {}
        full = (versions['full_mm'] || unit['height_mm']).to_f
        gmm  = versions['gola_mm'].to_f
        return nil unless gmm.positive? && full > gmm

        z0 = base_z_mm(unit)
        { x_mm: 0.0, y_mm: 0.0, z_mm: z0 + gmm, w_mm: drawn_width_mm(unit).to_f,
          d_mm: GOLA_FILLER_PROFILE_DEPTH_MM.to_f, h_mm: full - gmm }
      end

      def draw_gola_filler_profile(entities, unit, gola, material)
        b = gola_filler_profile_box(unit, gola)
        return nil unless b

        code = ((unit['companions'] || []).find { |c| c['role'].to_s == 'filler_profile' } || {})
        code = (code['map'] || {})[unit['width_mm'].to_s] || code['code']
        Geometry.box(entities, "GOLA_FILLER_PROFILE#{code ? "_#{code}" : ''}",
                     b[:x_mm], b[:y_mm], b[:z_mm], b[:w_mm], b[:d_mm], b[:h_mm], material)
      end

      def companion_refs_for(unit, gola_system = nil)
        # map + compact, not filter_map: filter_map is Ruby 2.7 and the headless
        # harness has to run on the Ruby macOS actually ships, which is still
        # 2.6. SketchUp's own Ruby is far newer, so this only ever showed up as
        # nineteen failures on one machine and none on the other.
        lines = (unit['companions'] || []).map do |c|
          code =
            if c['by'] == 'width'
              (c['map'] || {})[unit['width_mm'].to_s]
            elsif c['applies_to_widths_mm']
              c['code'] if c['applies_to_widths_mm'].include?(unit['width_mm'])
            else
              c['code']
            end
          next nil unless code

          line = { 'code' => code, 'qty' => 1, 'um' => 'PZ', 'origin' => 'implied' }
          line['source_ref'] = c['source_ref'] if c['source_ref']
          line
        end
        lines = lines.compact
        lines += gola_profile_refs(unit, gola_system) unless own_recess_piece?(unit)
        lines.empty? ? nil : lines
      end

      # The volume an appliance occupies in the run, NOT the machine itself.
      # Deliberate: the machine is the client's and its real dimensions are not
      # a catalog fact, but the space it takes is — the door width comes from
      # the catalog and the height from our own standards (floor to worktop
      # underside, because an appliance stands on the floor and the plinth in
      # front of it is cut away). Depth is inherited from the run when a
      # neighbour is selected, otherwise the d.62 default, and the note says
      # which happened.
      #
      # It is never an order line: manufacturer is the client, there is no
      # code, and the exporter must skip object_class = appliance.
      NICHE_DEFAULT_DEPTH_MM = 620
      PLACEHOLDER_TAG        = 'UCON — Placeholder (not ours)'

      # HOW TALL THE APPLIANCE'S SPACE IS - asked of the object, not assumed.
      # It was PLINTH_H_MM + 780, hard-wired to a dishwasher under a worktop,
      # and it drew an 880-tall box behind a 2100 fridge panel: a phantom base
      # cabinet standing where the fridge is. The rule that replaces it gives
      # the SAME 880 for the dishwasher, because a dishwasher panel really does
      # run from the plinth to the worktop underside.
      # A niche has a BOTTOM as well as a top, and until 0.43 it had neither of
      # its own. Floor to the top of the panel is right for a dishwasher: the
      # machine stands on the floor and the panel covers its opening. For a US
      # fridge housing it was wrong at both ends - the phantom came out from
      # under the plinth, and it ran 66,4 past the real cutout at the top.
      #
      # Both ends now come from the registry when the family states them, and
      # the old rule stands unchanged for every family that does not.
      def niche_bottom_mm(unit)
        niche = unit['appliance_niche']
        return 0 unless niche
        # The top of the plinth - THIS unit's plinth, which since 0.51 is a
        # family fact rather than a global 100. The older comment here said
        # "the plinth height is a standard and stays one"; the factory
        # drawings say otherwise for H.84, so it is asked of the object like
        # everything else (domain rule 5). Still no second copy of the number: the
        # family states it once and this reads it.
        return plinth_h_mm(unit) if niche['bottom'] == 'plinth_top'

        niche['bottom_mm'].to_f
      end

      def niche_top_mm(unit)
        niche = unit['appliance_niche']
        # The old rule - the top of the front - answers for anything stating no
        # housing AND, since 2026-08-24, for anything stating only where its
        # housing BEGINS. The dishwasher panel is the second case: its phantom
        # starts on the plinth like the fridge's and ends where the panel ends.
        # Writing 880 into the registry would have put a second copy of
        # 100 + 780 somewhere it can drift away from the family that owns it.
        return base_z_mm(unit) + unit['height_mm'] if niche.nil? || niche['top_mm'].nil?

        niche['top_mm'].to_f
      end

      def niche_height_mm(unit)
        niche_top_mm(unit) - niche_bottom_mm(unit)
      end

      # Said on the object, because both numbers come from outside Cesar and
      # nobody reading the model would otherwise know where to argue with them.
      def niche_span_note(unit)
        niche = unit['appliance_niche']
        return '' unless niche

        note = "Housing drawn #{niche_bottom_mm(unit).round(1)} to " \
               "#{niche_top_mm(unit).round(1)} above the floor - the appliance " \
               "maker's required cutout, not a Cesar dimension, so INDICATIVE " \
               'like the aperture. '
        # 2026-08-24: a housing raised onto the plinth because the DRAWING
        # needs it there, not because the machine is, has to say so on itself -
        # otherwise the model states a measurement it never made.
        if niche['bottom_is_representation']
          note += 'The machine itself stands on the floor: the housing is ' \
                  'drawn from the plinth top so the plinth line reads unbroken ' \
                  'on the sheet, and the plinth ORDERED under it is one with a ' \
                  'cutout. '
        end
        # THE SAME SENTENCE READ FROM THE OTHER END, 2026-08-26 (owed 10
        # finding 1). A housing drawn from the FLOOR is honest about the
        # machine and breaks the plinth line, so the drawing has to say what
        # the elevation will show. There the box was raised to keep the line;
        # here the line is kept in front of a housing that starts on the floor.
        # Both are representations and both have to admit it - which is the
        # whole of learned rule 4 applied to our own drawing.
        if niche['bottom'] == 'floor' && unit['plinth_continues']
          note += 'The machine stands on the FINISHED FLOOR and the housing is ' \
                  'drawn from it. The plinth box in front is a REPRESENTATION ' \
                  'that keeps the plinth line unbroken on the sheet, and the ' \
                  'plinth ORDERED there is one with a cutout. '
        end
        # No leftover, no sentence about one. A fridge front runs past its
        # cutout; a dishwasher panel ends exactly where its phantom does, and
        # 880 - 880 is not a closing panel.
        if (base_z_mm(unit) + unit['height_mm']) - niche_top_mm(unit) > 0.001
          note += 'The front runs past it at the top, and that leftover is the ' \
                  'closing panel inside the housing - not this article. '
        end
        note
      end

      def niche_attributes_for(unit, depth_mm = nil, inherited = false)
        d = depth_mm || NICHE_DEFAULT_DEPTH_MM
        {
          'schema_version' => Contract::SCHEMA_VERSION,
          'object_class'   => 'appliance',
          'manufacturer'   => 'client',
          'unit_type'      => "Appliance niche for #{unit['description']}",
          'geometry_kind'  => 'linear',
          'width_mm'       => unit['width_mm'],
          'depth_mm'       => d,
          'height_mm'      => niche_height_mm(unit),
          'code_status'    => 'PRELIMINARY',
          'status'         => 'PLANNING',
          'source_ref'     => unit['source_ref'],
          'notes'          => 'Placeholder for the client-supplied appliance: the SPACE it ' \
                              'occupies in the run, not the machine. Width from the Cesar door ' \
                              "code #{unit['code']}; height = floor to the top of the panel " \
                              '(the appliance stands on the floor and the panel covers its ' \
                              'opening, so the two share a top - unless the family states a ' \
                              'housing of its own); ' \
                              "depth #{inherited ? 'inherited from the neighbouring unit' : 'defaulted to d.62 - no neighbour was selected'}. " \
                              'TWO STATES, AND THE OBJECT SAYS WHICH IS WHICH (2026-08-26, owed ' \
                              '10 findings 2 and 3). The width above is the Cesar door NOMINAL, ' \
                              'declared for the drawing - it is not the machine\'s cutout, and for ' \
                              'built-in refrigeration the two differ with the sign of the ' \
                              'installation: the published opening is NARROWER than the door at a ' \
                              'standard install and WIDER at flush inset, from one nominal. The ' \
                              'depth is MEASURED when a neighbour was selected and DECLARED ' \
                              'otherwise. The required cutout is deliberately not copied here: ' \
                              'ApplianceCheck asks the appliance module for it live, because a ' \
                              'second copy of a published number is a second thing to go stale. ' \
                              'Name the machine and the seam reports every disagreement. ' \
                              "#{niche_span_note(unit)}" \
                              'Never an order line: the machine is not a Cesar object. The ' \
                              "page's 'cutout for plinth 40' is recorded as unresolved and is not drawn."
        }
      end

      # ------------------------------------------- the remainder above a housing
      #
      # 2026-08-26, Andriy, owed 10 finding 4. In a 2200 run a Designer column
      # leaves 66 mm above its opening and a Classic 73, and the engine drew
      # NOTHING there. The niche note called the span "the closing panel inside
      # the housing"; no closing panel existed. A span named in prose and drawn
      # by no body is the silent deletion SS4.2 rule 4 forbids, wearing a
      # sentence as a disguise.
      #
      # THREE NUMBERS AND NOT ONE OF THEM IS OURS. The HEIGHT is what is left
      # over the machine's published opening; the SETBACK is an appliance rule
      # (a Sub-Zero hinge draws the panel inward as the door opens); the
      # MATERIAL is one too. The engine owns only where the run's top is. They
      # are therefore asked through the seam, in the direction the seam already
      # runs, and NOTHING IS DRAWN UNTIL A MACHINE IS NAMED - the same shape as
      # B6's run gap: the number that fixes the body does not exist until
      # somebody says which machine stands there.
      #
      # THE ARTICLE IS OPEN AND THE OBJECT SAYS SO. A filler is priced by
      # HEIGHT and printed p.434 prints no H.66 and no H.73, so there is no
      # code to give this. It goes out as a row with no article - which the
      # exporter already prints as "CUSTOM SIZE - NO ARTICLE, to be quoted" -
      # rather than as a guess that would look answered.
      def above_housing_attributes_for(unit, info)
        {
          'schema_version' => Contract::SCHEMA_VERSION,
          'object_class'   => 'filler',
          'manufacturer'   => 'Cesar',
          'unit_type'      => "Closing filler above the #{info['model']} housing",
          'geometry_kind'  => 'linear',
          'width_mm'       => unit['width_mm'],
          'depth_mm'       => Standards::PANEL_T_MM,
          'height_mm'      => info['h_mm'],
          'code_status'    => 'PRELIMINARY',
          'status'         => 'PLANNING',
          'source_ref'     => unit['source_ref'],
          'notes'          => "The span left above #{info['model']}'s published opening " \
                              "inside our own #{unit['height_mm']} run: " \
                              "#{info['bottom_mm'].round(1)} to #{info['top_mm'].round(1)} " \
                              'above the floor. THE HEIGHT IS THE MACHINE\'S, not Cesar\'s - ' \
                              'it is the run top less the published opening, so it moves with ' \
                              'the installation type. Set back ' \
                              "#{info['setback_mm']} mm from the front plane because the " \
                              'appliance hinge draws the panel inward; material ' \
                              "#{info['material']}. NO ARTICLE YET: a filler is priced by " \
                              'height and the page prints none at this height, so the code is ' \
                              'deliberately absent rather than guessed, and the appliance ' \
                              "rules offer #{Array(info['fill']).join(' or ')}. " \
                              'Until it is answered this is a row to be quoted, not a code. ' \
                              'NOT VISIBLE ON AN ELEVATION, and that is a decision rather than ' \
                              'an oversight (Andriy, 2026-08-26). The Cesar front in front of ' \
                              'this strip is drawn NOMINAL to the top of the run, so it covers ' \
                              'this band; the panel Sub-Zero actually supplies is shorter - its ' \
                              'typical column panel is 2029 on a 102 toe kick with a 3 reveal, ' \
                              'which is 69 below our 2200. The nominal rule was confirmed in ' \
                              'the WIDTH axis on the same reading (762 drawn, 756 supplied) and ' \
                              'is kept in the height axis too. So this article is an ORDER LINE ' \
                              'and not a face: somebody must still make it, and the sheet will ' \
                              'not show it.'
        }
      end

      def draw_above_housing(model, unit, placement, appliance, material, installation = nil)
        return nil unless appliance
        return nil unless defined?(ApplianceCheck) && ApplianceCheck.available?

        info = ApplianceCheck.above_housing(
          unit, appliance, 'installation' => installation
        )
        return nil unless info['checked'] && info['applies']
        return nil if info['error'] || info['h_mm'].to_f <= 0.5

        attrs = above_housing_attributes_for(unit, info)
        defn  = model.definitions.add(
          "UCON_ABOVE_HOUSING_#{unit['width_mm']}_#{Time.now.strftime('%Y%m%d_%H%M%S')}"
        )
        Geometry.box(
          defn.entities, 'FILLER_ABOVE_HOUSING',
          0, front_y_mm + info['setback_mm'].to_f, info['bottom_mm'],
          attrs['width_mm'], attrs['depth_mm'], attrs['height_mm'], material
        )
        Contract.write!(defn, attrs)
        inst = model.active_entities.add_instance(defn, placement)
        inst.name = "Filler above #{appliance} — #{attrs['height_mm'].round(1)} mm, no article yet"
        inst
      end

      # Depth of the selected UCON unit, so a niche can inherit the run it is
      # placed into instead of guessing.
      def selected_depth_mm(model)
        sel = model.selection.grep(Sketchup::ComponentInstance).first
        return nil unless sel

        attrs = Contract.read(sel.definition)
        d = attrs && attrs['depth_mm']
        d && d.to_i.positive? && d.to_i != Standards::FRONT_T_MM ? d.to_i : nil
      rescue StandardError
        nil
      end

      # ---- where an end panel sits, once it has a ground --------------------
      #
      # BOTH OF THESE ARE ANDRIY'S, 2026-08-26, looking at the first two YU0028
      # in the model. Both are drawing decisions the catalog does not make, and
      # both were wrong in the first version because the panel was built through
      # the ordinary cabinet path, which answers a cabinet's questions.
      #
      # ON THE FLOOR, NOT ON THE PLINTH. A cabinet stands on its plinth and the
      # plinth is drawn under it. A panel runs PAST the plinth to the floor -
      # the plinth returns behind it - so its bottom is the floor and nothing is
      # drawn beneath it. The first version inherited plinth_h_mm from the
      # neighbour and used it as a datum, which is what panel_ground is for; the
      # ground answers WHICH FLOOR, not how high above it.
      #
      # A hung panel is the other case and keeps the hung datum: "on the floor"
      # is meaningless 1400 up a wall.
      def panel_base_z_mm(unit)
        return mount_bottom_mm(unit) if wall_hung?(unit)
        # ON THE NEIGHBOUR'S PLINTH, when a person says so (core 1.9.6). Andriy,
        # 2026-09-28, 7612: FH0030 is 2220 like the column it closes, and from
        # the floor it stops 60 short of a column on the run's 60 plinth. The
        # default stays the floor; 'plinth' lifts the board by the plinth its
        # ground came with (panel_ground carries the neighbour's).
        # core 1.9.7 (Andriy, off the panel: 'there should be a 6 cm option'):
        # the choice is the HEIGHT, 60 or 100, not 'whatever the neighbour had' -
        # a panel built before 1.9.3 remembers no neighbour, and the panel offered
        # it the Standards 100 as if that were the run's.
        b = (unit || {})['panel_bottom'].to_s
        return b.to_f if PANEL_BOTTOMS.include?(b) && b != 'floor'
        return plinth_h_mm(unit) if b == 'plinth' # 1.9.6 objects, if any

        0.0
      end

      # ---- WHAT A PERSON MAY CHOOSE ABOUT THE GROUND (core 1.9.6) -----------
      # Two choices, each offered only where the catalog leaves it open:
      # the plinth height of a unit whose plinth follows its run (one-front tall,
      # USA panels, tall strips - Project Guidelines p.87 / p.70: H.6 beside
      # H.84, H.10 beside H.78), and whether an end panel starts on the floor or
      # on its neighbour's plinth. Everything else has its ground from its family.
      PLINTH_CHOICES_MM = [60, 100].freeze
      PANEL_BOTTOMS = %w[floor 60 100].freeze

      def plinth_choosable?(unit)
        u = unit || {}
        u['plinth_from_run'] ? !wall_hung?(u) : false
      end

      def panel_bottom_choosable?(unit)
        u = unit || {}
        u['object_class'].to_s == 'panel' && !Registry.sheet_panel?(u) && !wall_hung?(u)
      end

      # ---- which colour a body is drawn in (core 1.9.26) ----------------------
      #
      # Andriy, 7612 HERO, 2026-10-03: "the corner panels and the top fillers are
      # a different colour from the fronts". They were drawn in carcass grey, and
      # they are not carcass: an end side panel, a top filler, a corner panel is
      # ordered IN THE DOOR FINISH (the FINISH variants on C00130 / B70130 /
      # DV731Q say so) and is seen beside the doors. A panel SHEET (Linear
      # Elements) in melamine, laminate or Technomat keeps the carcass colour - it
      # is painted with its own material by whoever places it (HPL Bianco Kos,
      # carcass melamine). A sheet in a DOOR finish - veneer or lacquer, like the
      # DV731Q top fillers cut from veneered sheet - is a finish piece too.
      def body_finish(unit)
        u = unit || {}
        return :carcass unless u['object_class'].to_s == 'panel'
        return :front unless Registry.sheet_panel?(u)

        "#{u['finish_family']} #{u['description']}".match?(/veneer|lacquer/i) ? :front : :carcass
      end

      # ---- an open unit, drawn as its boards (core 1.9.23, spec 7612-S8) ---
      #
      # THE QUESTION IS ASKED OF THE DATA, NOT OF A CODE LIST. An open unit of
      # printed p.455-456 is a cabinet with front_layout 'none' whose type says
      # "Open base / wall / tall unit". Three other things also have no front and
      # must stay solid: panels and fillers (object_class says so), the open end
      # units W.20 of p.450-452 (their shelf count is not printed - the icon draws
      # shelves, nobody has counted them in writing), and the Horizontal Thin
      # (a cabinet with a METAL shelf, not this construction). The description
      # test is what keeps the last two out.
      def open_unit?(unit)
        u = unit || {}
        return false unless u['object_class'].to_s == 'cabinet'
        return false unless (u['front_layout'] || {})['kind'].to_s == 'none'

        u['description'].to_s.match?(/\AOpen (base|wall|tall) unit\b/i)
      end

      # How many fixed shelves the row states. "without shelf" (wall H.36) has an
      # empty interior_confirmed and is 0; a type that states nothing is 0 too -
      # an invented shelf would be a drawing of something nobody read.
      def open_shelf_count(unit)
        Array((unit || {})['interior_confirmed']).each do |line|
          m = line.to_s.match(/(\d+)\s+fixed shel/i)
          return m[1].to_i if m
        end
        0
      end

      # The boards, as [name, x, y, z, w, d, h] in mm in the unit frame. PURE.
      # The envelope is exactly the solid box it replaces - x 0..w, y y0..y0+d,
      # z z0..z0+h - because seven readers measure CARCASS by its bounds
      # (selected_top_mm, the filler measure, placement, the gap audits, Apply's
      # shift, the probes). Sides full height and depth; the back full height
      # between the sides, flush with the rear face; top, bottom and shelves
      # between the sides, from the front plane to the back. Shelves at equal
      # clear spacing - the spacing is not printed, the icon is the only source,
      # so it is an assumption and stays one until a page says otherwise.
      def open_carcass_parts(unit, z0, w, d, h)
        t  = Standards::OPEN_PANEL_T_MM.to_f
        b  = Standards::OPEN_BACK_T_MM.to_f
        y0 = panel_front_y_mm(unit)
        iw = w - 2 * t
        id = d - b
        n  = open_shelf_count(unit)
        unless iw.positive? && id.positive? && (h - 2 * t - n * t).positive?
          raise ArgumentError, "#{unit['code']}: #{w} x #{d} x #{h} is too small for an open box of #{t} boards with #{n} shelves"
        end

        parts = [
          ['SIDE_L', 0,     y0,      z0,         t,  d,  h],
          ['SIDE_R', w - t, y0,      z0,         t,  d,  h],
          ['BOTTOM', t,     y0,      z0,         iw, id, t],
          ['TOP',    t,     y0,      z0 + h - t, iw, id, t],
          ['BACK',   t,     y0 + id, z0,         iw, b,  h]
        ]
        clear = (h - 2 * t - n * t) / (n + 1).to_f
        (1..n).each do |k|
          parts << ["SHELF_#{k}", t, y0, (z0 + t + k * clear + (k - 1) * t).round(1), iw, id, t]
        end
        parts
      end

      # The CARCASS group holds the boards as nested groups, so its bounds are
      # their union. The colour sits on CARCASS and the boards inherit it: a
      # finish painted on the body (probe_verify_finishes reads CARCASS) must
      # reach every board, which a material on each board would block.
      def draw_open_carcass(entities, unit, z0, w, d, h, material)
        g = entities.add_group
        g.name = 'CARCASS'
        open_carcass_parts(unit, z0, w, d, h).each do |name, x, y, z, pw, pd, ph|
          Geometry.box(g.entities, name, x, y, z, pw, pd, ph, nil)
        end
        g.material = material
        g
      end

      # ITS FRONT EDGE IS IN THE PLANE OF THE DOORS. Every unit is drawn from
      # its origin BACKWARDS from the front line, so y = 0 is the CARCASS front
      # and a door occupies the 22 mm in front of it. A panel drawn at y = 0
      # therefore finished 22 mm behind the fronts it adjoins - which is exactly
      # what Andriy saw. It starts one front thickness further forward.
      #
      # The 3 mm this leaves at the back is the catalog's own rounding: d.64,5
      # is 620 of carcass plus 22 of door rounded up from 642. The panel is
      # longer than the thing it finishes, and the surplus has to be at one end
      # or the other. It goes at the BACK, where a wall hides it - the front is
      # the edge that must line up, and that is the whole point of the article.
      # AND A SHEET IS THE OTHER CASE, 2026-08-27. Everything above is about an
      # end panel, which finishes a run from the SIDE and therefore has a front
      # edge that must land in the plane of the doors. A panel behind a run has
      # no front edge at all - it is seen from the room side, its face is its
      # width, and shifting it forward by a door thickness would push it into
      # the carcass it is bolted to. Its y is where the placement puts it.
      def panel_front_y_mm(unit)
        # AN OPEN UNIT IS THE OTHER CASE (core 1.9.8). Its printed d.37,5 / d.64,5
        # is carcass + 2,2 of door plane - printed p.450 says so in as many words -
        # and it has no door to stand in that plane. So its box starts where the
        # doors beside it start, exactly like an end panel.
        return -Standards::FRONT_T_MM.to_f if (unit || {})['depth_includes_front']
        return 0.0 unless (unit || {})['object_class'].to_s == 'panel'
        return 0.0 if Registry.sheet_panel?(unit)

        -Standards::FRONT_T_MM.to_f
      end

      # ---- an end panel's ground -------------------------------------------
      #
      # WHERE AN END PANEL'S BOTTOM SITS IS NOT A CATALOG FACT, and the panel
      # pages are the first section in this registry where that is true. Every
      # other object knows its own ground because its FAMILY does: a base unit
      # stands on the H.78 plinth, a wall unit hangs. printed p.440 prices
      # SIXTEEN heights in one table - H.36 beside H.278 - and says nothing
      # about where any of them begins, because the honest answer is "wherever
      # the run it joins begins". A panel is a board beside a kitchen, not a
      # module in it.
      #
      # So the panel does not guess: it reads the ground off the unit it is
      # placed beside, through that unit's CODE and the registry, not off its
      # geometry. Going through the code is what makes the answer the same one
      # the neighbour was built from - a measured bottom would also be a
      # measurement of whatever anybody has since moved.
      #
      # Returns nil when there is nothing to read, and build refuses rather
      # than defaulting. Standards::PLINTH_H_MM would have been RIGHT for the
      # island and wrong for every wall-height panel in the same table, which
      # is the kind of default that survives until it reaches a sheet.
      def panel_ground(model)
        sel = selected_unit(model)
        return nil unless sel

        attrs = Contract.read(sel.definition) || {}
        code  = attrs['code'].to_s
        return nil if code.empty?

        neighbour = Registry.lookup(code)
        { 'mounting'         => neighbour['mounting'],
          'mounting_default' => neighbour['mounting_default'],
          'plinth_h_mm'      => neighbour['plinth_h_mm'],
          'ground_from_code' => code }
      rescue StandardError
        nil
      end

      # A SHEET DOES NOT INHERIT - it stands on the floor and says so. What the
      # selection gives it is WHERE, not how high: placement_transform seats it
      # against the back of whatever is selected.
      def sheet_ground(model)
        sel = selected_unit(model)
        return nil unless sel

        attrs = Contract.read(sel.definition) || {}
        code  = attrs['code'].to_s
        return nil if code.empty?

        { 'mounting' => 'floor', 'plinth_h_mm' => 0, 'ground_from_code' => code }
      rescue StandardError
        nil
      end

      # The plinth of the selected FLOOR unit, from its code. nil when nothing
      # is selected, when it hangs, or when its family states no plinth - the
      # caller then keeps its own family's number.
      def run_plinth_note(unit)
        if unit['plinth_chosen']
          return " PLINTH CHOSEN: #{unit['plinth_h_mm'].to_i} mm (H.#{(unit['plinth_h_mm'].to_i / 10)}), " \
                 'set in the properties panel - Project Guidelines p.87 / p.70.'
        end
        return '' unless unit['plinth_from_code']

        " PLINTH TAKEN FROM THE RUN: #{unit['plinth_h_mm'].to_i} mm, off " \
        "#{unit['plinth_from_code']} beside it - the catalog prints no plinth for this panel " \
        'and its family was drawn for an H.78 run.'
      end

      # ---- THE GROUND IS KEPT ON THE UNIT (core 1.9.3, 2026-09-28) ---------
      # Found in 7612 Hillside Dr: two CH4640 fridge panels were built beside
      # CK7744 on the run's 60 plinth, then Apply in the panel redrew them on
      # 100. Apply starts again from Registry.lookup(code), and a ground taken
      # from the SELECTED neighbour at build time lives nowhere in the registry -
      # so plinth_from_run, an end panel's ground and a Thin's unit-below were
      # all lost on the first Apply. The build now writes what it inherited into
      # its own dictionary, and inherited_ground hands it back.
      GROUND_DICT = 'UCON_GROUND'.freeze

      def remember_ground!(definition, ground)
        (ground || {}).each do |k, v|
          if v.nil?
            definition.delete_attribute(GROUND_DICT, k.to_s) if definition.respond_to?(:delete_attribute)
            next
          end

          definition.set_attribute(GROUND_DICT, k.to_s, v)
        end
      end

      def inherited_ground(definition)
        dict = definition.respond_to?(:attribute_dictionary) &&
               definition.attribute_dictionary(GROUND_DICT)
        return {} unless dict

        h = {}
        dict.each_pair { |k, v| h[k.to_s] = v }
        h
      end

      def run_plinth_ground(model)
        sel = selected_unit(model)
        return nil unless sel

        attrs = Contract.read(sel.definition) || {}
        code  = attrs['code'].to_s
        return nil if code.empty?

        n = Registry.lookup(code)
        return nil if wall_hung?(n) || n['plinth_h_mm'].nil?

        { 'plinth_h_mm' => n['plinth_h_mm'], 'plinth_from_code' => code }
      rescue StandardError
        nil
      end

      def stands_on_unit_below?(unit)
        (unit || {})['stands_on'].to_s == 'unit_below'
      end

      # The CARCASS TOP of the selected unit, from its code: where it stands plus
      # how tall it is. A floor unit's plinth is part of the answer; a hung one's
      # mount height is.
      def unit_below_ground(model)
        sel = selected_unit(model)
        return nil unless sel

        attrs = Contract.read(sel.definition) || {}
        code  = attrs['code'].to_s
        return nil if code.empty?

        # THE UNIT'S OWN GROUND, not only its code's (core 1.9.6): a one-door
        # tall on the run's 60 plinth is 2280 high, and Registry.lookup alone
        # says 2320 - a top element would have floated 40 mm above it.
        below = effective(Registry.lookup(code).merge(inherited_ground(sel.definition)), attrs)
        top = base_z_mm(below).to_f + below['height_mm'].to_f
        return nil unless top.positive?

        { 'stands_on_top_mm' => top, 'stands_on_code' => code }
      rescue StandardError
        nil
      end

      # [ground, nil] / [nil, why] / [nil, nil] for a filler beside the selected
      # unit. Read through the neighbour's code and its own ground, never its
      # geometry (the same rule as unit_below_ground). A neighbour that is not a
      # registry unit - the drawn passage door - says nothing either way.
      def filler_beside_ground(model, filler)
        sel = selected_unit(model)
        return [nil, nil] unless sel

        attrs = Contract.read(sel.definition) || {}
        code  = attrs['code'].to_s
        return [nil, nil] if code.empty?

        row = (Registry.lookup(code) rescue nil)
        return [nil, nil] unless row

        nb = effective(row.merge(inherited_ground(sel.definition)), attrs)
        nb_h = nb['height_mm'].to_f
        f_h  = filler['height_mm'].to_f
        if nb_h.positive? && f_h.positive? && (nb_h - f_h).abs > 1
          return [nil, "#{filler['code']} is #{f_h.round} mm high, and #{code} beside it is #{nb_h.round}.\n\n" \
                       "A filler closes the gap in ONE row, so it is as high as the unit it " \
                       "stands beside. Pick the filler of #{code}'s own height" +
                       (nb['family'].to_s.start_with?('Top elements') ? ' - beside a top element H.72 that is PE0151 (Wall units H.72).' : '.') +
                       "\n\nNothing was drawn."]
        end

        bottom = base_z_mm(nb).to_f
        return [nil, nil] unless wall_hung?(nb) || nb['stands_on_top_mm']
        return [nil, nil] unless bottom > 1

        [{ 'mounting' => 'wall_hung', 'mount_bottom_mm' => bottom }, nil]
      rescue StandardError
        [nil, nil]
      end

      # ---- THE HEIGHT A FILLER TAKES FROM A CUT NEIGHBOUR (core 1.9.35) -----
      # LA Demo Kitchen, spec 2026-11-27 S1 row 4: the H.120 upper row is cut
      # to 961-1200 under a light panel (the 7612 decision), and the PJ0151 at
      # the wall must be as high as the unit it closes against. Before this the
      # filler was refused with "pick the filler of PJ0900's own height" - and
      # there is no other filler to pick: PJ0151 IS that height's filler, only
      # cut. So the refusal stays for a DIFFERENT family (that one really is the
      # wrong article) and gives way for the SAME family when the neighbour's
      # own height is a modification.
      #
      # WHY ONLY A MODIFIED NEIGHBOUR: an unmodified neighbour of the same
      # family already has the filler's height, and one whose height differs
      # without being cut is a family mismatch the old refusal exists to name.
      # The height then goes through Registry.with_ordered_height, so the order
      # carries HEIGHT REDUCTION exactly as a cut cabinet does - whether Cesar
      # prices it for a filler (its own DB height range is 961-1380) is open
      # with Elda, see claude/findings-2026-11-27-s1-pj0151-pe1299.md.
      #
      # Pure: the arguments are the filler row, the neighbour's EFFECTIVE row
      # and its REGISTRY row, so the headless suite decides it, not a model.
      def filler_follow_height(filler, neighbour_effective, neighbour_registry)
        return nil unless filler && neighbour_effective && neighbour_registry
        return nil unless filler['object_class'].to_s == 'filler'

        fam = filler['family'].to_s
        return nil if fam.empty? || neighbour_effective['family'].to_s != fam

        nb_h  = neighbour_effective['height_mm'].to_f
        cat_h = neighbour_registry['height_mm'].to_f
        f_h   = filler['height_mm'].to_f
        return nil unless nb_h.positive? && cat_h.positive? && f_h.positive?
        return nil if (nb_h - cat_h).abs <= 1 # the neighbour is not cut
        return nil if (nb_h - f_h).abs <= 1   # nothing to follow

        nb_h.round
      end

      # The model half of filler_follow_height: the selected unit, read through
      # its CODE and its own attributes - the same reading filler_beside_ground
      # makes, so the two cannot disagree about who the neighbour is.
      def filler_height_from_neighbour(model, filler)
        sel = selected_unit(model)
        return nil unless sel

        attrs = Contract.read(sel.definition) || {}
        code  = attrs['code'].to_s
        return nil if code.empty?

        row = (Registry.lookup(code) rescue nil)
        return nil unless row

        nb = effective(row.merge(inherited_ground(sel.definition)), attrs)
        filler_follow_height(filler, nb, row)
      rescue StandardError
        nil
      end

      def stands_on_needs_a_unit_message(code, unit = nil)
        if unit && unit['family'].to_s.start_with?('Top elements')
          return "#{code} cannot stand on the floor.\n\n" \
                 "It is a tall unit TOP ELEMENT - printed p.170-173, 'without fixings': it rests " \
                 "on the tall unit beneath it, so its bottom is that unit's top.\n\n" \
                 'Select the tall unit it sits on and build again. Nothing was drawn.'
        end
        "#{code} cannot stand on the floor.\n\n" \
        "printed p.458 opens with 'Can only be fitted below a top', and the page " \
        'draws the three in order: a set of base units underneath, this module, ' \
        "and a mandatory top above. So its bottom is the top of the run it joins, " \
        "and there is no honest default for which run.\n\n" \
        'Select the unit it sits on and build again. Nothing was drawn.'
      end

      def panel_needs_a_ground_message(code, unit = nil)
        if unit && Registry.sheet_panel?(unit)
          return "#{code} is a panel cut to size, and it needs a run to stand behind.\n\n" \
                 'Linear Elements printed p.214 prices it by the square metre and ' \
                 'draws it in one place: behind base units, on adjustable feet, ' \
                 'fixed to their backs with a kit. Which units decides where the ' \
                 "board goes and how many kits the order carries.\n\n" \
                 'Select the unit the panel starts behind and build again. Nothing ' \
                 'was drawn - a board dropped at the origin is not a placement.'
        end

        "#{code} is an end panel, and an end panel has no ground of its own.\n\n" \
        "printed p.440 prices sixteen heights in one table and states where none " \
        "of them begins, because that is a fact about the run, not about the " \
        "article. Select the unit this panel finishes and build again: the panel " \
        "takes that unit's mounting and plinth through its code.\n\n" \
        "Nothing was drawn - a panel dropped on a guessed datum is a wrong " \
        "elevation that looks like a right one."
      end

      # ---- WHICH TOP, EXACTLY, 2026-08-28 ----------------------------------
      #
      # PURE, AND IT RAISES RATHER THAN DEFAULTING - the same shape as
      # run_gap_attributes and for the same reason. Three things have to be true
      # before a top is an order line, and only one of them is in the code:
      #
      #   the CODE gives the thickness (40 or 60) and nothing else;
      #   the BAND gives the depth, chosen from eight (Registry.with_ordered_depth);
      #   the GROUP gives the price, and it is not in the code at all.
      #
      # The group is the part that will be forgotten, because every other
      # article in this registry prices itself from its code. Here one code
      # spans five groups and eight bands - forty numbers - so a top without a
      # group is not a cheap top, it is an unpriceable one that LOOKS complete.
      # That is why this refuses instead of leaving the key off the object.
      #
      # The FINISH NAME is a different thing again: it is an order field, it
      # changes no code and no price, and it may legitimately be unchosen while
      # the drawing is being made. So it is optional, and the object says which
      # of the two it has.
      def worktop_article(code, depth_band_mm, finish_group, finish = nil)
        unit = Registry.lookup(code)
        unless unit['object_class'].to_s == 'worktop'
          raise ArgumentError,
                "#{code} is not a worktop - it is #{unit['object_class']}. " \
                'A run is covered by a top, and nothing else in this registry is one.'
        end

        matrix = unit['points_per_lm_by_group_and_band']
        if matrix.nil?
          raise ArgumentError,
                "#{code} carries no finish groups, so this engine cannot tell what " \
                'it costs. The section it came from is incomplete.'
        end

        g = finish_group.to_s.strip.upcase
        unless matrix.key?(g)
          raise ArgumentError,
                "A ceramic top needs its FINISH GROUP, and #{finish_group.inspect} is " \
                "not one of #{matrix.keys.sort.join(', ')}.\n\n" \
                'The group is not in the article code: one code is priced across all ' \
                'of them, so a top without a group cannot be priced at all - and it ' \
                'would reach the factory looking like a finished line.'
        end

        ordered = Registry.with_ordered_depth(unit, depth_band_mm)
        band    = ordered['depth_mm']

        { unit: ordered,
          code: code,
          thickness_mm: unit['height_mm'].to_f,
          depth_mm: band,
          pricing_group_ref: g,
          family: unit['family'],
          unit_type: "#{unit['description'] || 'Ceramic top'} - group #{g}",
          source_ref: unit['source_ref'],
          finish_note: if finish.to_s.strip.empty?
                         "Finish group #{g}; THE FINISH IS NOT CHOSEN - an order field " \
                         'that changes no code and no price, and it has to be named ' \
                         'before this line is sent.'
                       else
                         "Finish group #{g}, #{finish.to_s.strip}."
                       end }
      end

      # ---- THE WORKTOP, 2026-08-27 -----------------------------------------
      #
      # THE FIRST OBJECT IN THIS MODEL WITH object_class 'worktop'. The Contract
      # has allowed the word since v1; nothing ever wrote it, which is why
      # core/08_project.rb says in as many words that the thickness "cannot be
      # measured, in that model or in any other like it". It still cannot. What
      # CAN be measured is everything else, and this method measures all of it.
      #
      #   LENGTH and DEPTH  - from the selected run.
      #   THE TOP IT SITS ON - from each selected unit's CODE and the registry,
      #                        the same way an end panel takes its ground.
      #   THICKNESS          - STATED on the model, and refused if nobody stated it.
      #
      # AND IT REFUSES A RUN THAT DOES NOT AGREE WITH ITSELF. Two units of
      # different heights under one slab is not a worktop, it is two; drawing one
      # would put a surface through the middle of a cabinet and call it a
      # measurement. The message names both heights.
      #
      # DRAWN AND, SINCE 2026-08-28, ORDERABLE. It was written the day before
      # with no article at all: Volume 3's tops chapter was unextracted, so the
      # object carried code nil and manufacturer 'client' and said so on itself
      # - the run gap's shape, and for the run gap's reason.
      #
      # Linear Elements printed p.110 is now held (the 4 and 6 cm ceramic tops),
      # and an article changes three things rather than one:
      #
      #   THICKNESS stops being stated and becomes the CODE'S. TOPDR008040 is
      #   40 and TOPDR008060 is 60; there is nothing to state and nothing to
      #   default. If the project already states a different number the two are
      #   in contradiction and this refuses - overwriting the project silently
      #   would move every run gap's top by the difference.
      #
      #   DEPTH stops being measured and becomes a CHOSEN BAND. The page prices
      #   eight and no ninth, so it is not derived from the carcass under it -
      #   see the section's own depth_note, and Registry.with_ordered_depth.
      #   The band is anchored at the carcass BACK and the difference goes to
      #   the FRONT, as an overhang past the door face, because the back is
      #   against a wall and cannot absorb anything.
      #
      #   LENGTH stops being merely measured and becomes ORDERED: 3140 is the
      #   sheet, and a run longer than that is two tops with a joint somebody
      #   has to place. with_ordered_width raises for us; this only makes the
      #   message say what the number means.
      #
      # WITH NO ARTICLE IT STILL DRAWS THE OLD SLAB, unchanged, because a
      # kitchen whose top nobody has chosen still needs a surface in the
      # elevation. The two paths are told apart by one argument and they say
      # different things on the object.
      #
      # THE FINISH GROUP IS NOT IN THE CODE. One code spans five groups and
      # eight bands, so the group rides on `pricing_group_ref` - the one key
      # Contract SS1.2 lets near a price list, and it holds the REFERENCE and
      # never a number. Nothing here computes points; the exporter looks them up.
      def build_worktop(model = Sketchup.active_model, code: nil, depth_band_mm: nil,
                        finish_group: nil, finish: nil)
        article = worktop_article(code, depth_band_mm, finish_group, finish) if code
        t = article ? article[:thickness_mm] : Project.worktop_t_mm(model)
        if article && (stated = Project.worktop_t_mm(model)) &&
           (stated - article[:thickness_mm]).abs > 0.001
          raise ArgumentError,
                "This project states a #{stated.round} mm worktop and " \
                "#{article[:code]} is #{article[:thickness_mm].round}.\n\n" \
                'Both numbers are already in the model - every run gap and hood ' \
                'reservation was drawn to the stated one - so one of them is ' \
                'wrong and nothing here may choose which. State the thickness ' \
                'that matches the article, or order the article that matches the ' \
                'thickness.'
        end
        if t.nil?
          raise ArgumentError,
                "No worktop thickness is stated on this model.\n\n" \
                'A worktop is 20, 30, 40 or 60 depending on what the client chose, ' \
                'and no drawn body here can be measured for it. State it once - it ' \
                'is kept on the model and every run uses the same number.'
        end

        # A FILLER IS PART OF THE RUN, AND THIS DID NOT KNOW IT. Andriy,
        # 2026-08-28: 'над кабинетом рисует, а над филлером нет'. The stone runs
        # over the strip that closes a run exactly as it runs over the boxes -
        # ask any fitter - and the filter here named two classes and left the
        # third out, so a filler in the middle of a selection contributed
        # nothing to the length and a filler on its own was refused as 'not a
        # run'. The top came out short by the width of the strip, which is the
        # quiet half of the bug: the refusal at least announced itself.
        picked = model.selection.grep(Sketchup::ComponentInstance).select do |i|
          a = (Contract.read(i.definition) rescue nil)
          a && a['code'] && %w[cabinet corner_unit filler].include?(a['object_class'].to_s)
        end
        if picked.empty?
          raise ArgumentError,
                "Select the run this top covers.\n\n" \
                'A worktop has no length of its own: it is as long as what is under ' \
                'it. Select one unit for one unit, or the whole run for the whole run - ' \
                'the fillers that close it included, because the stone runs over them too.'
        end

        # BUT A FILLER IS NOT A BODY, and the difference decides two numbers.
        # Its LENGTH counts - that is the fix above. Its DEPTH and its TOP do
        # not: a closing strip takes both from the run it closes, which is why
        # the catalog prints it in a chapter of its own with a width RANGE and
        # no dimensions to speak of. So the span is measured over everything
        # picked and the datum is read off the boxes.
        #
        # OURS, NOT THE BOOK'S. printed p.548 says nothing about what a top
        # covers. This is the engine's rule, written here so it can be argued
        # with rather than discovered.
        bodies = picked.select do |i|
          %w[cabinet corner_unit].include?(Contract.read(i.definition)['object_class'].to_s)
        end
        if bodies.empty?
          raise ArgumentError,
                "That is a filler and nothing else.\n\n" \
                'A closing strip takes its depth and its height from the run it closes, ' \
                'so a top over fillers alone has no depth to be drawn to. Select the run ' \
                'the strip belongs to.'
        end

        anchor = bodies.min_by { |i| i.transformation.origin.x.to_mm }
        frame  = anchor.transformation
        inv    = frame.inverse

        tops   = {}
        depths = {}
        lo = nil
        hi = nil
        picked.each do |i|
          a = Contract.read(i.definition)
          # THE OBJECT AS IT WAS ORDERED, not the catalog row. effective()
          # restores the width an article never printed - a filler carries a
          # width RANGE and no width at all - and the recorded width_mm is the
          # one that was drawn, which is the only honest number for a span:
          # a unit cut from 450 to 437 occupies 437 of the run, and the row
          # still says 450.
          u = effective(Registry.lookup(a['code']), a)
          w = a['width_mm'] ? a['width_mm'].to_f : drawn_width_mm(u).to_f
          if bodies.include?(i)
            tops[(base_z_mm(u).to_f + u['height_mm'].to_f).round(1)] ||= a['code']
            depths[u['depth_mm'].to_f.round(1)] ||= a['code']
          end
          [0.0, w].each do |x|
            pt = Geom::Point3d.new(x.mm, 0, 0).transform(i.transformation).transform(inv)
            v  = pt.x.to_mm
            lo = lo.nil? || v < lo ? v : lo
            hi = hi.nil? || v > hi ? v : hi
          end
        end

        # ---- TWO DEPTHS ARE ONE WORKTOP, AFTER ALL --------------------------
        #
        # This was a REFUSAL for about an hour on 2026-08-28, written to mirror
        # the two-heights one above, and the model refused a real run within
        # minutes: B81087 at 620 beside B70501 at 350.
        #
        # THE MIRROR WAS FALSE, and the asymmetry is the whole point. Two
        # HEIGHTS under one slab is impossible - the surface would pass through
        # the middle of a cabinet, and no thickness of stone fixes it. Two
        # DEPTHS is ordinary joinery: a top runs at one depth and a shallower
        # unit sits under it with more room in front. What is wrong is only the
        # other direction - a top NARROWER than something beneath it, which
        # leaves a carcass uncovered.
        #
        # So the depth is the DEEPEST, which is the only value that covers
        # everything picked, and the shallower units are named on the object
        # with the overhang each one gets. Andriy's call when it was put to him;
        # the control he loses is none, because a tail he does not want under
        # stone is a tail he does not select - which is exactly how he had
        # already decided to draw the west run.
        deepest = depths.keys.max
        overhung = depths.reject { |mm, _| mm == deepest }
                          .map { |mm, code| "#{code} at #{mm.round} (#{(deepest - mm).round} clear)" }

        top     = tops.keys.first
        # THE DEEPEST, not whichever box happened to be leftmost. With one depth
        # in the selection these are the same number; with two the anchor's was
        # a coin toss that could leave a carcass uncovered.
        carcass = deepest.to_f
        w       = (hi - lo).round(1)

        # THE FRONT OF THE FINISHED RUN, and it is not the carcass. front_y_mm
        # is negative - the door and its gap stand proud of the box - so the run
        # measures carcass - front_y_mm from face to back. That number, 644,5 on
        # a 620 carcass, is what an unordered slab has always been drawn to.
        finished = (carcass - front_y_mm).round(1)

        if article
          # THE BAND IS THE DEPTH, AND THE BACK IS THE DATUM. A wall cannot
          # absorb 5,5 mm; a front edge can, and that is what an overhang IS.
          # A band NARROWER than the finished run is not refused here - a top
          # set back off the door face is a design somebody may want - but it is
          # named on the object, because it does not look deliberate in a
          # drawing.
          d  = article[:depth_mm].to_f
          y0 = carcass - d
          # A RUN LONGER THAN THE SHEET IS TWO TOPS AND A JOINT, and it needs
          # saying in those words. with_ordered_width refuses it correctly and
          # in the wrong voice: its message was written for a FILLER, so it
          # talks about a clear space rounding up and about two fillers, and
          # neither sentence is about stone. Nothing here is scribed and nothing
          # rounds; what is true is that the slab does not come out of one
          # sheet.
          #
          # THE JOINT IS NOT PLACED HERE. Where the stone is cut is a decision
          # with a person's name on it - it is visible forever, it wants to fall
          # over a carcass side rather than over a drawer, and it is not the
          # midpoint just because the midpoint is arithmetic. So this says what
          # has to happen and stops: build the run in two selections, and the
          # joint falls where the selection is split, which puts it on a cabinet
          # boundary by construction.
          max = article[:unit]['max_length_mm'].to_f
          if max.positive? && w > max
            shortfall = (w - max).round
            raise ArgumentError,
                  "That run is #{w.round} mm and one top is #{max.round} at most.\n\n" \
                  "This is two tops and a JOINT between them, not a longer top. Where the " \
                  "stone is cut is visible forever and wants to fall over a carcass side, " \
                  "so nothing here places it for you.\n\n" \
                  "Build the run in two selections: the joint falls where you split them, " \
                  "which puts it on a cabinet boundary. Neither part may exceed #{max.round}, " \
                  "so at least #{shortfall} mm has to go in the second one."
          end
          Registry.with_ordered_width(article[:unit], w)
          over = (finished - d).round(1)
          overhang = if over.negative?
                       "#{(-over).round(1)} proud of the door face"
                     elsif over.zero?
                       'flush with the door face'
                     else
                       "#{over.round(1)} SHORT of the door face - the top is set back"
                     end
        else
          y0 = front_y_mm
          d  = finished
        end

        attrs = if article
                  { 'schema_version' => Contract::SCHEMA_VERSION,
                    'object_class'   => 'worktop',
                    'manufacturer'   => 'cesar',
                    'family'         => article[:family],
                    'unit_type'      => article[:unit_type],
                    'geometry_kind'  => 'linear',
                    'width_mm'       => w,
                    'depth_mm'       => d.round(1),
                    'height_mm'      => t,
                    'code'           => article[:code],
                    # PRELIMINARY, and it stays that way until Elda prices it.
                    # The article is chosen; the order is not confirmed, and
                    # this project has never used CONFIRMED for a line nobody
                    # outside has seen.
                    'code_status'    => 'PRELIMINARY',
                    'status'         => 'PLANNING',
                    # THE REFERENCE, NEVER THE NUMBER - Contract SS1.2. The group
                    # is an ORDER AXIS the code does not carry (domain rule 6),
                    # so without this key the line is unpriceable and looks
                    # complete, which is the worst way to be wrong.
                    'pricing_group_ref' => article[:pricing_group_ref],
                    'source_ref'     => article[:source_ref],
                    'notes'          => "Length #{w.round} MEASURED off the run; it starts at " \
                                        "#{top.round}, which is that run's top taken through its code " \
                                        "and not off a body somebody may have moved. Depth #{d.round} " \
                                        "is a CHOSEN BAND, not a measurement - printed p.110 prices " \
                                        "eight and no ninth - seated against the carcass back, so it " \
                                        "stands #{overhang} (the finished run is #{finished.round}). " \
                                        "Thickness #{t.round} is the ARTICLE'S, not stated. " \
                                        "#{overhung.empty? ? '' : "Runs over shallower units: #{overhung.join('; ')} mm of clear front under the stone. "}" \
                                        "#{article[:finish_note]}" }
                else
                  { 'schema_version' => Contract::SCHEMA_VERSION,
                    'object_class'   => 'worktop',
                    # Nobody has chosen the article, so the honest manufacturer
                    # is the one who has not been asked yet. The tops chapter IS
                    # extracted now (printed p.110, the 4 and 6 cm ceramics) -
                    # this path means nobody picked from it, which is a different
                    # sentence from the one written here on 2026-08-27.
                    'manufacturer'   => 'client',
                    'unit_type'      => 'Worktop - drawn, not ordered',
                    'geometry_kind'  => 'linear',
                    'width_mm'       => w,
                    'depth_mm'       => d.round(1),
                    'height_mm'      => t,
                    'code'           => nil,
                    'code_status'    => 'PRELIMINARY',
                    'status'         => 'PLANNING',
                    'source_ref'     => 'no article chosen - CESAR - 3 Linear Elements.pdf printed p.110 holds the 4 and 6 cm ceramic tops and nobody has picked one',
                    'notes'          => "Length #{w.round} and depth #{d.round} MEASURED off the run; " \
                                        "it starts at #{top.round}, which is that run's top taken through its " \
                                        "code and not off a body somebody may have moved; thickness #{t.round} " \
                                        'STATED on the model. NOT ORDERED: no top article is chosen, and this ' \
                                        'object must not reach a factory as a line. ' \
                                        "#{overhung.empty? ? '' : "Runs over shallower units: #{overhung.join('; ')} mm of clear front under the stone."}" }
                end
        Contract.validate!(attrs)

        # ---- AND NOT A SECOND SLAB ON TOP OF THE FIRST, 2026-08-28 ----------
        #
        # A run whose top was drawn before a filler was added has to be drawn
        # AGAIN, over the whole run, because stone under 3140 is one piece and a
        # fabricator would not put a seam beside a 50 mm strip - Andriy's call
        # when the two ways of covering a filler were put to him. Rebuilding
        # means deleting the old slab first, and forgetting to is invisible:
        # two 40 mm slabs at the same height read as one surface from every
        # angle a kitchen is ever looked at, and the order goes out with two
        # tops on it.
        #
        # IT REFUSES AND DOES NOT DELETE. Removing geometry somebody else drew
        # to make room for our own is the kind of help that loses work - and the
        # old slab may be the one that is right. So it names what is in the way
        # and stops.
        seat_here = Geom::Transformation.translation(
          Geom::Vector3d.new(0, 0, -frame.origin.z)
        ) * frame
        planned = Geom::BoundingBox.new
        [lo, hi].each do |x|
          [y0, y0 + d].each do |y|
            [top, top + t].each do |z|
              planned.add(Geom::Point3d.new(x.mm, y.mm, z.mm).transform(seat_here))
            end
          end
        end
        in_the_way = model.active_entities.grep(Sketchup::ComponentInstance).select do |i|
          att = (Contract.read(i.definition) rescue nil)
          next false unless att && att['object_class'].to_s == 'worktop'

          # A shared EDGE is not an overlap. Two tops that meet at a joint touch
          # on one plane and nothing is stacked; the tolerance is a millimetre
          # so that a butted pair passes and a duplicate cannot.
          box = i.bounds.intersect(planned)
          box.valid? && box.width.to_mm > 1.0 && box.depth.to_mm > 1.0
        end
        unless in_the_way.empty?
          raise ArgumentError,
                "There is already a worktop here.\n\n" \
                "#{in_the_way.map(&:name).first(3).join("\n")}\n\n" \
                'Stone under 3140 mm is ONE piece, so a run that has grown a filler is ' \
                'drawn again over the whole run rather than patched beside itself - and ' \
                'two slabs at the same height look like one from every angle. Delete the ' \
                'old top and build again. Nothing was drawn and nothing was deleted.'
        end

        model.start_operation('UCON: build worktop', true)
        begin
          defn = model.definitions.add("UCON_WORKTOP_#{Time.now.strftime('%Y%m%d_%H%M%S')}")
          mat  = Geometry.material(model, 'UCON_Worktop_Stone', [200, 200, 198])
          Geometry.box(defn.entities, 'CARCASS', lo, y0, top, w, d, t, mat)
          Contract.write!(defn, attrs)
          # THE SAME SEAT THE OVERLAP TEST USED. It was computed twice, once
          # here and once above, which is how the guard and the geometry drift
          # apart: a check that measures a different box from the one that gets
          # drawn stops being a check without ever going red.
          inst = model.active_entities.add_instance(defn, seat_here)
          # THE NAME IS READ IN THE OUTLINER AND NOWHERE ELSE, and the two
          # paths must not look alike there: one of these is an order line and
          # the other is a placeholder, and the outliner is where somebody
          # notices they built the wrong one.
          inst.name = if article
                        "UCON worktop #{article[:code]} - #{w.round} x #{d.round} x " \
                        "#{t.round}, group #{article[:pricing_group_ref]}"
                      else
                        "UCON worktop - #{w.round} x #{d.round} x #{t.round}, drawn not ordered"
                      end
          model.selection.clear
          model.selection.add(inst)
          model.commit_operation
          inst
        rescue StandardError
          model.abort_operation
          raise
        end
      end

      # ---- the run gap, B6 -------------------------------------------------
      #
      # A SPAN BETWEEN TWO CABINETS WHERE A FREESTANDING MACHINE STANDS ON THE
      # FLOOR. Not an opening in anything: the guide prints such a machine's
      # WIDTH and nothing else, because nothing is built around it. Until this
      # existed the item was skipped and the span was marked by nothing - and a
      # foreign component standing in an unmarked span looks like a settled
      # question, which is worse than an empty one.
      #
      # WHY IT IS DRAWN HERE AND NOT BY THE APPLIANCE MODULE, WHICH KNOWS THE
      # WIDTH. Decided 2026-08-25, claude/appliance-rules-decided.md §12: a
      # reservation nobody can see is worse than no reservation, so it must
      # carry this contract - and only this tree may write it. Nothing is lost,
      # because a run gap exists only inside a run and a run is drawn here. The
      # arrow of §11 survives intact: the ENGINE asks (88_appliance_check.rb)
      # and the appliance module answers.
      RESERVED_TAG = 'UCON — Reserved void'

      # PURE, and it RAISES instead of defaulting. 610, 620 and 635 are all live
      # depths in this project, so a silently chosen one is a wrong drawing that
      # looks right - and the top of the run is the same kind of number.
      # THE TOP IS TWO NUMBERS AND THEY HAVE DIFFERENT NATURES, which is why they
      # are not summed by the caller and handed over as one. The carcass top is
      # MEASURED off the body beside the gap; the worktop is STATED for the
      # project, because no model here draws one. The object says which is which.
      #
      # CORRECTED 2026-08-25, the same evening, from the first run in the real
      # kitchen (learned rule 9). The reservation was drawn to 880 - the carcass - and
      # the answer was that a gap in the run is a gap in the FINISHED run: floor
      # to the top of the stone. 880 + 40 = 920, and the range's own 928,4 stands
      # 8,4 proud of it, which is what a pro range does.
      def run_gap_attributes(model_no, width_mm:, depth_mm:, carcass_top_mm:, worktop_t_mm:,
                             source_ref:, note: nil)
        unless width_mm.to_f.positive?
          raise ArgumentError, "no printed width for #{model_no} - a run gap is its width or nothing"
        end
        unless depth_mm.to_f.positive?
          raise ArgumentError, "the run's depth is not measured - select the unit beside the gap"
        end
        unless carcass_top_mm.to_f.positive?
          raise ArgumentError, "the run's carcass top is not measured - select the unit beside the gap"
        end
        unless worktop_t_mm.to_f.positive?
          raise ArgumentError,
                'the worktop thickness is not stated for this project - nothing in the model draws ' \
                'a worktop, so it cannot be measured'
        end

        top_mm = carcass_top_mm.to_f + worktop_t_mm.to_f

        { 'schema_version' => Contract::SCHEMA_VERSION,
          'object_class'   => 'void',
          'void_role'      => 'run_gap',
          # The span holds the client's own machine, exactly as an appliance
          # niche does, and nobody manufactures a reservation. The exporter
          # keeps it out of the order by CLASS and not by this, so this key is
          # here to be read by a person and not by a filter.
          'manufacturer'   => 'client',
          'unit_type'      => "Reserved run gap — #{model_no}",
          'geometry_kind'  => 'linear',
          'width_mm'       => width_mm,
          'depth_mm'       => depth_mm,
          'height_mm'      => top_mm,
          'code'           => nil,
          'code_status'    => 'PRELIMINARY',
          'status'         => 'PLANNING',
          'source_ref'     => source_ref,
          'notes'          => [note,
                               "Top #{top_mm.round} = #{carcass_top_mm.round} MEASURED off the unit " \
                               "beside the gap + #{worktop_t_mm.round} STATED for the worktop; depth " \
                               "#{depth_mm.round} measured the same way. Nothing here is defaulted.",
                               Project.stated_note('worktop thickness', worktop_t_mm.to_f)]
                              .compact.join(' | ') }
      end

      # The top of the CARCASS beside the gap, read off the neighbour the way the
      # corner seat is: by measuring a body that is already standing correctly
      # rather than by rebuilding the number from a family and a plinth.
      #
      # THE BODY, NOT THE INSTANCE. An instance's bounds are everything its
      # definition carries, and a definition carries symbols too - an open door
      # leaf reaches forward, a plan symbol sits above its row. The box the
      # generator named CARCASS is the only thing here that is the cabinet. Where
      # there is none - a corner unit draws its own geometry - the instance is
      # the honest fallback and there is nothing better to measure.
      def selected_top_mm(model)
        sel = selected_unit(model)
        return nil unless sel

        body = sel.definition.entities.grep(Sketchup::Group).find { |g| g.name == 'CARCASS' }
        t = if body
              (sel.transformation.origin.z + body.bounds.max.z).to_mm
            else
              sel.bounds.max.z.to_mm
            end
        t.positive? ? t : nil
      rescue StandardError
        nil
      end

      # THE COMMAND. Ask the appliance layer for the printed width, measure the
      # run off the neighbour, draw the reservation. Refuses, with a sentence,
      # rather than inventing any of the three.
      def build_run_gap(model_no, model = Sketchup.active_model, worktop_t_mm: nil)
        depth   = selected_depth_mm(model)
        carcass = selected_top_mm(model)
        unless depth && carcass
          raise ArgumentError,
                "Select the unit beside the gap first.\n\n" \
                'A run gap takes its depth and its top from the RUN, and the guide ' \
                'prints neither. Nothing is defaulted here on purpose.'
        end

        worktop = worktop_t_mm || Project.worktop_t_mm(model)
        unless worktop.to_f.positive?
          raise ArgumentError,
                "This project has not stated its worktop thickness.\n\n" \
                'A gap in the run is a gap in the FINISHED run - floor to the top of the ' \
                'stone - and no model here draws a worktop to measure. State it once in ' \
                'the palette and it travels in the .skp.'
        end

        gap = ApplianceCheck.run_gap(model_no, 'depth_mm' => depth,
                                     'section_top_mm' => carcass + worktop)
        raise ArgumentError, gap['reason'].to_s unless gap['checked']
        raise ArgumentError, "#{model_no}: #{gap['reason']}" unless gap['applies']

        attrs = run_gap_attributes(model_no, width_mm: gap['w'], depth_mm: gap['d'],
                                   carcass_top_mm: carcass, worktop_t_mm: worktop,
                                   source_ref: gap['source'], note: gap['note'])

        # Seated exactly like a cabinet continuing the run - same side rule,
        # same corner turn, same inherited rotation. A reservation that lands by
        # a different path is a reservation that lands somewhere else.
        placement = placement_transform(model, attrs)

        model.start_operation("UCON: reserve run gap #{model_no}", true)
        begin
          mat = Geometry.material(model, 'UCON_Void_Red', VOID_RGB)
          mat.alpha = 0.35 if mat.respond_to?(:alpha=)
          definition = model.definitions.add(
            "UCON_VOID_RUN_GAP_#{attrs['width_mm'].round}_#{Time.now.strftime('%Y%m%d_%H%M%S')}"
          )
          Geometry.box(definition.entities, "VOID_RUN_GAP_#{attrs['width_mm'].round}",
                       0, 0, 0, attrs['width_mm'], attrs['depth_mm'], attrs['height_mm'], mat)
          Contract.write!(definition, attrs)

          instance = model.active_entities.add_instance(definition, placement)
          instance.name = "UCON void — run gap #{attrs['width_mm'].round(1)} mm " \
                          "(#{model_no}, unassigned)"
          instance.layer = model.layers[RESERVED_TAG] || model.layers.add(RESERVED_TAG)

          model.selection.clear
          model.selection.add(instance)
          model.commit_operation
          model.active_view.zoom(instance)
          instance
        rescue StandardError
          model.abort_operation
          raise
        end
      end

      # ---- the wall reservation, the hood ---------------------------------
      #
      # A hood is built into nothing. It is not a niche, because nothing decides
      # its division; it is not a run gap, because a run gap is a span on the
      # FLOOR between two runs and this hangs. What it is, is a volume that no
      # wall unit may be planned into - and Contract v2.4 gives that its own
      # void_role because THE DATUM IS DIFFERENT: this one is measured from the
      # countertop, and nothing else in the contract is.
      #
      # TWO NUMBERS, TWO NATURES, exactly as the run gap's top has. The
      # countertop is MEASURED off the object the hood hangs over; the height
      # above it is STATED by a person, because Wolf printed p.144 gives a RANGE
      # - 762 to 914 - and 152 mm of decision is not something this file may
      # settle. The object says which is which.

      # Anything in the selection carrying our dictionary, not only a coded unit.
      # The thing a hood hangs over in this kitchen is a run-gap VOID, which has
      # no code at all, so selected_unit cannot see it.
      def selected_contract_instance(model)
        model.selection.grep(Sketchup::ComponentInstance).find do |i|
          i.definition.attribute_dictionary(Contract::DICTIONARY)
        end
      end

      # WHERE THIS KITCHEN'S COUNTERTOP IS, measured off the thing below and
      # never assumed - and it answers WHY as well as WHAT, because a number
      # whose provenance is not written down becomes a constant within a week.
      #
      # Two honest paths and they are not the same measurement:
      #   * a run-gap void is already drawn floor-to-FINISHED-run, so its own
      #     height IS the countertop and nothing is added to it;
      #   * a cabinet is drawn to its CARCASS, so the stated worktop is added -
      #     the same two-natured sum run_gap_attributes makes.
      def countertop_from(model, inst, attrs)
        if attrs['object_class'].to_s == 'void' && attrs['void_role'].to_s == 'run_gap'
          top = attrs['height_mm'].to_f
          return [top, "#{top.round} MEASURED off the run-gap reservation below, which is " \
                       'already drawn floor to the finished run']
        end

        carcass = begin
          body = inst.definition.entities.grep(Sketchup::Group).find { |g| g.name == 'CARCASS' }
          body ? (inst.transformation.origin.z + body.bounds.max.z).to_mm : inst.bounds.max.z.to_mm
        rescue StandardError
          nil
        end
        return [nil, nil] unless carcass.to_f.positive?

        worktop = Project.worktop_t_mm(model)
        return [nil, nil] unless worktop.to_f.positive?

        [carcass.to_f + worktop.to_f,
         "#{(carcass.to_f + worktop.to_f).round} = #{carcass.round} MEASURED off the body below " \
         "+ #{worktop.round} STATED for the worktop"]
      end

      # PURE, and it RAISES instead of defaulting, for the same reasons the run
      # gap's does. Reachable from the headless suite.
      def wall_reservation_attributes(model_no, width_mm:, depth_mm:, height_mm:,
                                      bottom_mm:, countertop_mm:, bottom_above_top_mm:,
                                      source_ref:, note: nil, countertop_note: nil)
        unless width_mm.to_f.positive? && depth_mm.to_f.positive? && height_mm.to_f.positive?
          raise ArgumentError,
                "#{model_no} publishes no envelope - a hood reservation is its envelope or nothing"
        end
        unless countertop_mm.to_f.positive?
          raise ArgumentError,
                "the countertop is not measured - select what the hood hangs over"
        end
        unless bottom_mm.to_f > countertop_mm.to_f
          raise ArgumentError,
                "a hood cannot hang at or below the countertop (#{bottom_mm.round} vs #{countertop_mm.round})"
        end

        { 'schema_version' => Contract::SCHEMA_VERSION,
          'object_class'   => 'void',
          'void_role'      => 'wall_reservation',
          # The client's own machine, exactly as a run gap holds one. The
          # exporter keeps a void out of the order by CLASS, so this key is here
          # for a person to read and not for a filter.
          'manufacturer'   => 'client',
          'unit_type'      => "Reserved wall volume - #{model_no}",
          'geometry_kind'  => 'linear',
          # THE CONTRACT ALREADY HAD THE WORDS FOR THIS, and finding that out is
          # why the void_role is the only thing v2.4 added. A hood IS wall-hung,
          # and §1.3 says mount_bottom_mm is 'a PROJECT decision at trust level
          # PLANNING, never a catalog fact' - which is exactly what a mounting
          # height chosen inside a printed range is. The first draft wrote
          # mount_bottom_mm without mounting and the contract refused it, which
          # is the invariant doing its job.
          'mounting'       => 'wall_hung',
          'width_mm'       => width_mm,
          'depth_mm'       => depth_mm,
          'height_mm'      => height_mm,
          'mount_bottom_mm' => bottom_mm,
          'code'           => nil,
          'code_status'    => 'PRELIMINARY',
          'status'         => 'PLANNING',
          'source_ref'     => source_ref,
          'notes'          => [note,
                               "Countertop #{countertop_note}; the hood hangs #{bottom_above_top_mm.round} " \
                               "above it, which is STATED - the guide prints a range and not a number - " \
                               "so the bottom is #{bottom_mm.round} and the top #{(bottom_mm + height_mm).round}.",
                               'DRAWN, NEVER ORDERED: the machine is the client\'s and no Cesar article ' \
                               'carries a hood.']
                              .compact.join(' | ') }
      end

      # THE COMMAND. Measure the countertop off what the hood hangs over, take
      # the envelope and the printed range from the appliance layer, and refuse
      # with a sentence rather than inventing any of it.
      def build_wall_reservation(model_no, model = Sketchup.active_model, bottom_above_top_mm: nil)
        inst = selected_contract_instance(model)
        unless inst
          raise ArgumentError,
                "Select what the hood hangs over first.\n\n" \
                'A hood is measured from the COUNTERTOP, and no page can know where this ' \
                "kitchen's is. Select the range's reservation, or the unit the cooking " \
                'surface stands in.'
        end
        attrs = Contract.read(inst.definition)
        countertop, countertop_note = countertop_from(model, inst, attrs)
        unless countertop
          raise ArgumentError,
                "That selection cannot say where the countertop is.\n\n" \
                'A cabinet is drawn to its carcass, so this project must also state its ' \
                'worktop thickness; a run-gap reservation already carries the finished top. ' \
                'Nothing is defaulted here on purpose.'
        end

        r = ApplianceCheck.wall_reservation(model_no,
                                            'countertop_mm' => countertop,
                                            'bottom_above_top_mm' => bottom_above_top_mm)
        raise ArgumentError, r['reason'].to_s unless r['checked']
        raise ArgumentError, "#{model_no}: #{r['reason']}" unless r['applies']

        # printed p.144: a wall hood should be AT LEAST AS WIDE as the cooking
        # surface. Refused rather than drawn narrow, because a hood that does not
        # cover what it hangs over is a wrong drawing that looks right.
        #
        # AGAINST THE MACHINE BELOW, NEVER AGAINST THE BOX BELOW. The first draft
        # compared the hood's published width to the SELECTION's drawn width and
        # would have refused this kitchen's own hood on its first use: the south
        # run gap is drawn 1220,0 - it says "(DF48650C/S/P, 0,8 breathing space)"
        # on itself - while the range is 1219 and the hood is 1219, so p.144 is
        # satisfied exactly. A drawn number carries decisions a published one does
        # not. Both numbers in this comparison are the appliance maker's.
        #
        # And when the object below names no machine we know, NOTHING IS COMPARED
        # and the reservation says so. A comparison that cannot be made is not a
        # comparison that failed.
        below_model = ApplianceCheck.model_named_in(
          "#{attrs['unit_type']} #{attrs['notes']}"
        )
        covers = below_model && ApplianceCheck.covers?(model_no, below_model)
        if covers == false
          below_w = ::UCON::Appliances.opening(below_model)['w']
          raise ArgumentError,
                "#{model_no} is #{r['w'].round} wide and #{below_model} is #{below_w.round}.\n\n" \
                'Wolf printed p.144: a wall hood should be at least as wide as the cooking ' \
                'surface. Pick the wider hood rather than drawing this one short.'
        end
        below_w = attrs['width_mm'].to_f

        below_d = attrs['depth_mm'].to_f
        wall_y  = below_d.positive? ? below_d : r['d'].to_f
        x0      = below_w.positive? ? ((below_w - r['w'].to_f) / 2.0) : 0.0
        y0      = wall_y - r['d'].to_f

        full = wall_reservation_attributes(
          model_no,
          width_mm: r['w'], depth_mm: r['d'], height_mm: r['h'],
          bottom_mm: r['bottom_mm'], countertop_mm: countertop,
          bottom_above_top_mm: bottom_above_top_mm.to_f,
          source_ref: r['source'], note: r['note'], countertop_note: countertop_note
        )
        Contract.validate!(full)

        frame = inst.transformation
        model.start_operation("UCON: reserve wall volume #{model_no}", true)
        begin
          mat = Geometry.material(model, 'UCON_Void_Red', VOID_RGB)
          mat.alpha = 0.35 if mat.respond_to?(:alpha=)
          defn = model.definitions.add(
            "UCON_VOID_WALL_#{full['width_mm'].round}_#{Time.now.strftime('%Y%m%d_%H%M%S')}"
          )
          Geometry.box(defn.entities, "VOID_WALL_#{full['width_mm'].round}",
                       x0, y0, full['mount_bottom_mm'],
                       full['width_mm'], full['depth_mm'], full['height_mm'], mat)
          Contract.write!(defn, full)

          o    = frame.origin
          seat = Geom::Transformation.translation(Geom::Vector3d.new(0, 0, -o.z)) * frame
          i    = model.active_entities.add_instance(defn, seat)
          i.name = "UCON void - wall reservation #{full['width_mm'].round} mm " \
                   "(#{model_no}, client's machine)"
          i.layer = model.layers[RESERVED_TAG] || model.layers.add(RESERVED_TAG)

          model.selection.clear
          model.selection.add(i)
          model.commit_operation
          model.active_view.zoom(i)
          i
        rescue StandardError
          model.abort_operation
          raise
        end
      end

      # Does this unit hang? Catalog-level fact, carried by the registry
      # family. Asked in one place so nothing downstream has to know the
      # spelling.
      def wall_hung?(unit)
        unit['mounting'].to_s == 'wall_hung'
      end

      # HOW TALL THIS UNIT'S PLINTH IS - asked of the object, never assumed.
      #
      # It was Standards::PLINTH_H_MM, one global 100, in five places. The
      # factory drawings say it is a property of the HEIGHT FAMILY: H.78
      # stands on 100 (Project Guidelines printed p.73 and p.82), H.84 on 60
      # (p.90), and N_Elle repeats both pairings, so it follows the height
      # family and not the collection. A constant chosen when there was one
      # family is learned rule 6 waiting for the second, and the H.84 chapter is
      # already mapped in catalog_map.
      #
      # ZERO IS A REAL VALUE, NOT A MISSING ONE: it means the carcass stands
      # on the floor and nothing is drawn beneath it. That is how the 5 mm
      # shim foot is modelled - see the note in 10_standards.rb for the
      # decision and the article numbers.
      #
      # Absent means the family has not said, and the UCON standard answers.
      def plinth_h_mm(unit)
        stated = (unit || {})['plinth_h_mm']
        stated.nil? ? Standards::PLINTH_H_MM : stated.to_f
      end

      # Is there anything to draw down there at all? Two different reasons for
      # no, and the drawing cannot tell them apart: a hung unit never meets the
      # floor, and a shim-footed one meets it directly.
      def plinth?(unit)
        # A THIRD REASON FOR NO, added 2026-08-26: a panel runs past the plinth
        # to the floor and the plinth returns behind it. It still INHERITS
        # plinth_h_mm from its neighbour - panel_ground needs the whole ground,
        # not a piece of it - so the flag cannot be read off that number.
        return false if (unit || {})['object_class'].to_s == 'panel'

        !wall_hung?(unit) && plinth_h_mm(unit) > 0
      end

      # How wide the plinth is. A corner unit is not dimensioned by a width, so
      # it answers from its own footprint.
      def plinth_width_mm(unit)
        unit['geometry_kind'] == 'corner' ? corner_parts(unit)[:carcass] : drawn_width_mm(unit)
      end

      # THE GOLA JOINT READS AS ONE LINE, like the plinth (2026-09-27, Andriy).
      # With the door dropped 30 mm, the carcass front shows in the grip zone,
      # and where two carcasses meet their front corner edges drew a tick at
      # every joint. The front vertical edges are split at the top of the gola
      # door and the upper piece is hidden while the door is gola - shown again
      # when it goes back to full front. Below the split the door covers them,
      # so nothing else changes. Idempotent: an edge already split is not split
      # again. Returns how many pieces it hid.
      def gola_joint!(definition, unit, gola)
        versions = (unit || {})['door_versions']
        return 0 unless versions && versions['gola_mm']
        # A recess part-way up a tall column is not the recess this split is
        # written for (2026-09-28): the type says joint false and nothing moves.
        return 0 if versions['joint'] == false

        body = definition.entities.grep(Sketchup::Group).find { |g| g.name == 'CARCASS' }
        return 0 unless body

        tol = 0.01.mm
        zs  = (base_z_mm(unit) + versions['gola_mm'].to_f).mm
        vertical = lambda do
          es = body.entities.grep(Sketchup::Edge).select do |e|
            v = e.end.position - e.start.position
            v.x.abs < tol && v.y.abs < tol && v.z.abs > tol
          end
          y_front = es.map { |e| e.start.position.y }.min
          es.select { |e| (e.start.position.y - y_front).abs < tol }
        end
        vertical.call.each do |e|
          lo, hi = [e.start.position.z.to_f, e.end.position.z.to_f].minmax
          next unless lo < zs.to_f - tol.to_f && hi > zs.to_f + tol.to_f

          a = e.start.position
          e.split(Geom::Point3d.new(a.x, a.y, zs))
        end
        # In plain floats: a Length compares within SketchUp's own tolerance
        # (0.001"), so `870 mm > 870 mm - 0.01 mm` is FALSE as Lengths - 1.8.3
        # hid nothing on a box unit because of exactly that.
        upper = vertical.call.select do |e|
          [e.start.position.z.to_f, e.end.position.z.to_f].min > zs.to_f - tol.to_f
        end
        upper.each { |e| e.hidden = gola }
        gola ? upper.size : 0
      end

      # THE ONE WRITER OF A PLINTH. It was written out three times in this file
      # and the panel could not draw one at all, which stopped mattering the
      # moment mounting became a choice: switching a unit to wall-hung has to
      # take its plinth away, and switching back has to bring it. Four copies
      # of that would have been four chances to update three.
      #
      # Returns nil when this unit has no plinth, so a caller can erase and
      # redraw unconditionally.
      def draw_plinth(entities, unit, model)
        return nil unless plinth?(unit)
        # DOOR TO FLOOR (core 1.9.18): the plinth is still there, behind the
        # door - only its drawn box goes, plinth? and the ground are unchanged.
        return nil if plinth_behind_door?(unit)

        s = Standards
        plinth = Geometry.box(
          entities, 'PLINTH', 0, s::PLINTH_SETBACK_MM, 0,
          plinth_width_mm(unit), s::PLINTH_T_MM, plinth_h_mm(unit),
          Geometry.material(model, 'UCON_Plinth_White', [245, 245, 245])
        )
        Geometry.hide_vertical_edges(plinth) if s::HIDE_PLINTH_VERTICAL_EDGES
        plinth
      end

      # Does this unit hang BY NATURE, because its family does? A wall unit
      # does. A base unit does not, however it has been configured - and that
      # is the distinction, not whether it happens to be hanging right now.
      def hangs_by_nature?(unit)
        (unit || {})['mounting_default'].to_s == 'wall_hung'
      end

      # How high the bottom of a hung unit sits above the finished floor.
      # TWO DIFFERENT QUESTIONS WEARING ONE NAME, and until 0.52 this method
      # answered only the first:
      #
      #   * A WALL unit hangs because that is what it is, and how high is a
      #     PROJECT decision Cesar says nothing about. That is the seam M1.6
      #     takes over; until then every wall unit gets the same number.
      #
      #   * A BASE or TALL unit that has been CHOSEN to hang is a different
      #     case entirely. Its worktop is the same worktop as its neighbours',
      #     so its bottom is not free: it sits exactly where its plinth would
      #     have put it. The gap that opens underneath is then the plinth
      #     height, and that gap IS what the option is bought for. Returning
      #     1400 here would have hung a base unit at wall-cabinet height.
      #
      # Derived, not invented: the number comes from the family's own plinth.
      def mount_bottom_mm(unit)
        # A value already written onto the object wins: it is what the drawing
        # was made from, and recomputing it would quietly move geometry the
        # next time anything is re-applied. This is also the seam M1.6 needs.
        stated = (unit || {})['mount_bottom_mm']
        return stated.to_f unless stated.nil?
        return Standards::WALL_MOUNT_BOTTOM_MM if hangs_by_nature?(unit)

        plinth_h_mm(unit)
      end

      # THE REGISTRY ROW AS THIS INSTANCE HAS IT: catalog facts overlaid with
      # the choices made on one object.
      #
      # Every geometry question must be asked of this and never of the bare
      # registry row, and the reason is a bug we have already paid for once.
      # Panel.apply looks the code up afresh, so a choice stored on the object
      # was invisible to the rebuild - the same shape as the gola pairing that
      # was lost for weeks because the dialog and the helper disagreed. A base
      # unit somebody hung would have been redrawn standing on its plinth.
      #
      # Only keys a PERSON can set are overlaid. Dimensions, codes and family
      # facts stay the catalog's - an object may not out-vote the registry
      # about what article it is.
      INSTANCE_KEYS = %w[mounting mount_bottom_mm].freeze

      def effective(unit, attrs)
        u = (unit || {}).dup
        a = attrs || {}
        INSTANCE_KEYS.each { |k| u[k] = a[k] unless a[k].nil? }
        # AND THE ORDERED WIDTH - which is NOT an instance key and must not
        # become one. The two do opposite things: INSTANCE_KEYS overrides what
        # the catalog SAID, this restores what the catalog NEVER said. A filler
        # row carries width_range_mm and no width at all, so every rebuild
        # re-read a nil width and the front collapsed - which is exactly what
        # the first filler to meet the properties panel did, with
        # "Non-positive dimension for FRONT: w=".
        #
        # THE THIRD INSTANCE OF LEARNED RULE 11, and in the very method written to
        # settle the second one. Validated on the way back in, so an edited
        # object cannot smuggle a width the article cannot be made at.
        u = Registry.with_ordered_width(u, a['width_mm']) if u['width_range_mm']
        # AND A MODIFIED WIDTH ON A FIXED-WIDTH CODE (core 1.9.19). The line
        # above only ever ran for fillers, so a SE1200 built at 1220 (WIDTH
        # INCREASE) or a SE0900 cut to 762 (WIDTH REDUCTION) came back from
        # here at the catalog width: the carcass stayed 1220 but every rebuilt
        # front, and FRONT SPLIT, measured 1200 - 7612 v0.4, two fronts of 600
        # under a 1220 box. Gated on the object's OWN width variant, so only a
        # width the build already validated and recorded is restored; a stray
        # width_mm without one still cannot out-vote the registry.
        if !u['width_range_mm'] && width_modified?(a) && !a['width_mm'].nil?
          u = Registry.with_ordered_width(u, a['width_mm'])
        end
        # AND THE HEIGHT, the same two cases (core 1.9.20). Before the variants
        # below on purpose: DOOR TO FLOOR measures from the restored height.
        u = with_object_height(u, a)
        # AND THE VARIANTS, which are neither of the two above. An INSTANCE_KEY
        # overrides what the catalog said; the ordered width restores what it
        # never said; a VARIANT is a choice the catalog has no opinion about at
        # all - stainless rather than lacquer, a light under the shelf. It lives
        # only on the object, so the merge that hands the object to the drawing
        # code must carry it or the drawing cannot see the choice.
        #
        # THIS IS WHY THE LED WAS NEVER DRAWN. Panel#apply wrote the variant
        # correctly, Contract stored and read it back correctly, and then handed
        # Symbols.draw a `chosen` built here - with the variant dropped on the
        # floor. Symbols#draw_led asks led_variant(unit) first and returned
        # immediately, every time, silently. Same shape as the wall-hung overlay
        # two screens above: a key written correctly that the thing which needs
        # it is never given. Fourth time this year (learned rule 11).
        u['variants'] = a['variants'] unless a['variants'].nil?
        # A FRONT SPLIT REQUEST (core 1.9.13) lives as a variant - the object
        # contract has no key for it and must not grow one for a request - and
        # is read back here so the fronts and their marks follow it on rebuild.
        n = front_split_of(u)
        u['front_split'] = n if n
        # DOOR TO FLOOR (core 1.9.18) - the same shape as FRONT SPLIT: a
        # request, so a variant and never a contract key. A stored value that
        # no longer passes (the ground changed under it) is simply not drawn -
        # the order still carries the line, and the front stays on the carcass
        # rather than being drawn through the floor.
        v = door_to_floor_variant_of(u)
        if v
          mm, _why = door_to_floor_check(u, v['value'])
          u['door_to_floor_mm'] = mm if mm
        end
        # FRONT BELOW (core 1.9.21), the same shape again, measured from the
        # carcass instead of the floor. Each check refuses while the other
        # variant is on the object, so two answers to one question draw neither.
        v = front_below_variant_of(u)
        if v
          mm, _why = front_below_check(u, v['value'])
          u['front_below_mm'] = mm if mm
        end
        u
      end

      FRONT_SPLIT_KEY = 'FRONT SPLIT'.freeze

      WIDTH_MOD_KEYS = ['WIDTH INCREASE', 'WIDTH REDUCTION'].freeze

      def width_modified?(attrs)
        Array((attrs || {})['variants']).any? { |x| WIDTH_MOD_KEYS.include?(x['key']) }
      end

      HEIGHT_MOD_KEYS = ['HEIGHT INCREASE', 'HEIGHT REDUCTION'].freeze

      def height_modified?(attrs)
        Array((attrs || {})['variants']).any? { |x| HEIGHT_MOD_KEYS.include?(x['key']) }
      end

      # THE HEIGHT THE ORDER CHOSE, put back over the registry row (core
      # 1.9.20, 7612-S2). The mirror of the 1.9.19 width fix and found by its
      # review: effective restored a modified width and not a modified height,
      # so Apply on B80601 cut to 720 would have rebuilt fronts, symbols and the
      # contract's front_height_mm at the catalog 780 over a 720 carcass.
      #
      # A SHEET (height_range_mm) has no catalog height at all - its height IS
      # the order - so it is restored unconditionally, as a sheet's width is.
      # A FIXED height only when the object carries its own HEIGHT INCREASE /
      # REDUCTION variant: that is the record that the build validated it, and
      # a stray height_mm without one may not out-vote the registry.
      #
      # Ordering rules and refusals stay Registry.with_ordered_height's; the
      # one refusal added here is about DRAWING. A stack of fronts sums to its
      # height, and the catalog prints the surcharge for a reduction (printed
      # p.548) but not which front absorbs it - so a stacked unit at a modified
      # height is refused by name instead of guessed (Elda Q17 territory).
      def with_object_height(unit, attrs)
        a = attrs || {}
        asked = a['height_mm']
        return unit if asked.nil? || asked.to_s.empty?
        return Registry.with_ordered_height(unit, asked) if unit['height_range_mm']
        return unit unless height_modified?(a)
        return unit if (asked.to_f - unit['height_mm'].to_f).abs < 0.001

        if (unit['front_layout'] || {})['kind'] == 'horizontal'
          raise ArgumentError,
                "#{unit['code']} at #{asked} mm (catalog #{unit['height_mm']}): a stack of fronts " \
                'cannot be drawn at a modified height - the catalog prices the change ' \
                '(printed p.548) but does not print which front absorbs it. Ask Elda; ' \
                'nothing is guessed.'
        end

        Registry.with_ordered_height(unit, asked)
      end

      def front_split_of(unit)
        v = Array((unit || {})['variants']).find { |x| x['key'] == FRONT_SPLIT_KEY }
        m = v && v['value'].to_s.match(/\A(\d+) x/)
        n = m && m[1].to_i
        n && n > 1 ? n : nil
      end

      # 7612, 2026-09-30 (Andriy): ONE box 1220 over two 24-inch fridge panels,
      # with TWO top-hung fronts of 610 on the line of the panels below. The
      # catalog prints the top element with one top-hung door; two is a request
      # to Elda (Q39), so it is a variant that says NOT PRINTED, never a type.
      def front_split_variant(unit, n)
        w = drawn_width_mm(unit).to_f / n
        { 'key' => FRONT_SPLIT_KEY,
          'value' => "#{n} x #{w.round} mm #{(unit['front_layout'] || {})['hinge_axis'] ? "#{unit['front_layout']['hinge_axis']}-hung " : ''}fronts - REQUESTED, NOT PRINTED",
          'label' => "#{n} fronts #{w.round}",
          'source_ref' => 'No printed position: the type prints one front. Elda Q39 (7612), after Avenida Q11 / estimate 30833 row 8.' }
      end

      # ---- DOOR TO FLOOR (core 1.9.18) -----------------------------------
      #
      # 7612, 2026-10-02 (Andriy): the whole tall row gets doors that run down
      # to 10 mm above the floor, on the line of the passage door, while the
      # carcasses stay on their 60 plinth. The catalog prints NO height
      # increase for these articles - printed p.548 prices reductions only, and
      # plinth H.1 "doors on the ground" is printed for Revego / Hide & Seek
      # alone (printed p.183 / p.196) - so, exactly like FRONT SPLIT, it is a
      # per-object request to Cesar (Elda Q40): drawn, and said on the order as
      # NOT PRINTED, with no surcharge code (domain rule 1).
      #
      # The value is the height of the front's bottom ABOVE THE FLOOR, in mm,
      # not the amount added: the passage door fixes the line (10), and that is
      # the number that has to agree across the row whatever each unit's ground.
      # The top of the front does not move.
      DOOR_TO_FLOOR_KEY = 'DOOR TO FLOOR'.freeze

      def door_to_floor_variant_of(unit)
        Array((unit || {})['variants']).find { |x| x['key'] == DOOR_TO_FLOOR_KEY }
      end

      # How far the carcass bottom stands above the floor of its own row - the
      # gap a lowered front has to cover. Measured from row_datum_mm, so a unit
      # that hangs, or stands on another, has no gap and refuses on its own.
      def door_to_floor_ground_mm(unit)
        base_z_mm(unit).to_f - row_datum_mm(unit).to_f
      end

      # [mm, nil] when the request can be drawn, [nil, reason] when not. Pure,
      # and the ONE judge: the variant writer raises with its reason, effective
      # reads the same answer and draws nothing when it is a refusal.
      def door_to_floor_check(unit, value)
        u = unit || {}
        code = u['code'] || 'This object'
        # Two answers to "where does the lowest front end" (core 1.9.21).
        if front_below_variant_of(u)
          return [nil, "#{code} already carries FRONT BELOW: DOOR TO FLOOR and FRONT BELOW " \
                       'cannot both set the bottom of one front - remove one.']
        end
        m = value.to_s.strip.match(/\A(-?\d+(?:[.,]\d+)?)\s*(?:mm)?\z/i)
        return [nil, "DOOR TO FLOOR #{value.inspect}: not a number of mm above the floor."] unless m

        mm = m[1].tr(',', '.').to_f
        return [nil, "DOOR TO FLOOR #{m[1]} mm: the front's bottom must be above the floor (more than 0)."] unless mm > 0

        # A corner door covers part of its carcass only; taking the plinth away
        # behind it would open the rest of the corner to the floor.
        if u['geometry_kind'] == 'corner'
          return [nil, "#{code} is a corner unit: DOOR TO FLOOR is not drawn on a corner door."]
        end

        slabs = front_slabs_as_printed(u)
        fronts = slabs.reject { |sl| sl[:kind] }
        return [nil, "#{code} has no front: DOOR TO FLOOR needs a front to lengthen."] if fronts.empty?
        unless bottom_fronts(slabs).any?
          return [nil, "#{code}: its lowest element is not a front, so no front can run down to the floor."]
        end

        # Hung or stacked: base_z and row_datum are the same height, so there
        # is no gap at all - said as that, not as "stands 0 mm above its floor".
        if wall_hung?(u) || u['stands_on_top_mm']
          return [nil, "#{code} hangs / stands on another unit: there is no gap to the floor for DOOR TO FLOOR."]
        end

        ground = door_to_floor_ground_mm(u)
        unless mm < ground
          return [nil, "DOOR TO FLOOR #{m[1]} mm: #{code} stands #{ground.round} mm above its floor; " \
                       'the front can only run down into that gap (less than the plinth height).']
        end
        [mm, nil]
      end

      # The variant line, refused by name (ArgumentError) when it cannot be
      # drawn. Value is the bare number, as stored and as read back.
      def door_to_floor_variant(unit, value)
        mm, why = door_to_floor_check(unit, value)
        raise ArgumentError, why unless mm

        { 'key' => DOOR_TO_FLOOR_KEY,
          'value' => (mm % 1).zero? ? mm.to_i.to_s : mm.to_s,
          'label' => "door to #{(mm % 1).zero? ? mm.to_i : mm} mm above floor",
          'source_ref' => 'No printed position: the catalog prints door height reductions only (printed p.548). Elda Q40 (7612).' }
      end

      # The fronts that start at the carcass bottom - the only ones a lowered
      # front can be. A pair of leaves side by side are both lowest.
      def bottom_fronts(slabs)
        slabs.select { |sl| sl[:kind].nil? && sl[:z_mm].to_f.abs < 0.001 }
      end

      # Bottom front(s) run down to the requested height above the floor; the
      # top stays where it was, so the slab grows by exactly what it drops.
      # Everything else in the stack - niches, upper doors - is untouched.
      def lower_to_floor(slabs, unit)
        mm = (unit || {})['door_to_floor_mm']
        below = (unit || {})['front_below_mm']
        return slabs unless mm || below

        # DOOR TO FLOOR names where the bottom ends (above the floor); FRONT
        # BELOW names how far it drops (below the carcass). Same move.
        drop = (mm ? door_to_floor_ground_mm(unit) - mm.to_f : below.to_f).round(1)
        return slabs unless drop > 0

        low = bottom_fronts(slabs)
        slabs.map do |sl|
          next sl unless low.include?(sl)

          sl.merge(z_mm: (sl[:z_mm].to_f - drop).round(1), h_mm: (sl[:h_mm].to_f + drop).round(1))
        end
      end

      # The plinth is behind a front that runs past it; drawing its box would
      # put a second face in front of the lengthened door.
      def plinth_behind_door?(unit)
        !(unit || {})['door_to_floor_mm'].nil?
      end

      # ---- FRONT BELOW (core 1.9.21) -------------------------------------
      #
      # 7612, 2026-10-02 (Andriy): the sink-wall uppers get doors that run
      # 22 mm below the hung carcass, over the light shelf; the slot behind the
      # lowered door is the grip, so no handles. Kitchen System printed
      # p.554-557 (Fronts) prices it - "projecting door fronts, refer to the
      # cost of the next standard-height front up" - so it is drawn and said on
      # the order, with no code invented (domain rule 1).
      #
      # DOOR TO FLOOR's mirror, measured from the CARCASS bottom: that one
      # refuses a hung unit by design, this one is meant for it. The value is
      # the drop in mm; the top of the front does not move. 100 is the limit:
      # nothing read prints a projection that far, and a bigger number is far
      # likelier a typed height than a projection.
      FRONT_BELOW_KEY = 'FRONT BELOW'.freeze
      FRONT_BELOW_MAX_MM = 100

      def front_below_variant_of(unit)
        Array((unit || {})['variants']).find { |x| x['key'] == FRONT_BELOW_KEY }
      end

      # [mm, nil] or [nil, reason]; the one judge, as door_to_floor_check is.
      def front_below_check(unit, value)
        u = unit || {}
        code = u['code'] || 'This object'
        if door_to_floor_variant_of(u)
          return [nil, "#{code} already carries DOOR TO FLOOR: FRONT BELOW and DOOR TO FLOOR " \
                       'cannot both set the bottom of one front - remove one.']
        end

        m = value.to_s.strip.match(/\A(-?\d+(?:[.,]\d+)?)\s*(?:mm)?\z/i)
        return [nil, "FRONT BELOW #{value.inspect}: not a number of mm below the carcass."] unless m

        mm = m[1].tr(',', '.').to_f
        return [nil, "FRONT BELOW #{m[1]} mm: the drop must be more than 0."] unless mm > 0
        unless mm <= FRONT_BELOW_MAX_MM
          return [nil, "FRONT BELOW #{m[1]} mm: more than #{FRONT_BELOW_MAX_MM} mm below the carcass " \
                       'is not a projecting front - check the number.']
        end

        if u['geometry_kind'] == 'corner'
          return [nil, "#{code} is a corner unit: FRONT BELOW is not drawn on a corner door."]
        end

        slabs = front_slabs_as_printed(u)
        return [nil, "#{code} has no front: FRONT BELOW needs a front to lengthen."] if slabs.none? { |sl| sl[:kind].nil? }
        unless bottom_fronts(slabs).any?
          return [nil, "#{code}: its lowest element is not a front, so no front can project below it."]
        end

        # A hung unit may not project to or past the floor either (review of
        # 1.9.21): the carcass bottom is its mount height, and a drop of that
        # much or more would put the front on or through the floor.
        if wall_hung?(u)
          bottom = base_z_mm(u).to_f
          unless mm < bottom
            return [nil, "FRONT BELOW #{m[1]} mm: #{code} hangs with its carcass bottom at " \
                         "#{bottom.round} mm above the floor; the front cannot drop that far."]
          end
        end

        # A standing unit may project only into the gap above its own floor;
        # reaching the floor is a different request with its own name.
        unless wall_hung?(u)
          gap = door_to_floor_ground_mm(u)
          unless mm < gap
            return [nil, "FRONT BELOW #{m[1]} mm: #{code} stands #{gap.round} mm above its floor, so " \
                         'the front would reach it - that is DOOR TO FLOOR, not FRONT BELOW.']
          end
        end
        [mm, nil]
      end

      def front_below_variant(unit, value)
        mm, why = front_below_check(unit, value)
        raise ArgumentError, why unless mm

        n = (mm % 1).zero? ? mm.to_i : mm
        { 'key' => FRONT_BELOW_KEY,
          'value' => n.to_s,
          'label' => "front #{n} mm below the carcass",
          'source_ref' => 'Kitchen System printed p.554-557 (Fronts): a projecting door front is priced ' \
                          'as the next standard-height front up. No code of its own.' }
      end

      # ---- the wall-hung option (printed p.548) -------------------------
      #
      # A standing catalog option, not an exception: nearly every base and
      # tall price table prints "Surch. for wall-hung version on page 548" in
      # its margin. It is the FIRST option in this engine that nobody can
      # infer from the article code - the same code is ordered either way and
      # the difference travels as a surcharge line - which makes it the first
      # true `origin: chosen` companion Contract v2 was built to carry.
      #
      # Three ways to be unavailable, and they are not the same:
      #   * the unit already hangs, so there is nothing to choose;
      #   * it is not a cabinet - an appliance FRONT bolts to the client's
      #     machine and is never fixed to a wall;
      #   * the page says so. Three types in the whole book print "not
      #     available wall hung" (printed p.34 and p.37) and NONE of them is
      #     in this registry, because those pages are not extracted. The flag
      #     is read anyway, so extracting them later is a data change and not
      #     a code change.
      def wall_hung_available?(unit)
        u = unit || {}
        return false if hangs_by_nature?(u)
        return false if u['wall_hung'] == false
        return false unless (u['object_class'] || 'cabinet') == 'cabinet'

        %w[base tall].include?(u['unit_class'].to_s)
      end

      # The order line the choice produces. ORIGIN: CHOSEN - a person decided
      # this and no rule can rederive it, which is exactly the distinction
      # Contract v2 4.2 draws against an implied line: an implied line is
      # recomputed on every apply, a chosen one is not.
      #
      # Two fixings for a base, four for a tall, and the catalog prices them
      # as two different articles. qty is 1 - one surcharge per unit, not per
      # fixing; p.548 prices the pair.
      def wall_hung_ref(unit)
        return nil unless wall_hung_available?(unit)

        row = ((Registry.data['modifications'] || {})['codes'] || {})['wall_hung'] || {}
        entry = row[(unit || {})['unit_class'].to_s]
        return nil unless entry && entry['code']

        { 'code' => entry['code'], 'qty' => 1, 'um' => 'PZ', 'origin' => 'chosen',
          'source_ref' => 'printed p.548 - wall-hung version, fixings 240 kg per pair' }
      end

      # Where this unit's carcass starts above the floor: the plinth for
      # something that stands, the hanging height for something that hangs.
      #
      # It lives HERE and only here. It used to be recomputed independently in
      # the generator, the symbol renderer and the properties panel, and when
      # wall units arrived two of the three were updated - so re-applying a
      # handle dropped a hanging front to plinth height. Three copies of a rule
      # is three chances to update two of them.
      # THE FRONT LINE. Every front in a run stands on it, whatever is behind
      # it - a carcass, or a client's fridge. It was written out twice in build
      # and a third time in 70_symbols, which is three chances to move two.
      # A panel is flush with its neighbours BECAUSE they ask the same method,
      # not because two expressions happen to agree.
      def front_y_mm
        -(Standards::FRONT_GAP_MM + Standards::FRONT_T_MM)
      end

      def base_z_mm(unit)
        # Set by unit_below_ground before anything reads a dimension: the top of
        # the run this element sits on.
        on = (unit || {})['stands_on_top_mm']
        return on.to_f if on

        return panel_base_z_mm(unit) if (unit || {})['object_class'].to_s == 'panel'

        wall_hung?(unit) ? mount_bottom_mm(unit) : plinth_h_mm(unit)
      end

      # WHERE THE UNIT'S ROW STARTS - a different question from base_z_mm, and
      # the two must not be confused. base_z_mm answers "where does the carcass
      # begin" (a floor unit begins on top of its plinth). row_datum_mm answers
      # "where does the row this unit belongs to begin" - the floor for a floor
      # unit, the hanging height for a hung one.
      #
      # It exists because plan symbols must ride with their row. Drawn at one
      # global height they collide: a base unit and the wall unit above it put
      # their swing arcs on the same millimetre and neither can be read.
      def row_datum_mm(unit)
        # A unit standing on another rides with THAT row's top (core 1.9.12):
        # the top elements of 7612 drew their plan arcs on the floor, under the
        # base units' own, 2280 below the element they describe.
        on = (unit || {})['stands_on_top_mm']
        return on.to_f if on

        wall_hung?(unit) ? mount_bottom_mm(unit) : 0
      end

      def attributes_for(unit)
        corner = unit['geometry_kind'] == 'corner'
        attrs = {
          'schema_version'  => Contract::SCHEMA_VERSION,
          'object_class'    => unit['object_class'] || 'cabinet',
          'manufacturer'    => unit['manufacturer'],
          'family'          => unit['family'],
          'unit_type'       => unit['description'],
          'geometry_kind'   => corner ? 'corner' : 'linear',
          'height_mm'       => unit['height_mm'],
          'depth_mm'        => unit['depth_mm'],
          'opening'         => unit['opening'],
          'opening_method'  => 'handle',
          'front_height_mm' => unit['height_mm'],
          'code'            => unit['code'],
          'code_status'     => 'PRELIMINARY',
          'status'          => 'PLANNING',
          'source_ref'      => unit['source_ref'],
          'notes'           => notes_for(unit)
        }
        # A corner unit is dimensioned by its corner geometry, not by a single
        # width — Contract §1.1 requires exactly one of the two.
        if corner
          attrs['corner_geometry'] = unit['corner_geometry']
        else
          attrs['width_mm'] = unit['width_mm']
        end
        # Stated on every object, not only the hung ones: "floor" is a fact
        # about a base unit, and leaving it out would make the absence of the
        # key mean two different things (floor, or nobody asked).
        if wall_hung?(unit)
          attrs['mounting']        = 'wall_hung'
          attrs['mount_bottom_mm'] = mount_bottom_mm(unit)
        else
          attrs['mounting'] = 'floor'
        end
        # A REDUCTION IS A VARIANT, NOT A COMPANION, and that is read off a real
        # order rather than off the Modifications page. The source extract calls
        # a modification 'a separate order line'; Metron's estimate 2026/30831
        # priced 560 as B80601 with the variant WIDTH REDUCTION and a flat 138
        # points ON THE SAME ROW. The estimate is the thing that actually went
        # out, so the estimate wins. §4.2 rule 6: a variant earns its own key
        # only when geometry reads it - nothing reads this, so it lives in
        # `variants` and not in the key list.
        # AN INCREASE IS THE OTHER HALF, AND IT IS NOT THE SAME THING. A
        # reduction is a printed option with a code and a point value; an
        # increase is printed nowhere. Both reach the drawing, and the drawing
        # says which is which - because the LayOut sheet goes to Elda, she
        # enters it in Metron, and the difference between what she can key in
        # and what she cannot is the whole point of sending it.
        if unit['width_increased_from_mm']
          attrs['variants'] = Array(attrs['variants']) + [{
            'key' => 'WIDTH INCREASE',
            'value' => "REQUESTED, from #{unit['width_increased_from_mm']} mm - NOT PRINTED",
            'source_ref' => 'No printed option: the Modifications section lists reduction only ' \
                            '(989370 / 989380). No code and no surcharge exists for a wider ' \
                            'carcass in anything read. Elda Q11, open - this drawing is the ask.'
          }]
          attrs['notes'] = [attrs['notes'],
                            "WIDTH INCREASED #{unit['width_increased_from_mm']} -> " \
                            "#{unit['width_mm']} mm. THE CATALOG DOES NOT PRINT THIS. Drawn to " \
                            'be priced: no article code exists for the change, and feasibility ' \
                            'must be confirmed with Cesar before it is relied on.'].compact.join(' | ')
        end
        if unit['width_reduced_from_mm']
          attrs['variants'] = Array(attrs['variants']) + [{
            'key' => 'WIDTH REDUCTION',
            'value' => "Yes, from #{unit['width_reduced_from_mm']} mm",
            'source_ref' => 'Elda 2026-08-24 (Q3, closed for width); surcharge codes ' \
                            '989370 base/wall and 989380 tall, _manifest.json'
          }]
          # FEASIBILITY IS NOT OURS TO ASSERT. The Modifications section's own
          # master rule: 'Always check feasibility with Cesar before relying on a
          # modified item.' So the note says so on the object, where whoever
          # reads the order sees it.
          attrs['notes'] = [attrs['notes'],
                            "WIDTH REDUCED #{unit['width_reduced_from_mm']} -> " \
                            "#{unit['width_mm']} mm. Feasibility to be confirmed with " \
                            'Cesar before it is relied on.'].compact.join(' | ')
        end
        # HEIGHT, the same two directions and NOT the same evidence. Reduction
        # is printed and priced - 989370 / 138 points, printed p.548, and for a
        # TALL unit at the same code and the same points, where a width
        # reduction charges tall units 989380 / 227. Increase is printed
        # nowhere. The variants say which is which, because the difference
        # between what Elda can key into Metron and what she cannot is the whole
        # reason the sheet is being sent.
        if unit['height_increased_from_mm']
          attrs['variants'] = Array(attrs['variants']) + [{
            'key' => 'HEIGHT INCREASE',
            'value' => "REQUESTED, from #{unit['height_increased_from_mm']} mm - NOT PRINTED",
            'source_ref' => 'No printed option: the Modifications section prices height ' \
                            'REDUCTION only (989370). The only printed way to a taller unit ' \
                            'is printed p.550\'s combined tall unit, which stacks two standard ' \
                            'carcasses under one door and is a different article. Elda Q11 ' \
                            'question 4, open - this drawing is the ask.'
          }]
          attrs['notes'] = [attrs['notes'],
                            "HEIGHT INCREASED #{unit['height_increased_from_mm']} -> " \
                            "#{unit['height_mm']} mm. THE CATALOG DOES NOT PRINT THIS. Drawn to " \
                            'be priced: no article code exists for the change, and feasibility ' \
                            'must be confirmed with Cesar before it is relied on.'].compact.join(' | ')
        end
        if unit['height_reduced_from_mm']
          attrs['variants'] = Array(attrs['variants']) + [{
            'key' => 'HEIGHT REDUCTION',
            'value' => "Yes, from #{unit['height_reduced_from_mm']} mm",
            'source_ref' => 'printed p.548 / PDF 550, surcharge code 989370 at 138 points for ' \
                            'base, wall AND tall alike, _manifest.json ' \
                            'modifications.codes.height_reduction. No minimum height is ' \
                            'printed - Elda Q3.'
          }]
          attrs['notes'] = [attrs['notes'],
                            "HEIGHT REDUCED #{unit['height_reduced_from_mm']} -> " \
                            "#{unit['height_mm']} mm. NO EXCLUSION LIST IS PRINTED FOR HEIGHT - " \
                            'the one on printed p.548 is headed for WIDTH (Elda Q17). ' \
                            'Feasibility to be confirmed with Cesar before it is relied on.'].compact.join(' | ')
        end
        # THE CUSTOM-SIZED DOOR (core 1.9.38, S7): its height is an order axis
        # the article code does not carry, so it rides on the row as a variant -
        # the same place a WIDTH REDUCTION rides - and the note says what decided
        # it, or that nothing did.
        if (door = custom_door_variant(unit))
          attrs['variants'] = Array(attrs['variants']) + [door]
          attrs['notes'] = [attrs['notes'],
                            if unit['fit_opening_mm']
                              "CUSTOM-SIZED DOOR #{door['label']}: from #{unit['fit_model']} " \
                              "#{unit['fit_installation']} cut-out #{fmt_mm(unit['fit_opening_mm'])} " \
                              "(#{unit['fit_source']}). PRELIMINARY."
                            else
                              "CUSTOM-SIZED DOOR #{door['label']}: " \
                              "#{unit['fit_status'] || 'door nominal, appliance unknown'}."
                            end].compact.join(' | ')
        end
        companions = companion_refs_for(unit)
        attrs['companion_refs'] = companions if companions
        attrs
      end

      def notes_for(unit)
        interior = unit['interior_confirmed']
        interior_note =
          if interior.empty?
            'No interior configuration confirmed by source.'
          else
            "Source confirms interior: #{interior.join(', ')} — deliberately not drawn (envelope-only representation)."
          end
        handed_note = unit['handed'] ? ' Handed unit: hinge_side is chosen per order and is not set by the generator.' : ''
        # The aperture is the one thing on this object that no Cesar page
        # states. Saying so on the object itself is the difference between a
        # placeholder and a wrong drawing.
        # A GLASS DOOR SAYS WHOSE NUMBER ITS FRAME IS, 2026-08-26. The catalog
        # prints no frame section anywhere Andriy or this session could find -
        # not the glass chapter, not Unit structure, not the technical pages,
        # not the filler table - so 25 is UCON's, declared once and drawn
        # CAD-style, and the object is the place that has to admit it.
        glass_note =
          if (frame_mm = (unit['front_layout'] || {})['glass_frame_mm'])
            " Glass door #{GLASS_FRAME_LABEL}: the frame is drawn at #{frame_mm} mm, " \
            'which is a UCON declaration and not a Cesar dimension - the catalog ' \
            'prints no frame section for a glass door on any page read so far. The ' \
            'pane is drawn opaque and flat, the CAD convention, and at full front ' \
            'thickness. Nothing here is a manufacturing statement.'
          else
            ''
          end
        cutout_note =
          if (unit['front_layout'] || {})['cutout']
            " Aperture #{CUTOUT_LABEL}: the catalog never dimensions it. " \
            'Rails are carried from appliance specifications and must be ' \
            'checked against the actual machine before this leaves the office.'
          else
            ''
          end
        # SAID ONLY WHERE IT IS TRUE. A filler whose clear space was not a whole
        # number is ordered UP and cut on site, and the two widths on this object
        # disagree on purpose - so the object has to say which is which.
        scribe_note =
          if unit['scribe_mm']
            " ORDERED #{unit['width_mm']} FOR A CLEAR SPACE OF #{unit['width_clear_mm']}: " \
            "#{format('%.1f', unit['scribe_mm'])} mm is scribed off on site. A filler is " \
            'ordered in whole millimetres and the rounding is UP by rule, because up is the ' \
            'only direction a fitter can correct. THE BODY IS DRAWN AT THE CLEAR SPACE, so ' \
            'the sheet shows no gap that will not exist: the attributes are the order and ' \
            'the geometry is the drawing.'
          else
            ''
          end
        # WAS 'Front drawn flush; 1.5 mm reveal recorded, not drawn.' until
        # 2026-08-26. FRONT_REVEAL_MM was deleted that day because nothing read
        # it, and the sentence outlived the number by one commit - it went on
        # telling every object about a 1,5 that no longer existed anywhere.
        # AN END PANEL SAYS WHOSE GROUND IT IS STANDING ON, and what its two
        # depths mean. Both because nobody reading the sheet can tell: the
        # panel's bottom came from a neighbour rather than from its own family,
        # and the depth it is drawn at is the catalog's DRAWN depth, which is
        # not the carcass depth it serves.
        panel_note =
          if unit['object_class'] == 'panel'
            base = unit['ground_from_code'] ?
                   "Ground taken from #{unit['ground_from_code']}, the unit it finishes - " \
                   'the catalog states no ground for a panel. ' : ''
            label = unit['printed_depth_label']
            depth = label ? "Drawn at the catalog's own d. #{unit['depth_mm']} mm, printed " \
                            "'#{label}'. The two numbers differ by a door face per side and " \
                            'which one describes the board is Elda Q21. ' : ''
            " END PANEL, 2.2 cm thick - the FRONT thickness, because the board lies in the " \
            "plane of the doors it adjoins. #{base}#{depth}" \
            'No front is drawn: a panel does not open. The 45-degree edge must face the ' \
            'door, which follows from which end it stands at and is placement, not an ' \
            'attribute - but WHICH PAGE the code came from is a real choice and cannot be ' \
            'undone by moving it.'
          else
            ''
          end
        "Generated from registry/cesar.json (#{unit['registry_status']}). " \
        "#{interior_note}#{handed_note} Front drawn flush: the faces meet, and no reveal is " \
        'drawn or stored.' \
        "#{scribe_note}#{glass_note}#{cutout_note}#{panel_note}#{run_plinth_note(unit)}"
      end
    end
  end
end
