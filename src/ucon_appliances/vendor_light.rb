# frozen_string_literal: true
#
# UCON Appliances — the light copy of a manufacturer's file (A3, 2026-11-28).
# The SketchUp layer of spec claude/spec-2026-11-28-appliances-a3-light-vendor-bodies.md.
#
# WHY A COPY, AND WHY ONCE. Probe 1021/1022r: a TradeCAD file is a triangle
# mesh with every edge hard - each flat face shows its fan of diagonals - and
# PCG366W alone is 41 518 faces. Andriy decided (1) the diagonals go: edges
# smoothed, (2) the machines get lighter. Doing that at every insertion would
# redo the same work on the same file each time and make put_body slow; so it
# is done ONCE per model, here, and the result is a file of its own:
# <brand>/cad/_ucon_light/<MODEL>.skp. The original is never written.
#
# THE RULES ARE NOT HERE. What merges, what softens, what a texture becomes,
# when a copy is refused - all in lib/appliances.rb (merge_edge?, soft_edge?,
# average_rgb, color_groups, light_copy_problems), where the suite sees them.
# This file only walks the geometry and asks.
#
# THE USER'S MODEL IS LEFT AS IT WAS. Everything happens inside one operation
# that is ABORTED at the end, after the copy is saved: the load, the working
# copies, the new materials all go back. The definition count before and after
# is printed so a probe can see that the abort really undid the load.
#
# NO DECIMATION (spec, "Не входит"). No vertex moves. If a model is still heavy
# after merging, the report says so and proposes the next step.

require 'sketchup.rb'
require 'json'
require 'fileutils'
require File.join(File.dirname(__FILE__), 'lib', 'appliances')

