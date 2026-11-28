# frozen_string_literal: true
#
# UCON Appliances — the machine bodies (A1, 2026-11-27). The SketchUp layer.
#
# The rules - which body, does it fit, what the void becomes - are in
# lib/appliances.rb and run headless. This file measures a host, draws a body
# and writes attributes. If a decision is being made here, that is the bug.
#
# THE BOUNDARY (appliance-rules-decided.md §11, unchanged). The engine's niche
# is READ, never written: its geometry and its CabinetEngine dictionary are
# observation, which §11 allows in both directions. The engine is never called.
# A body is this module's object: its own dictionary (UCON_APPLIANCE), its own
# tag, never an order line. The link to the niche lives ON THE BODY (HOST_PID);
# the niche is found by it and never learns about the body.
#
# PROBE-SAFE BY CONSTRUCTION. Nothing here opens a dialog. Every refusal is a
# line in `findings` and the call returns a Hash; a probe can run it unattended.
# `place` in main.rb used to stop a probe on its first messagebox - that is the
# thing A1 set out to fix, and the reason these methods exist apart from it.

require 'sketchup.rb'
require File.join(File.dirname(__FILE__), 'lib', 'appliances')

module UCON
  module Appliances
    BODY_TAG  = 'UCON — Appliances 3D'
    BODY_DICT = 'UCON_APPLIANCE'
    ENGINE_DICT = 'CabinetEngine'

    # One material per role, no textures: the GLB stays light, and a TradeCAD
    # file's own textures are replaced on load (see remap_vendor!). PANEL takes
    # the colour of the configurator's FRONT_* material when the model has one.
    BODY_COLORS = {
      'APPLIANCE_STEEL'       => [190, 192, 194],
      'APPLIANCE_GLASS_BLACK' => [18, 18, 20],
      'APPLIANCE_PANEL'       => [214, 208, 196],
      'APPLIANCE_DARK'        => [58, 58, 60]
    }.freeze

    # The repository root, through the Plugins symlink: a body's vendor file
    # lives in sources/, beside src/, and only the real path reaches it.
    REPO_ROOT = File.expand_path('../..', File.realpath(__dir__))

    module_function

    # --------------------------------------------------------------- the API

    # Put the body of `model_no` into `host`. Returns
    #   { 'ok', 'body', 'findings', 'source', 'fit' }
    # `host` - an engine niche ("Appliance niche ..."), the Cesar front that
    # stands before it, a base unit under a worktop, or UCON-CUSTOM-HOOD.
    # quiet: kept for the signature the spec names; this method never opens a
    # dialog either way. force: draw a body that does not fit and say so on it.
    def put_body(host, model_no, installation: nil, quiet: true, force: false, countertop_mm: nil)
      _ = quiet
      findings = []
      su = Sketchup.active_model
      rec = find(model_no)
      return refuse(findings, "#{model_no} is not in the appliance catalogue") unless rec

      probs = body_problems(model_no)
      return refuse(findings, *probs) unless probs.empty?

      b = rec['body']
      return refuse(findings, fit_words(body_fit({ 'kind' => 'none' }, model_no)).first) if b['host'] == 'none'

      h = measure_host(host, countertop_mm: countertop_mm)
      return refuse(findings, h['error']) if h['error']

      findings.concat(h['findings'])
      if (old = body_on(su, h['pid']))
        return refuse(findings, "#{h['name']} already holds a body (#{old.get_attribute(BODY_DICT, 'MODEL')}) - " \
                                'one body per niche; use swap_body')
      end

      inst = (installation || default_installation(model_no) || 'standard').to_s
      fit = body_fit(h['fit_host'], model_no, inst)
      unless fit['fits'] || force
        return refuse(findings, "#{model_no} does not fit #{h['name']}:", *fit_words(fit)).merge('fit' => fit)
      end

      body = nil
      su.start_operation("Appliance body #{model_no}", true)
      begin
        body = draw_body(su, h, rec, inst, fit, force, findings)
        if body
          su.commit_operation
        else
          su.abort_operation
        end
      rescue StandardError => e
        su.abort_operation
        findings << "failed: #{e.class}: #{e.message}"
        body = nil
      end
      { 'ok' => !body.nil?, 'body' => body, 'findings' => findings, 'source' => b['source'], 'fit' => fit }
    end

    # Replace the body in a niche with another model. The new model is checked
    # against THE SAME HOST before anything changes; a refusal leaves the model
    # exactly as it was and returns the mismatches. force: true builds it anyway
    # and writes the mismatches on the new body.
    def swap_body(body_or_host, new_model, force: false, installation: nil, countertop_mm: nil)
      su = Sketchup.active_model
      findings = []
      old = nil
      host = body_or_host
      if body?(body_or_host)
        old = body_or_host
        host = entity_by_pid(su, old.get_attribute(BODY_DICT, 'HOST_PID'))
        return refuse(findings, 'the body\'s host is gone from the model - nothing to check the new model against') unless host
      end
      rec = find(new_model)
      return refuse(findings, "#{new_model} is not in the appliance catalogue") unless rec

      probs = body_problems(new_model)
      return refuse(findings, *probs) unless probs.empty?

      h = measure_host(host, countertop_mm: countertop_mm)
      return refuse(findings, h['error']) if h['error']

      old ||= body_on(su, h['pid'])
      inst = (installation || default_installation(new_model) || 'standard').to_s
      fit = body_fit(h['fit_host'], new_model, inst)
      unless fit['fits'] || force
        return { 'ok' => false, 'body' => old, 'findings' => findings + fit_words(fit),
                 'mismatches' => fit['mismatches'], 'fit' => fit, 'changed' => false }
      end

      from = old && old.get_attribute(BODY_DICT, 'MODEL')
      body = nil
      su.start_operation("Swap appliance body to #{new_model}", true)
      begin
        findings.concat(h['findings'])
        body = draw_body(su, h, rec, inst, fit, force, findings)
        if body
          old.erase! if old && old.valid?
          su.commit_operation
        else
          su.abort_operation
        end
      rescue StandardError => e
        su.abort_operation
        findings << "failed: #{e.class}: #{e.message}"
        body = nil
      end
      { 'ok' => !body.nil?, 'body' => body || old, 'findings' => findings, 'mismatches' => fit['mismatches'],
        'fit' => fit, 'from' => from, 'to' => new_model, 'changed' => !body.nil? }
    end

    # Every body in the model: what it is, where it stands, what the check said.
    def bodies(su = Sketchup.active_model)
      out = []
      su.definitions.each do |d|
        d.instances.each do |i|
          next unless body?(i)

          pid = i.get_attribute(BODY_DICT, 'HOST_PID')
          host = entity_by_pid(su, pid)
          out << { 'model' => i.get_attribute(BODY_DICT, 'MODEL'),
                   'installation' => i.get_attribute(BODY_DICT, 'INSTALLATION'),
                   'host_pid' => pid, 'host' => host ? (host.name.to_s.empty? ? host.definition.name : host.name) : nil,
                   'host_found' => !host.nil?, 'check' => i.get_attribute(BODY_DICT, 'CHECK'),
                   'mismatch' => i.get_attribute(BODY_DICT, 'MISMATCH'), 'source' => i.get_attribute(BODY_DICT, 'BODY_SOURCE'),
                   'body_pid' => i.persistent_id }
        end
      end
      out
    end

    # ------------------------------------------------------------- helpers

    def refuse(findings, *lines)
      { 'ok' => false, 'body' => nil, 'findings' => findings + lines.compact, 'source' => nil }
    end

    def body?(e)
      e.is_a?(Sketchup::ComponentInstance) && e.valid? && e.get_attribute(BODY_DICT, 'ROLE') == 'appliance_body'
    end

    def entity_by_pid(su, pid)
      return nil if pid.nil?

      su.find_entity_by_persistent_id(pid.to_i)
    end

    def body_on(su, pid)
      su.definitions.each do |d|
        d.instances.each { |i| return i if body?(i) && i.get_attribute(BODY_DICT, 'HOST_PID').to_i == pid.to_i }
      end
      nil
    end

    def engine_attr(e, key)
      v = e.get_attribute(ENGINE_DICT, key)
      v = e.definition.get_attribute(ENGINE_DICT, key) if v.nil? && e.respond_to?(:definition)
      v
    end

    def mmv(len)
      len.to_f.to_mm.round(1)
    end

    # Model and ComponentDefinition both answer #entities: a body goes beside
    # its host, whatever holds the host.
    def parent_entities(e)
      e.parent.entities
    end

    # Bounds of an instance's own definition, in the instance's frame (= the
    # host frame for every engine object: niche and front share one placement).
    def local_box(inst)
      b = inst.definition.bounds
      { 'x0' => mmv(b.min.x), 'x1' => mmv(b.max.x), 'y0' => mmv(b.min.y), 'y1' => mmv(b.max.y),
        'z0' => mmv(b.min.z), 'z1' => mmv(b.max.z) }
    end

    # -------------------------------------------------------- measure a host
    #
    # Everything below READS. The answer is a frame (the host's transformation)
    # and the numbers the anchor and the fit check ask for, in mm, in that frame.
    def measure_host(host, countertop_mm: nil)
      unless host.is_a?(Sketchup::ComponentInstance) && host.valid?
        return { 'error' => 'the host is not a component instance in this model' }
      end

      klass = engine_attr(host, 'object_class').to_s
      code = engine_attr(host, 'code').to_s
      if code.start_with?('UCON-CUSTOM-HOOD') || host.name.to_s.start_with?('UCON-CUSTOM-HOOD')
        return measure_hood(host)
      end
      return measure_niche(host) if %w[appliance appliance_front].include?(klass)
      return measure_worktop_host(host, countertop_mm) unless klass.empty?

      { 'error' => "#{host.name} is not an engine object (no CabinetEngine object_class) - " \
                   'a body stands in an engine niche, on an engine base unit or in UCON-CUSTOM-HOOD' }
    end

    # The niche and the Cesar front share one placement (60_generator: one
    # `placement` for both instances), so the sibling is found by transformation.
    def sibling(host, klass)
      parent_entities(host).grep(Sketchup::ComponentInstance).find do |i|
        next false if i == host

        engine_attr(i, 'object_class').to_s == klass && i.transformation.to_a == host.transformation.to_a
      end
    end

    def measure_niche(host)
      klass = engine_attr(host, 'object_class').to_s
      niche = klass == 'appliance' ? host : sibling(host, 'appliance')
      front = klass == 'appliance_front' ? host : sibling(host, 'appliance_front')
      return { 'error' => "#{host.name}: no engine niche shares its placement" } unless niche

      box = local_box(niche)
      findings = []
      fronts_y = box['y0']
      if front
        fronts_y = [local_box(front)['y0'], box['y0']].min
      else
        findings << "#{niche.name}: no Cesar front stands before this niche - a panel-ready machine has no panel here"
      end
      top = box['z1'] + mmv(niche.transformation.origin.z)
      bottom = box['z0'] + mmv(niche.transformation.origin.z)
      { 'kind' => 'niche', 'host' => niche, 'frame' => niche.transformation, 'pid' => niche.persistent_id,
        'name' => niche.name.to_s, 'findings' => findings,
        'x_center' => (box['x0'] + box['x1']) / 2.0, 'fronts_y' => fronts_y, 'carcass_front_y' => box['y0'],
        'floor_z' => -mmv(niche.transformation.origin.z), 'niche_bottom_z' => box['z0'],
        'run_top_mm' => front ? local_box(front)['z1'] + mmv(niche.transformation.origin.z) : top,
        'fit_host' => { 'kind' => 'niche', 'width_mm' => box['x1'] - box['x0'], 'depth_mm' => box['y1'] - box['y0'],
                        'height_mm' => box['z1'] - box['z0'], 'bottom_mm' => bottom, 'top_mm' => top } }
    end

    # A base unit under a worktop. The worktop is the ENGINE's (it owns it);
    # its height is read from the object over the unit's centre - the same rule
    # the engine's own top_over uses - and never written.
    def measure_worktop_host(host, countertop_mm)
      box = local_box(host)
      findings = []
      inv = host.transformation.inverse
      top = worktop_over(host)
      if top
        pts = (0..7).map { |k| top.bounds.corner(k).transform(inv) }
        wt_z = mmv(pts.map(&:z).max)
        wt_front = mmv(pts.map(&:y).min)
      elsif countertop_mm
        wt_z = countertop_mm.to_f - mmv(host.transformation.origin.z)
        wt_front = box['y0']
        findings << "no worktop object over #{host.name}: the countertop height #{countertop_mm} was STATED by the caller, " \
                    'and the worktop front is taken as the unit\'s front'
      else
        return { 'error' => "#{host.name}: no worktop over it, and no countertop_mm stated - the worktop is the engine's; " \
                            'build it first or state its height. Nothing is defaulted.' }
      end
      w = engine_attr(host, 'width_mm') || (box['x1'] - box['x0'])
      d = engine_attr(host, 'depth_mm') || (box['y1'] - box['y0'])
      { 'kind' => 'worktop', 'host' => host, 'frame' => host.transformation, 'pid' => host.persistent_id,
        'name' => host.name.to_s, 'findings' => findings,
        'x_center' => (box['x0'] + box['x1']) / 2.0, 'worktop_z' => wt_z, 'worktop_front_y' => wt_front,
        'cabinet_back_y' => box['y1'],
        'fit_host' => { 'kind' => 'worktop', 'width_mm' => w.to_f, 'depth_mm' => d.to_f } }
    end

    def worktop_over(host)
      c = host.bounds.center
      zmin = host.bounds.max.z - 5.mm
      cands = parent_entities(host).select { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }
      over = cands.select do |e|
        next false if e == host

        b = e.bounds
        next false unless b.min.x <= c.x && c.x <= b.max.x && b.min.y <= c.y && c.y <= b.max.y && b.min.z >= zmin

        klass = e.respond_to?(:definition) ? engine_attr(e, 'object_class').to_s : e.get_attribute(ENGINE_DICT, 'object_class').to_s
        klass == 'worktop' || e.layer.name =~ /worktop/i
      end
      over.min_by { |e| e.bounds.min.z }
    end

    # UCON-CUSTOM-HOOD: the cut-out is READ from the geometry the engine drew -
    # the inner loop of the bottom panel's face - so it is the hole that exists,
    # not the hole the catalogue meant.
    def measure_hood(host)
      bottom = host.definition.entities.grep(Sketchup::Group).find { |g| g.name.to_s.start_with?('bottom') }
      return { 'error' => "#{host.name}: no bottom panel in the hood box" } unless bottom

      hole = nil
      bottom.entities.grep(Sketchup::Face).each do |f|
        next unless f.normal.z.abs > 0.99 && f.loops.size > 1

        inner = f.loops.reject(&:outer?).first
        pts = inner.vertices.map { |v| v.position.transform(bottom.transformation) }
        hole = pts
        break
      end
      return { 'error' => "#{host.name}: the hood-box bottom has no cut-out" } unless hole

      xs = hole.map { |p| mmv(p.x) }
      ys = hole.map { |p| mmv(p.y) }
      zb = mmv(bottom.bounds.min.z)
      { 'kind' => 'hood_insert', 'host' => host, 'frame' => host.transformation, 'pid' => host.persistent_id,
        'name' => host.name.to_s, 'findings' => [],
        'x_center' => (xs.min + xs.max) / 2.0, 'y_center' => (ys.min + ys.max) / 2.0, 'hood_bottom_z' => zb,
        'fit_host' => { 'kind' => 'hood_insert', 'cutout_w_mm' => xs.max - xs.min, 'cutout_d_mm' => ys.max - ys.min } }
    end

    # ------------------------------------------------------------- materials

    def body_material(su, name)
      m = su.materials[name]
      return m if m

      m = su.materials.add(name)
      rgb = BODY_COLORS.fetch(name)
      if name == 'APPLIANCE_PANEL'
        front = su.materials.find { |x| x.name.to_s.start_with?('FRONT_') }
        rgb = [front.color.red, front.color.green, front.color.blue] if front
      end
      m.color = Sketchup::Color.new(*rgb)
      m
    end

    # A TradeCAD file arrives with its own materials and textures. Every face is
    # given an appliance material by how dark it was, and the imported materials
    # are then removed - only those that arrived with this file.
    def remap_vendor!(su, defn, mats, before)
      dark = body_material(su, mats['dark'] || 'APPLIANCE_DARK')
      steel = body_material(su, mats['default'] || 'APPLIANCE_STEEL')
      pick = lambda do |m|
        next steel unless m

        c = m.color
        (0.299 * c.red + 0.587 * c.green + 0.114 * c.blue) < 70 ? dark : steel
      end
      seen = {}
      walk = lambda do |d|
        next if seen[d]

        seen[d] = true
        d.entities.each do |e|
          case e
          when Sketchup::Face
            e.material = pick.call(e.material || e.back_material)
            e.back_material = e.material
          when Sketchup::Group, Sketchup::ComponentInstance
            e.material = nil
            walk.call(e.definition)
          end
        end
      end
      walk.call(defn)
      (su.materials.map(&:name) - before).each do |n|
        m = su.materials[n]
        su.materials.remove(m) if m && !BODY_COLORS.key?(n)
      end
    end

    # -------------------------------------------------------------- drawing

    def def_name(model_no, inst)
      "UCON_BODY_#{model_no.gsub(/[^A-Za-z0-9]/, '_')}_#{inst}"
    end

    # One definition per model + installation, so two identical machines are
    # two instances of one component.
    def body_definition(su, rec, inst, findings)
      name = def_name(rec['model'], inst)
      existing = su.definitions[name]
      return [existing, existing.get_attribute(BODY_DICT, 'FRAME')] if existing

      b = rec['body']
      if b['source'] == 'vendor_skp'
        vendor_definition(su, rec, name, findings)
      else
        parametric_definition(su, rec, inst, name)
      end
    end

    def parametric_definition(su, rec, inst, name)
      defn = su.definitions.add(name)
      body_parts(rec['model'], inst).each { |p| draw_part(su, defn.entities, p) }
      frame = { 'w' => rec['body']['envelope']['w'], 'd' => rec['body']['envelope']['d'], 'z0' => 0 }
      defn.set_attribute(BODY_DICT, 'FRAME', frame.to_a.flatten)
      [defn, frame.to_a.flatten]
    end

    def draw_part(su, ents, p)
      g = ents.add_group
      g.name = p['name']
      mat = body_material(su, p['material'])
      x = p['x'].to_f
      y = p['y'].to_f
      z = p['z'].to_f
      w = p['w'].to_f
      d = p['d'].to_f
      h = p['h'].to_f
      pt = ->(a, b, c) { Geom::Point3d.new(a.mm, b.mm, c.mm) }
      if d.zero?
        # a FACE in the x-z plane: a printed outline with no printed thickness
        f = g.entities.add_face(pt.call(x, y, z), pt.call(x + w, y, z), pt.call(x + w, y, z + h), pt.call(x, y, z + h))
        if (hl = p['hole'])
          inner = g.entities.add_face(pt.call(x + hl['x'], y, z + hl['z']), pt.call(x + hl['x'] + hl['w'], y, z + hl['z']),
                                      pt.call(x + hl['x'] + hl['w'], y, z + hl['z'] + hl['h']),
                                      pt.call(x + hl['x'], y, z + hl['z'] + hl['h']))
          inner.erase! if inner && inner.valid?
        end
      elsif h.zero?
        f = g.entities.add_face(pt.call(x, y, z), pt.call(x + w, y, z), pt.call(x + w, y + d, z), pt.call(x, y + d, z))
      else
        f = g.entities.add_face(pt.call(x, y, z), pt.call(x + w, y, z), pt.call(x + w, y + d, z), pt.call(x, y + d, z))
        f.reverse! if f.normal.z.negative?
        f.pushpull(h.mm)
      end
      g.entities.grep(Sketchup::Face).each { |q| q.material = mat; q.back_material = mat }
      g
    end

    # The vendor body is wrapped: an outer definition whose frame is the body
    # frame (x from the left, y from the front, z from the bottom of the
    # bounding box), holding the TradeCAD definition moved into it.
    def vendor_definition(su, rec, name, findings)
      b = rec['body']
      path = File.join(REPO_ROOT, b['file'])
      unless File.file?(path)
        findings << "#{rec['model']}: vendor file missing on this machine - #{b['file']} (sources/ is not in git)"
        return [nil, nil]
      end
      before = su.materials.map(&:name)
      vdef = su.definitions.load(path)
      remap_vendor!(su, vdef, b['materials'] || {}, before)
      vb = vdef.bounds
      rot = b['front'] == '+y' ? Geom::Transformation.rotation(ORIGIN, Z_AXIS, 180.degrees) : Geom::Transformation.new
      rb = Geom::BoundingBox.new
      (0..7).each { |k| rb.add(vb.corner(k).transform(rot)) }
      shift = Geom::Transformation.translation(Geom::Vector3d.new(-rb.min.x, -rb.min.y, -rb.min.z))
      outer = su.definitions.add(name)
      outer.entities.add_instance(vdef, shift * rot)
      w = mmv(rb.width)
      d = mmv(rb.height)
      h = mmv(rb.depth)
      env = b['envelope']
      { 'w' => w, 'd' => d, 'h' => h }.each do |k, v|
        next unless env[k]

        if (v - env[k].to_f).abs > 15
          findings << format('%s: the vendor file is %g along %s, the page prints %g (%s) - check its orientation in the probe',
                             rec['model'], v, k, env[k], env['source'])
        end
      end
      # where the vendor origin sits in the body frame: the worktop plane of a
      # cooktop whose file is drawn from it (body anchor z_from skp_origin)
      z0 = mmv(-rb.min.z)
      frame = ['w', w, 'd', d, 'z0', z0]
      outer.set_attribute(BODY_DICT, 'FRAME', frame)
      [outer, frame]
    end

    # The body frame's origin, in the host frame, from the anchor.
    def body_origin(h, rec, inst, frame)
      an = body_anchor(rec['model'], inst)
      fr = Hash[*frame]
      w = fr['w'].to_f
      d = fr['d'].to_f
      cx = h['x_center']
      ox = cx - w / 2.0
      plane = case an['y']
              when 'carcass_front' then h['carcass_front_y']
              when 'fronts' then h['fronts_y']
              when 'worktop_front' then h['worktop_front_y']
              when 'cabinet_back' then h['cabinet_back_y']
              when 'cutout_center' then h['y_center']
              end
      oy = if an['y'] == 'cutout_center'
             plane - d / 2.0
           else
             y_local = an['y_from'] == 'back' ? d - an['y_at_body_mm'].to_f : an['y_at_body_mm'].to_f
             plane - y_local
           end
      datum = case an['z']
              when 'floor' then h['floor_z']
              when 'niche_bottom' then h['niche_bottom_z']
              when 'worktop' then h['worktop_z']
              when 'hood_bottom' then h['hood_bottom_z']
              end
      z_at = an['z_from'] == 'skp_origin' ? fr['z0'].to_f : an['z_at_body_mm'].to_f
      [ox, oy, datum - z_at]
    end

    def draw_body(su, h, rec, inst, fit, force, findings)
      defn, frame = body_definition(su, rec, inst, findings)
      return nil unless defn

      ox, oy, oz = body_origin(h, rec, inst, frame)
      local = Geom::Transformation.translation(Geom::Vector3d.new(ox.mm, oy.mm, oz.mm))
      body = parent_entities(h['host']).add_instance(defn, h['frame'] * local)
      body.name = "Body #{rec['model']} — #{rec['product_name']}"
      body.layer = su.layers[BODY_TAG] || su.layers.add(BODY_TAG)

      # §4: the remainder over a TALL housing, against the run top the front
      # reaches. An oven or a coffee machine sits mid-height in a cabinet, and
      # "run top minus its opening" would be a number with no meaning.
      tall = h['kind'] == 'niche' && rec['install_class'] == 'tall_opening'
      v = tall ? void(h['run_top_mm'], rec['model'], inst) : { 'applies' => false }
      check = if fit['fits'] then 'fits'
              elsif force then 'forced'
              else 'not_checked'
              end
      notes = ["APPLIANCE BODY - #{rec['brand']} #{rec['model']}, the machine, not the opening. Never an order line."]
      notes << "FORCED into a host it does not fit: #{fit_words(fit).join('; ')}" if check == 'forced'
      notes << "Gaps: #{fit['gaps'].map { |g| format('%s %+g', g['axis'], g['delta_mm']) }.join(', ')}" unless fit['gaps'].to_a.empty?
      notes << "Cutout vs host (seam, reported, not blocking): #{fit['seam'].join('; ')}" unless fit['seam'].to_a.empty?
      notes << "Body: #{rec['body']['source']}, #{rec['body']['envelope']['source']}"
      notes << "Anchor: #{body_anchor(rec['model'], inst)['source']}"
      {
        'ROLE' => 'appliance_body', 'MODEL' => rec['model'], 'BRAND' => rec['brand'], 'TYPE' => rec['type'],
        'PRODUCT' => rec['product_name'], 'INSTALLATION' => inst,
        'HOST_PID' => h['pid'], 'HOST_KIND' => h['kind'], 'HOST_NAME' => h['name'],
        'BODY_SOURCE' => rec['body']['source'], 'BODY_FILE' => rec['body']['file'],
        'CHECK' => check, 'MISMATCH' => fit_words(fit).join(' | '),
        'VOID_H_MM' => v['applies'] ? v['h'] : nil, 'VOID_FILL' => v['applies'] ? v['fill'].join(' | ') : nil,
        'SOURCE' => rec['body']['envelope']['source'], 'STATUS' => 'PRELIMINARY - from the manufacturer design guide',
        'NOTES' => notes.join(' | ')
      }.each { |k, val| body.set_attribute(BODY_DICT, k, val) unless val.nil? }
      findings << "#{rec['model']}: #{check}"
      body
    end
  end
end
