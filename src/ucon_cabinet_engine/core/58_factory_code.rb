# frozen_string_literal: true
#
# UCON Cabinet Engine — core/58_factory_code.rb
#
# A CODE THE FACTORY ISSUED AND THE BOOK DOES NOT PRINT ("elemento a disegno"),
# turned into a unit the generator can draw. Spec 2026-11-27 S5; the rule it
# implements is claude/decisions-2026-09-03-factory-assigned-codes.md - HER
# CODE, OUR DIMENSION, and the geometry comparison is not optional.
#
# PURE RUBY, NO SKETCHUP: every refusal and every attribute is decided here and
# checked headlessly. Generator.build_factory_code is the thin drawing half.
#
# WHY A SEPARATE PATH AND NOT A REGISTRY ROW. registry/cesar is the printed
# catalog and only the printed catalog (domain rule 1). PE1299 is a Metron
# article with no printed page in any of the five volumes (findings
# 2026-11-27 S1), and the exporter tells "catalog article" from "a disegno" by
# asking the registry. A row there would make the A DISEGNO flag lie. So the
# store is factory_codes/cesar.json, outside registry/, and it says what Metron
# ALLOWS for an article - never which object owns it.
#
# WHY THE ESTIMATE IS AN ARGUMENT AND NEVER A DEFAULT (S5 AC-1). One code, one
# position, one named row of one named document. The store lists the estimates
# that have named a code, as history; it never lends one to a new object,
# because a second cabinet that looks the same gets its own round trip.
#
# WHY source_kind AND a_disegno ARE NOT CONTRACT KEYS. Both are DERIVED, and a
# stored copy would be a second thing to keep true: a_disegno is the
# exporter's A DISEGNO flag, asked of the registry (Export.flag_for), and
# source_kind is read off a source_ref that names an estimate row. Adding them
# to Contract::KEYS would be a versioned revision (domain rule 3) for two
# facts nothing draws from. describe() returns them for whoever asks.

require 'json'