module UCON
  module Appliances
    module_function

    # prepare_vendor('PCG366W') or prepare_vendor (every model with a vendor
    # body, converted files included). Probe-safe: no dialog, a Hash back.
    #   { 'ok', 'models' => [{ 'model', 'ok', 'before', 'after', 'light_file', 'findings' }], 'findings' }
    #   erase_deg (A6): edges are ERASED only below it (rules.json vendor_light.erase_deg,
    #   0.02); pass another to find the working number from a probe without editing code.
    def prepare_vendor(model_no = nil, keep_textures: false, soft_deg: nil, coplanar_deg: nil, erase_deg: nil)
      self.vendor_root = REPO_ROOT
      list = model_no ? [model_no.to_s] : all.map { |a| a['model'] }.select { |m| vendor_spec(m) }
      rows = list.map do |m|
        prepare_one(m, keep_textures: keep_textures, soft_deg: soft_deg, coplanar_deg: coplanar_deg, erase_deg: erase_deg)
      rescue StandardError => e
        { 'model' => m, 'ok' => false, 'findings' => ["#{m}: failed: #{e.class}: #{e.message}"] }
      end
      { 'ok' => rows.all? { |r| r['ok'] }, 'models' => rows, 'findings' => rows.flat_map { |r| r['findings'] } }
    end

    def prepare_one(model_no, keep_textures: false, soft_deg: nil, coplanar_deg: nil, erase_deg: nil)
      su = Sketchup.active_model
      findings = []
      v = vendor_spec(model_no)
      return { 'model' => model_no, 'ok' => false, 'findings' => ["#{model_no}: no manufacturer 3D to prepare"] } unless v

      src = File.join(REPO_ROOT, v['file'])
      unless File.file?(src)
        return { 'model' => model_no, 'ok' => false,
                 'findings' => ["#{model_no}: manufacturer file missing on this machine - #{v['file']}"] }
      end
      rel = light_file(model_no)
      dst = File.join(REPO_ROOT, rel)
      defs_before = su.definitions.size
      mats_before = su.materials.size
      row = { 'model' => model_no, 'light_file' => rel, 'ok' => false }
      su.start_operation("Prepare light copy #{model_no}", true)
      begin
        vdef = load_vendor_file(su, src, findings)
        raise 'the manufacturer file loaded no definition' unless vdef

        before = mesh_stats(vdef)
        before['bytes'] = File.size(src)
        # A4: the safe merge first, on a copy of its own; if any edge could
        # not be put back, or the merged copy fails bounds / area, that copy
        # is dropped and a fresh one made with NO edge erased (smooth_only).
        work = unique_copy(su, vdef)
        tree = defs_in(work)
        merge = new_merge_stat
        tree.each { |d| merge_coplanar_safe!(d, coplanar_deg, merge, erase_deg: erase_deg) }
        tried = merge['broken'].zero? ? light_copy_problems(model_no, before, mesh_stats(work)) : []
        mode = light_mode(merge['broken'], tried)
        if mode == 'smooth_only'
          findings.concat(tried.map { |t| "#{t} (merged attempt, discarded)" })
          work = unique_copy(su, vdef)
          tree = defs_in(work)
        end
        tree.each { |d| merge['hidden'] += hide_coplanar!(d, coplanar_deg) }
        merged = mode == 'merged' ? merge['erased'] : 0
        softened = 0
        tree.each { |d| softened += soften!(d, soft_deg) }
        tex = keep_textures ? { 'replaced' => 0, 'merged' => 0, 'how' => [] } : flatten_textures!(su, model_no, tree)
        removed = drop_empty!(work)
        after = mesh_stats(work)
        probs = light_copy_problems(model_no, before, after)
        if probs.empty?
          FileUtils.mkdir_p(File.dirname(dst))
          work.save_as(dst)
          after['bytes'] = File.size(dst)
          row['ok'] = true
        else
          after['bytes'] = nil
          findings.concat(probs)
          findings << "#{model_no}: light copy NOT saved - the original stays in use"
        end
        findings << light_mode_words(model_no, mode, merge)
        row['mode'] = mode
        row['merge'] = merge
        findings.concat(light_report_words(model_no, before, after))
        findings << format('%s: %d edges between coplanar faces erased, %d edges smoothed (< %g deg), %d textures as colour ' \
                           '(%d materials merged), %d empty groups removed%s', model_no, merged, softened,
                           (soft_deg || light_rules['soft_deg'] || 20).to_f, tex['replaced'], tex['merged'], removed,
                           keep_textures ? ', textures KEPT (keep_textures: true)' : '')
        findings.concat(tex['how'])
        row['before'] = before
        row['after'] = after
        row['params'] = { 'soft_deg' => soft_deg || light_rules['soft_deg'], 'coplanar_deg' => coplanar_deg || light_rules['coplanar_deg'],
                          'erase_deg' => erase_tol_deg(erase_deg), 'keep_textures' => keep_textures }
        if row['ok']
          File.write(dst.sub(/\.skp\z/, '.json'),
                     JSON.pretty_generate(row.merge('source_file' => v['file'], 'source' => v['source'],
                                                    'prepared' => Time.now.strftime('%Y-%m-%d %H:%M'),
                                                    'sketchup' => Sketchup.version, 'appliances' => VERSION,
                                                    'light_rules_version' => light_rules['version'])))
        end
      ensure
        su.abort_operation
      end
      findings << format('%s: model definitions %d -> %d, materials %d -> %d after the abort (equal = the model is as it was)',
                         model_no, defs_before, su.definitions.size, mats_before, su.materials.size)
      row.merge('findings' => findings)
    end

    # A working copy whose WHOLE TREE is its own: the outer definition and every
    # nested one. make_unique copies only when a definition has more than one
    # instance, and a freshly loaded file - or the file the A2 bodies already
    # use - would otherwise be edited in place. So a second instance is added
    # first, which forces the copy, then removed. Returns the copy's definition.
    def unique_copy(su, vdef)
      host = su.definitions.add('UCON_PREP_TMP')
      a = host.entities.add_instance(vdef, Geom::Transformation.new)
      b = host.entities.add_instance(vdef, Geom::Transformation.new)
      a.make_unique
      b.erase!
      uniq_nested!(a.definition, {})
      a.definition
    end

    def uniq_nested!(defn, seen)
      return if seen[defn]

      seen[defn] = true
      defn.entities.to_a.each do |e|
        next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)

        e.make_unique if e.definition.instances.size > 1
        uniq_nested!(e.definition, seen)
      end
    end

    def defs_in(defn, out = [])
      return out if out.include?(defn)

      out << defn
      defn.entities.each do |e|
        defs_in(e.definition, out) if e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
      end
      out
    end

    def normal_a(face)
      n = face.normal
      [n.x, n.y, n.z]
    end

    def mat_key(face)
      [face.material && face.material.name, face.back_material && face.back_material.name]
    end

    # Step 1 (A4). A3 erased every coplanar edge in one call and probe 1028
    # found holes in all four copies. Now: in rounds, a batch of edges no two
    # of which touch the same face (so each merge is alone), each one passing
    # safe_merge_edge? (the faces share only the edge's two ends). After the
    # batch is erased each merge is checked - one face where two were, with
    # their summed area (merge_healed?) - and a failed one is put back with
    # add_line between the old ends, which splits the face again; it is then
    # never tried again. An edge that cannot be put back (the faces are gone
    # or the split areas differ) counts as broken, and one broken edge sends
    # the whole model to smooth_only - the caller discards this copy.
    #
    # A5.3 (probe 1030r: unsafe 0 on all five, broken 1714 / 157 / 60 / 14 / 11,
    # TCM24PS erased 0): THE ALGORITHM IS UNCHANGED - this session could not
    # run SketchUp, and a rewrite on a guess is what A4 was. What is new is the
    # account: each failed merge is counted under its reason (merge_fail_reason),
    # each failed restore under its own (restore_fail_reason), with the angle
    # and the plane gap of the two faces (note_merge!), and `trace` - an Array,
    # passed only by the diagnostic probe tools/probes/a5_merge_diagnose.rb -
    # receives one row per failed merge with the faces before and after.
    # NOTE on the counts: the loop RETURNS after the first round with a broken
    # edge, so every number in a smooth_only report is that ONE round (stat
    # 'rounds' says which). "erased 0, broken 157" (TCM24PS) means: in round 1
    # not one merge of the batch healed - not that no edge in the model could.
    #
    # A6 (probe 1034r): the edge is ERASED only when merge_decision says :erase
    # - angle below erase_deg (0.02). An edge flat within coplanar_deg but not
    # within erase_deg is counted once in 'kept_angle' and left standing for
    # hide_coplanar!. The check of a merge looks through the first still-valid
    # other edge of each old face (probe_faces), not one fixed edge - A6.2.
    def merge_coplanar_safe!(defn, tol_deg, stat, trace = nil, erase_deg: nil)
      ents = defn.entities
      stat['erase_deg'] = erase_tol_deg(erase_deg)
      tol = light_rules['merge_area_tol_ratio']
      %w[why_not_healed why_not_put_back].each { |k| stat[k] ||= {} }
      never = {}
      key = ->(a, b) { [a, b].map { |p| p.to_a.map { |c| c.to_f.round(4) } }.sort }
      loop do
        used = {}
        batch = []
        ents.grep(Sketchup::Edge).each do |e|
          fs = e.faces
          next unless fs.size == 2
          next if used[fs[0]] || used[fs[1]]

          f1, f2 = fs
          ns = fs.map { |f| normal_a(f) }
          ms = fs.map { |f| mat_key(f) }
          act = merge_decision(ns, ms, erase_deg: erase_deg, coplanar_deg: tol_deg)
          next unless act

          s = e.start.position
          t = e.end.position
          next if never[key.call(s, t)]

          if act == :hide
            stat['kept_angle'] = stat['kept_angle'].to_i + 1
            never[key.call(s, t)] = true
            next
          end

          shared = (f1.vertices & f2.vertices).size
          unless safe_merge_edge?(ns, ms, shared_vertices: shared, same_face: f1 == f2, tol_deg: erase_tol_deg(erase_deg))
            stat['unsafe'] += 1
            never[key.call(s, t)] = true
            next
          end
          p1 = f1.edges - [e]
          p2 = f2.edges - [e]
          next if p1.empty? || p2.empty?

          used[f1] = used[f2] = true
          far = (f2.vertices - [e.start, e.end]).map { |v| v.position.to_a }
          row = { e: e, a1: f1.area, a2: f2.area, p1: p1, p2: p2, s: s, t: t,
                  deg: normal_angle_deg(normal_a(f1), normal_a(f2)), gap: plane_gap_mm(f1.plane, far) }
          row[:before] = [face_facts(f1), face_facts(f2)] if trace
          batch << row
        end
        break if batch.empty?

        stat['rounds'] = stat['rounds'].to_i + 1
        ents.erase_entities(batch.map { |b| b[:e] })
        batch.each do |b|
          side = ->(es) { es.map { |pe| pe.valid? ? pe.faces : nil } }
          s1 = side.call(b[:p1])
          s2 = side.call(b[:p2])
          alive, got = probe_faces(s1, s2)
          stat['probe_fallback'] = stat['probe_fallback'].to_i + 1 if alive && (s1.first.nil? || s2.first.nil?)
          why = merge_fail_reason(b[:a1], b[:a2], got.map(&:area), probes_valid: alive, tol_ratio: tol)
          note_merge!(stat, why, b[:deg], b[:gap])
          if why.nil?
            stat['erased'] += 1
            next
          end
          never[key.call(b[:s], b[:t])] = true
          after = got.map { |f| face_facts(f) } if trace
          back = restore_edge!(ents, b, tol)
          if back[:why].nil?
            stat['restored'] += 1
          else
            stat['broken'] += 1
            stat['why_not_put_back'][back[:why]] = stat['why_not_put_back'][back[:why]].to_i + 1
          end
          next unless trace

          trace << { 'round' => stat['rounds'], 'from_mm' => b[:s].to_a.map { |c| (c * 25.4).round(3) },
                     'to_mm' => b[:t].to_a.map { |c| (c * 25.4).round(3) }, 'deg' => b[:deg].round(6),
                     'plane_gap_mm' => b[:gap].round(6), 'why_not_healed' => why, 'before' => b[:before],
                     'after' => after, 'probe_edges_valid' => alive, 'add_line' => back }
        end
        return stat unless stat['broken'].zero?
      end
      stat
    end

    # The facts of one face for the diagnostic trace: area mm2, normal, vertex
    # and loop counts (a loop count > 1 is a face with a hole).
    def face_facts(f)
      { 'area_mm2' => (f.area * 645.16).round(3), 'normal' => normal_a(f).map { |c| c.round(6) },
        'vertices' => f.vertices.size, 'loops' => f.loops.size }
    end

    # Put an erased edge back: a line between its old ends splits the healed
    # face again. Restored only when the two faces it now separates have the
    # two areas they had before (either order, same tolerance).
    # A5.3: returns { why: nil | RESTORE_FAIL_REASONS, faces:, areas_mm2: } -
    # the same test as A4's true / false, with the failure named.
    def restore_edge!(ents, b, tol)
      e = ents.add_line(b[:s], b[:t])
      n = e ? e.faces.size : nil
      areas = e ? e.faces.map(&:area) : []
      { why: restore_fail_reason(n, areas, b[:a1], b[:a2], tol_ratio: tol), faces: n,
        areas_mm2: areas.map { |a| (a * 645.16).round(3) } }
    rescue StandardError => ex
      { why: 'raised', faces: nil, areas_mm2: [], error: "#{ex.class}: #{ex.message}" }
    end

    # Every coplanar edge still standing (skipped as unsafe, put back, or all
    # of them in smooth_only) is soft + smooth + hidden: the geometry stays,
    # the diagonal goes (spec A4 §1).
    def hide_coplanar!(defn, tol_deg)
      n = 0
      defn.entities.grep(Sketchup::Edge).each do |e|
        fs = e.faces
        next unless merge_edge?(fs.map { |f| normal_a(f) }, fs.map { |f| mat_key(f) }, tol_deg: tol_deg)

        e.soft = true
        e.smooth = true
        e.hidden = true
        n += 1
      end
      n
    end

    # Step 2. Soft AND smooth: soft hides the line, smooth shades across it.
    def soften!(defn, thr_deg)
      n = 0
      defn.entities.grep(Sketchup::Edge).each do |e|
        next unless soft_edge?(e.faces.map { |f| normal_a(f) }, threshold_deg: thr_deg)

        e.soft = true
        e.smooth = true
        n += 1
      end
      n
    end

    # Step 3. Every material on the copy is replaced by a NEW one - the user's
    # model shares material names with whatever the A2 bodies loaded, and
    # editing those in place would repaint bodies that are not being prepared.
    # A texture's colour is sampled on a 64 x 64 grid (ImageRep#color_at_uv);
    # where that is not available, SketchUp's own average (Material#color of a
    # textured material) is used, and the line says which.
    def flatten_textures!(su, model_no, tree)
      used = {}
      tree.each do |d|
        d.entities.each do |e|
          mats = e.is_a?(Sketchup::Face) ? [e.material, e.back_material] : (e.respond_to?(:material) ? [e.material] : [])
          mats.compact.each { |m| used[m] = true }
        end
      end
      src = used.keys
      how = []
      rgb = src.map do |m|
        c = m.texture ? texture_rgb(m, how) : nil
        c || [m.color.red, m.color.green, m.color.blue]
      end
      groups = color_groups(rgb)
      tag = model_no.to_s.gsub(/[^A-Za-z0-9]/, '_')
      made = {}
      repl = {}
      src.each_with_index do |m, i|
        g = groups[i]
        made[g] ||= begin
          nm = su.materials.unique_name("UCON_L_#{tag}_#{made.size + 1}")
          nm2 = su.materials.add(nm)
          nm2.color = Sketchup::Color.new(*rgb[g])
          nm2.alpha = src[g].alpha
          nm2
        end
        repl[m] = made[g]
      end
      tree.each do |d|
        d.entities.each do |e|
          if e.is_a?(Sketchup::Face)
            e.material = repl[e.material] if e.material
            e.back_material = repl[e.back_material] if e.back_material
          elsif e.respond_to?(:material) && e.material
            e.material = repl[e.material]
          end
        end
      end
      { 'replaced' => src.count(&:texture), 'merged' => src.size - made.size, 'how' => how.uniq }
    end

    def texture_rgb(m, how)
      rep = m.texture.respond_to?(:image_rep) ? m.texture.image_rep : nil
      if rep && rep.respond_to?(:color_at_uv)
        px = []
        (0...64).each do |i|
          (0...64).each do |j|
            c = rep.color_at_uv((i + 0.5) / 64.0, (j + 0.5) / 64.0)
            px << [c.red, c.green, c.blue, c.alpha]
          end
        end
        got = average_rgb(px)
        return got if got
      end
      how << "#{m.name}: texture colour taken from SketchUp's own average (Material#color) - ImageRep sampling not available"
      [m.color.red, m.color.green, m.color.blue]
    end

    # Step 4. A group or component whose definition holds nothing is erased,
    # deepest first, until none is left.
    def drop_empty!(defn)
      n = 0
      loop do
        empties = defs_in(defn).flat_map do |d|
          d.entities.select do |e|
            (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && e.definition.entities.size.zero?
          end.map { |e| [d, e] }
        end
        break if empties.empty?

        empties.each { |d, e| d.entities.erase_entities([e]) if e.valid? }
        n += empties.size
      end
      n
    end

    # Counts weighted by instances, as SketchUp draws them; bounds in mm; area
    # in mm2 (what light_copy_problems compares).
    def mesh_stats(defn)
      memo = {}
      walk = lambda do |d|
        return memo[d] if memo[d]

        s = { 'faces' => 0, 'edges' => 0, 'soft_edges' => 0, 'area' => 0.0, 'mats' => {} }
        d.entities.each do |e|
          case e
          when Sketchup::Face
            s['faces'] += 1
            s['area'] += e.area
            [e.material, e.back_material].compact.each { |m| s['mats'][m.name] = !m.texture.nil? }
          when Sketchup::Edge
            s['edges'] += 1
            s['soft_edges'] += 1 if e.soft?
          when Sketchup::Group, Sketchup::ComponentInstance
            c = walk.call(e.definition)
            %w[faces edges soft_edges area].each { |k| s[k] += c[k] }
            s['mats'].merge!(c['mats'])
            s['mats'][e.material.name] = !e.material.texture.nil? if e.material
          end
        end
        memo[d] = s
      end
      s = walk.call(defn)
      b = defn.bounds
      { 'faces' => s['faces'], 'edges' => s['edges'], 'soft_edges' => s['soft_edges'],
        'materials' => s['mats'].size, 'textures' => s['mats'].values.count(true),
        'area' => (s['area'] * 645.16).round(0), # sq inch -> mm2
        'w' => b.width.to_mm.round(2), 'd' => b.height.to_mm.round(2), 'h' => b.depth.to_mm.round(2) }
    end
  end
end
