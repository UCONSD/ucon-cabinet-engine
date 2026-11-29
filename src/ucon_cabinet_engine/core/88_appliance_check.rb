# frozen_string_literal: true
#
# UCON Cabinet Engine — core/88_appliance_check.rb  ::  THE ONE SEAM TO THE
# APPLIANCE MODULE, AND IT ONLY EVER ASKS QUESTIONS.
#
# The appliances live in a SEPARATE extension with a separate namespace, a
# separate attribute dictionary and separate data files. That is not tidiness,
# it is the Object Contract: §1.2 forbids commercial data in the CabinetEngine
# dictionary and §1.1 closes the key list, while an appliance record carries a
# manufacturer's price and a dozen keys this contract has never heard of.
#
# So the dependency runs ONE WAY and it is OPTIONAL:
#
#   * nothing in core/ requires the appliance module, and the engine builds,
#     draws and exports exactly as before when it is not installed;
#   * this file never writes an attribute, never draws, never orders. It reads
#     what the generator would draw and reports what disagrees with the
#     appliance maker's published opening;
#   * the appliance module never calls back into the engine.
#
# `available?` is therefore a real question with a useful answer, and every
# entry point below returns `'checked' => false` with a reason rather than
# raising when the answer is no. A missing optional extension is a state, not
# a fault.
#
# Pure Ruby, no SketchUp: the whole thing is reachable from
# tools/test_appliance_seam.rb.

