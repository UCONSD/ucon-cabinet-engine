# frozen_string_literal: true
#
# UCON — appliance openings. The pure layer.
#
# No SketchUp, no network, no state beyond a memoised read of its JSON files,
# so the whole rule set runs headlessly:  ruby test_appliances.rb
#
# WHY THIS IS NOT PART OF THE CABINET ENGINE'S CONTRACT
#
# Object Contract v2 §1.2 forbids commercial data in the CabinetEngine
# dictionary, and its key list is closed. An appliance record carries a price
# and half a dozen keys the contract has never heard of, so it lives in its own
# namespace and its own attribute dictionary, and the generator is never asked
# to store one. The single seam back is a COMPARISON: Appliances.matches_niche?
# tells the engine whether a Cesar unit's declared appliance_niche agrees with
# the machine somebody specified. It validates; it never builds.
#
# The files have deliberately different lifecycles:
#   brands.json      which brands exist, in button order; decided 2026-09-24
#   brands/<key>.json  ONE CATALOGUE PER BRAND FAMILY - geometry and services,
#                    versioned by the manufacturer document it was read from.
#                    Until 2026-09-24 this was a single appliances.json; it
#                    moved, byte for byte, to brands/sub_zero_group.json.
#   rules.json       UCON's decisions, versioned by the day they were decided
#   prices.json      a dated MSRP snapshot, the only file that goes stale fast.
#                    SUB-ZERO GROUP ONLY. Other brands carry no prices on
#                    purpose: prices are checked when a proposal is made
#                    (Andriy, 2026-09-24). A model without a price is complete.
#   sets.json        which models make up a preset; totals are never stored.
#                    Sub-Zero group only, for the same reason.

require 'json'

