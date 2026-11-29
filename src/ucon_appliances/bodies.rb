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
require 'json'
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
    # A3: the catalogue looks for converted files and light copies here.
    self.vendor_root = REPO_ROOT

    module_function

    # --------------------------------------------------------------- the API

    # What a caller may state about the host instead of having it measured.
    # They ride on the body (PARAMS) so set_body_mode can redraw it in the
    # same place without being told again.
    HOST_PARAMS = %w[countertop_mm worktop_front_mm wall_y_mm wall_gap_mm backsplash_mm adhesive_mm opening].freeze

    # Put the body of `model_no` into `host`. Returns
    #   { 'ok', 'body', 'findings', 'source', 'fit', 'mode' }
    # `host` - an engine niche ("Appliance niche ..."), the Cesar front before
    # it, a column with an APPLIANCE_OPENING (CR7744, CR7757), a base unit
    # under a worktop, or UCON-CUSTOM-HOOD.
    # body: :planning | :vendor (A2 decision 1). nil -> the manufacturer's
    #   file where there is one, else the planning box and a line saying so.
    # keep_vendor_materials: nil -> true for a vendor body (Andriy wants the
    #   machine as the manufacturer drew it); false remaps to APPLIANCE_* -
    #   the GLB path.
    # In the unit's frame (mm, y = 0 the carcass front, + toward the wall):
    #   worktop_front_mm, wall_y_mm. countertop_mm is a height from the floor.
    # opening: n - the n-th APPLIANCE_OPENING of a column, from the bottom.
    # detail: :light (default) | :original - A3: the vendor body loads the
    #   light copy (_ucon_light/) when it exists and is not older than the
    #   manufacturer's file; otherwise the original, with a line saying so.
    # quiet: kept for the signature the spec names; never a dialog either way.
    def put_body(host, model_no, body: nil, installation: nil, quiet: true, force: false, detail: nil,
                 keep_vendor_materials: nil, countertop_mm: nil, worktop_front_mm: nil, wall_y_mm: nil,
                 wall_gap_mm: nil, backsplash_mm: nil, adhesive_mm: nil, opening: nil)
      _ = quiet
      params = { 'countertop_mm' => countertop_mm, 'worktop_front_mm' => worktop_front_mm, 'wall_y_mm' => wall_y_mm,
                 'wall_gap_mm' => wall_gap_mm, 'backsplash_mm' => backsplash_mm, 'adhesive_mm' => adhesive_mm,
                 'opening' => opening }.reject { |_, v| v.nil? }
      findings = []
      su = Sketchup.active_model
      rec = find(model_no)
      return refuse(findings, "#{model_no} is not in the appliance catalogue") unless rec

      probs = body_problems(model_no)
      return refuse(findings, *probs) unless probs.empty?

      mode, why = body_mode_for(model_no, body)
      return refuse(findings, why) unless mode
      return refuse(findings, "detail #{detail.inspect} is not one of #{DETAILS.join(', ')}") if detail && !DETAILS.include?(detail.to_s)

      findings << why if why
      return refuse(findings, fit_words(body_fit({ 'kind' => 'none' }, model_no)).first) if rec['body']['host'] == 'none'

      h = measure_host(host, params)
      return refuse(findings, h['error']) if h['error']

      findings.concat(h['findings'])
      if (old = body_on(su, h['pid'], h['slots']))
        return refuse(findings, "#{h['name']} already holds a body (#{old.get_attribute(BODY_DICT, 'MODEL')}) - " \
                                'one body per niche; use swap_body')
      end

      inst = (installation || default_installation(model_no) || 'standard').to_s
      fit = body_fit(h['fit_host'], model_no, inst)
      unless fit['fits'] || force
        return refuse(findings, "#{model_no} does not fit #{h['name']}:", *fit_words(fit)).merge('fit' => fit)
      end

      keep = keep_vendor_materials.nil? ? true : keep_vendor_materials
      out = nil
      su.start_operation("Appliance body #{model_no}", true)
      begin
        out = draw_body(su, h, rec, inst, fit, force, findings, mode: mode, keep: keep, params: params, detail: detail)
        out ? su.commit_operation : su.abort_operation
      rescue StandardError => e
        su.abort_operation
        findings << "failed: #{e.class}: #{e.message}"
        out = nil
      end
      { 'ok' => !out.nil?, 'body' => out, 'findings' => findings, 'source' => out && out.get_attribute(BODY_DICT, 'BODY_SOURCE'),
        'fit' => fit, 'mode' => mode }
    end

    # Replace the body in a niche with another model. The new model is checked
    # against THE SAME HOST before anything changes; a refusal leaves the model
    # exactly as it was and returns the mismatches. force: true builds it anyway
    # and writes the mismatches on the new body. The old body's mode, material
    # choice and stated host numbers carry over unless given again.
    def swap_body(body_or_host, new_model, force: false, installation: nil, body: nil, keep_vendor_materials: nil,
                  countertop_mm: nil, opening: nil, detail: nil)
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

      params = old ? stored_params(old) : {}
      params['countertop_mm'] = countertop_mm if countertop_mm
      params['opening'] = opening if opening
      h = measure_host(host, params)
      return refuse(findings, h['error']) if h['error']

      old ||= body_on(su, h['pid'], h['slots'])
      params = stored_params(old).merge(params) if old
      mode, why = body_mode_for(new_model, body || (old && old.get_attribute(BODY_DICT, 'BODY_MODE')))
      return refuse(findings, why) unless mode

      inst = (installation || default_installation(new_model) || 'standard').to_s
      fit = body_fit(h['fit_host'], new_model, inst)
      unless fit['fits'] || force
        return { 'ok' => false, 'body' => old, 'findings' => findings + fit_words(fit),
                 'mismatches' => fit['mismatches'], 'fit' => fit, 'changed' => false }
      end

      keep = keep_vendor_materials
      keep = old.get_attribute(BODY_DICT, 'VENDOR_MATERIALS') != 'remapped' if keep.nil? && old
      keep = true if keep.nil?
      detail ||= old && old.get_attribute(BODY_DICT, 'BODY_DETAIL')
      from = old && old.get_attribute(BODY_DICT, 'MODEL')
      out = nil
      su.start_operation("Swap appliance body to #{new_model}", true)
      begin
        findings << why if why
        findings.concat(h['findings'])
        out = draw_body(su, h, rec, inst, fit, force, findings, mode: mode, keep: keep, params: params, detail: detail)
        if out
          old.erase! if old && old.valid?
          purge_brought!(su, findings)
          su.commit_operation
        else
          su.abort_operation
        end
      rescue StandardError => e
        su.abort_operation
        findings << "failed: #{e.class}: #{e.message}"
        out = nil
      end
      { 'ok' => !out.nil?, 'body' => out || old, 'findings' => findings, 'mismatches' => fit['mismatches'],
        'fit' => fit, 'from' => from, 'to' => new_model, 'changed' => !out.nil?, 'mode' => mode }
    end

    # Switch bodies between the printed box and the manufacturer's file, all of
    # them or one model's (decision 1: planned in boxes, finished in vendor
    # 3D). Each body is redrawn on its own host with its own stated numbers,
    # in ONE operation - one undo. A model with no vendor file stays a box and
    # the findings say so; nothing is refused for it.
    # A3: detail :light (default) | :original. A vendor body already drawn
    # from the original file is REDRAWN from its light copy when one exists, and
    # afterwards what only the old bodies used - UCON_BODY_* definitions with no
    # instance, and the definitions and materials the manufacturer files brought
    # (listed in the model's own UCON_APPLIANCE_MODEL dictionary) - is removed.
    # Nothing the module did not bring is touched.
    def set_body_mode(mode, model_no = nil, keep_vendor_materials: nil, detail: nil)
      su = Sketchup.active_model
      m = mode.to_s
      return refuse([], "body mode #{mode.inspect} is not one of #{BODY_MODES.join(', ')}") unless BODY_MODES.include?(m)
      return refuse([], "detail #{detail.inspect} is not one of #{DETAILS.join(', ')}") if detail && !DETAILS.include?(detail.to_s)

      targets = all_bodies(su).select { |b| model_no.nil? || b.get_attribute(BODY_DICT, 'MODEL') == model_no.to_s }
      findings = []
      changed = []
      su.start_operation("Appliance bodies: #{m}", true)
      begin
        targets.each do |old|
          model = old.get_attribute(BODY_DICT, 'MODEL')
          got, why = body_mode_for(model, m)
          findings << why if why
          keep = keep_vendor_materials.nil? ? old.get_attribute(BODY_DICT, 'VENDOR_MATERIALS') != 'remapped' : keep_vendor_materials
          same_detail = got != 'vendor' ||
                        vendor_file_choice(model, detail)['detail'] == (old.get_attribute(BODY_DICT, 'BODY_DETAIL') || 'original')
          if got == old.get_attribute(BODY_DICT, 'BODY_MODE') && same_detail && keep_vendor_materials.nil?
            next
          end

          host = entity_by_pid(su, old.get_attribute(BODY_DICT, 'HOST_PID'))
          unless host
            findings << "#{old.name}: its host is gone - left as it is"
            next
          end
          params = stored_params(old)
          h = measure_host(host, params)
          if h['error']
            findings << "#{old.name}: #{h['error']} - left as it is"
            next
          end
          inst = old.get_attribute(BODY_DICT, 'INSTALLATION')
          fit = body_fit(h['fit_host'], model, inst)
          forced = old.get_attribute(BODY_DICT, 'CHECK') == 'forced'
          nb = draw_body(su, h, find(model), inst, fit, forced, findings, mode: got, keep: keep, params: params, detail: detail)
          next unless nb

          old.erase!
          changed << nb
        end
        purge_brought!(su, findings) unless changed.empty?
        su.commit_operation
      rescue StandardError => e
        su.abort_operation
        return refuse(findings, "failed: #{e.class}: #{e.message}")
      end
      { 'ok' => true, 'mode' => m, 'changed' => changed.size, 'bodies' => changed, 'findings' => findings }
    end

    # Every body in the model: what it is, where it stands, what the check
    # said, which variant is drawn and which papers go with it.
    def bodies(su = Sketchup.active_model)
      all_bodies(su).map do |i|
        pid = i.get_attribute(BODY_DICT, 'HOST_PID')
        host = entity_by_pid(su, pid)
        model = i.get_attribute(BODY_DICT, 'MODEL')
        { 'model' => model, 'installation' => i.get_attribute(BODY_DICT, 'INSTALLATION'),
          'mode' => i.get_attribute(BODY_DICT, 'BODY_MODE'), 'detail' => body_detail_shown(i.get_attribute(BODY_DICT, 'BODY_MODE'), i.get_attribute(BODY_DICT, 'BODY_DETAIL')),
          'documents' => documents(model),
          'host_pid' => pid, 'host' => host ? (host.name.to_s.empty? ? host.definition.name : host.name) : nil,
          'host_slots' => i.get_attribute(BODY_DICT, 'HOST_SLOTS'),
          'host_found' => !host.nil?, 'check' => i.get_attribute(BODY_DICT, 'CHECK'),
          'mismatch' => i.get_attribute(BODY_DICT, 'MISMATCH'), 'source' => i.get_attribute(BODY_DICT, 'BODY_SOURCE'),
          'body_pid' => i.persistent_id }
      end
    end

    # ------------------------------------------------------------- helpers

    # A5.2: a body erased BY HAND leaves its tree behind exactly as a replaced
    # one did, and nothing in this module runs after a person's Delete. This is
    # the same purge on its own: one operation, one undo, probe-safe. It
    # removes only what purge_brought! would - never a foreign definition.
    def purge_bodies
      su = Sketchup.active_model
      findings = []
      su.start_operation('Appliance bodies: remove unused', true)
      begin
        got = purge_brought!(su, findings)
        su.commit_operation
      rescue StandardError => e
        su.abort_operation
        return refuse(findings, "failed: #{e.class}: #{e.message}")
      end
      { 'ok' => !got.nil?, 'removed' => got, 'findings' => findings }
    end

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

    def all_bodies(su)
      out = []
      su.definitions.each { |d| d.instances.each { |i| out << i if body?(i) } }
      out
    end

    # One body per niche. A column holds one per OPENING: two ovens in
    # CR7744's two openings are two bodies on one host, and a combination oven
    # across both conflicts with either. slots nil = the whole host.
    def body_on(su, pid, slots = nil)
      all_bodies(su).find do |i|
        next false unless i.get_attribute(BODY_DICT, 'HOST_PID').to_i == pid.to_i

        have = i.get_attribute(BODY_DICT, 'HOST_SLOTS').to_s.split(',')
        slots.nil? || have.empty? || !(have & slots).empty?
      end
    end

    def stored_params(b)
      raw = b.get_attribute(BODY_DICT, 'PARAMS').to_s
      raw.empty? ? {} : JSON.parse(raw)
    rescue JSON::ParserError
      {}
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
    # What is DECIDED about those numbers is in lib/appliances.rb (unit_box,
    # pick_column_aperture, wall_plane, carcass_depth_words).
    def measure_host(host, params = {})
      unless host.is_a?(Sketchup::ComponentInstance) && host.valid?
        return { 'error' => 'the host is not a component instance in this model' }
      end

      klass = engine_attr(host, 'object_class').to_s
      code = engine_attr(host, 'code').to_s
      if code.start_with?('UCON-CUSTOM-HOOD') || host.name.to_s.start_with?('UCON-CUSTOM-HOOD')
        return measure_hood(host)
      end
      return measure_niche(host) if %w[appliance appliance_front].include?(klass)

      parts = part_boxes(host)
      return measure_column(host, parts, params) unless column_slots(parts).empty?
      return measure_worktop_host(host, parts, params) unless klass.empty?

      { 'error' => "#{host.name} is not an engine object (no CabinetEngine object_class) - " \
                   'a body stands in an engine niche, in a column with an appliance opening, on an engine base unit ' \
                   'or in UCON-CUSTOM-HOOD' }
    end

    # The top-level groups of a unit's definition, as boxes in the unit frame.
    # Group#bounds is in the parent's frame, which here IS the unit frame.
    def part_boxes(host)
      host.definition.entities.select { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }.map do |g|
        b = g.bounds
        { 'name' => g.respond_to?(:name) && !g.name.to_s.empty? ? g.name.to_s : g.definition.name.to_s,
          'x0' => mmv(b.min.x), 'x1' => mmv(b.max.x), 'y0' => mmv(b.min.y), 'y1' => mmv(b.max.y),
          'z0' => mmv(b.min.z), 'z1' => mmv(b.max.z) }
      end
    end

    def host_label(host)
      n = host.name.to_s
      c = engine_attr(host, 'code').to_s
      n.empty? ? (c.empty? ? host.definition.name : c) : n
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
      findings = carcass_depth_words(niche.name.to_s, box['y1'] - box['y0'])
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

    # A COLUMN WITH AN APPLIANCE OPENING (probe 1020: CR7744, CR7757 refused
    # with "no worktop over it" - the column is class `cabinet` and fell into
    # the base-unit branch). The opening is the engine's APPLIANCE_OPENING
    # group on the fronts plane; its CabinetEngine width_mm / height_mm are
    # read beside the geometry and a disagreement is reported, not resolved.
    def measure_column(host, parts, params)
      name = host_label(host)
      slots = column_slots(parts)
      ap = pick_column_aperture(name, slots, opening: params['opening'])
      return { 'error' => ap['error'] } if ap['error']

      findings = []
      groups = host.definition.entities.grep(Sketchup::Group).select { |g| ap['slots'].include?(g.name.to_s) }
      groups.each do |g|
        bx = parts.find { |p| p['name'] == g.name.to_s }
        { 'height_mm' => bx['z1'] - bx['z0'], 'width_mm' => bx['x1'] - bx['x0'] }.each do |k, v|
          said = g.get_attribute(ENGINE_DICT, k)
          next if said.nil? || (said.to_f - v).abs <= 1

          findings << format('%s %s: drawn %g, its CabinetEngine %s says %g', name, g.name, v, k, said.to_f)
        end
      end
      ub = unit_box(parts)
      return { 'error' => "#{name}: #{ub['error']}" } if ub['error']

      carcass = ub['carcass'] || ub
      depth = carcass['y1'] - carcass['y0']
      findings.concat(carcass_depth_words(name, depth))
      oz = mmv(host.transformation.origin.z)
      findings << format('%s: opening %s, %g x %g, z %g..%g in the column', name, ap['slots'].join(' + '),
                         ap['x1'] - ap['x0'], ap['z1'] - ap['z0'], ap['z0'], ap['z1'])
      { 'kind' => 'column_opening', 'host' => host, 'frame' => host.transformation, 'pid' => host.persistent_id,
        'name' => name, 'findings' => findings, 'slots' => ap['slots'],
        'x_center' => (ap['x0'] + ap['x1']) / 2.0, 'fronts_y' => ap['y0'], 'carcass_front_y' => carcass['y0'],
        'floor_z' => -oz, 'niche_bottom_z' => ap['z0'],
        'fit_host' => { 'kind' => 'column_opening', 'width_mm' => ap['x1'] - ap['x0'], 'height_mm' => ap['z1'] - ap['z0'],
                        'depth_mm' => depth, 'bottom_mm' => ap['z0'] + oz } }
    end

    # A base unit under a worktop. Its box is CARCASS + FRONT + PLINTH, never
    # the definition bounds (SYM_* symbols, probe 1020). The worktop is looked
    # for over the unit, also inside top-level groups (LA draws it inside
    # "LA KITCHEN (drawn)"); a stated countertop_mm / worktop_front_mm wins and
    # a disagreement with what was found is reported.
    def measure_worktop_host(host, parts, params)
      name = host_label(host)
      ub = unit_box(parts)
      return { 'error' => "#{name}: #{ub['error']}" } if ub['error']

      findings = []
      dbx = local_box(host)
      if dbx['y0'] < ub['y0'] - 1 || dbx['y1'] > ub['y1'] + 1
        findings << format('%s: definition bounds y %g..%g, the cabinet (%s) y %g..%g - the difference is %s, not cabinet',
                           name, dbx['y0'], dbx['y1'], ub['from'].join(', '), ub['y0'], ub['y1'],
                           ub['ignored'].empty? ? 'other groups' : ub['ignored'].join(', '))
      end
      carcass = ub['carcass'] || ub
      oz = mmv(host.transformation.origin.z)
      inv = host.transformation.inverse
      top = worktop_over(host)
      wt_z = wt_front = nil
      if top
        pts = (0..7).map { |k| top.bounds.corner(k).transform(inv) }
        wt_z = mmv(pts.map(&:z).max)
        wt_front = mmv(pts.map(&:y).min)
        findings << format('%s: worktop found (%s), top %g above the floor, front edge at y %g', name,
                           top.name.to_s.empty? ? top.layer.name : top.name, wt_z + oz, wt_front)
      end
      if params['countertop_mm']
        stated = params['countertop_mm'].to_f - oz
        if wt_z && (stated - wt_z).abs > 1
          findings << format('%s: countertop STATED %g, the worktop found is at %g - the stated number is used',
                             name, params['countertop_mm'], wt_z + oz)
        end
        wt_z = stated
      end
      if params['worktop_front_mm']
        wt_front = params['worktop_front_mm'].to_f
        findings << "#{name}: worktop front edge STATED at y #{wt_front} in the unit frame"
      end
      unless wt_z
        return { 'error' => "#{name}: no worktop found over it (not beside it, not inside a top-level group), and no " \
                            'countertop_mm stated - state the countertop height from the floor. Nothing is defaulted.' }
      end
      unless wt_front
        wt_front = ub['y0']
        findings << "#{name}: no worktop edge measured or stated - the worktop front is taken at the unit's front " \
                    "(y #{wt_front}, fronts included)"
      end
      wall = wall_plane(carcass['y1'], wall_y_mm: params['wall_y_mm'], wall_gap_mm: params['wall_gap_mm'])
      findings << "#{name}: #{wall['how']}"
      depth = carcass['y1'] - carcass['y0']
      findings.concat(carcass_depth_words(name, depth))
      w = engine_attr(host, 'width_mm') || (carcass['x1'] - carcass['x0'])
      { 'kind' => 'worktop', 'host' => host, 'frame' => host.transformation, 'pid' => host.persistent_id,
        'name' => name, 'findings' => findings,
        'x_center' => (carcass['x0'] + carcass['x1']) / 2.0, 'worktop_z' => wt_z, 'worktop_front_y' => wt_front,
        'cabinet_back_y' => carcass['y1'], 'wall_y' => wall['y'],
        'fit_host' => { 'kind' => 'worktop', 'width_mm' => w.to_f, 'depth_mm' => depth } }
    end

    WORKTOP_NAME = /worktop|countertop|counter top|benchtop/i.freeze

    # Over the unit's centre, its bottom no lower than the unit's top - 5. Looked
    # for among the unit's siblings and, two levels down, inside the model's
    # top-level groups: by CabinetEngine class, or by name or tag.
    def worktop_over(host)
      c = host.bounds.center
      zmin = host.bounds.max.z - 5.mm
      hits = []
      visit = lambda do |ents, tr, depth|
        ents.each do |e|
          next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
          next if e == host

          klass = engine_attr(e, 'object_class').to_s
          named = klass == 'worktop' || e.name.to_s =~ WORKTOP_NAME || e.layer.name =~ WORKTOP_NAME ||
                  (e.respond_to?(:definition) && e.definition.name.to_s =~ WORKTOP_NAME)
          bb = Geom::BoundingBox.new
          (0..7).each { |k| bb.add(e.bounds.corner(k).transform(tr)) }
          if named && bb.min.x <= c.x && c.x <= bb.max.x && bb.min.y <= c.y && c.y <= bb.max.y && bb.min.z >= zmin
            hits << [e, bb]
          elsif depth.positive? && klass.empty?
            visit.call(e.definition.entities, tr * e.transformation, depth - 1)
          end
        end
      end
      top_tr = host.parent.is_a?(Sketchup::Model) ? Geom::Transformation.new : nil
      visit.call(parent_entities(host), Geom::Transformation.new, 0)
      visit.call(host.model.entities, Geom::Transformation.new, 2) if top_tr && hits.empty?
      best = hits.min_by { |_, bb| bb.min.z }
      best && WorktopHit.new(best[0], best[1])
    end

    # A found worktop, with its bounds in the MODEL frame (a nested one's own
    # #bounds would be in its parent group's frame).
    WorktopHit = Struct.new(:entity, :bounds) do
      def name; entity.name; end
      def layer; entity.layer; end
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

    # One definition per model + installation + variant (+ material choice for
    # a vendor file), so two identical machines are two instances of one
    # component and switching back to a mode reuses what was loaded.
    def def_name(model_no, inst, mode = 'planning', keep = true, detail = 'original')
      tail = if mode == 'vendor'
               (detail == 'light' ? '_vendor_light' : '_vendor') + (keep ? '' : '_remapped')
             else
               '_planning'
             end
      "UCON_BODY_#{model_no.gsub(/[^A-Za-z0-9]/, '_')}_#{inst}#{tail}"
    end

    def body_definition(su, rec, inst, mode, keep, findings, choice = nil)
      name = def_name(rec['model'], inst, mode, keep, choice && choice['detail'])
      existing = su.definitions[name]
      return [existing, existing.get_attribute(BODY_DICT, 'FRAME')] if existing

      if mode == 'vendor'
        vendor_definition(su, rec, name, keep, findings, choice)
      else
        parametric_definition(su, rec, inst, name)
      end
    end

    def parametric_definition(su, rec, inst, name)
      defn = su.definitions.add(name)
      body_parts(rec['model'], inst).each { |p| draw_part(su, defn.entities, p) }
      frame = ['w', rec['body']['envelope']['w'], 'd', rec['body']['envelope']['d'], 'z0', 0]
      defn.set_attribute(BODY_DICT, 'FRAME', frame)
      [defn, frame]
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

    # Faces in a definition, counted through nested components once per
    # definition and multiplied by their instances - what SketchUp draws.
    def face_count(defn, memo = {})
      return memo[defn] if memo.key?(defn)

      n = 0
      defn.entities.each do |e|
        case e
        when Sketchup::Face then n += 1
        when Sketchup::Group, Sketchup::ComponentInstance then n += face_count(e.definition, memo)
        end
      end
      memo[defn] = n
    end

    HEAVY_FACES = 50_000

    # The vendor body is wrapped: an outer definition whose frame is the body
    # frame (x from the left, y from the front, z from the bottom of the
    # bounding box), holding the TradeCAD definition moved into it.
    # keep: true leaves the manufacturer's materials (A2, Andriy: the machine
    # as the vendor drew it); false remaps to APPLIANCE_* by brightness and
    # removes the imported materials and textures - the GLB path.
    # A3: choice (vendor_file_choice) says WHICH file - the light copy or the
    # original - and the remap is done on a copy of the tree of its own, so a
    # kept body of the same model is never repainted by a remapped one.
    def vendor_definition(su, rec, name, keep, findings, choice = nil)
      v = body_view(rec['model'], 'vendor')
      choice ||= vendor_file_choice(rec['model'])
      findings << choice['why'] if choice['why']
      rel = choice['file'] || v['file']
      path = File.join(REPO_ROOT, rel)
      unless File.file?(path)
        findings << "#{rec['model']}: vendor file missing on this machine - #{rel} (sources/ is not in git)"
        return [nil, nil]
      end
      before = su.materials.map(&:name)
      vdef = load_vendor_file(su, path, findings)
      return [nil, nil] unless vdef

      faces = face_count(vdef)
      findings << format('%s vendor body (%s, %s): %d faces, %s', rec['model'], choice['detail'] || 'original', rel, faces,
                         keep ? 'manufacturer materials kept' : 'remapped to APPLIANCE_* (textures removed)')
      if faces > HEAVY_FACES
        findings << "#{rec['model']}: the vendor file is heavy (#{faces} faces > #{HEAVY_FACES}) - a simplified copy " \
                    'is proposed, NOT made: say so and it will be a separate task'
      end
      vb = vdef.bounds
      turn = front_turn_deg(v['front']) || 0
      rot = turn.zero? ? Geom::Transformation.new : Geom::Transformation.rotation(ORIGIN, Z_AXIS, turn.degrees)
      rb = Geom::BoundingBox.new
      (0..7).each { |k| rb.add(vb.corner(k).transform(rot)) }
      shift = Geom::Transformation.translation(Geom::Vector3d.new(-rb.min.x, -rb.min.y, -rb.min.z))
      outer = su.definitions.add(name)
      inner = outer.entities.add_instance(vdef, shift * rot)
      unless keep
        inner = remap_copy(su, outer, inner, shift * rot)
        remap_vendor!(su, inner.definition, v['materials'] || {}, before)
      end
      w = mmv(rb.width)
      d = mmv(rb.height)
      h = mmv(rb.depth)
      env = v['envelope']
      { 'w' => w, 'd' => d, 'h' => h }.each do |k, val|
        next unless env[k]

        if (val - env[k].to_f).abs > 15
          # A5.4: the cause where the catalogue names one (vendor.file_vs_print), the
          # A2 warning where it does not - the line is printed either way.
          findings << vendor_dims_words(rec['model'], k, val, env[k], env['source'])
        end
      end
      # where the vendor origin sits in the body frame: the worktop plane of a
      # cooktop whose file is drawn from it (vendor anchor z_from skp_origin)
      z0 = mmv(-rb.min.z)
      frame = ['w', w, 'd', d, 'z0', z0]
      outer.set_attribute(BODY_DICT, 'FRAME', frame)
      outer.set_attribute(BODY_DICT, 'FACES', faces)
      outer.set_attribute(BODY_DICT, 'DETAIL', choice['detail'] || 'original')
      [outer, frame]
    end

    # The remapped body's tree, made its own (the same forced copy as
    # prepare_vendor's unique_copy): a second instance forces make_unique to
    # copy, then every nested definition shared with the kept file is copied.
    def remap_copy(su, outer, inner, tr)
      twin = outer.entities.add_instance(inner.definition, tr)
      inner.make_unique
      twin.erase!
      uniq_nested!(inner.definition, {})
      remember_brought!(su, 'BROUGHT_DEFINITIONS', defs_in(inner.definition).map(&:name))
      mark_brought!(su, defs_in(inner.definition).map(&:name))
      inner
    end

    MODEL_DICT = 'UCON_APPLIANCE_MODEL'

    # LOAD A MANUFACTURER'S FILE: a .skp by definitions.load; a converted .dwg /
    # .dae / .ifc (A3 decision 3) by model.import, whose new top definition is
    # taken and any instance the importer placed is erased - the body is drawn
    # by draw_body like any other. What the load brought (definitions,
    # materials) is written in the model's own dictionary, so a later purge
    # removes only those (spec §2).
    def load_vendor_file(su, path, findings)
      defs0 = su.definitions.map(&:name)
      mats0 = su.materials.map(&:name)
      vdef = nil
      if File.extname(path).downcase == '.skp'
        vdef = su.definitions.load(path)
      else
        top0 = su.entities.to_a
        ok = su.import(path, false)
        su.select_tool(nil)
        fresh = su.definitions.reject { |d| defs0.include?(d.name) || d.image? }
        nested = fresh.flat_map { |d| d.entities.select { |e| e.respond_to?(:definition) }.map(&:definition) }
        vdef = (fresh - nested).max_by { |d| d.entities.size }
        placed = su.entities.to_a - top0
        su.entities.erase_entities(placed.select { |e| e.respond_to?(:definition) && e.definition == vdef }) unless placed.empty?
        findings << "#{File.basename(path)}: imported (#{File.extname(path)}), ok=#{ok.inspect}, #{fresh.size} new definitions, " \
                    "#{vdef ? vdef.name : 'none'} taken as the body - CHECK in the probe (import was not run by the session that wrote this)"
      end
      if vdef
        new_defs = su.definitions.map(&:name) - defs0
        new_mats = su.materials.map(&:name) - mats0
        remember_brought!(su, 'BROUGHT_DEFINITIONS', new_defs)
        remember_brought!(su, 'BROUGHT_MATERIALS', new_mats)
        mark_brought!(su, new_defs, new_mats)
      end
      vdef
    end

    # A5.2: the mark on the thing itself, beside the model's list. Only names
    # that were NOT in the model before the load reach here.
    BROUGHT_MARK = 'ucon_appliances'

    def mark_brought!(su, def_names, mat_names = [])
      def_names.each { |n| (d = su.definitions[n]) && d.set_attribute(BODY_DICT, 'BROUGHT_BY', BROUGHT_MARK) }
      mat_names.each { |n| (m = su.materials[n]) && m.set_attribute(BODY_DICT, 'BROUGHT_BY', BROUGHT_MARK) }
    end

    def remember_brought!(su, key, names)
      return if names.empty?

      have = JSON.parse(su.get_attribute(MODEL_DICT, key) || '[]')
      su.set_attribute(MODEL_DICT, key, JSON.generate((have + names).uniq))
    rescue JSON::ParserError
      su.set_attribute(MODEL_DICT, key, JSON.generate(names.uniq))
    end

    # Spec §2: after a redraw, nothing of the old bodies stays behind - but only
    # what this module brought. A5.2: the WHOLE tree of a replaced body, not its
    # top definition (probe 1030: 219 definitions, 100 522 faces left behind).
    # The decision is purge_plan in lib/appliances.rb; this reads the model into
    # it and removes what it returns. What the module brought is known three
    # ways: the UCON_BODY_ name, the model's BROUGHT_DEFINITIONS list, and (A5)
    # the BROUGHT_BY mark written on each definition and material at load - the
    # mark travels with the definition when the list does not (a copied
    # component, an old list). A definition that was in the model before the
    # load is never in the diff, so never marked: a manufacturer file that
    # reuses a definition the user already has does not make it ours.
    # Definitions the module brought before 0.9.0 carry neither list nor mark
    # and are NOT removed - never guessed (probe 1031 cleaned LA v0.39 by hand).
    def purge_brought!(su, findings)
      brought = JSON.parse(su.get_attribute(MODEL_DICT, 'BROUGHT_DEFINITIONS') || '[]')
      by_name = {}
      tree = {}
      owned = []
      su.definitions.each do |d|
        next if d.image?

        by_name[d.name] = d
        tree[d.name] = d.entities.select { |e| e.is_a?(Sketchup::ComponentInstance) || e.is_a?(Sketchup::Group) }
                        .map { |e| e.definition.name }
        mine = d.name.start_with?('UCON_BODY_') || brought.include?(d.name) || d.get_attribute(BODY_DICT, 'BROUGHT_BY') == BROUGHT_MARK
        owned << d.name if mine
      end
      roots = su.entities.select { |e| e.is_a?(Sketchup::ComponentInstance) || e.is_a?(Sketchup::Group) }
                .map { |e| e.definition.name }
      plan = purge_plan(tree, roots, owned)
      unused_foreign = purge_plan(tree, roots, tree.keys - owned).size
      gone_defs = 0
      faces = 0
      plan.each do |n|
        d = by_name[n]
        next unless d && d.valid?

        f = d.entities.grep(Sketchup::Face).size
        next unless su.definitions.remove(d)

        gone_defs += 1
        faces += f
      end
      left = su.definitions.map(&:name)
      su.set_attribute(MODEL_DICT, 'BROUGHT_DEFINITIONS', JSON.generate(brought & left))

      listed = JSON.parse(su.get_attribute(MODEL_DICT, 'BROUGHT_MATERIALS') || '[]')
      marked = su.materials.select { |m| m.get_attribute(BODY_DICT, 'BROUGHT_BY') == BROUGHT_MARK }.map(&:name)
      used = {}
      mark = ->(m) { used[m.name] = true if m }
      # every definition that is left - an unused foreign one too: a material
      # it holds is not ours to take from it
      ([su.entities] + su.definitions.map(&:entities)).each do |ents|
        ents.each do |e|
          next unless e.respond_to?(:material)

          mark.call(e.material)
          mark.call(e.back_material) if e.is_a?(Sketchup::Face)
        end
      end
      gone_mats = 0
      purge_materials_plan((listed + marked) & su.materials.map(&:name), used.keys).each do |n|
        m = su.materials[n]
        next unless m

        su.materials.remove(m)
        gone_mats += 1
      end
      su.set_attribute(MODEL_DICT, 'BROUGHT_MATERIALS', JSON.generate(listed & su.materials.map(&:name)))
      findings << purge_words(gone_defs, faces, gone_mats, kept_foreign: unused_foreign)
      { 'definitions' => gone_defs, 'faces' => faces, 'materials' => gone_mats }
    rescue JSON::ParserError => e
      findings << "appliance bodies: purge skipped - the model's #{MODEL_DICT} list is not JSON (#{e.message})"
      nil
    end

    def draw_body(su, h, rec, inst, fit, force, findings, mode: 'planning', keep: true, params: {}, detail: nil)
      choice = mode == 'vendor' ? vendor_file_choice(rec['model'], detail) : nil
      defn, frame = body_definition(su, rec, inst, mode, keep, findings, choice)
      if defn.nil? && mode == 'vendor'
        findings << "#{rec['model']}: drawn as the planning box instead"
        mode = 'planning'
        defn, frame = body_definition(su, rec, inst, mode, keep, findings)
      end
      return nil unless defn

      ox, oy, oz = body_origin(h, rec['model'], inst, frame, mode: mode,
                               backsplash_mm: params['backsplash_mm'], adhesive_mm: params['adhesive_mm'])
      findings.concat(overhang_words(rec['model'], h, oy)) if h['kind'] == 'worktop'
      local = Geom::Transformation.translation(Geom::Vector3d.new(ox.mm, oy.mm, oz.mm))
      body = parent_entities(h['host']).add_instance(defn, h['frame'] * local)
      body.name = "Body #{rec['model']} — #{rec['product_name']}"
      body.layer = su.layers[BODY_TAG] || su.layers.add(BODY_TAG)

      # §4: the remainder over a TALL housing, against the run top the front
      # reaches. An oven or a coffee machine sits mid-height in a cabinet, and
      # "run top minus its opening" would be a number with no meaning.
      tall = h['kind'] == 'niche' && rec['install_class'] == 'tall_opening'
      vd = tall ? void(h['run_top_mm'], rec['model'], inst) : { 'applies' => false }
      check = if fit['fits'] then 'fits'
              elsif force then 'forced'
              else 'not_checked'
              end
      view = body_view(rec['model'], mode)
      an = body_anchor(rec['model'], inst, mode: mode)
      notes = ["APPLIANCE BODY - #{rec['brand']} #{rec['model']}, the machine, not the opening. Never an order line."]
      notes << "FORCED into a host it does not fit: #{fit_words(fit).join('; ')}" if check == 'forced'
      notes << "Gaps: #{fit['gaps'].map { |g| format('%s %+g', g['axis'], g['delta_mm']) }.join(', ')}" unless fit['gaps'].to_a.empty?
      notes << "Cutout vs host (seam, reported, not blocking): #{fit['seam'].join('; ')}" unless fit['seam'].to_a.empty?
      notes << "Body: #{mode} (#{view['source']}), #{rec['body']['envelope']['source']}"
      notes << "Anchor: #{an['source']}"
      if mode == 'vendor' && view['source'] == 'vendor_rfa_converted'
        cv = view['conversion'] || {}
        notes << "geometry by the manufacturer, converted from RFA #{File.basename(view['converted_from'].to_s)} " \
                 "(by #{cv['by'] || 'not recorded'}, #{cv['date'] || 'date not recorded'}, #{cv['tool'] || 'tool not recorded'}); front #{view['front_status']}"
      end
      if mode == 'vendor' && view['source'] == 'community'
        c = view['community'] || {}
        notes << "COMMUNITY MODEL, NOT THE MANUFACTURER'S FILE - #{c['from']}: \"#{c['component']}\" " \
                 "(chosen by #{c['chosen_by']}, #{c['chosen_on']}; author #{c['author'] || 'not recorded'})"
        # A5.4 (probe 1030): the words were only in the instance's NOTES, which
        # Entity Info does not show; the definition's description is what it shows.
        desc = community_description(rec['model'])
        defn.description = desc if desc && defn.description.to_s != desc
        if view['for_installation'] && view['for_installation'] != inst
          findings << "#{rec['model']}: the community model carries the #{view['for_installation']} frame, the installation is #{inst} - drawn as it is"
        end
      end
      body_detail = mode == 'vendor' ? defn.get_attribute(BODY_DICT, 'DETAIL') || 'original' : nil
      notes << "Detail: #{body_detail} (#{body_detail == 'light' ? 'the light copy made by prepare_vendor' : 'the manufacturer file as published'})" if body_detail
      {
        'ROLE' => 'appliance_body', 'MODEL' => rec['model'], 'BRAND' => rec['brand'], 'TYPE' => rec['type'],
        'PRODUCT' => rec['product_name'], 'INSTALLATION' => inst,
        'HOST_PID' => h['pid'], 'HOST_KIND' => h['kind'], 'HOST_NAME' => h['name'],
        'HOST_SLOTS' => h['slots'] ? h['slots'].join(',') : nil,
        'BODY_MODE' => mode, 'BODY_SOURCE' => view['source'], 'BODY_FILE' => view['file'], 'BODY_DETAIL' => body_detail,
        'BODY_LIGHT_FILE' => body_detail == 'light' && choice ? choice['file'] : nil,
        'VENDOR_MATERIALS' => mode == 'vendor' ? (keep ? 'kept' : 'remapped') : nil,
        'PARAMS' => params.empty? ? nil : JSON.generate(params),
        'CHECK' => check, 'MISMATCH' => fit_words(fit).join(' | '),
        'VOID_H_MM' => vd['applies'] ? vd['h'] : nil, 'VOID_FILL' => vd['applies'] ? vd['fill'].join(' | ') : nil,
        'SOURCE' => rec['body']['envelope']['source'], 'STATUS' => 'PRELIMINARY - from the manufacturer design guide',
        'NOTES' => notes.join(' | ')
      }.each { |k, val| body.set_attribute(BODY_DICT, k, val) unless val.nil? }
      findings << "#{rec['model']}: #{check} (#{mode})"
      body
    end
  end
end

# A3: the light copy lives in its own file, and bodies.rb needs two of its
# helpers (uniq_nested!, defs_in) for a remapped body. `load`, not require: a
# probe reloads the package by loading lib/appliances.rb and bodies.rb, and a
# require would keep the old vendor_light.rb in a reloaded session.
load File.join(File.dirname(__FILE__), 'vendor_light.rb')