module UCON
  module CabinetEngine
    module ApplianceCheck
      module_function

      # The appliance extension registers UCON::Appliances when it loads. It is
      # a sibling extension in the same Plugins folder, not a file of ours, so
      # this is asked at CALL time and never memoised: a session can install it
      # and reload core without restarting SketchUp.
      def available?
        defined?(::UCON::Appliances) ? true : false
      end

      def unavailable
        { 'checked' => false, 'agrees' => nil, 'findings' => [], 'offers' => [],
          'reason' => 'the UCON Appliances extension is not installed in this session' }
      end

      # WHAT THE ENGINE WOULD ACTUALLY DRAW, in the four numbers the appliance
      # layer knows how to judge. It is deliberately built from the generator's
      # own functions rather than from the registry row: the row states a
      # fragment (`bottom: plinth_top`, sometimes a `top_mm`) and the drawing
      # rule that turns the fragment into a box lives in 60_generator.rb. Read
      # the row instead and the seam would check a niche nobody draws.
      #
      # depth_mm is passed in because the generator takes it from the run when
      # a neighbour is selected and defaults to d.62 otherwise - it is a fact
      # about the placement, not about the unit.
      def drawn_niche(unit, depth_mm = nil)
        stated = unit['appliance_niche']
        {
          'bottom'    => (stated && stated['bottom']) || 'floor',
          'bottom_mm' => Generator.niche_bottom_mm(unit),
          'top_mm'    => Generator.niche_top_mm(unit),
          'height_mm' => Generator.niche_height_mm(unit),
          'width_mm'  => unit['width_mm'],
          'depth_mm'  => depth_mm || Generator::NICHE_DEFAULT_DEPTH_MM
        }
      end

      # THE REVIEW. `unit` is a Registry.lookup row, `model` is the appliance
      # somebody specified. Nothing here decides anything: it returns findings
      # (things that disagree) and offers (things the appliance rules propose),
      # and the caller - a person, at a palette - decides.
      #
      # opts:
      #   'installation'  standard | flush_inset. Absent means the appliance
      #                   module's own default for that model.
      #   'depth_mm'      the run's depth, when a neighbour was selected.
      #   'run_top_mm'    the top of the section the housing stands in, so the
      #                   void above it can be answered. Absent means do not ask.
      #   'front_system'  handle | gola. Absent means read the unit's
      #                   opening_method, which is where the engine keeps it.
      def review(unit, model, opts = {})
        return unavailable unless available?

        a = ::UCON::Appliances
        findings = []
        offers   = []

        # 1. THE GOLA RULE COMES FIRST, because it can CHANGE THE MODEL. A grip
        # recess takes the top of a base opening, so an undercounter machine
        # under one must be the ADA variant - and checking the geometry of a
        # model that is about to be substituted would judge the wrong machine.
        front = opts['front_system'] || unit['opening_method'] || 'handle'
        sub = a.for_front_system(model, front)
        unless sub['ok']
          findings << sub['error']
          (sub['remedies'] || []).each { |r| offers << r }
          return { 'checked' => true, 'agrees' => false, 'model' => model,
                   'findings' => findings, 'offers' => offers }
        end
        if sub['substituted']
          offers << "#{front} front: specify #{sub['model']} rather than #{sub['from']} - " \
                    'a grip recess takes the top of the opening and the ADA variant is the ' \
                    'one that fits under it'
          model = sub['model']
        end

        # 2. THE GEOMETRY. The appliance layer is the sole judge: it holds the
        # published openings and the page each was read from, and this file
        # holds no copy of either. Domain rule 1 applies on that side of the seam
        # exactly as it does on this one.
        niche = drawn_niche(unit, opts['depth_mm'])
        cmp = a.matches_niche?(niche, model, opts['installation'])
        return cmp.merge('model' => model, 'offers' => offers, 'niche' => niche) unless cmp['checked']

        findings.concat(cmp['findings'])

        # 3. THE VOID ABOVE, when the caller says how tall the section is. Not a
        # finding - an unfilled gap above a housing is not a mistake, it is a
        # decision nobody has made yet, and the appliance rules always name
        # something to offer.
        if opts['run_top_mm']
          v = a.void(opts['run_top_mm'], model, opts['installation'])
          if v['applies'] && v['error']
            findings << "#{v['error']}: #{opts['run_top_mm']} - the opening leaves #{v['h']}"
          elsif v['applies'] && v['h'].to_f > 0.5
            offers << "#{v['h'].round(1)} left above the housing: #{v['fill'].join(' or ')}, " \
                      "#{v['material']}, set back #{v['setback_mm']} from the front plane"
          end
        end

        { 'checked' => true, 'agrees' => findings.empty?, 'model' => model,
          'findings' => findings, 'offers' => offers, 'niche' => niche }
      end

      # ------------------------------------------------- the void above, in mm
      #
      # `review` already reports the remainder above a housing, and it reports
      # it as a SENTENCE: "66 left above the housing: filler, carcass, set back
      # 55 from the front plane". That is the right answer for a person and a
      # useless one for the generator, which cannot draw a body from prose.
      # This asks the same question and returns the numbers.
      #
      # It still decides nothing, and the three numbers are all the appliance
      # module's: the HEIGHT is what is left over its published opening, the
      # SETBACK is the appliance rule (a Sub-Zero hinge draws the panel inward),
      # the MATERIAL likewise. The engine owns only where the run's top is.
      #
      # So nothing is drawn until a machine is NAMED - the same shape as B6's
      # run gap, and for the same reason: the number that fixes the body does
      # not exist until somebody says which machine stands there.
      #
      # opts:
      #   'installation'     standard | flush_inset, as in review.
      #   'section_top_mm'   the top of the section the housing stands in.
      #                      Defaults to the unit's own front top.
      def above_housing(unit, model, opts = {})
        return unavailable unless available?

        a   = ::UCON::Appliances
        top = opts['section_top_mm'] ||
              (Generator.base_z_mm(unit) + unit['height_mm'].to_f)
        v = a.void(top, model, opts['installation'])

        unless v['applies']
          return { 'checked' => true, 'applies' => false, 'reason' => v['reason'] }
        end
        if v['error']
          return { 'checked' => true, 'applies' => true, 'error' => v['error'],
                   'h_mm' => v['h'] }
        end

        { 'checked' => true, 'applies' => true, 'model' => model,
          'h_mm' => v['h'], 'bottom_mm' => top - v['h'], 'top_mm' => top,
          'fill' => v['fill'], 'material' => v['material'],
          'setback_mm' => v['setback_mm'] }
      end

      # ------------------------------------------ the cut-out of a column (S7)
      #
      # A COLUMN WITH A CUSTOM-SIZED DOOR (printed p.422 / p.427: CR7744, CK7744)
      # is ordered with its door height, and the catalog leaves that number to the
      # appliance. This asks for it and for nothing else: the published cut-out
      # height for one installation, and the page it was read from. What the
      # column then does with it is Generator.fit_stack, on this side of the seam.
      #
      # THREE ANSWERS, AND ONLY ONE OF THEM RAISES. No module, an old module or a
      # model nobody catalogued is a STATE - the column is drawn nominal and says
      # why (spec S7). An installation the model does not offer is the person's
      # mistake, and a nominal drawing would hide it: that one is refused, with
      # the list. `installation` nil means the module's own default for the model
      # (default_installation - standard for a stainless oven, §3).
      def column_opening(model, installation = nil)
        unless available?
          return { 'checked' => false, 'known' => false,
                   'reason' => 'the UCON Appliances extension is not installed in this session' }
        end
        a = ::UCON::Appliances
        unless a.respond_to?(:find) && a.respond_to?(:installations_for)
          return { 'checked' => false, 'known' => false,
                   'reason' => 'the installed UCON Appliances package is older than this engine' }
        end

        rec = a.find(model)
        unless rec
          return { 'checked' => true, 'known' => false,
                   'reason' => "#{model} is not in the appliance catalog" }
        end
        offered = a.installations_for(model)
        inst = installation.to_s.empty? ? (a.default_installation(model) || offered.first) : installation.to_s
        unless offered.include?(inst)
          raise ArgumentError,
                "#{model}: installation #{inst.inspect} is not offered - the guide prints " \
                "#{offered.empty? ? 'no installation at all' : offered.join(' / ')} for it."
        end
        o = rec['installations'][inst] || {}
        unless o['h']
          return { 'checked' => true, 'known' => false,
                   'reason' => "#{model} #{inst}: no published cut-out height" }
        end

        { 'checked' => true, 'known' => true, 'model' => rec['model'], 'installation' => inst,
          'h_mm' => o['h'].to_f, 'source' => o['source'] }
      end

      # ------------------------------------------------------------ run gaps
      #
      # THE SECOND QUESTION, AND IT IS STILL ONLY A QUESTION. A run gap is a
      # span between two cabinets where a freestanding machine stands on the
      # floor - the guide prints its WIDTH and nothing else, because the machine
      # is not built into anything. B6.
      #
      # WHY THE ENGINE DRAWS IT AND THE APPLIANCE MODULE DOES NOT, decided
      # 2026-08-25: a reservation nobody can see is worse than an empty gap, so
      # the void must carry this contract - and only this tree may write it.
      # A run gap exists only inside a run, and a run is drawn here, so nothing
      # is lost: the appliance module reports the span it did not reserve and
      # names this command. §11's arrow is untouched, and this file still never
      # writes an attribute and never draws.
      #
      # WHAT THE ENGINE MUST STATE, because the guide cannot know it: the run's
      # own depth and the top of the section. Both are measured from the unit
      # beside the gap - never taken from a constant. 610, 620 and 635 are all
      # live depths in this project.
      # AN INSTALLED PACKAGE CAN STILL BE TOO OLD, and that is a state rather
      # than a fault, exactly as an absent one is. It happened on the FIRST run
      # of this in SketchUp: the engine is loaded from the repository by a
      # one-line dev loader, so `Reload core` brings it up to date in a second,
      # while the appliance package is an INSTALLED .rbz COPY that changes only
      # when somebody rebuilds and reinstalls it. Two extensions, two clocks -
      # §11, on purpose - and this is what that costs. Without this guard the
      # caller was handed `undefined method 'run_gap?'`, which reports what Ruby
      # noticed instead of what to do about it.
      def run_gaps_supported?
        available? && ::UCON::Appliances.respond_to?(:run_gap) &&
          ::UCON::Appliances.respond_to?(:run_gap?)
      end

      # nil when the question can be asked; otherwise the sentence a person
      # needs. One place, so the palette and the generator say the same thing.
      def run_gap_reason
        return 'the UCON Appliances extension is not installed in this session' unless available?
        return nil if run_gaps_supported?

        'the installed UCON Appliances package is older than this engine and knows ' \
        'nothing about a run gap. Rebuild it — ruby tools/build_rbz.rb — reinstall ' \
        'the .rbz through Extension Manager, and restart SketchUp.'
      end

      def run_gap(model, opts = {})
        return { 'checked' => false, 'applies' => false, 'reason' => run_gap_reason } unless run_gaps_supported?

        g = ::UCON::Appliances.run_gap(model, opts['installation'],
                                       run_depth_mm: opts['depth_mm'],
                                       section_top_mm: opts['section_top_mm'])
        g.merge('checked' => true, 'model' => model)
      end

      # Every model the appliance layer says stands in a run rather than in an
      # opening. Observation, and the palette's list: a person should not have
      # to type a model number the other tree already knows.
      def run_gap_models
        return [] unless run_gaps_supported?

        ::UCON::Appliances.all.map { |a| a['model'] }.select do |m|
          ::UCON::Appliances.run_gap?(m)
        end
      end

      # THE MIRROR OF run_gap_models. A run gap publishes a width and nothing
      # else; a housing publishes a HEIGHT, and only a machine with one can say
      # how much of our run it leaves over. Sorted, because a list a person
      # picks from must not reorder itself between two openings of the dialog.
      #
      # An old installed package is a STATE here too: `void` and `opening_h`
      # both predate the run-gap work, so this asks for them by name rather
      # than assuming the copy in Plugins is the one in this repository.
      def housing_models
        return [] unless available? &&
                         ::UCON::Appliances.respond_to?(:opening_h) &&
                         ::UCON::Appliances.respond_to?(:void)

        ::UCON::Appliances.all.map { |a| a['model'] }.select do |m|
          next false if ::UCON::Appliances.respond_to?(:run_gap?) &&
                        ::UCON::Appliances.run_gap?(m)

          !::UCON::Appliances.opening_h(m).nil?
        end.sort
      end

      # Every item of a preset that reserves a span instead of filling an
      # opening, in the order the set states them. A set with none returns [],
      # which is a fact and not a failure.
      def run_gaps_in_set(set_key, opts = {})
        unless run_gaps_supported?
          return { 'checked' => false, 'gaps' => [], 'reason' => run_gap_reason }
        end

        set = ::UCON::Appliances.set(set_key)
        unless set
          return { 'checked' => false, 'gaps' => [], 'reason' => "unknown set #{set_key}" }
        end

        gaps = []
        set['items'].each do |it|
          it['qty'].to_i.times do
            g = run_gap(it['model'], opts)
            gaps << g.merge('slot' => it['slot']) if g['applies']
          end
        end
        { 'checked' => true, 'gaps' => gaps }
      end

      # ------------------------------------------------- the wall reservation
      #
      # THE THIRD RESERVATION, AND THE SAME ARROW. A hood publishes no opening at
      # all - `installations` is empty for every PW model, which is the guide
      # speaking and not a gap - so it can be neither a niche nor a run gap, and
      # it still occupies a volume no wall unit may be planned into.
      #
      # The appliance module answers with the envelope and the printed mounting
      # range; THE ENGINE DRAWS, for the reason B6 settled: a reservation nobody
      # can see is worse than an empty wall, and only this tree may write this
      # contract. This file still never writes an attribute and never draws.
      #
      # WHAT THE ENGINE MUST STATE, because the guide cannot know it: where this
      # kitchen's countertop is. And what the PERSON must state, because the
      # guide prints a RANGE rather than a number: how far above it the hood
      # hangs. Neither is defaulted - 762 to 914 is 152 mm of decision.
      #
      # THE OLD-PACKAGE GUARD IS HERE FROM THE FIRST LINE, and that is deliberate.
      # The run gap learned it the expensive way, in the model, as
      # `undefined method 'run_gap?'`: the engine is loaded from the repository by
      # a dev loader and `Reload core` updates it in a second, while the appliance
      # package is an installed .rbz copy that moves only when somebody rebuilds
      # it. On 2026-08-28 the installed copy was 0.2.0 and knew none of this, and
      # a probe said so before a single line of it ran. An installed package that
      # is too old is a STATE, like an absent one, and not a Ruby error.
      def wall_reservations_supported?
        available? && ::UCON::Appliances.respond_to?(:wall_reservation) &&
          ::UCON::Appliances.respond_to?(:wall_reservation_models)
      end

      # nil when the question can be asked; otherwise the sentence a person
      # needs. One place, so the palette and the generator say the same thing.
      def wall_reservation_reason
        return 'the UCON Appliances extension is not installed in this session' unless available?
        return nil if wall_reservations_supported?

        'the installed UCON Appliances package is older than this engine and knows ' \
        'nothing about a hood on a wall. Rebuild it — ruby tools/build_rbz.rb — ' \
        'reinstall the .rbz through Extension Manager, and restart SketchUp.'
      end

      def wall_reservation(model_no, opts = {})
        unless wall_reservations_supported?
          return { 'checked' => false, 'applies' => false, 'reason' => wall_reservation_reason }
        end

        r = ::UCON::Appliances.wall_reservation(
          model_no,
          countertop_mm: opts['countertop_mm'],
          bottom_above_top_mm: opts['bottom_above_top_mm']
        )
        r.merge('checked' => true, 'model' => model_no)
      end

      # Every model the appliance layer says hangs on a wall rather than standing
      # in an opening or in a run. The palette's list, sorted for the same reason
      # housing_models is: a list a person picks from must not reorder itself
      # between two openings of the dialog.
      def wall_reservation_models
        return [] unless wall_reservations_supported?

        ::UCON::Appliances.wall_reservation_models
      end

      # ------------------------------- which machine is that object reserving?
      #
      # A reservation carries its machine in PROSE - "Reserved run gap —
      # DF48650C/S/P" - and prose is not a key. This does not parse it: it asks
      # the appliance module for its list of models and looks for one of THOSE in
      # the text, which is a lookup against a closed list rather than a decode by
      # analogy (domain rule 5's distinction, on the appliance side of the seam).
      #
      # LONGEST MATCH WINS, because DW2451 is a substring of DW2451/ADA and the
      # shorter answer would be confidently wrong. No match returns nil, and every
      # caller must be able to carry on without an answer - not knowing which
      # machine stands there is a normal state, not a fault.
      def model_named_in(text)
        return nil unless available?

        t = text.to_s
        return nil if t.empty?

        ::UCON::Appliances.all.map { |a| a['model'] }
                          .select { |m| t.include?(m) }
                          .max_by(&:length)
      end

      # printed p.144: a wall hood should be AT LEAST AS WIDE as the cooking
      # surface. TWO PUBLISHED NUMBERS AND NEVER A DRAWN ONE - which is the whole
      # point of this method existing at all.
      #
      # WHY IT IS NOT A COMPARISON AGAINST WHAT IS DRAWN, found 2026-08-28 before
      # it ever ran: the south run gap in the Avenida Primavera model is drawn
      # 1220,0 and says why on itself - "(DF48650C/S/P, 0,8 breathing space)". The
      # hood is 1219 and the range is 1219, so p.144 is satisfied exactly - and a
      # check against the DRAWN box would have refused the hood for being 1 mm
      # narrower than our own breathing space. A drawn number carries decisions a
      # published one does not, and comparing across that line is how this project
      # has been wrong before.
      #
      # nil when either side is unknown: a comparison that cannot be made is not a
      # comparison that failed.
      def covers?(hood_model, machine_model)
        return nil unless available?

        hood = ::UCON::Appliances.find(hood_model)
        hw   = hood && hood['envelope'] && hood['envelope']['w']
        mw   = begin
          o = ::UCON::Appliances.opening(machine_model)
          o && o['w']
        end
        return nil unless hw && mw

        hw.to_f >= mw.to_f
      end

      # A SENTENCE FOR A HUMAN, because a hash of findings is not a report.
      # Deliberately not written onto the object: an appliance disagreement is
      # a fact about the SPECIFICATION, and the moment it is stamped into a
      # note it becomes a second copy that outlives the model somebody changed.
      def report(unit, model, opts = {})
        r = review(unit, model, opts)
        return "#{unit['code']}: not checked - #{r['reason']}" unless r['checked']

        head = "#{unit['code']} vs #{r['model']}: " +
               (r['agrees'] ? 'the drawn housing agrees with the published opening' : 'DISAGREES')
        lines = r['findings'].map { |f| "  ! #{f}" } + r['offers'].map { |o| "  > #{o}" }
        ([head] + lines).join("\n")
      end
    end
  end
end
