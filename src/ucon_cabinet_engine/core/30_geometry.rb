# frozen_string_literal: true
#
# UCON Cabinet Engine — core/30_geometry.rb
#
# Primitive geometry helpers. This is the one core file that legitimately
# depends on the SketchUp API; everything above it (standards, contract
# validation, and the future code grammar) stays SketchUp-free so it can be
# exercised headlessly.
#
# All public arguments are plain millimetre numbers. Conversion to SketchUp's
# internal Length happens here and nowhere else — so the rest of the engine
# never has to remember which unit it is holding.
#
# Origin convention, inherited unchanged from the frozen B80601 baseline:
#   x — across the cabinet face, left to right
#   y — depth, front face at 0, increasing toward the back
#   z — height, floor at 0, increasing upward

module UCON
  module CabinetEngine
    module Geometry
      EDGE_TOLERANCE_MM = 0.001

      module_function

      # Fetch-or-create a named material. The model is passed in rather than
      # reached for globally, so nothing here depends on the active document.
      def material(model, name, rgb)
        mat = model.materials[name] || model.materials.add(name)
        mat.color = Sketchup::Color.new(*rgb)
        mat
      end

      # Axis-aligned box as a named group.
      def box(entities, name, x_mm, y_mm, z_mm, w_mm, d_mm, h_mm, material)
        unless [w_mm, d_mm, h_mm].all? { |v| v.to_f > 0 }
          raise ArgumentError,
                "Non-positive dimension for #{name}: w=#{w_mm} d=#{d_mm} h=#{h_mm}"
        end

        x = x_mm.mm
        y = y_mm.mm
        z = z_mm.mm
        w = w_mm.mm
        d = d_mm.mm
        h = h_mm.mm

        group = entities.add_group
        group.name = name

        face = group.entities.add_face(
          [x,     y,     z],
          [x + w, y,     z],
          [x + w, y + d, z],
          [x,     y + d, z]
        )
        raise "Face creation failed for #{name}" unless face

        face.reverse! if face.normal.z < 0
        face.pushpull(h)
        group.material = material

        # Edge color mode is by-material (symbols render gray); without an
        # explicit material, edges INHERIT the group's material and the whole
        # carcass would outline in its face color. Pin unit edges to black.
        edge_mat = Geometry.material(group.model, 'UCON_Edge_Black', [0, 0, 0])
        group.entities.grep(Sketchup::Edge).each { |e| e.material = edge_mat }
        group
      end

      # A solid from a plan polygon, extruded up. The 8x8 corner filler is one
      # L-shaped piece, not two panels leaning together.
      # A PANEL WITH THROUGH-HOLES, IN ONE EXTRUSION (core 1.9.39, S7b).
      # The holes are inner loops of the bottom face, and the ring that is left
      # is pushed up once - exactly the move `box` makes, nothing more.
      #
      # WHY NOT A SECOND PUSHPULL. 1.9.38 drew a box and then pushed a face down
      # through it, and with a ROUND hole in the top panel SketchUp 2025 deleted
      # the definition being built: the next add_group raised "reference to
      # deleted Entities" (probe 1028 / 1028b; the same move with a rectangle in
      # the horizontal survived). A cut into an existing solid inside a
      # definition with no instance yet is the step SketchUp resolves on its
      # own terms, and a curve from add_circle is the second variable. This
      # removes both: no cut into a solid, and a hole is a polygon of points
      # (CustomUcon.hole_polygon_mm), never a curve.
      #
      # holes_mm: arrays of [x, y] points, in the same frame as x/y_mm.
      # UNTESTED HEADLESS - it draws. Probe 1029 is the check.
      def slab_with_holes(entities, name, x_mm, y_mm, z_mm, w_mm, d_mm, h_mm, holes_mm, material)
        unless [w_mm, d_mm, h_mm].all? { |v| v.to_f > 0 }
          raise ArgumentError, "Non-positive dimension for #{name}: w=#{w_mm} d=#{d_mm} h=#{h_mm}"
        end

        z = z_mm.mm
        group = entities.add_group
        group.name = name
        ge = group.entities
        outer = ge.add_face([x_mm.mm, y_mm.mm, z], [(x_mm + w_mm).mm, y_mm.mm, z],
                            [(x_mm + w_mm).mm, (y_mm + d_mm).mm, z], [x_mm.mm, (y_mm + d_mm).mm, z])
        raise "Face creation failed for #{name}" unless outer

        # Each loop drawn on the face splits it; the piece inside is erased and
        # the hole is left. The ring is then the only face in the group.
        holes_mm.each do |pts|
          inner = ge.add_face(pts.map { |px, py| [px.mm, py.mm, z] })
          raise "Hole face creation failed for #{name}" unless inner

          inner.erase! if inner.valid?
        end
        rings = ge.grep(Sketchup::Face)
        raise "#{name}: #{rings.length} faces after the holes, expected one ring" unless rings.length == 1

        ring = rings.first
        ring.reverse! if ring.normal.z < 0
        ring.pushpull(h_mm.mm)
        group.material = material
        edge_mat = Geometry.material(group.model, 'UCON_Edge_Black', [0, 0, 0])
        ge.grep(Sketchup::Edge).each { |e| e.material = edge_mat }
        soften_hole_walls!(ge, holes_mm)
        group
      end

      # S7c (core 1.9.40, probe 1029): the wall of the round duct hole showed
      # its 48 vertical edges - a polygon standing in for a circle, drawn as a
      # cage. Those edges are soft + smooth: hidden, and the wall shades as one
      # curved surface. Only the WALL of a hole that is a polygon for a curve
      # (CustomUcon.soft_hole_wall? - more than four sides); a rectangle's
      # corners are real corners and stay drawn, and so do the hole's top and
      # bottom outlines and every edge of the slab - the drawing needs them.
      # The edges are only flagged, never erased: the group stays one solid.
      # A wall edge is found as a vertical edge standing on a hole vertex
      # (within 0.01 mm), which is what pushpull makes of each vertex.
      # UNTESTED HEADLESS - it edits geometry. Probe 1033 counts the edges;
      # CustomUcon.visible_slab_edges says how many must stay drawn.
      def soften_hole_walls!(ents, holes_mm)
        tol = 0.01.mm
        pts = holes_mm.select { |h| CustomUcon.soft_hole_wall?(h) }.flatten(1).map { |px, py| [px.mm, py.mm] }
        return 0 if pts.empty?

        n = 0
        ents.grep(Sketchup::Edge).each do |e|
          a = e.start.position
          b = e.end.position
          next unless (a.x - b.x).abs <= tol && (a.y - b.y).abs <= tol
          next unless pts.any? { |px, py| (a.x - px).abs <= tol && (a.y - py).abs <= tol }

          e.soft = true
          e.smooth = true
          n += 1
        end
        n
      end

      def prism(entities, name, plan_pts_mm, z_mm, h_mm, material)
        group = entities.add_group
        group.name = name
        face = group.entities.add_face(
          plan_pts_mm.map { |p| [p[0].mm, p[1].mm, z_mm.mm] }
        )
        raise "Face creation failed for #{name}" unless face

        face.reverse! if face.normal.z < 0
        face.pushpull(h_mm.mm)
        group.material = material
        edge_mat = Geometry.material(group.model, 'UCON_Edge_Black', [0, 0, 0])
        group.entities.grep(Sketchup::Edge).each { |e| e.material = edge_mat }
        group
      end

      # A FRONT WITH A HOLE THROUGH IT.
      #
      # An aperture is not a box. `box` extrudes a FOOTPRINT upwards, so the
      # hole it could make would run top to bottom; the wine cooler door needs
      # one that runs through the THICKNESS. So this one is built the other way
      # round - the front face in the x-z plane, an inner loop dropped out of
      # it, and the remaining ring extruded backwards by the front thickness.
      #
      # Rails are measured from the panel's own four edges. That is how every
      # appliance maker dimensions the panel, and it is the only form in which
      # the numbers can be carried from one machine to another.
      def framed_slab(entities, name, x_mm, y_mm, z_mm, w_mm, d_mm, h_mm,
                      rails, material)
        left   = rails[:left].to_f
        right  = rails[:right].to_f
        bottom = rails[:bottom].to_f
        top    = rails[:top].to_f
        ap_w   = w_mm - left - right
        ap_h   = h_mm - bottom - top
        unless ap_w > 0 && ap_h > 0
          raise ArgumentError,
                "Aperture for #{name} is not positive: #{ap_w} x #{ap_h}. " \
                "Rails l#{left} r#{right} b#{bottom} t#{top} do not fit " \
                "#{w_mm} x #{h_mm}."
        end

        group = entities.add_group
        group.name = name
        y = y_mm.mm
        outer = [[x_mm, z_mm], [x_mm + w_mm, z_mm],
                 [x_mm + w_mm, z_mm + h_mm], [x_mm, z_mm + h_mm]]
        face = group.entities.add_face(outer.map { |a, b| [a.mm, y, b.mm] })
        raise "Face creation failed for #{name}" unless face

        ax = x_mm + left
        az = z_mm + bottom
        hole = [[ax, az], [ax + ap_w, az],
                [ax + ap_w, az + ap_h], [ax, az + ap_h]]
        inner = group.entities.add_face(hole.map { |a, b| [a.mm, y, b.mm] })
        # Erasing the FACE leaves its edges behind - they bound the ring too -
        # which is exactly the hole we want. A nil here would leave a solid
        # slab with a rectangle drawn on it, which looks close enough to right
        # to survive a glance, so it is an error and not a fallback.
        raise "Inner loop failed for #{name}" unless inner

        inner.erase!

        ring = group.entities.grep(Sketchup::Face).first
        raise "Aperture cut failed for #{name}" unless ring

        # The slab must end up occupying y .. y + d, exactly where a box would.
        # Which way that is depends on which way the face came out facing, so
        # ask it rather than assume.
        ring.pushpull(ring.normal.y < 0 ? -d_mm.mm : d_mm.mm)
        group.material = material
        edge_mat = Geometry.material(group.model, 'UCON_Edge_Black', [0, 0, 0])
        group.entities.grep(Sketchup::Edge).each { |e| e.material = edge_mat }
        group
      end

      # A box with no faces: the twelve edges only.
      #
      # Convention (Drawing_Spec): a Cesar object has surfaces, a stand-in for
      # something that is not ours has none. A solid grey box for a client
      # appliance reads as a cabinet we are selling, which is a lie on a
      # presentation sheet; a wireframe volume reads as "this space is taken,
      # by something else". Built as a normal box, then its faces are erased —
      # the same trick the opening symbols use.
      def wire_box(entities, name, x_mm, y_mm, z_mm, w_mm, d_mm, h_mm, material)
        group = box(entities, name, x_mm, y_mm, z_mm, w_mm, d_mm, h_mm, material)
        group.entities.grep(Sketchup::Face).each(&:erase!)
        group.entities.grep(Sketchup::Edge).each { |e| e.material = material }
        group
      end

      # Hide the four vertical corner edges of a group. Used on the plinth so a
      # run of adjacent cabinets reads as one continuous base rather than a row
      # of separate blocks.
      def hide_vertical_edges(group)
        tolerance = EDGE_TOLERANCE_MM.mm
        group.entities.grep(Sketchup::Edge).each do |edge|
          vector = edge.end.position - edge.start.position
          next unless vector.x.abs < tolerance &&
                      vector.y.abs < tolerance &&
                      vector.z.abs > tolerance

          edge.hidden = true
        end
      end
    end
  end
end