module UCON
  module Appliances
    # The package's own version, and the ONLY place it is written. The
    # extension loader reads it from here; the panel shows it beside the
    # engine's core version. Two extensions, two clocks, on purpose - a shared
    # number would make "the engine runs without appliances" untestable.
    VERSION = '0.7.0'

    module_function

    DATA_DIR = File.expand_path('../data', __dir__)

    # The suite points this at a copy of the data to prove what a broken or
    # missing brand file does. Nothing else sets it.
    def data_dir
      @data_dir || DATA_DIR
    end

    def data_dir=(dir)
      @data_dir = dir
      reset!
    end

    def load_file(name)
      @files ||= {}
      @files[name] ||= JSON.parse(File.read(File.join(data_dir, "#{name}.json")))
    end

    def reset!
      @files = nil
      @index = nil
      @catalogs = nil
      @load_problems = nil
    end

    # Classic defs, not endless ones: the headless suite is run on the Ruby
    # macOS ships (2.6) as well as on 3.x, and an endless def is a syntax error
    # there. Same reason the engine's own harness was fixed in 848f10f.
    def rules
      load_file('rules')
    end

    def prices
      load_file('prices')
    end

    def sets
      load_file('sets')
    end

    # ------------------------------------------------------------ brands
    #
    # Four brands at the door, decided 2026-09-24: the brand is a FILTER on the
    # list, never a lock on the kitchen. One catalogue file per brand family.
    #
    # ONE BAD FILE MUST NOT TAKE THE OTHERS DOWN. A brand whose file is missing,
    # unreadable or holds a model that belongs to another family is reported in
    # load_problems and contributes nothing; every other brand loads. This is the
    # lesson that made the registry loader a blocker before a second cabinet
    # manufacturer, applied here before a second appliance family arrives.

    def brands
      load_file('brands')['brands']
    end

    def brand(key)
      brands.find { |b| b['key'] == key.to_s }
    end

    def brand_keys
      brands.map { |b| b['key'] }
    end

    # The rows of one brand family, in file order. [] for an empty brand, an
    # unknown key, or a brand whose file failed - the reason is in load_problems.
    def for_brand(key)
      catalogs[key.to_s] || []
    end

    # The family a model belongs to, or nil.
    def brand_key_of(model)
      a = find(model)
      a && a['brand_key']
    end

    def load_problems
      catalogs
      @load_problems
    end

    def catalogs
      return @catalogs if @catalogs

      @load_problems = []
      seen = {}
      @catalogs = {}
      brands.each do |b|
        rows = read_catalog(b)
        kept = []
        rows.each do |a|
          model = a['model'].to_s
          if seen[model]
            @load_problems << "#{b['key']}: #{model} is already in #{seen[model]} - the first one is kept"
            next
          end
          seen[model] = b['key']
          kept << a.merge('brand_key' => b['key'])
        end
        @catalogs[b['key']] = kept
      end
      @catalogs
    end

    def read_catalog(b)
      path = File.join(data_dir, b['catalog'].to_s)
      unless File.file?(path)
        @load_problems << "#{b['key']}: catalogue file #{b['catalog']} is missing"
        return []
      end
      doc = JSON.parse(File.read(path))
      rows = doc.is_a?(Hash) ? doc['appliances'] : nil
      unless rows.is_a?(Array)
        @load_problems << "#{b['key']}: #{b['catalog']} has no appliances list"
        return []
      end
      foreign = rows.reject { |a| (b['sub_brands'] || []).include?(a['brand']) }
      unless foreign.empty?
        names = foreign.map { |a| "#{a['model']} (#{a['brand']})" }.join(', ')
        @load_problems << "#{b['key']}: #{names} not a brand of this family - file skipped"
        return []
      end
      rows
    rescue JSON::ParserError, SystemCallError => e
      @load_problems << "#{b['key']}: #{b['catalog']} cannot be read - #{e.class}"
      []
    end

    def all
      brand_keys.flat_map { |k| for_brand(k) }
    end

    # What the panel's brand buttons show, in button order: the label, how many
    # models the family holds today, and whether it has preset sets. The panel
    # draws exactly this and decides nothing of its own.
    def brand_menu
      brands.map do |b|
        { 'key' => b['key'], 'label' => b['label'], 'sub_brands' => b['sub_brands'],
          'count' => for_brand(b['key']).size, 'sets' => !b['sets'].nil? }
      end
    end

    # The brand the panel opens on: the one remembered from last time if it
    # still exists, otherwise the first brand that holds any model, otherwise
    # the first button. A remembered key that no longer exists is not an error.
    def opening_brand(remembered = nil)
      return remembered.to_s if brand(remembered)

      first_full = brands.find { |b| !for_brand(b['key']).empty? }
      (first_full || brands.first)['key']
    end

    def index
      @index ||= all.each_with_object({}) { |a, h| h[a['model']] = a }
    end

    def find(model)
      index[model.to_s]
    end

    def price(model)
      row = prices['prices'].find { |p| p['model'] == model.to_s }
      row && row['msrp_usd']
    end

    # ------------------------------------------------------------ installation
    #
    # The finish decides what is on offer, not the designer. Flush inset is
    # printed as available for overlay models only, so a stainless unit is
    # never shown the choice - it is absent, not refused.

    # WHAT IS ON OFFER IS WHAT THE GUIDE PRINTS, not what the finish suggests.
    # An earlier version handed every panel-ready model a flush inset option and
    # so offered one to the whole Designer series, which has a single opening
    # table and no flush inset at all. The data answers; the finish only gates
    # whether a printed flush table may be shown.
    def installations_for(model)
      a = find(model) or return []
      keys = a['installations'].keys
      return keys if a['finish'] == 'panel_ready'

      keys - ['flush_inset']
    end

    def default_installation(model)
      a = find(model) or return nil
      offered = installations_for(model)
      return nil if offered.empty?
      return nil if a['series'] == 'PRO' # no default until Andriy decides

      offered.include?('flush_inset') ? 'flush_inset' : 'standard'
    end

    # The opening, in mm from the floor. Returns nil for anything with no
    # opening at all - a wall hood is not a gap in the cabinetry.
    def opening(model, installation = nil)
      a = find(model) or return nil
      inst = installation || default_installation(model) || 'standard'
      a['installations'][inst] || a['installations']['standard']
    end

    def opening_h(model, installation = nil)
      o = opening(model, installation)
      o && o['h']
    end

    # ------------------------------------------------------------------- void
    #
    # The remainder above a housing in a run. Never left raw: the caller always
    # gets something to offer. Below the threshold a filler, above it a choice.

    def void(section_top_mm, model, installation = nil)
      h = opening_h(model, installation)
      # 'fill' is present on every return, empty where the question does not
      # apply, so a caller never has to test for nil before asking what to offer.
      unless h
        return { 'applies' => false, 'fill' => [],
                 'reason' => 'no published opening height for this appliance' }
      end

      v = section_top_mm - h
      if v.negative?
        return { 'applies' => true, 'h' => v, 'fill' => [],
                 'error' => 'section is shorter than the opening' }
      end

      threshold = rules['void']['threshold_mm']
      fill = v <= threshold ? [rules['void']['at_or_below']] : rules['void']['above']
      { 'applies' => true, 'h' => v, 'fill' => fill,
        'material' => rules['void']['material'],
        'setback_mm' => setback_for(model) }
    end

    # The filler plane. A Sub-Zero hinge draws the panel inward, so anything
    # above the housing sits back on the appliance carcass.
    def setback_for(model)
      a = find(model) or return 0
      rules['filler']['applies_to_brands'].include?(a['brand']) ? rules['filler']['setback_from_cabinet_front_mm'] : 0
    end

    def fits?(section_top_mm, model, installation = nil)
      h = opening_h(model, installation)
      h.nil? ? true : section_top_mm >= h
    end

    # --------------------------------------------------------------- run gap
    #
    # THE OTHER SHAPE, and B6. A void above a housing is what a published
    # opening does not fill. A RUN GAP is what the guide does not publish at
    # all: a pro range stands on the floor BETWEEN two runs rather than inside
    # an opening, so its page prints a width and nothing else. Until this was
    # built, place_set skipped such an item entirely and 1219 mm of run was
    # marked by nothing - which is worse than an empty gap, because a foreign
    # component standing in it looks like a settled question.
    #
    # THE DATA RULE WAS NEVER THE PROBLEM. "A value reaches the file only if it
    # is printed" stands untouched; what was missing was a concept.
    #
    # READ FROM THE DATA, NOT FROM THE CLASS: an opening exists, it has a width,
    # and it has NEITHER a height NOR a depth. `install_class ==
    # 'freestanding_run'` sits on the same models and is the cross-check - a
    # check fails if the two ever disagree, because then one of them is a typo.
    #
    # THE DEPTH IS PART OF THE TEST AND THAT WAS LEARNED THE SAME HOUR. Width
    # and no height alone also catches EC3050TE/S, a coffee system that IS built
    # into a cabinet: it publishes a width and a depth off p.86 and no height.
    # A machine that stands in a run publishes ONE number, because nothing about
    # it is an opening; a slot with two numbers and a missing third is a page
    # somebody has not finished reading. See height_missing? below.
    def run_gap?(model, installation = nil)
      o = opening(model, installation)
      return false unless o

      !o['w'].nil? && o['h'].nil? && o['d'].nil?
    end

    # THE OTHER WAY A HEIGHT CAN BE ABSENT, and it is not a concept but a hole.
    # It must never be drawn: until this was caught, such a model reached the
    # housing builder and came out as a box zero millimetres high - present in
    # the model, invisible on the screen, and countable by the schedule.
    #
    # Documented absence is a fact - every range says in its own notes why its
    # height is not printed. Silent absence is a page to re-read.
    def height_missing?(model, installation = nil)
      o = opening(model, installation)
      return false unless o
      return false if countertop?(model)

      o['h'].nil? && !run_gap?(model, installation)
    end

    # ------------------------------------------------- the worktop cutout
    #
    # THE FOURTH SHAPE, 2026-09-24, and it arrived with Thermador. A cooktop and
    # a downdraft are not openings in a run: they are cut into the WORKTOP, so
    # their datum is the worktop surface, not the floor. They publish a width, a
    # front-to-back depth and how far they reach BELOW the worktop
    # (`below_top`), and no height from the floor - by construction, not by
    # omission. So they are neither a run gap (a depth is printed) nor a hole
    # (nothing is missing), and the floor-based housing builder must never see
    # one. Drawing the cutout is the engine's, in the worktop it owns.
    def countertop?(model)
      a = find(model)
      !a.nil? && a['install_class'] == 'countertop_cutout'
    end

    # --------------------------------------------------------- pairing
    #
    # A DOWNDRAFT GOES WITH A COOKTOP, NEVER WITH A RANGE (Andriy, 2026-09-24,
    # confirmed on Thermador Vol. 10.1 p.126 and p.108). It rises out of the
    # worktop behind the cooktop, and a range has no worktop behind its burners.
    # The rule lives on the model's own record (`companions.pairs_with`), so a
    # second manufacturer's downdraft carries its own printed rule and this code
    # does not change.
    #
    # Pure: it is handed the models of one kitchen - a set, a register, a list
    # typed by hand - and answers in words. It never stops anything; a finding
    # is for the person specifying, as with every other check in this file.
    def pairing_problems(models)
      recs = models.map { |m| find(m) }.compact
      types = recs.map { |a| a['type'] }
      recs.each_with_object([]) do |a, problems|
        rule = a['companions'] && a['companions']['pairs_with']
        next unless rule

        bad = recs.select { |o| (rule['never_types'] || []).include?(o['type']) }
        bad.each do |o|
          problems << "#{a['model']} is a downdraft and #{o['model']} is a #{o['type']} - " \
                      "#{rule['rule']} (#{rule['source']})"
        end
        if (types & (rule['only_types'] || [])).empty?
          problems << "#{a['model']} has no cooktop to stand behind - it pairs only with " \
                      "#{rule['only_types'].join(' or ')} (#{rule['source']})"
        end
      end
    end

    # The height rule, on its own so both of its branches can be checked:
    # THE HEIGHT COMES FROM THE APPLIANCE WHERE IT PUBLISHES ONE, and from the
    # section top only where it does not (Reserved_Void_Spec v0.1 §3, corrected
    # 2026-08-25 against the model - a pro range's top stands ABOVE the worktop,
    # so "floor to worktop" was wrong as a rule even where it is right as a
    # number). No freestanding range publishes a height today, so the fallback
    # is the branch that runs; the other exists because the guide may print one
    # tomorrow and the rule must not have to be rewritten when it does.
    def run_gap_height(published_h, section_top_mm)
      published_h || section_top_mm
    end

    # The reservation, as numbers. PURE - it draws nothing, and the two facts
    # the guide cannot know are the caller's to state: how deep the run is and
    # where its top is. A caller that states neither gets a REFUSAL, not a
    # default: 610, 620 and 635 are all live depths in this project, and a
    # silent choice between them is a wrong drawing that looks right.
    def run_gap(model, installation = nil, run_depth_mm: nil, section_top_mm: nil)
      o = opening(model, installation)
      unless o && run_gap?(model, installation)
        return { 'applies' => false,
                 'reason' => 'this model publishes a full opening, or no width at all' }
      end
      if run_depth_mm.to_f <= 0
        return { 'applies' => false,
                 'reason' => 'the run depth is not stated - measure it from the unit beside the gap' }
      end

      h = run_gap_height(o['h'], section_top_mm)
      if h.to_f <= 0
        return { 'applies' => false,
                 'reason' => 'neither the appliance nor the caller states a height' }
      end

      { 'applies' => true, 'model' => model, 'role' => 'run_gap',
        'w' => o['w'], 'd' => run_depth_mm, 'h' => h,
        'height_from' => o['h'] ? 'the published opening' : 'the section top',
        'datum' => rules['datum']['value'],
        'holds' => rules['void']['run_gap']['holds'],
        'source' => o['source'],
        'note' => run_gap_note(model, o, h) }
    end

    # The words that go on the drawn box. They live in rules.json, not here:
    # what a reservation says to whoever opens the model is a decision, and
    # decisions have a date and an author.
    def run_gap_note(model, opening_row, h)
      r = rules['void']['run_gap']
      a = find(model)
      name = a && a['product_name'] ? " (#{a['product_name']})" : ''
      [format('%s - %s mm of run, floor to %s mm', r['when_unassigned'], opening_row['w'], h.round),
       "Holds: #{r['holds']} - #{model}#{name}",
       opening_row['h'] ? nil : r['top_note'],
       r['proud_note'],
       "Source: #{opening_row['source']}"].compact.join(' | ')
    end

    # ------------------------------------------------- the wall reservation
    #
    # THE THIRD RESERVATION, AND IT IS STILL ONLY AN ANSWER. A hood is built
    # into nothing: `installations` is empty for every PW model and that is not
    # a gap in the data, it is what the guide says. So it can never be a niche
    # and it can never be a run gap - and it still occupies a volume that no
    # wall unit may be planned into, which is exactly what a reservation is for.
    #
    # THE ENGINE DRAWS IT, this module only answers - §11's arrow, and the same
    # decision B6 took for the run gap: a reservation nobody can see is worse
    # than an empty wall, and only the engine's tree may write that contract.
    #
    # AND IT REFUSES RATHER THAN DEFAULTING, for a reason printed on the page.
    # p.144 gives the mounting height as a RANGE - 762 to 914 from the bottom of
    # the hood to the countertop - and a range is a decision somebody makes, not
    # a constant this file may pick. The countertop is the engine's to state,
    # because only the engine knows where this kitchen's worktop is.
    #
    # Nothing is drawn until BOTH numbers are stated, which is the run gap's
    # rule one axis over.
    def wall_reservation(model, countertop_mm: nil, bottom_above_top_mm: nil)
      a = find(model)
      return { 'applies' => false, 'reason' => "unknown model #{model}" } unless a

      env = a['envelope']
      unless env && a['mounting']
        return { 'applies' => false,
                 'reason' => 'this model publishes no envelope and no mounting height' }
      end
      if countertop_mm.to_f <= 0
        return { 'applies' => false,
                 'reason' => 'the countertop height is not stated - the engine must measure or declare it' }
      end

      m = a['mounting']
      if bottom_above_top_mm.nil?
        return { 'applies' => false,
                 'reason' => format('the mounting height is not stated - the guide prints a RANGE, ' \
                                    '%d to %d above the countertop, and a range is a decision',
                                    m['bottom_min_mm'], m['bottom_max_mm']) }
      end
      b = bottom_above_top_mm.to_f
      if b < m['bottom_min_mm'] || b > m['bottom_max_mm']
        return { 'applies' => false,
                 'reason' => format('%g is outside the printed mounting range %d to %d above the countertop',
                                    b, m['bottom_min_mm'], m['bottom_max_mm']) }
      end

      bottom = countertop_mm.to_f + b
      { 'applies' => true, 'model' => model, 'role' => 'wall_reservation',
        'w' => env['w'], 'd' => env['d'], 'h' => env['h'],
        'bottom_mm' => bottom, 'top_mm' => bottom + env['h'],
        'datum' => 'countertop',
        'source' => env['source'],
        'note' => format('RESERVED - %s (%s), envelope %d x %d x %d, bottom %g above the ' \
                         'countertop within the printed %d-%d. The body is a wedge and the ' \
                         'reservation is its envelope. Source: %s',
                         model, a['product_name'], env['w'], env['d'], env['h'], b,
                         m['bottom_min_mm'], m['bottom_max_mm'], m['source']) }
    end

    # Every model this module says hangs on a wall rather than sitting in an
    # opening. The palette's list, so nobody types a model number twice.
    def wall_reservation_models
      all.map { |x| x['model'] }.select { |m| find(m)['envelope'] && find(m)['mounting'] }.sort
    end

    # ------------------------------------------------------------------- gola
    #
    # A grip recess takes the top of the base opening, so every undercounter
    # appliance under it must be the ADA variant. Where no ADA variant exists
    # this is an error at specification time, and the remedies are Cesar's.

    def for_front_system(model, front_system)
      a = find(model) or return { 'ok' => false, 'error' => "unknown model #{model}" }
      return { 'ok' => true, 'model' => model } unless front_system.to_s == 'gola'
      return { 'ok' => true, 'model' => model } unless a['install_class'] == 'undercounter'

      # ALREADY THE ADA MACHINE, added 2026-08-28 WITH the three ADA rows - and
      # the rows are what exposed it. Until today `find` returned nil for every
      # ADA model, so this method could never reach the question: an ADA model
      # was an unknown model and died one line up. Now DW2451/ADA is a row whose
      # own ada_variant is null, and without this line the branch below would
      # refuse THE ONE MACHINE THAT IS CORRECT under a grip recess, in the words
      # "has no ADA variant".
      #
      # A row that IS the ADA height needs no substitution, and needing none is
      # not an error. Substituted is deliberately absent from this answer rather
      # than false: nothing was swapped, so the caller must not offer a swap.
      return { 'ok' => true, 'model' => model } if a['ada_height']

      if a['ada_variant']
        { 'ok' => true, 'model' => a['ada_variant'], 'substituted' => true, 'from' => model }
      else
        { 'ok' => false, 'model' => model,
          'error' => "#{model} has no ADA variant and cannot sit under a grip recess",
          'remedies' => rules['gola']['remedies'] }
      end
    end

    # ------------------------------------------------------------------- sets

    def set(key)
      sets['sets'].find { |s| s['key'] == key.to_s }
    end

    # Totals are computed, never stored: a price file dated one day and a total
    # dated another is two facts that can disagree.
    def set_total(key)
      s = set(key) or return nil
      core = %w[fridge fridge2 cooking hood dw]
      excluded = prices['programme']['excluded_addons']
      total = 0
      addons = 0
      lines = s['items'].map do |it|
        p = price(it['model']).to_f
        total += p * it['qty']
        addons += it['qty'] unless core.include?(it['slot']) || excluded.include?(it['model'].split('/').first)
        { 'model' => it['model'], 'qty' => it['qty'], 'line_usd' => p * it['qty'] }
      end
      pr = prices['programme']
      rebate = [pr['cap'], pr['base'] + pr['per_addon'] * addons].min
      { 'key' => s['key'], 'lines' => lines, 'total_usd' => total,
        'addons' => addons, 'rebate_usd' => rebate, 'net_usd' => total - rebate }
    end

    # Consistency, checked when a set is built rather than when a drawing fails.
    def set_problems(key)
      s = set(key) or return ["unknown set #{key}"]
      problems = []
      cooking = s['items'].find { |i| i['slot'] == 'cooking' }
      hood    = s['items'].find { |i| i['slot'] == 'hood' }
      if cooking && hood
        cw = find(cooking['model'])&.fetch('nominal_w_in', nil)
        hw = find(hood['model'])&.fetch('nominal_w_in', nil)
        problems << "hood #{hw}in is narrower than cooking #{cw}in" if cw && hw && hw < cw
      end
      problems.concat(pairing_problems(s['items'].map { |i| i['model'] }))
      s['items'].each do |i|
        problems << "#{i['model']} is not in the catalogue" unless find(i['model'])
        problems << "#{i['model']} has no price" if price(i['model']).nil?
      end
      problems
    end

    # ------------------------------------------------------------ the body
    #
    # A1, 2026-11-27: THE MACHINE ITSELF, not the gap it needs. Until now this
    # module described what UCON must keep clear; LA Demo Kitchen drew every
    # machine by hand as a grey box. `body` is the third description of a model,
    # beside `installations` (the cutout) and `services`, and it obeys the same
    # file rule: every number is printed by the manufacturer and names its page.
    #
    # Two sources. `vendor_skp` is the manufacturer's TradeCAD SketchUp file,
    # placed by its bounding box. `parametric` is boxes built from the PRINTED
    # appliance dimensions where no SKP exists. A position the page does not
    # print (a body centred under its trim) is written on the part as a
    # representation, and an arithmetic result says `derived` and from what -
    # so nothing in the file looks like a measurement it is not.
    #
    # The frame is the engine's own (Geometry, origin convention): x across the
    # face, y from the front (0) toward the back, z up from the body's bottom.

    BODY_SOURCES = %w[vendor_skp parametric].freeze
    BODY_HOSTS = %w[niche worktop hood_insert none].freeze
    BODY_MATERIALS = %w[APPLIANCE_STEEL APPLIANCE_GLASS_BLACK APPLIANCE_PANEL APPLIANCE_DARK].freeze

    def body(model)
      a = find(model)
      a && a['body']
    end

    # The anchor for one installation: the model's own, with that
    # installation's printed overrides on top (an oven's flush face is 25 mm
    # further out than its standard one, from the same page).
    def body_anchor(model, installation = nil)
      b = body(model) or return nil
      base = b['anchor'] || {}
      over = (base['installations'] || {})[installation.to_s] || {}
      base.reject { |k, _| k == 'installations' }.merge(over)
    end

    # The parts drawn for one installation: a trim kit exists only where the
    # installation that needs it was chosen.
    def body_parts(model, installation = nil)
      b = body(model) or return []
      inst = (installation || default_installation(model) || 'standard').to_s
      (b['parts'] || []).select { |p| p['when_installation'].nil? || p['when_installation'] == inst }
    end

    # Everything wrong with one body block, in words. [] is a clean block. The
    # suite runs it over every model; the SketchUp layer runs it before
    # drawing, so a broken block is refused, never half-drawn.
    def body_problems(model)
      b = body(model)
      return ["#{model}: no body block"] unless b

      out = []
      out << "#{model}: body source #{b['source'].inspect} is not one of #{BODY_SOURCES.join(', ')}" unless BODY_SOURCES.include?(b['source'])
      out << "#{model}: body host #{b['host'].inspect} is not one of #{BODY_HOSTS.join(', ')}" unless BODY_HOSTS.include?(b['host'])
      env = b['envelope'] || {}
      out << "#{model}: the envelope names no page" unless env['source'].to_s.match?(/p\.\d+/)
      %w[w d].each { |k| out << "#{model}: envelope #{k} is not a number" unless env[k].is_a?(Numeric) && env[k].positive? }
      out << "#{model}: the anchor names no source" unless (b['anchor'] || {})['source'].to_s.strip != ''
      if b['source'] == 'vendor_skp'
        out << "#{model}: a vendor body names no .skp file" unless b['file'].to_s.end_with?('.skp')
        out << "#{model}: a vendor body does not say which way its front faces" unless %w[-y +y].include?(b['front'])
      end
      if b['source'] == 'parametric'
        parts = b['parts'] || []
        out << "#{model}: a parametric body has no parts" if parts.empty?
        parts.each do |p|
          out << "#{model}: part #{p['name']} names no page" unless p['source'].to_s.match?(/p\.\d+/)
          out << "#{model}: part #{p['name']} uses #{p['material']}, not an appliance material" unless BODY_MATERIALS.include?(p['material'])
          %w[x y z w d h].each do |k|
            out << "#{model}: part #{p['name']} #{k} is not a number" unless p[k].is_a?(Numeric)
          end
          out << "#{model}: part #{p['name']} has no extent" if [p['w'], p['d'], p['h']].count { |v| v.to_f.zero? } > 1
        end
      end
      unless b['host'] == 'none'
        an = b['anchor'] || {}
        %w[x z].each { |k| out << "#{model}: the anchor states no #{k}" if an[k].nil? }
      end
      out
    end

    # DOES THIS MODEL FIT THIS HOST - the question swap_body asks before it
    # touches anything. PURE: the SketchUp layer measures the host and hands
    # the numbers in.
    #
    # It refuses only on what does not physically go in: a cutout WIDER, TALLER
    # or DEEPER than the space. A narrower machine is a GAP, reported with its
    # millimetres and not refused - a 24 in column in a 30 in niche goes in, and
    # whether that is acceptable is a person's decision, not this file's.
    #
    # The published opening is what is compared, as in matches_niche?, because
    # it is the manufacturer's statement of the space the machine needs; the
    # seam's own findings ride along under 'seam' so the two never disagree in
    # silence.
    #
    #   niche   {'kind'=>'niche', 'width_mm', 'depth_mm', 'height_mm', 'bottom_mm', 'top_mm'}
    #   worktop {'kind'=>'worktop', 'width_mm', 'depth_mm'}
    #   hood    {'kind'=>'hood_insert', 'cutout_w_mm', 'cutout_d_mm'}
    def body_fit(host, model, installation = nil, tol_mm: 1.0)
      a = find(model)
      return { 'checked' => false, 'fits' => false, 'mismatches' => [], 'gaps' => [],
               'reason' => "unknown model #{model}" } unless a

      b = a['body'] || {}
      want = b['host']
      kind = host['kind'].to_s
      res = { 'checked' => true, 'model' => model, 'mismatches' => [], 'gaps' => [], 'seam' => [] }
      if want == 'none'
        return res.merge('fits' => false, 'reason' => "#{model} reserves nothing in the cabinetry - #{(b['anchor'] || {})['source']}")
      end
      if want != kind
        return res.merge('fits' => false, 'reason' => "#{model} goes into a #{want}, and this host is a #{kind}")
      end

      inst = (installation || default_installation(model) || 'standard').to_s
      too = lambda do |axis, have, need, src|
        next if have.nil? || need.nil?

        d = (need.to_f - have.to_f).round(1)
        row = { 'axis' => axis, 'host_mm' => have.to_f.round(1), 'required_mm' => need.to_f.round(1),
                'delta_mm' => d, 'source' => src }
        if d > tol_mm
          res['mismatches'] << row
        elsif d < -tol_mm
          res['gaps'] << row
        end
      end

      case kind
      when 'niche'
        o = opening(model, inst)
        return res.merge('fits' => false, 'reason' => "#{model} publishes no opening for #{inst}") unless o

        # THE MACHINE IS WHAT HAS TO GO IN, so the refusal compares the body's
        # printed envelope, not the cutout. Found on the first run: every engine
        # niche is d.62 = 620 and every Thermador column asks for a 635 CUTOUT,
        # so a cutout comparison refused all eight LA columns - while the
        # machine itself is 610 deep and goes in. That is §13 finding 2 ("two
        # states") arriving from the other side, and the answer is the same: the
        # cutout disagreement is REPORTED (under 'seam', the seam's own words),
        # never used to block. Same for width (§13 finding 3: a flush cutout is
        # wider than the door nominal by design).
        env = b['envelope'] || {}
        esrc = env['source']
        too.call('width', host['width_mm'], env['w'], esrc)
        floor_datum = %w[tall_opening undercounter].include?(a['install_class'])
        too.call(floor_datum ? 'height from the floor' : 'height',
                 floor_datum ? host['top_mm'] : host['height_mm'], env['h'], esrc)
        # depth: deeper is room behind the machine, never a gap worth naming.
        # A face that stands proud of the cabinet (oven, coffee) is not in the
        # niche, so only what goes behind the fronts plane is compared.
        inside = body_depth_inside(model, inst)
        if inside && host['depth_mm'] && inside - host['depth_mm'].to_f > tol_mm
          too.call('depth behind the fronts', host['depth_mm'], inside, esrc)
        end
        res['seam'] = matches_niche?({ 'width_mm' => host['width_mm'], 'depth_mm' => host['depth_mm'],
                                       'bottom' => host['bottom_mm'].to_f <= tol_mm ? 'floor' : nil,
                                       'bottom_mm' => host['bottom_mm'],
                                       'top_mm' => floor_datum ? host['top_mm'] : nil },
                                     model, inst)['findings'] || []
      when 'worktop'
        o = opening(model, inst)
        return res.merge('fits' => false, 'reason' => "#{model} publishes no cutout") unless o

        if o['w'] && host['width_mm'] && o['w'].to_f - host['width_mm'].to_f > tol_mm
          too.call('cutout width against the cabinet under it', host['width_mm'], o['w'], o['source'])
        end
        if o['d'] && host['depth_mm'] && o['d'].to_f - host['depth_mm'].to_f > tol_mm
          too.call('cutout depth against the cabinet under it', host['depth_mm'], o['d'], o['source'])
        end
      when 'hood_insert'
        ins = a['insert'] || {}
        # A cut-out is made FOR one insert: any difference either way is a
        # wrong hole, so both directions are mismatches here.
        %w[w d].each do |k|
          have = host["cutout_#{k}_mm"]
          need = ins["cutout_#{k}_mm"]
          next if have.nil? || need.nil?

          d = (need.to_f - have.to_f).round(1)
          next if d.abs <= tol_mm

          res['mismatches'] << { 'axis' => "insert cut-out #{k == 'w' ? 'width' : 'depth'}",
                                 'host_mm' => have.to_f.round(1), 'required_mm' => need.to_f,
                                 'delta_mm' => d, 'source' => ins['source'] }
        end
      end
      res.merge('fits' => res['mismatches'].empty?, 'installation' => inst)
    end

    # How much of the body lies BEHIND its anchor plane - the part a niche has
    # to hold. nil when the envelope prints no depth.
    def body_depth_inside(model, installation = nil)
      b = body(model) or return nil
      d = (b['envelope'] || {})['d'] or return nil
      an = body_anchor(model, installation) || {}
      y = an['y_at_body_mm'].to_f
      an['y_from'] == 'back' ? y : d.to_f - y
    end

    # The words a refusal carries: one line per axis, millimetres and page.
    def fit_words(fit)
      return [fit['reason']] if fit['reason']

      fit['mismatches'].map do |m|
        format('%s: needs %g, the host gives %g (%+g mm) - %s', m['axis'], m['required_mm'], m['host_mm'],
               m['delta_mm'], m['source'])
      end
    end

    # ------------------------------------------------------- seam to the engine
    #
    # The ONLY call the cabinet engine makes. It compares the niche a Cesar unit
    # type declares against the machine that was actually specified, and says
    # what disagrees. It returns findings; it does not decide, draw or store.
    def matches_niche?(niche, model, installation = nil)
      o = opening(model, installation)
      return { 'checked' => false, 'reason' => 'no published opening for this model' } unless o

      found = []
      if niche['top_mm'] && o['h'] && (niche['top_mm'].to_f - o['h']).abs > 1
        found << "niche top #{niche['top_mm']} vs published opening height #{o['h']}"
      end
      # THE TOP AND THE HEIGHT ARE TWO QUESTIONS, and a housing that starts on
      # a plinth answers the first one correctly while failing the second. The
      # engine's USA tall niche tops out at 2133.6 - which IS the required 84in
      # from the floor - and begins at the plinth top, so the opening it draws
      # is only 2033.6 tall. Comparing tops alone would have called that a
      # match, so the drawn height is compared too when the caller states it.
      if niche['height_mm'] && o['h'] && (niche['height_mm'].to_f - o['h']).abs > 1
        found << "drawn housing height #{niche['height_mm']} vs required opening height #{o['h']}"
      end
      if niche['depth_mm'] && o['d'] && niche['depth_mm'].to_f < o['d'] - 1
        found << "niche depth #{niche['depth_mm']} is shallower than the required #{o['d']}"
      end
      if niche['width_mm'] && o['w'] && (niche['width_mm'].to_f - o['w']).abs > 1
        found << "niche width #{niche['width_mm']} vs published opening width #{o['w']}"
      end
      if niche['bottom'] != 'floor' && niche['bottom_mm'].to_f > 1
        found << "niche bottom is #{niche['bottom'] || niche['bottom_mm']}, " \
                 'but an appliance housing is measured from the floor'
      end
      { 'checked' => true, 'agrees' => found.empty?, 'findings' => found }
    end
  end
end