module UCON
  module CabinetEngine
    module FactoryCode
      module_function

      # "Metron estimate 2026/30833 row 8" - the form decisions 2026-09-03 put
      # on the first object, and the form describe() recognises. "rows 11 and
      # 13" is accepted too: a shared definition already carries one.
      ESTIMATE_RE  = %r{\bestimate\s+(\d{4}/\d{5})\s+rows?\s+(\d+)}i.freeze
      ESTIMATE_ARG = %r{\A\d{4}/\d{5}\z}.freeze
      # FRN + 5 digits of height + 4 of width: verified on six codes in
      # docs/Cesar_Estimate_Teardown_v0.1.md. Checked as a SHAPE only - the code
      # is a size bin, not the cut piece (teardown E1), so it is never compared
      # with our size and never assembled from it.
      FRN_RE       = /\AFRN\d{9}\z/.freeze
      FRONT_COUNTS = [0, 1, 2].freeze
      FRONT_SIZE_KEY = 'FRONT SIZE'
      COMPOSITION_KEY = 'COMPOSITION'
      BOTTOM_CUTOUT_KEY = 'BOTTOM CUT-OUT'
      SOURCE_KIND = 'factory_order'

      def store_path
        File.join(Registry.repo_root, 'factory_codes', 'cesar.json')
      end

      # mtime-cached like the registry: the file is edited by hand while
      # SketchUp is open, and a stale store would refuse a code just added.
      def store
        path = store_path
        raise "Factory-code store missing: #{path}" unless File.exist?(path)

        stamp = File.mtime(path).to_f
        if @store.nil? || @store_stamp != stamp
          @store = JSON.parse(File.read(path))
          @store_stamp = stamp
        end
        @store
      end

      def article(code)
        (store['codes'] || {})[code.to_s]
      end

      def codes
        (store['codes'] || {}).keys.sort
      end

      def catalog_article?(code)
        !Registry.lookup(code).nil?
      rescue ArgumentError
        false
      end

      def source_ref_for(estimate, row)
        "Metron estimate #{estimate} row #{row}"
      end

      # THE ONE ENTRY POINT. Returns a unit hash the generator draws from, or
      # raises ArgumentError in a sentence that names what is missing. The
      # order of the refusals is the order of the questions: is it ours to
      # build here at all, where did it come from, what size, what is in it.
      def unit_for(code, width_mm: nil, height_mm: nil, depth_mm: nil, fronts: nil,
                   estimate: nil, row: nil, front_lines: nil, mount_bottom_mm: nil,
                   bottom_cutout: nil)
        code = code.to_s.strip
        raise ArgumentError, 'A factory code is needed - the one on the estimate row.' if code.empty?

        if catalog_article?(code)
          raise ArgumentError,
                "#{code} is a printed catalog article. Build it from the picker: the " \
                'factory-code path is only for what the book does not print.'
        end

        art = article(code)
        unless art
          raise ArgumentError,
                "#{code} is not in the printed catalog and not in factory_codes/cesar.json. " \
                'A code is never assembled from the grammar. If an estimate named it, ' \
                'add it to the store from the Metron snapshot first, with its ranges.'
        end

        source_ref = estimate_source!(code, estimate, row)
        dims = dimensions!(code, art, width_mm, height_mm, depth_mm)
        n = front_count!(code, fronts)
        front_w = n.zero? ? nil : (dims['w'] / n.to_f).round(1)
        max_front = (store['front_max_width_mm'] || 1200).to_f
        if front_w && front_w > max_front
          raise ArgumentError,
                "#{code}: one front #{fmt(front_w)} mm wide is over the #{fmt(max_front)} mm " \
                "a front panel may be. #{store['front_max_width_source']} Ask for 2 fronts."
        end
        lines = front_lines!(code, n, front_lines, estimate, front_w, dims['h'])

        {
          'code'           => code,
          'description'    => "#{art['description_en']} - ELEMENTO A DISEGNO",
          'family'         => art['family'],
          'object_class'   => art['object_class'] || 'cabinet',
          'manufacturer'   => 'cesar',
          'geometry_kind'  => 'linear',
          'width_mm'       => dims['w'],
          'height_mm'      => dims['h'],
          'depth_mm'       => dims['d'],
          'mounting'       => 'wall_hung',
          'mount_bottom_mm' => (mount_bottom_mm || Standards::WALL_MOUNT_BOTTOM_MM).to_f,
          'front_layout'   => front_layout(n),
          'opening'        => %w[none door doors][n],
          'fronts'         => n,
          'front_w_mm'     => front_w,
          'front_lines'    => lines,
          'bottom_cutout'  => (bottom_cutout.to_s.strip.empty? ? nil : bottom_cutout.to_s.strip),
          'source_ref'     => source_ref,
          'range_mm'       => art['range_mm'],
          'factory_code'   => true
        }
      end

      def estimate_source!(code, estimate, row)
        est = estimate.to_s.strip
        if est.empty? || row.nil? || row.to_s.strip.empty?
          raise ArgumentError,
                "#{code}: a factory code needs the estimate it came from - name the " \
                'estimate and its row (estimate: "2026/30833", row: 8). The code is ' \
                "Elda's, and the object has to say which document gave it."
        end
        unless est =~ ESTIMATE_ARG
          raise ArgumentError,
                "#{code}: estimate #{est.inspect} is not a Metron estimate number (YYYY/NNNNN)."
        end
        r = Integer(row.to_s, 10) rescue nil
        raise ArgumentError, "#{code}: row #{row.inspect} is not a row number." unless r && r > 0

        source_ref_for(est, r)
      end

      # ALL THREE, OR NOTHING. A customisable carcass has no size of its own -
      # the nominal 1200 is the slot label, not a measurement (decisions
      # 2026-09-03: her 1200 against our 1220). So nothing defaults.
      def dimensions!(code, art, w, h, d)
        given = { 'w' => w, 'h' => h, 'd' => d }
        missing = given.select { |_k, v| v.nil? || v.to_s.strip.empty? }.keys
        unless missing.empty?
          raise ArgumentError,
                "#{code}: a custom carcass needs W, H and D - all three are ours " \
                "(missing: #{missing.map(&:upcase).join(', ')})."
        end
        out = {}
        given.each do |axis, v|
          f = Float(v) rescue nil
          raise ArgumentError, "#{code}: #{axis.upcase} #{v.inspect} is not a number." unless f && f > 0

          out[axis] = f == f.round ? f.round : f
        end
        range = art['range_mm'] || {}
        bad = out.reject do |axis, v|
          lo, hi = range[axis]
          lo && hi && v >= lo && v <= hi
        end
        unless bad.empty?
          raise ArgumentError,
                "#{code} is made #{range_text(range)} (Metron snapshot, factory_codes/cesar.json). " \
                "Asked: #{bad.map { |a, v| "#{a.upcase} #{fmt(v)}" }.join(', ')}."
        end
        out
      end

      def range_text(range)
        %w[w h d].map do |a|
          lo, hi = range[a]
          lo ? "#{a.upcase} #{fmt(lo)}-#{fmt(hi)}" : "#{a.upcase} (no range held)"
        end.join(', ')
      end

      # THE COMPOSITION IS STATED, NEVER ASSUMED. Metron draws PE1299 with no
      # front and Elda has shipped it with two doors; both are real, so the
      # caller says which this object is.
      def front_count!(code, fronts)
        n = fronts.is_a?(Integer) ? fronts : (Integer(fronts.to_s, 10) rescue nil)
        unless n && FRONT_COUNTS.include?(n)
          raise ArgumentError,
                "#{code}: say what is in it - fronts: 0 (carcass only, as Metron draws it), " \
                "1 or 2. Got #{fronts.inspect}."
        end
        n
      end

      def front_layout(n)
        case n
        when 0 then { 'kind' => 'none' }
        when 1 then { 'kind' => 'single' }
        else { 'kind' => 'vertical_split', 'count' => n }
        end
      end

      # A FRONT IS ITS OWN ORDER ROW (estimate 2026/30830, Alta Vista - FRN rows
      # under the carcass). Its CODE comes off her estimate or stays nil; its
      # SIZE is ours. A nil code is deliberate: Contract §4.2 rule 4 - unknown is
      # null - and the exporter prints it as UNRESOLVED, which is exactly the
      # question Elda answers.
      def front_lines!(code, n, given, estimate, front_w, h)
        return [] if n.zero?

        list = given.nil? ? Array.new(n) { {} } : Array(given)
        unless list.length == n
          raise ArgumentError,
                "#{code}: #{n} front(s) and #{list.length} front line(s) - one line per front."
        end
        list.each_with_index.map do |raw, i|
          l = (raw || {}).each_with_object({}) { |(k, v), o| o[k.to_s] = v }
          frn = l['code'].to_s.strip
          src =
            if frn.empty?
              "no FRN code yet - Elda names it with the estimate for #{code}"
            else
              unless frn =~ FRN_RE
                raise ArgumentError,
                      "#{code}: front #{i + 1} code #{frn.inspect} is not an FRN front code " \
                      '(FRN + 9 digits). It comes off her estimate, verbatim.'
              end
              est = (l['estimate'] || estimate).to_s.strip
              estimate_source!(frn, est, l['row'])
            end
          {
            'code' => frn.empty? ? nil : frn, 'qty' => 1, 'um' => 'PZ', 'origin' => 'chosen',
            'source_ref' => src,
            'variants' => [{
              'key' => FRONT_SIZE_KEY,
              'value' => "H #{fmt(h)} x W #{fmt(front_w)} x #{Standards::FRONT_T_MM} mm - our " \
                         'dimension; an FRN code names a size bin, not the cut piece (teardown E1)',
              'label' => "#{fmt(h)}x#{fmt(front_w)}"
            }]
          }
        end
      end

      # THE OBJECT CONTRACT RECORD. Built here and not by Generator.attributes_for,
      # which reads registry-only keys (interior_confirmed, front_layout's
      # hardware, companions resolved from rows this code does not have).
      def attributes_for(unit)
        u = unit
        n = u['fronts'].to_i
        variants = [{
          'key' => COMPOSITION_KEY,
          'value' => n.zero? ? 'Carcass only, no front (as Metron draws it)' :
                               "Carcass + #{n} front#{n > 1 ? 's' : ''}, ordered as separate rows",
          'source_ref' => u['source_ref']
        }]
        if u['bottom_cutout']
          variants << {
            'key' => BOTTOM_CUTOUT_KEY,
            'value' => "REQUESTED for #{u['bottom_cutout']} - NOT DRAWN; its size comes from " \
                       "the appliance's own guide",
            'source_ref' => 'spec 2026-11-27 S5 row 8: a mark, not geometry. What the bottom of ' \
                            'this carcass is, is in no source - Elda, open.'
          }
        end
        attrs = {
          'schema_version'  => Contract::SCHEMA_VERSION,
          'object_class'    => u['object_class'],
          'manufacturer'    => u['manufacturer'],
          'family'          => u['family'],
          'unit_type'       => u['description'],
          'geometry_kind'   => 'linear',
          'width_mm'        => u['width_mm'],
          'height_mm'       => u['height_mm'],
          'depth_mm'        => u['depth_mm'],
          'mounting'        => 'wall_hung',
          'mount_bottom_mm' => u['mount_bottom_mm'],
          'opening'         => u['opening'],
          'code'            => u['code'],
          'code_status'     => 'PRELIMINARY',
          'status'          => 'PLANNING',
          'source_ref'      => u['source_ref'],
          'variants'        => variants,
          'notes'           => notes_for(u)
        }
        if n > 0
          attrs['opening_method']  = 'handle'
          attrs['front_height_mm'] = u['height_mm']
        end
        lines = Array(u['front_lines'])
        attrs['companion_refs'] = lines unless lines.empty?
        attrs
      end

      def notes_for(u)
        n = u['fronts'].to_i
        parts = []
        parts << "ELEMENTO A DISEGNO. Code #{u['code']} from #{u['source_ref']} (#{SOURCE_KIND}), " \
                 'not from the printed catalog: registry/cesar holds no row for it and must not ' \
                 '(decisions 2026-09-03).'
        parts << "Size is OURS, inside Metron's range #{range_text(u['range_mm'] || {})} " \
                 '(factory_codes/cesar.json, CONTROL). Her code, our dimension: compare her ' \
                 'drawing with this one before the code is relied on.'
        parts << (n.zero? ? 'Carcass only - no front drawn.' :
                            "#{n} front(s) of #{fmt(u['front_w_mm'])} x #{fmt(u['height_mm'])}, " \
                            'each its own order row (FRN).')
        parts << 'Metron may add WIDTH / HEIGHT REDUCTION to the row (estimate 2026/30830 did for ' \
                 'PB1299 at 1067) - that is hers to price, not ours to state.'
        parts << "Bottom cut-out for #{u['bottom_cutout']} requested and not drawn." if u['bottom_cutout']
        parts << 'Hangs; no plinth. code_status stays PRELIMINARY until Elda or Giorgio confirm ' \
                 'in writing (domain rule 2).'
        parts.join(' ')
      end

      # WHAT S5 CALLED source_kind AND a_disegno, derived on demand. See the
      # header for why neither is stored.
      def describe(attrs)
        a = attrs || {}
        code = a['code'].to_s
        m = a['source_ref'].to_s.match(ESTIMATE_RE)
        catalog = !code.empty? && catalog_article?(code)
        kind = if catalog then 'catalog'
               elsif m && !code.empty? then SOURCE_KIND
               end
        {
          'source_kind' => kind,
          'a_disegno'   => !code.empty? && !catalog,
          'estimate'    => m && m[1],
          'row'         => m && m[2].to_i
        }
      end

      def fmt(v)
        f = v.to_f
        f == f.round ? f.round.to_s : format('%.1f', f)
      end
    end
  end
end
