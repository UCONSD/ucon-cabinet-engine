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
    VERSION = '0.13.0'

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

    BODY_SOURCES = %w[vendor_skp vendor_rfa_converted parametric].freeze
    VENDOR_SOURCES = %w[vendor_skp community vendor_rfa_converted].freeze
    # A4 (Andriy, 2026-11-28): the order a vendor body is looked for - the
    # manufacturer's SKP, then a model from the community (3D Warehouse, chosen
    # by a person and recorded), then a converted RFA shell ONLY where the
    # model says allow_converted: true, then the planning box. The catalogue
    # holds one `vendor` slot (manufacturer or community, whichever exists),
    # so the first two are one lookup today.
    VENDOR_ORDER = %w[vendor_skp community vendor_rfa_converted planning].freeze
    # Which way the file's face looks -> the turn about Z that makes it look
    # toward -y (the engine's front). The community TCM24PS faces +x.
    FRONT_TURN_DEG = { '-y' => 0, '+y' => 180, '+x' => -90, '-x' => 90 }.freeze
    BODY_MODES = %w[planning vendor].freeze
    BODY_HOSTS = %w[niche worktop hood_insert none].freeze
    BODY_MATERIALS = %w[APPLIANCE_STEEL APPLIANCE_GLASS_BLACK APPLIANCE_PANEL APPLIANCE_DARK].freeze

    # A2, 2026-11-28 (Andriy, decision 1): EVERY MODEL HAS TWO BODIES. `planning`
    # is the printed box - what a plan is worked in; `vendor` is the
    # manufacturer's own 3D file - what the finished model shows. The block
    # keeps what both share (host, envelope, anchor) at its top and each
    # variant beside it, so a printed number is written once. Where the
    # manufacturer publishes no SKP, `vendor` is null and `vendor_absent` says
    # why: an empty slot with no reason reads as an oversight.
    def body(model)
      a = find(model)
      a && a['body']
    end

    def vendor_body?(model)
      !vendor_spec(model).nil?
    end

    # A3 (decision 3): A FILE CONVERTED FROM THE MANUFACTURER'S RFA. Four
    # models publish only DWG / RFA; Andriy converts the RFA through Revit and
    # drops the result in cad/converted/<MODEL>.<ext>. The catalogue already
    # carries `convertible_from`, so the day the file appears the model has a
    # vendor body WITHOUT a code change - this is the lookup that makes it so.
    # vendor_root is the repository root; nil (the default headless) means
    # nothing on disk is looked at and a convertible model stays a box.
    CONVERTED_EXTS = %w[.skp .dwg .dae .ifc].freeze

    def vendor_root
      @vendor_root
    end

    def vendor_root=(dir)
      @vendor_root = dir
    end

    # A4 (Andriy, 2026-11-28): a converted RFA is a body only where the model
    # says allow_converted: true. The Thermador shells were 2 206 and 1 440
    # faces with no detail (probe 1023rb) - worse than the box, so the four
    # convertible models say false, and set_body_mode(:vendor) for a whole
    # model leaves them as they are. The file is still FOUND (this lookup);
    # it is only not drawn.
    def converted_file(model)
      b = body(model) or return nil
      cf = b['convertible_from'] or return nil
      return nil unless vendor_root && cf['converted_dir']

      CONVERTED_EXTS.each do |ext|
        rel = File.join(cf['converted_dir'], "#{model}#{ext}")
        return rel if File.file?(File.join(vendor_root, rel))
      end
      nil
    end

    # The vendor variant as drawn: the catalogue's own, or one made from a
    # converted file. The made one says where it came from and that its front
    # is assumed, because nobody has looked at that file yet.
    def vendor_spec(model)
      b = body(model) or return nil
      return b['vendor'] if b['vendor']

      cf = b['convertible_from']
      return nil unless cf && cf['allow_converted'] == true

      rel = converted_file(model) or return nil
      { 'source' => 'vendor_rfa_converted', 'file' => rel, 'front' => cf['front'] || '-y',
        'front_status' => cf['front_status'], 'converted_from' => cf['rfa'], 'conversion' => cf['conversion'],
        'light_file' => light_file_for(rel, model) }
    end

    # ------------------------------------------- the light copy (A3, pure)
    #
    # Decisions 1-2: the manufacturer's mesh is triangulated (every flat face
    # is a fan of triangles with a visible diagonal) and heavy (PCG366W 41 518
    # faces, 0 soft edges). prepare_vendor in vendor_light.rb makes a light
    # copy ONCE per model; these are its rules, so the suite can see them.
    DETAILS = %w[light original].freeze

    def light_rules
      rules['vendor_light'] || {}
    end

    # <brand>/cad/_ucon_light/<MODEL>.skp - beside the brand's other CAD, and
    # under sources/ like every vendor file (git-ignored, one per machine).
    def light_file_for(vendor_file, model)
      head = vendor_file.to_s.split('/cad/').first
      "#{head}/cad/_ucon_light/#{model.to_s.gsub(/[^A-Za-z0-9]/, '_')}.skp"
    end

    def light_file(model)
      v = vendor_spec(model) or return nil
      v['light_file'] || light_file_for(v['file'], model)
    end

    # Which file a vendor body loads, and the line when it is not the light
    # one. mtimes are numbers (Time#to_f) or nil for a missing file.
    def light_choice(detail, original_mtime, light_mtime)
      det = (detail || 'light').to_s
      return [nil, "detail #{detail.inspect} is not one of #{DETAILS.join(', ')}"] unless DETAILS.include?(det)
      return ['original', nil] if det == 'original'
      return ['original', 'light copy not prepared - the original manufacturer file is used (run prepare_vendor)'] if light_mtime.nil?
      if original_mtime && light_mtime < original_mtime
        return ['original', 'light copy is OLDER than the manufacturer file - the original is used (run prepare_vendor again)']
      end

      ['light', nil]
    end

    # The file a vendor body loads for one detail, on this machine: the light
    # copy when it exists and is not older than the original, else the
    # original with the line that says why. Needs vendor_root.
    #   { 'detail' => 'light'|'original', 'file' => rel, 'why' => words|nil }
    def vendor_file_choice(model, detail = nil)
      v = vendor_spec(model) or return { 'detail' => nil, 'file' => nil, 'why' => "#{model}: no manufacturer 3D" }
      mt = lambda do |rel|
        p = vendor_root && rel && File.join(vendor_root, rel)
        p && File.file?(p) ? File.mtime(p).to_f : nil
      end
      lf = light_file(model)
      got, why = light_choice(detail, mt.call(v['file']), mt.call(lf))
      return { 'detail' => nil, 'file' => nil, 'why' => why } unless got

      if got == 'light'
        # A6.3: a copy made under other rules is SAID to be stale, never
        # rebuilt here - prepare_vendor is a deliberate step with a report.
        meta_path = File.join(vendor_root, lf.sub(/\.skp\z/, '.json'))
        meta = begin
          File.file?(meta_path) ? JSON.parse(File.read(meta_path)) : nil
        rescue JSON::ParserError
          nil
        end
        why = light_copy_stale_words(model, meta)
        return { 'detail' => got, 'file' => lf, 'why' => why }
      end

      { 'detail' => got, 'file' => got == 'light' ? lf : v['file'], 'why' => why && "#{model}: #{why}" }
    end

    # A6.3: the light copy is STALE when it was made with another erase_deg or
    # another revision of the vendor_light rules (rules.json vendor_light.version)
    # than the ones in force. meta: its <MODEL>.json, parsed, or nil. Returns
    # the line for put_body's findings, or nil when the copy is current. A copy
    # from before A6 has neither key - it erased edges up to coplanar_deg, so
    # it is stale by definition, and the line says that rather than guessing.
    def light_copy_stale_words(model, meta)
      want_v = light_rules['version']
      want_e = erase_tol_deg(nil)
      return "#{model}: light copy has no <MODEL>.json beside it - the rules it was made with are unknown; run prepare_vendor('#{model}') again" unless meta.is_a?(Hash)

      got_v = meta['light_rules_version']
      got_e = (meta['params'] || {})['erase_deg']
      diffs = []
      diffs << "rules revision #{got_v.nil? ? 'none (before A6)' : got_v} vs #{want_v}" unless got_v == want_v
      diffs << "erase_deg #{got_e.nil? ? 'none (before A6)' : format('%g', got_e)} vs #{format('%g', want_e)}" unless got_e && (got_e.to_f - want_e).abs < 1e-9
      return nil if diffs.empty?

      "#{model}: light copy is STALE - made with #{diffs.join(', ')} - it is still used; run prepare_vendor('#{model}') again to rebuild it"
    end

    # The angle between two normals, in degrees. Vectors as [x, y, z].
    def normal_angle_deg(n1, n2)
      dot = n1.zip(n2).map { |a, b| a * b }.sum
      l = Math.sqrt(n1.map { |a| a * a }.sum) * Math.sqrt(n2.map { |a| a * a }.sum)
      return 180.0 if l.zero?

      Math.acos([[dot / l, 1.0].min, -1.0].max) * 180.0 / Math::PI
    end

    # Step 1: the edge between two faces goes when they are one plane of one
    # material (front and back both). Never an edge with one face or three.
    def merge_edge?(normals, materials, tol_deg: nil)
      tol = (tol_deg || light_rules['coplanar_deg'] || 0.5).to_f
      return false unless normals.size == 2 && materials.size == 2
      return false unless materials[0] == materials[1]

      normal_angle_deg(normals[0], normals[1]) < tol
    end

    # A4, probe 1028: STEP 1 MADE HOLES. Erasing every coplanar edge at once
    # lost 0.3 .. 10 % of the face area on three models and GAINED 1.2 % on
    # PCG366W, so all four copies were refused. The edge now goes only when
    # the merge cannot change the topology: exactly two faces, not one face on
    # both sides (a slit inside a merged ring), and the two faces share no
    # vertex but the edge's own two ends - a second shared vertex means the
    # merged loop would touch itself (a hole or a pinch), which is the case
    # SketchUp cannot heal into one face. shared_vertices is that count.
    def safe_merge_edge?(normals, materials, shared_vertices:, same_face: false, tol_deg: nil)
      return false if same_face
      return false unless shared_vertices == 2

      merge_edge?(normals, materials, tol_deg: tol_deg)
    end

    # A6.1 (probe 1034r, five files): EVERY broken merge was two faces at
    # 0.058922 .. 0.499708 deg that SketchUp did not take as one plane - it
    # deleted both on the erase - and none below 0.02 deg. coplanar_deg 0.5 is
    # OUR word for "looks flat" and stays the hiding rule; erasing needs
    # SketchUp's own, much tighter one, which it does not publish. erase_deg is
    # the working number from those data (rules.json says so beside it).
    def erase_tol_deg(erase_deg)
      (erase_deg || light_rules['erase_deg'] || 0.02).to_f
    end

    # What the merge does with an edge between two faces: :erase (one plane by
    # the tight test - the merge may try it), :hide (flat to the eye, not to
    # SketchUp - soft + smooth + hidden later, never erased), nil (not a
    # coplanar edge at all). Same materials rule as merge_edge?.
    def merge_decision(normals, materials, erase_deg: nil, coplanar_deg: nil)
      return nil unless merge_edge?(normals, materials, tol_deg: coplanar_deg)

      merge_edge?(normals, materials, tol_deg: erase_tol_deg(erase_deg)) ? :erase : :hide
    end

    # A6.2 (probe 1034r: 25 probe_gone on five files). The check looked through
    # ONE other edge of each old face; when a neighbouring merge in the same
    # batch left that edge collinear with another at a vertex of degree two,
    # SketchUp joined the two into one edge and the probe edge object was gone -
    # the merge had healed, the check could not see it, and the edge was put
    # back. Now every other edge of each old face is kept, in order, and the
    # first one still valid is the probe. side1 / side2: one entry per probe
    # edge, nil when it is no longer valid, else the faces it borders now.
    # Returns [alive, faces bounded by both probes]. Not alive only when NO edge
    # of an old face survived - that is still probe_gone.
    def probe_faces(side1, side2)
      a = side1.to_a.compact.first
      b = side2.to_a.compact.first
      return [false, []] unless a && b

      [true, a & b]
    end

    # ...and after the erase, the two faces must be ONE face with the sum of
    # their areas (merge_area_tol_ratio, 0.01 %). areas: the faces found where
    # the two used to be. Anything else - no face, two, a face larger than the
    # sum (a hole closed over) - and the edge is put back.
    def merge_healed?(area1, area2, areas, tol_ratio: nil)
      return false unless areas.size == 1

      want = area1.to_f + area2.to_f
      return false unless want.positive?

      rt = (tol_ratio || light_rules['merge_area_tol_ratio'] || 0.0001).to_f
      ((areas[0].to_f - want) / want).abs <= rt
    end

    # A5.3 (probe 1030r): ALL FIVE COPIES WENT smooth_only AND THE REPORT COULD
    # NOT SAY WHY - "could not be put back" was one number. These name the
    # failure. merge_healed? stays THE decision; merge_fail_reason only says,
    # for a merge that did not heal, which of the spec's four cases it was:
    #   probe_gone  - a probe edge (another edge of an old face) was erased by a
    #                 neighbouring erase; the check had nothing to look through
    #   no_face     - no face is bounded by both probe edges: SketchUp DELETED the
    #                 two faces instead of merging them
    #   two_faces   - two faces there; `two_faces_one_matches` when one of them
    #                 has exactly the summed area - the merge DID heal, and both
    #                 probe edges also border a face merged in the same batch (two
    #                 pairs side by side in a quad grid): a false refusal of the
    #                 CHECK, not of the geometry. Then the edge is put back.
    #   area_lost / area_gained - one face, the area is off
    # Not run in SketchUp by the session that wrote it - probe 1033.
    MERGE_FAIL_REASONS = %w[probe_gone no_face two_faces two_faces_one_matches area_lost area_gained].freeze
    RESTORE_FAIL_REASONS = %w[no_line no_face_at_line one_face_at_line more_faces_at_line areas_differ raised].freeze

    def merge_fail_reason(area1, area2, areas, probes_valid: true, tol_ratio: nil)
      return 'probe_gone' unless probes_valid
      return nil if merge_healed?(area1, area2, areas, tol_ratio: tol_ratio)
      return 'no_face' if areas.empty?
      if areas.size >= 2
        hit = areas.any? { |a| merge_healed?(area1, area2, [a], tol_ratio: tol_ratio) }
        return hit ? 'two_faces_one_matches' : 'two_faces'
      end
      areas[0].to_f > area1.to_f + area2.to_f ? 'area_gained' : 'area_lost'
    end

    # Why an erased edge could not be put back; nil = it was. faces_at_line: the
    # face count of the edge add_line returned (nil - add_line returned none).
    # The same test restore_edge! made in A4 - two faces with the two old areas,
    # either order - only with the failure named. add_line does not FIND faces:
    # where SketchUp deleted the two faces, the line comes back with none.
    def restore_fail_reason(faces_at_line, areas, area1, area2, tol_ratio: nil)
      return 'no_line' if faces_at_line.nil?
      return 'no_face_at_line' if faces_at_line.zero?
      return 'one_face_at_line' if faces_at_line == 1
      return 'more_faces_at_line' if faces_at_line > 2

      ok = ->(x, y) { merge_healed?(x, 0, [y], tol_ratio: tol_ratio) }
      return nil if (ok.call(area1, areas[0]) && ok.call(area2, areas[1])) || (ok.call(area1, areas[1]) && ok.call(area2, areas[0]))

      'areas_differ'
    end

    # How far the far vertices of one face lie from the other face's plane, in
    # mm. plane [a, b, c, d] (Face#plane, inches; normalised here in case it is
    # not), points [[x, y, z]] in inches. Whether SketchUp merges two faces
    # depends on ITS coplanarity test, not on coplanar_deg - this number and
    # the angle are what probe 1033 compares between healed and failed merges.
    def plane_gap_mm(plane, points)
      a, b, c, d = plane.map(&:to_f)
      l = Math.sqrt(a * a + b * b + c * c)
      return 0.0 if l.zero? || points.empty?

      points.map { |x, y, z| ((a * x + b * y + c * z + d) / l).abs * 25.4 }.max
    end

    # The merge counters, fresh: the A4 five plus the A5 reasons and the range
    # of angle and plane gap seen on merges that healed and on those that did not.
    def new_merge_stat
      { 'erased' => 0, 'unsafe' => 0, 'restored' => 0, 'broken' => 0, 'hidden' => 0,
        'why_not_healed' => {}, 'why_not_put_back' => {}, 'rounds' => 0,
        'kept_angle' => 0, 'probe_fallback' => 0, 'erase_deg' => nil,
        'healed_deg_max' => nil, 'failed_deg_min' => nil, 'failed_deg_max' => nil,
        'healed_gap_mm_max' => nil, 'failed_gap_mm_min' => nil, 'failed_gap_mm_max' => nil }
    end

    # One merge counted: healed (reason nil) or the reason, its angle and gap.
    def note_merge!(stat, reason, deg, gap_mm)
      ext = lambda do |key, val, fn|
        next if val.nil?

        stat[key] = stat[key].nil? ? val.to_f.round(6) : [stat[key], val.to_f.round(6)].send(fn)
      end
      if reason.nil?
        ext.call('healed_deg_max', deg, :max)
        ext.call('healed_gap_mm_max', gap_mm, :max)
      else
        (stat['why_not_healed'] ||= {})[reason] = stat['why_not_healed'][reason].to_i + 1
        ext.call('failed_deg_min', deg, :min)
        ext.call('failed_deg_max', deg, :max)
        ext.call('failed_gap_mm_min', gap_mm, :min)
        ext.call('failed_gap_mm_max', gap_mm, :max)
      end
      stat
    end

    # A5.2 (probe 1030 / 1031r): A REPLACED BODY LEFT ITS TREE BEHIND. After
    # set_body_mode / put_body the file grew 9 551 113 -> 13 563 817 bytes: 219
    # definitions, 100 522 faces, three copies of the PCG366W mesh at 41 518
    # faces each. purge_brought! (A3) asked `instances.empty?` of each candidate
    # and removed only what said yes; a nested definition still counted the
    # instance inside a parent that was itself unused, and a definition the
    # module never recorded was not a candidate at all.
    #
    # THE RULE, PURE, so the suite sees it (bodies.rb only reads the model into
    # these three arguments and removes what comes back):
    #   tree  {name => [names of the definitions instanced in it]} - every
    #         definition in the model, foreign ones included
    #   roots [names instanced in the model's own entities]
    #   owned [names this module brought] - UCON_BODY_*, the BROUGHT_DEFINITIONS
    #         list, or the BROUGHT_BY mark on the definition (A5)
    # A definition is USED when it is reachable from the roots (what
    # count_used_instances counts - a walk, not SketchUp's counter, so the rule
    # is the same headless and in the model). Removed: owned AND unused, and
    # NOT nested in any definition that stays - a foreign definition, used or
    # not, never loses an instance to this purge. Returned parents first, so
    # each definition is removed after everything that held it.
    def purge_plan(tree, roots, owned)
      used = {}
      todo = roots.to_a.dup
      until todo.empty?
        n = todo.shift
        next if used[n]

        used[n] = true
        todo.concat(tree[n].to_a)
      end
      dead = {}
      owned.to_a.each { |n| dead[n] = true if tree.key?(n) && !used[n] }
      parents = Hash.new { |h, k| h[k] = [] }
      tree.each { |par, kids| kids.to_a.uniq.each { |k| parents[k] << par unless k == par } }
      loop do
        keep = dead.keys.select { |n| parents[n].any? { |par| !dead[par] } }
        break if keep.empty?

        keep.each { |n| dead.delete(n) }
      end
      order = []
      left = dead.keys.sort
      until left.empty?
        ready = left.select { |n| parents[n].none? { |par| dead[par] && !order.include?(par) } }
        ready = [left.first] if ready.empty? # a cycle cannot occur in SketchUp; never loop forever
        order.concat(ready)
        left -= ready
      end
      order
    end

    # Materials the module brought that nothing left in the model uses.
    def purge_materials_plan(owned, used_names)
      u = used_names.to_a
      owned.to_a.uniq.reject { |n| u.include?(n) }.sort
    end

    def purge_words(defs, faces, mats, kept_foreign: 0)
      w = format('appliance bodies: %d unused definitions (%d faces) and %d materials removed - only what the appliance ' \
                 'module brought, unused, and held by nothing that stays', defs, faces, mats)
      kept_foreign.positive? ? "#{w}; #{kept_foreign} unused definitions NOT brought by the module left as they are" : w
    end

    # The mode a light copy is saved in. 'merged': the safe merge went through
    # and the copy passed its checks. 'smooth_only': it did not (an edge that
    # could not be put back, or the whole copy failed bounds / area), so the
    # copy is made again from the original with NO edge erased - coplanar
    # edges are soft + smooth + hidden, the geometry is the original's.
    def light_mode(broken_edges, merged_problems)
      broken_edges.to_i.zero? && merged_problems.to_a.empty? ? 'merged' : 'smooth_only'
    end

    def light_mode_words(model, mode, merge)
      m = merge || {}
      base = format('%s: light copy mode %s - %d coplanar edges erased, %d skipped as unsafe, %d put back, %d could not be put back',
                    model, mode.to_s.upcase, m['erased'].to_i, m['unsafe'].to_i, m['restored'].to_i, m['broken'].to_i)
      # A6.3: what the angle rule left standing, and how many rounds it took.
      # An A4/A5-shaped stat (no erase_deg) prints as before.
      unless m['erase_deg'].nil?
        base += format('; %d coplanar edges kept (angle >= erase_deg %g, soft + smooth + hidden, never erased); %d rounds',
                       m['kept_angle'].to_i, m['erase_deg'].to_f, m['rounds'].to_i)
        base += format('; %d merges checked through a second probe edge', m['probe_fallback'].to_i) if m['probe_fallback'].to_i.positive?
      end
      why = merge_why_words(m)
      base = "#{base}#{why}" unless why.empty?
      return base if mode == 'merged'

      "#{base}; the merged attempt was discarded and the copy made again from the original with no edge erased " \
        "(#{m['hidden'].to_i} coplanar edges soft + smooth + hidden)"
    end

    # A5.3: the reasons and the ranges, as one tail for the MODE line. Empty
    # when nothing failed (or the stat predates A5).
    def merge_why_words(m)
      h = m['why_not_healed'] || {}
      r = m['why_not_put_back'] || {}
      return '' if h.empty? && r.empty?

      list = ->(x) { x.sort_by { |k, v| [-v, k] }.map { |k, v| "#{k} #{v}" }.join(', ') }
      out = "; in round #{m['rounds'].to_i}: not healed - #{list.call(h)}"
      out += "; not put back - #{list.call(r)}" unless r.empty?
      rng = ->(a, b) { a.nil? ? 'none' : (b.nil? || a == b ? format('%g', a) : format('%g..%g', a, b)) }
      out + format('; angle deg healed max %s, failed %s; plane gap mm healed max %s, failed %s',
                   rng.call(m['healed_deg_max'], nil), rng.call(m['failed_deg_min'], m['failed_deg_max']),
                   rng.call(m['healed_gap_mm_max'], nil), rng.call(m['failed_gap_mm_min'], m['failed_gap_mm_max']))
    end

    # A5.4 (probe 1030): the manufacturer's file and the printed envelope differ
    # on five axes, and the engine says so at every insertion. Each one is
    # either explained in the catalogue - vendor.file_vs_print: axis, cause,
    # cause_source, and what part stays unexplained - or it stays the A2
    # warning. The line is printed EITHER WAY: a known cause is not a reason to
    # stop saying the file is not the page.
    def vendor_dims_words(model, axis, file_mm, printed_mm, env_source)
      v = (body(model) || {})['vendor'] || {}
      known = (v['file_vs_print'] || []).find { |r| r['axis'] == axis.to_s }
      base = format('%s: the vendor file is %g along %s, the page prints %g (%s)', model, file_mm, axis, printed_mm, env_source)
      return "#{base} - check its orientation in the probe" unless known && known['cause']

      tail = known['unexplained'] ? "; NOT explained: #{known['unexplained']}" : ''
      "#{base} - known: #{known['cause']} (#{known['cause_source']})#{tail}"
    end

    # A5.4: the words a community body's DEFINITION carries, so Entity Info
    # shows them (the instance NOTES alone are not shown there). nil for any
    # other source.
    def community_description(model)
      v = (body(model) || {})['vendor'] || {}
      return nil unless v['source'] == 'community'

      c = v['community'] || {}
      "COMMUNITY MODEL, NOT THE MANUFACTURER'S FILE - #{c['from']}: \"#{c['component']}\" " \
        "(chosen by #{c['chosen_by']}, #{c['chosen_on']}; author #{c['author'] || 'not recorded'})"
    end

    # A4: a vendor body drawn before 0.9.0 has no BODY_DETAIL (probe 1028);
    # it was the original file - there was nothing else then.
    def body_detail_shown(mode, detail)
      return nil unless mode.to_s == 'vendor'

      d = detail.to_s
      d.empty? ? 'original' : d
    end

    def front_turn_deg(front)
      FRONT_TURN_DEG[front.to_s]
    end

    # Step 2: an edge between faces closer than the threshold is soft and
    # smooth; at or above it the edge is a real crease and stays drawn.
    def soft_edge?(normals, threshold_deg: nil)
      thr = (threshold_deg || light_rules['soft_deg'] || 20).to_f
      return false unless normals.size == 2

      normal_angle_deg(normals[0], normals[1]) < thr
    end

    # Step 3: a texture becomes its average colour. Pixels [r, g, b(, a)];
    # a fully transparent pixel says nothing about the colour and is skipped.
    def average_rgb(pixels)
      seen = pixels.reject { |p| p.size > 3 && p[3].to_i.zero? }
      return nil if seen.empty?

      (0..2).map { |k| (seen.map { |p| p[k].to_f }.sum / seen.size).round }
    end

    # Colours within tol on every channel are one material. Returns, for each
    # input, the index of the colour it is merged into (the first of its kind).
    def color_groups(colors, tol: nil)
      t = (tol || light_rules['color_tol'] || 8).to_f
      reps = []
      colors.map do |c|
        hit = reps.find { |i| (0..2).all? { |k| (colors[i][k].to_f - c[k].to_f).abs <= t } }
        hit || (reps << colors.index(c)).last
      end
    end

    # The copy is refused - and the original kept - when its bounds moved or
    # its area shrank (a merge that made a hole). Boxes as {'w','d','h'} mm.
    def light_copy_problems(model, before, after)
      out = []
      tol = (light_rules['bounds_tol_mm'] || 0.1).to_f
      %w[w d h].each do |k|
        dv = (after[k].to_f - before[k].to_f).abs
        out << format('%s: the light copy is %.2f along %s, the original %.2f - %.2f apart (> %g)', model, after[k].to_f, k,
                      before[k].to_f, dv, tol) if dv > tol
      end
      if before['area'] && after['area'] && before['area'].to_f.positive?
        lost = (before['area'].to_f - after['area'].to_f) / before['area'].to_f
        rt = (light_rules['area_tol_ratio'] || 0.001).to_f
        if lost > rt
          out << format('%s: the light copy lost %.3f%% of the face area (> %g%%) - a merge made a hole', model, lost * 100, rt * 100)
        elsif -lost > rt
          # PCG366W, probe 1028: the area GREW. A merge closed a hole over
          # (a face where there was none) - as much a failure as a hole.
          out << format('%s: the light copy GAINED %.3f%% of the face area (> %g%%) - a merge closed a hole over', model,
                        -lost * 100, rt * 100)
        end
      end
      out
    end

    # Before / after, in one line per model, and the line that proposes the
    # next step when the copy is still heavy - proposed, never done.
    def light_report_words(model, before, after)
      keys = %w[faces edges soft_edges materials textures bytes]
      row = keys.map { |k| format('%s %s -> %s', k, before[k].inspect, after[k].inspect) }.join(', ')
      out = ["#{model}: #{row}"]
      lim = (light_rules['faces_followup'] || 15_000).to_i
      if after['faces'].to_i > lim
        out << "#{model}: still #{after['faces']} faces after merging and smoothing (> #{lim}) - no decimation was done; " \
               'the next step would be a decimated copy with a stated tolerance, a separate task for Andriy to say yes to'
      end
      out
    end

    # A3, spec §4: A TRIM FRAME MUST NOT LEAVE A COLUMN OPENING IT FITS IN.
    # The frame covers a cutout's edges by design when the cutout is smaller
    # than it (488 < 498), so an axis where the opening is SMALLER than the
    # frame is a seam line, not a refusal. Where the opening is larger (CR7757:
    # 600 against 498) the frame sits in it, and a frame below its floor lies on
    # the front under it - that is refused with the number. Parts in the body
    # frame; the body is centred on the opening and stands on its floor.
    def trim_frame_check(model, installation, opening_w, opening_h, body_w)
      res = { 'mismatches' => [], 'seam' => [], 'remainder' => nil }
      parts = body_parts(model, installation).select { |p| p['when_installation'] && p['d'].to_f.zero? }
      return res if parts.empty? || opening_w.nil? || opening_h.nil?

      src = parts.map { |p| p['source'].to_s[/\A\S+ p\.\d+/] }.compact.first
      x0 = parts.map { |p| p['x'].to_f }.min - body_w.to_f / 2.0
      x1 = parts.map { |p| p['x'].to_f + p['w'].to_f }.max - body_w.to_f / 2.0
      z0 = parts.map { |p| p['z'].to_f }.min
      z1 = parts.map { |p| p['z'].to_f + p['h'].to_f }.max
      half = opening_w.to_f / 2.0
      out = lambda do |axis, by, fits_inside|
        next if by <= 0.05

        row = { 'axis' => axis, 'host_mm' => nil, 'required_mm' => nil, 'delta_mm' => by.round(1), 'source' => src }
        row['words'] = format('%s by %g mm - the frame fits inside this opening and must not lie on the front around it - %s', axis, by.round(1), src)
        if fits_inside
          res['mismatches'] << row
        else
          res['seam'] << format('%s by %g - the opening is smaller than the frame, which covers its edge by design', axis, by.round(1))
        end
      end
      fits_w = (x1 - x0) <= opening_w.to_f + 0.05
      fits_h = (z1 - z0) <= opening_h.to_f + 0.05
      out.call('trim frame below the opening floor', -z0, fits_h)
      out.call('trim frame above the opening top', z1 - opening_h.to_f, fits_h)
      out.call('trim frame left of the opening', -half - x0, fits_w)
      out.call('trim frame right of the opening', x1 - half, fits_w)
      res['remainder'] = { 'below' => z0.round(1), 'above' => (opening_h.to_f - z1).round(1),
                           'left' => (x0 + half).round(1), 'right' => (half - x1).round(1) }
      res
    end

    # Which variant a request gets, and - when it is not the one asked for -
    # the line that says so. Default: the manufacturer's file where there is
    # one (decision 1: the finished model shows the vendor's machine).
    def body_mode_for(model, requested = nil)
      b = body(model) or return [nil, "#{model}: no body block"]
      req = requested.nil? ? nil : requested.to_s
      return [nil, "body #{requested.inspect} is not one of #{BODY_MODES.join(', ')}"] if req && !BODY_MODES.include?(req)
      return ['planning', nil] if req == 'planning'
      return ['vendor', nil] if vendor_spec(model)

      why = b['vendor_absent'] || 'no manufacturer 3D in the catalogue'
      ['planning', "#{model}: #{req ? 'manufacturer 3D asked for, none exists' : 'no manufacturer 3D'} - " \
                   "drawn as the planning box (#{why})"]
    end

    # One variant as one flat hash - the shape the drawing layer reads. A
    # variant's own anchor keys (a vendor file whose origin is the worktop
    # plane) lie on top of the shared anchor; both sources are kept.
    def body_view(model, mode = 'planning')
      b = body(model) or return nil
      v = mode.to_s == 'vendor' ? vendor_spec(model) : b['planning']
      return nil unless v

      view = b.reject { |k, _| %w[planning vendor vendor_absent anchor convertible_from].include?(k) }
      view = view.merge(v.reject { |k, _| k == 'anchor' }).merge('mode' => mode.to_s)
      view['anchor'] = (b['anchor'] || {}).merge(v['anchor'] || {}) { |k, a, o| k == 'source' ? "#{a}; #{o}" : o }
      view
    end

    # The anchor for one installation and one variant: the shared anchor, the
    # variant's keys over it, that installation's printed overrides on top (an
    # oven's flush face is 25 mm further out than its standard one).
    def body_anchor(model, installation = nil, mode: 'planning')
      v = body_view(model, mode) || body_view(model, 'planning') or return nil
      base = v['anchor'] || {}
      over = (base['installations'] || {})[installation.to_s] || {}
      base.reject { |k, _| k == 'installations' }.merge(over)
    end

    # The planning parts drawn for one installation: a trim kit exists only
    # where the installation that needs it was chosen.
    def body_parts(model, installation = nil)
      b = body(model) or return []
      inst = (installation || default_installation(model) || 'standard').to_s
      ((b['planning'] || {})['parts'] || []).select { |p| p['when_installation'].nil? || p['when_installation'] == inst }
    end

    # Everything wrong with one body block, in words. [] is a clean block. The
    # suite runs it over every model; the SketchUp layer runs it before
    # drawing, so a broken block is refused, never half-drawn.
    def body_problems(model)
      b = body(model)
      return ["#{model}: no body block"] unless b

      out = []
      out << "#{model}: body host #{b['host'].inspect} is not one of #{BODY_HOSTS.join(', ')}" unless BODY_HOSTS.include?(b['host'])
      env = b['envelope'] || {}
      out << "#{model}: the envelope names no page" unless env['source'].to_s.match?(/p\.\d+/)
      %w[w d].each { |k| out << "#{model}: envelope #{k} is not a number" unless env[k].is_a?(Numeric) && env[k].positive? }
      out << "#{model}: the anchor names no source" unless (b['anchor'] || {})['source'].to_s.strip != ''
      plan = b['planning']
      if !plan.is_a?(Hash)
        out << "#{model}: no planning body - every model has the printed box (decision 1, 2026-11-28)"
      else
        out << "#{model}: the planning body is not parametric" unless plan['source'] == 'parametric'
        parts = plan['parts'] || []
        out << "#{model}: the planning body has no parts" if parts.empty?
        parts.each do |p|
          out << "#{model}: part #{p['name']} names no page" unless p['source'].to_s.match?(/p\.\d+/)
          out << "#{model}: part #{p['name']} uses #{p['material']}, not an appliance material" unless BODY_MATERIALS.include?(p['material'])
          %w[x y z w d h].each do |k|
            out << "#{model}: part #{p['name']} #{k} is not a number" unless p[k].is_a?(Numeric)
          end
          out << "#{model}: part #{p['name']} has no extent" if [p['w'], p['d'], p['h']].count { |v| v.to_f.zero? } > 1
        end
      end
      v = b['vendor']
      if v.nil?
        out << "#{model}: no vendor body and no reason why (vendor_absent)" if b['vendor_absent'].to_s.strip.empty?
      else
        out << "#{model}: the vendor body is not one of #{VENDOR_SOURCES.join(', ')}" unless VENDOR_SOURCES.include?(v['source'])
        if %w[vendor_skp community].include?(v['source'])
          out << "#{model}: a vendor body names no .skp file" unless v['file'].to_s.end_with?('.skp')
        elsif !CONVERTED_EXTS.include?(File.extname(v['file'].to_s).downcase)
          out << "#{model}: a converted vendor file is not one of #{CONVERTED_EXTS.join(' ')}"
        end
        if v['light_file'] && !v['light_file'].to_s.include?('/_ucon_light/')
          out << "#{model}: the light copy is not under _ucon_light/"
        end
        out << "#{model}: a vendor body does not say which way its front faces" unless FRONT_TURN_DEG.key?(v['front'])
        if v['source'] == 'community'
          c = v['community'] || {}
          %w[from component chosen_by chosen_on].each do |k|
            out << "#{model}: a community body does not record #{k}" if c[k].to_s.strip.empty?
          end
          out << "#{model}: a community body must say it is not the manufacturer's file" unless c['not_manufacturer'] == true
          out << "#{model}: a community body outside cad/community/" unless v['file'].to_s.include?('/cad/community/')
        end
        out << "#{model}: a vendor body outside sources/" unless v['file'].to_s.start_with?('sources/')
      end
      if (cf = b['convertible_from'])
        out << "#{model}: convertible_from names no .rfa" unless cf['rfa'].to_s.end_with?('.rfa')
        out << "#{model}: convertible_from names no converted_dir" unless cf['converted_dir'].to_s.end_with?('/converted')
        out << "#{model}: convertible_from without a conversion record" unless cf['conversion'].is_a?(Hash)
        out << "#{model}: convertible_from does not say allow_converted true / false" unless [true, false].include?(cf['allow_converted'])
        out << "#{model}: convertible_from outside sources/" unless cf['rfa'].to_s.start_with?('sources/')
      end
      unless b['host'] == 'none'
        an = b['anchor'] || {}
        %w[x z].each { |k| out << "#{model}: the anchor states no #{k}" if an[k].nil? }
      end
      out
    end

    # ------------------------------------------------------- the documents
    #
    # A2 (decision 3): the manufacturer's papers travel with the model. Each
    # names a file under sources/ (git-ignored - it is on one machine and maybe
    # not the other) and the BSH document number its name starts with. Numbers
    # are NOT copied from a spec sheet into the catalogue without the design
    # guide agreeing; the sheet is kept to be opened, not to be mined.
    DOCUMENT_KINDS = %w[spec_sheet cad_archive design_guide].freeze
    # A7 (Dacor): a brand with no design guide and no CAD ships manuals
    # instead. They are optional - Thermador has none recorded - but a manual
    # that IS named is checked like any other paper, or a wrong path would sit
    # in the catalogue unseen.
    OPTIONAL_DOCUMENT_KINDS = %w[installation_manual mounting_manual].freeze

    def documents(model)
      a = find(model)
      a && a['documents']
    end

    # root: the repository root. nil -> the files are not looked for (the
    # suite passes nil on a machine without sources/ and says so).
    def document_problems(model, root: nil)
      d = documents(model)
      return ["#{model}: no documents block"] unless d.is_a?(Hash)

      out = []
      DOCUMENT_KINDS.each { |k| out << "#{model}: documents has no #{k} entry" unless d[k].is_a?(Hash) }
      files = DOCUMENT_KINDS.map { |k| [k, d[k]] } + (d['other_cad_archives'] || []).map { |x| ['other_cad_archive', x] }
      files += OPTIONAL_DOCUMENT_KINDS.select { |k| d.key?(k) }.map { |k| [k, d[k]] }
      files.each do |k, x|
        next unless x.is_a?(Hash)

        f = x['file']
        if f.nil?
          out << "#{model}: #{k} has neither a file nor a status" if x['status'].to_s.strip.empty?
          next
        end
        out << "#{model}: #{k} #{f} is outside sources/" unless f.start_with?('sources/')
        if x['doc_no'] && !File.basename(f).start_with?(x['doc_no'])
          out << "#{model}: #{k} doc_no #{x['doc_no']} is not the number its file name starts with"
        end
        out << "#{model}: #{k} #{f} is not on this machine" if root && !File.file?(File.join(root, f))
      end
      out
    end

    # The spec sheet to open, or why there is none: [path, nil] / [nil, words].
    def spec_sheet_path(model, root)
      d = documents(model) or return [nil, "#{model}: no documents block"]
      s = d['spec_sheet'] || {}
      return [nil, "#{model}: no spec sheet - #{s['status'] || 'not recorded'}"] unless s['file']

      path = File.join(root, s['file'])
      return [nil, "#{model}: spec sheet not on this machine - #{s['file']} (sources/ is not in git)"] unless File.file?(path)

      [path, nil]
    end

    # --------------------------------------------- hosts, measured (pure)
    #
    # The SketchUp layer reads groups out of an engine definition and hands
    # their boxes in here as {'name', 'x0','x1','y0','y1','z0','z1'} in mm, in
    # the unit's own frame. What is DECIDED about them is decided here, where
    # the suite can see it.

    def seating
      rules['body_seating'] || {}
    end

    # The unit's body without its symbols. probe 1020: BL2150's definition
    # bounds reached y -1191 against a carcass ending at -650, because the
    # SYM_* opening symbols (door swings on the plan) live inside the
    # definition. A rangetop seated by those bounds stood 521 mm in front of
    # the cabinet. So the box is the union of what is built - carcass, fronts,
    # plinth - and nothing that only describes motion.
    UNIT_BOX_PARTS = /\A(CARCASS|FRONT|PLINTH)/.freeze

    def unit_box(parts)
      used = parts.select { |p| p['name'].to_s.match?(UNIT_BOX_PARTS) }
      if used.empty?
        return { 'error' => 'no CARCASS, FRONT or PLINTH group in the unit - its definition bounds include the ' \
                            'opening symbols and are not the cabinet' }
      end

      box = {}
      %w[x y z].each do |a|
        box["#{a}0"] = used.map { |p| p["#{a}0"].to_f }.min
        box["#{a}1"] = used.map { |p| p["#{a}1"].to_f }.max
      end
      carcass = parts.find { |p| p['name'] == 'CARCASS' }
      box.merge('from' => used.map { |p| p['name'] }.uniq,
                'ignored' => parts.map { |p| p['name'].to_s }.select { |n| n.start_with?('SYM_') }.uniq,
                'carcass' => carcass)
    end

    # A COLUMN WITH AN APPLIANCE OPENING (probe 1020: CR7744, CR7757). The
    # engine draws no niche instance there - the opening is a group inside the
    # column's definition, APPLIANCE_OPENING_<h>, on the fronts plane. Two
    # openings stacked with no front between them are one aperture: a
    # combination oven takes both.
    OPENING_SLOT = /\AAPPLIANCE_OPENING/.freeze

    def column_slots(parts)
      parts.select { |p| p['name'].to_s.match?(OPENING_SLOT) }.sort_by { |p| p['z0'].to_f }
    end

    def column_apertures(slots, tol: 1.0)
      out = []
      slots.sort_by { |s| s['z0'].to_f }.each do |s|
        last = out.last
        if last && (s['z0'].to_f - last['z1']).abs <= tol
          last['z1'] = s['z1'].to_f
          last['slots'] << s['name']
          last['x0'] = [last['x0'], s['x0'].to_f].max
          last['x1'] = [last['x1'], s['x1'].to_f].min
        else
          out << { 'slots' => [s['name']], 'x0' => s['x0'].to_f, 'x1' => s['x1'].to_f, 'y0' => s['y0'].to_f,
                   'y1' => s['y1'].to_f, 'z0' => s['z0'].to_f, 'z1' => s['z1'].to_f }
        end
      end
      out
    end

    # opening: nil -> the one aperture there is, or a refusal naming the
    # choices; n -> the n-th opening from the bottom, alone (an oven in one of
    # CR7744's two 600 openings). Never a guess between two.
    def pick_column_aperture(name, slots, opening: nil)
      return { 'error' => "#{name}: the column has no APPLIANCE_OPENING group - not a column built for an appliance" } if slots.empty?

      if opening
        i = opening.to_i
        s = slots[i - 1] if i >= 1
        return column_apertures([s]).first if s

        return { 'error' => "#{name}: opening #{opening.inspect} - the column has #{slots.size} (1 = lowest)" }
      end
      aps = column_apertures(slots)
      return aps.first if aps.size == 1

      list = aps.each_with_index.map { |a, k| format('%d: %s z %g..%g', k + 1, a['slots'].join('+'), a['z0'], a['z1']) }
      { 'error' => "#{name}: #{aps.size} separate appliance openings (#{list.join('; ')}) - say which with opening: " \
                   "(1..#{slots.size}, 1 = lowest)" }
    end

    # Decision 5 (Andriy, 2026-11-28): 610 by the carcass is the least an
    # American machine needs. Shallower is a finding; 610 and more is silent.
    def carcass_depth_words(name, depth_mm)
      min = seating['min_carcass_depth_mm']
      return [] if min.nil? || depth_mm.nil? || depth_mm.to_f >= min.to_f - 0.5

      [format('%s: carcass depth %g is shallower than %g, the minimum for American appliances (%s)',
              name, depth_mm.to_f.round(1), min, seating['source'])]
    end

    # Where the wall is, in the unit's frame (y grows toward the wall). Stated
    # by the caller, or the carcass back plus a stated gap; the answer says
    # which, because a drawing must not pass a statement off as a measurement.
    def wall_plane(cabinet_back_y, wall_y_mm: nil, wall_gap_mm: nil)
      if wall_y_mm
        { 'y' => wall_y_mm.to_f, 'how' => "the wall at y #{wall_y_mm} in the unit's frame - STATED by the caller" }
      else
        gap = (wall_gap_mm || seating['wall_gap_default_mm'] || 0).to_f
        { 'y' => cabinet_back_y.to_f + gap,
          'how' => format('the wall taken at the carcass back + %g - %s', gap,
                          wall_gap_mm ? 'gap STATED by the caller' : 'no wall measured, gap defaulted') }
      end
    end

    # THE BODY FRAME'S ORIGIN, in the host frame, from the anchor. Moved here
    # from bodies.rb in A2 so the seating can be checked without SketchUp.
    # frame: {'w','d','z0'} (or the flat array the definition stores).
    def body_origin(h, model, installation, frame, mode: 'planning', backsplash_mm: nil, adhesive_mm: nil)
      an = body_anchor(model, installation, mode: mode)
      fr = frame.is_a?(Hash) ? frame : Hash[*frame]
      w = fr['w'].to_f
      d = fr['d'].to_f
      ox = h['x_center'] - w / 2.0
      plane = case an['y']
              when 'carcass_front' then h['carcass_front_y']
              when 'fronts' then h['fronts_y']
              when 'worktop_front' then h['worktop_front_y']
              when 'cabinet_back' then h['cabinet_back_y']
              when 'cutout_center' then h['y_center']
              when 'wall_backsplash'
                h['wall_y'] - (backsplash_mm || an['backsplash_mm']).to_f - (adhesive_mm || an['adhesive_mm']).to_f
              end
      raise "#{model}: the host gives no plane for anchor y #{an['y']}" if plane.nil?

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
      raise "#{model}: the host gives no datum for anchor z #{an['z']}" if datum.nil?

      z_at = an['z_from'] == 'skp_origin' ? fr['z0'].to_f : an['z_at_body_mm'].to_f
      [ox, oy, datum - z_at]
    end

    # Decision 4: a rangetop standing proud of the worktop edge is NORMAL -
    # the knobs are on its face. Said with its number, never as an error.
    def overhang_words(model, h, body_front_y)
      return [] unless h['worktop_front_y']

      over = (h['worktop_front_y'] - body_front_y).round(1)
      if over.positive?
        [format('%s stands %g in front of the worktop edge - normal for a rangetop, its controls are on its face ' \
                '(decision 4, 2026-11-28)', model, over)]
      else
        [format('%s: its front is %g behind the worktop edge', model, -over)]
      end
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
      # A2: a column with an APPLIANCE_OPENING is a niche the engine did not
      # draw as its own instance - a niche body goes into it.
      if want != kind && !(want == "niche" && kind == "column_opening")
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
when 'column_opening'
  # The opening in a column is a CUTOUT in a cabinet face, so the
  # published cutout is what is compared - the face of an oven or a
  # coffee machine stands on the fronts around it. Depth as in a niche:
  # only what lies behind the fronts plane.
  o = opening(model, inst)
  return res.merge('fits' => false, 'reason' => "#{model} publishes no opening for #{inst}") unless o

  too.call('opening width', host['width_mm'], o['w'], o['source'])
  too.call('opening height', host['height_mm'], o['h'], o['source'])
  tf = trim_frame_check(model, inst, host['width_mm'], host['height_mm'], (b['envelope'] || {})['w'])
  res['mismatches'].concat(tf['mismatches'])
  res['seam'].concat(tf['seam'])
  res['trim_frame'] = tf['remainder']
  inside = body_depth_inside(model, inst)
  if inside && host['depth_mm'] && inside - host['depth_mm'].to_f > tol_mm
    too.call('depth behind the fronts', host['depth_mm'], inside, (b['envelope'] || {})['source'])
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
        next m['words'] if m['words']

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
