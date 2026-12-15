# tools/probe_bridge.rb - a POST BOX INTO THE OPEN MODEL. Dev tool, not part of
# either extension: nothing in src/ requires it, it carries no version, and it
# never goes into an .rbz. Load it by hand when you want it:
#
#   load '/Users/andriydemko/dev/ucon-cabinet-engine/tools/probe_bridge.rb'
#
# It then polls tools/probe_inbox/ every POLL_S seconds. A .rb file that
# appears there is run, its console output is captured, the result is written to
# tools/probe_outbox.txt, and the file is moved to tools/probe_inbox/done/ so it
# runs once. Stop it with UCON::ProbeBridge.stop.
#
# WHY: a probe used to mean Andriy typing a load line for every question. The
# bridge cannot type into SketchUp and SketchUp cannot see the bridge, so the
# two meet in the file system, which both can reach.
#
# ---------------------------------------------------------------------------
# EVERY RUN IS ROLLED BACK, AND THAT IS A MECHANISM RATHER THAN A PROMISE.
# The script runs inside start_operation and the ensure block ALWAYS calls
# abort_operation, so anything it drew, moved or deleted is undone by SketchUp
# itself. File writes survive the rollback, which is why a probe's report still
# arrives.
#
# THE ONE HOLE, STATED RATHER THAN HIDDEN: a script that opens and COMMITS an
# operation of its own escapes the rollback - that is how SketchUp works and no
# wrapper here can prevent it. Worse than escaping: the inner commit CLOSES the
# outer operation, so everything the probe did afterwards sticks as well.
#
# MEASURED, NOT REASONED ABOUT, 2026-08-25. 07_wall_h222_build.rb ran UNARMED
# and applied in full - six units built through Generator.build, six moved, six
# erased, all of it permanent. So a probe that touches the engine is not rolled
# back in any part, and calling this "read-only unless armed" was wrong.
#
# THE FIRST DETECTOR WAS ALSO WRONG. It compared model.modified? before and
# after, which says nothing once the model has been edited at all - and it had
# been, so the run above passed in silence. It now compares a STRUCTURAL
# fingerprint: how many entities and definitions the model holds. Those move
# when anything is built, moved or erased, whatever the modified flag says.
#
# WHAT THE ROLLBACK IS STILL GOOD FOR: a probe that only reads and prints. That
# is most of them, and for those the guarantee holds. For anything that calls
# the engine, the honest statement is that it applies, and this file says so.
#
# NARROWED 2026-08-25, later, and by measurement again. The sentence above said
# "calling this read-only unless armed was wrong", which overshot: the rollback
# holds for anything that does not call an engine builder, INCLUDING probes that
# draw. Two runs that seated a reservation with Geometry.box, Contract.write!
# and add_instance - no Generator.build anywhere - were rolled back completely,
# and a later audit found neither of them in the model, the mis-seated first one
# included. No warning printed, correctly: the fingerprint came back unchanged.
#
# So the rule is sharper than "engine work applies, reading does not". It is:
# AN INNER commit_operation CLOSES THE OUTER ONE. Generator.build has one;
# Geometry.box does not. A probe that draws its own boxes is as reversible as
# one that only prints, and a probe that builds an article is not reversible at
# all - not in the part that builds, and not in anything it does afterwards.
#
# WHAT THE FINGERPRINT DOES NOT PROVE, 2026-08-30. Dated and added; the
# paragraphs above stand. Run 115 tripped the warning - positions 382874 ->
# 382653 - and that script contained no write of any kind. Twenty-odd unarmed
# runs before it had never tripped it. The cause was Andriy building in the
# model during the two seconds between the two snapshots: the next run showed
# the definition count had gone 309 -> 313 with no probe touching it.
#
# The detector is still worth having. But the warning's own text names ONE
# cause - "the script committed an operation of its own" - and that is a guess,
# not a reading. The fingerprint proves that SOMETHING changed between two
# instants; it cannot say who. A model open in front of a person is a shared
# model, and this bridge is not the only writer in it.
#
# HOW TO TELL THE TWO APART, and it costs one drop: run a second read-only
# probe. An escaped inner commit repeats - the same script writes again. A
# person's edit does not. Learned rule 20.
#
# THE OPERATION WAS BEING OPENED ON THE WRONG MODEL, 2026-09-02, and this is
# the fix, dated and added rather than folded into the paragraphs above. run_one
# did `model = Sketchup.active_model`, and on this Mac active_model answered with
# a document whose WINDOW WAS CLOSED - a Sub-Zero trade CAD out of ~/Downloads -
# for twenty minutes while 545 stood in front. So start_operation,
# abort_operation and the structural fingerprint were all about a file nobody
# had asked about. For a reading probe that cost nothing. For a writing one it
# was the entire safety net, and the fingerprint would have reported "rolled
# back" while watching the wrong document.
# Account: claude/findings-2026-09-02-active-model-is-not-the-front-window.md.
#
# THE MODEL IS NOW RESOLVED ONCE, IN run_one, BEFORE THE OPERATION OPENS, and
# handed to the probe as UCON::ProbeBridge.model - so the script, the operation
# and the fingerprint all name the same document. It is resolved the way the
# probes already resolve it: ObjectSpace.each_object(Sketchup::Model), matched on
# the title, and REFUSED unless exactly one model answers. A refusal runs
# nothing, opens no operation and writes the candidates it found into the outbox.
#
# WHICH model: a probe says so itself with a line in its own first 4 KB,
#
#   # UCON-MODEL: 30833
#
# and a probe that says nothing gets DEFAULT_TARGET, which is 545. This matters
# because two probes of 2026-09-02 want two different documents - 147 reads 545
# and 148 reads Elda's estimate model - and a bridge with one hard-wired name
# would put the operation back on the wrong one for the second of them.
#
# ARMED MODE is the deliberate exception: UCON::ProbeBridge.arm! makes the next
# ONE run commit instead of abort, and disarms itself immediately afterwards.
# It is for a script that is meant to build something. It is never sticky.
#
# SAVE AFTER AN ARMED RUN - 2026-12-14, Andriy's decision (MK v1.3: 1112c was
# applied, the save did not happen, and the release had to wait). An ARMED probe
# that carries the line
#     # UCON-SAVE: yes
# in its first 4 KB is SAVED right after its commit, by the bridge:
#   * only when the run was ARMED (a rolled-back run is never saved) and the probe
#     did NOT raise - a STOP or an error leaves the model unsaved for a person to look at;
#   * first a byte copy of the file as it is on disk goes to
#     ~/dev/_claude/skp_bak/<model>/<time>_before_<probe>.skp (size checked); no copy, no save;
#   * then model.save, and the result is checked: the file's mtime moved and
#     modified? is false. Every outcome is a SAVE line in the outbox and the log.
# The line is opt-in and visible: the Apply question shows the probe's opening
# comment, so the person pressing Yes sees that it saves.
# ---------------------------------------------------------------------------

module UCON
  module ProbeBridge
    POLL_S = 2
    WATCHDOG_S = 30
    FRONT_ONLY = true
    # The model a probe gets when it names none. A probe names one with a
    # "# UCON-MODEL: <fragment>" line in its own first 4 KB.
    DEFAULT_TARGET = '545_Avenida'
    DIR    = File.join(File.dirname(__FILE__), 'probe_inbox')
    DONE   = File.join(DIR, 'done')
    OUT    = File.join(File.dirname(__FILE__), 'probe_outbox.txt')
    # THE OUTBOX IS OVERWRITTEN EVERY RUN, so two probes dropped together used to
    # cost the first one's answer. The log keeps all of them; the outbox stays a
    # single latest-answer file because that is the one a reader wants open.
    LOG    = File.join(File.dirname(__FILE__), 'probe_log.txt')
    # 2026-12-14: copies of the model file taken before an ARMED run saves it (UCON-SAVE: yes)
    BAK    = File.expand_path('~/dev/_claude/skp_bak')

    class << self
      attr_reader :timer, :runs

      # THE MODEL OF THE RUN IN PROGRESS. A probe reads this instead of asking
      # Sketchup.active_model, and then the script, the operation and the
      # fingerprint are provably about one document. nil outside a run.
      attr_reader :model

      def target
        @target ||= DEFAULT_TARGET
      end

      def target=(fragment)
        @target = fragment.to_s
        puts "UCON probe bridge: default model is now '#{@target}'"
        @target
      end

      def start
        stop
        FileUtils_mkdir(DIR)
        FileUtils_mkdir(DONE)
        @runs ||= 0
        @armed = false
        @want_on = true
        @last_tick = Time.now
        @timer = UI.start_timer(POLL_S, true) { tick }
        # WATCHDOG (2026-11-11, 1791): the poll timer died silently twice with probes waiting in the inbox and Andriy
        # had to type start by hand. A second, trivial timer restarts the poll timer when it has not ticked for
        # WATCHDOG_S. A deliberate stop clears @want_on, so the watchdog leaves a stopped bridge alone.
        UI.stop_timer(@watchdog) if @watchdog
        @watchdog = UI.start_timer(WATCHDOG_S, true) { watchdog }
        Sketchup.status_text = 'UCON probe bridge: ON'
        puts "UCON probe bridge ON - watching #{DIR} every #{POLL_S}s"
        puts '  stop with UCON::ProbeBridge.stop'
        true
      end

      def stop
        @want_on = false
        UI.stop_timer(@timer) if @timer
        @timer = nil
        Sketchup.status_text = 'UCON probe bridge: off'
        true
      end

      def status
        puts(@timer ? "ON, #{@runs.to_i} run(s), armed=#{!!@armed}" : 'off')
        !@timer.nil?
      end

      # The next run COMMITS instead of aborting. One run only.
      def arm!
        @armed = true
        puts 'UCON probe bridge ARMED - the next run will COMMIT, then disarm.'
        true
      end

      private

      def FileUtils_mkdir(path)
        Dir.mkdir(path) unless File.directory?(path)
      end

      # WHICH MODEL THIS PROBE ASKED FOR. Read out of the file's own text before
      # anything is loaded, because the operation has to be open on the right
      # model before the script runs, and only the script knows which it wants.
      def target_for(path)
        head = File.open(path, 'r') { |f| f.read(4096) }.to_s
        want = head[/^[[:blank:]]*#[[:blank:]]*UCON-MODEL[[:blank:]]*:[[:blank:]]*(\S.*?)[[:blank:]]*$/, 1]
        want.nil? || want.empty? ? target : want
      end

      # The probes' own resolver, moved here so there is one of it. Title match,
      # case-insensitive, and the CALLER decides what a count other than one
      # means - this returns the list rather than picking.
      def resolve(fragment)
        rx = Regexp.new(Regexp.escape(fragment.to_s), Regexp::IGNORECASE)
        # FRONT DOCUMENT ONLY (2026-11-11, 1791): on the Mac, ObjectSpace keeps Model objects of documents that are
        # already closed (or were never really opened by Sketchup.open_file); a probe that wrote to one of them
        # crashed SketchUp 2026 three times. A probe now runs only on the active (front) document.
        if FRONT_ONLY
          am = begin
            Sketchup.active_model
          rescue StandardError
            nil
          end
          return(am && am.title.to_s =~ rx ? [am] : [])
        end
        found = []
        ObjectSpace.each_object(Sketchup::Model) do |mm|
          found << mm if mm.title.to_s =~ rx
        end
        # 2026-10-17: a document opened after the bridge started may have no Ruby object yet, so ObjectSpace misses it
        # (AP Main Kitchen, probes 766 / 766b: 0 matches while it was the active document). The active document
        # always has one - count it too.
        am = begin
          Sketchup.active_model
        rescue StandardError
          nil
        end
        found << am if am && am.title.to_s =~ rx && found.none? { |mm| mm.equal?(am) }
        found
      end

      # NOTHING RAN. No operation was opened, so there is nothing to roll back;
      # the file still moves to done/ so the bridge does not retry it forever.
      def refuse(path, name, want, found)
        lines = ["UCON probe bridge - run #{@runs}",
                 "file    : #{name}",
                 "at      : #{Time.now.strftime('%Y-%m-%d %H:%M:%S')}",
                 "REFUSED - #{found.length} model(s) answer to '#{want}', and it must be exactly 1.",
                 '  Nothing was loaded, no operation was opened, nothing was written.',
                 '  Open the document you meant (File > Open, as its own document),',
                 '  or name another with a "# UCON-MODEL: <fragment>" line in the probe.',
                 '-' * 72]
        found.each { |mm| lines << "  candidate: #{mm.title}   #{mm.path}" }
        lines << "  active_model would have said: #{begin
                                                      Sketchup.active_model.title
                                                    rescue StandardError
                                                      '(none)'
                                                    end}"
        write_out(lines)
        File.rename(path, File.join(DONE, "#{@runs}_REFUSED_#{name}"))
        Sketchup.status_text = "UCON probe bridge: run #{@runs} REFUSED - #{name}"
        puts "UCON probe bridge: REFUSED #{name} -> #{OUT}"
      end

      def watchdog
        return unless @want_on
        return if @last_tick && Time.now - @last_tick < WATCHDOG_S

        begin
          UI.stop_timer(@timer) if @timer
        rescue StandardError
          nil
        end
        @last_tick = Time.now
        @timer = UI.start_timer(POLL_S, true) { tick }
        File.open(LOG, 'a') { |f| f.puts "WATCHDOG #{Time.now.strftime('%Y-%m-%d %H:%M:%S')}: poll timer silent, restarted" }
        Sketchup.status_text = 'UCON probe bridge: ON (restarted by watchdog)'
      rescue StandardError
        nil
      end

      def tick
        return unless @timer

        @last_tick = Time.now
        pending = Dir.glob(File.join(DIR, '*.rb')).sort_by { |f| File.mtime(f) }
        return if pending.empty?

        pending.each { |f| run_one(f) }
        @last_tick = Time.now
      rescue StandardError => e
        # A raise inside a SketchUp timer kills the timer without a word, so it
        # is caught here and written down instead.
        write_out(["BRIDGE ERROR: #{e.class}: #{e.message}", *e.backtrace.first(8)])
      end

      def run_one(path)
        @runs = @runs.to_i + 1
        name   = File.basename(path)
        armed  = @armed
        @armed = false
        save_req = armed && (File.open(path, 'r') { |f| f.read(4096) }.to_s =~ /^[[:blank:]]*#[[:blank:]]*UCON-SAVE[[:blank:]]*:[[:blank:]]*yes\b/i ? true : false)

        # RESOLVED ONCE, HERE, BEFORE THE OPERATION OPENS - see the header.
        # Everything below uses this one object: the operation, the fingerprint,
        # the header line, and the probe itself through .model.
        want  = target_for(path)
        found = resolve(want)
        if found.length != 1
          refuse(path, name, want, found)
          return
        end
        model  = found.first
        @model = model
        # A STRUCTURAL FINGERPRINT, not model.modified?. See the header: the flag
        # is already true in any model somebody has been working in, so it could
        # not tell an aborted run from an applied one.
        before = fingerprint(model)
        buf    = StringIO.new
        old    = $stdout
        head   = ["UCON probe bridge - run #{@runs}",
                  "file    : #{name}",
                  "at      : #{Time.now.strftime('%Y-%m-%d %H:%M:%S')}",
                  "mode    : #{armed ? 'ARMED - this run COMMITS' : 'rolled back (abort_operation)'}",
                  "model   : #{model.title}   (asked for '#{want}', 1 match)",
                  "on disk : #{File.basename(model.path.to_s.empty? ? '(unsaved)' : model.path)}",
                  # PRINTED, AND DELIBERATELY NOT USED. When these two disagree
                  # the 2026-09-02 finding is happening again, and the run is
                  # still correct - which is the whole point of printing it.
                  "active  : #{begin
                                 Sketchup.active_model.title
                               rescue StandardError
                                 '(none)'
                               end}   - NOT USED",
                  # THE CODE IN MEMORY, NOT THE CODE ON DISK, and the difference
                  # has already cost one wrong conclusion: an export rule was
                  # fixed in the file, the probe ran against the version
                  # SketchUp still held, and the result read as the fix not
                  # working. core_stamp is the newest mtime among the core
                  # files, so a stamp OLDER than an edit you just made means
                  # Reload core has not been pressed.
                  "core    : #{begin
                                 UCON::CabinetEngine.version_line
                               rescue StandardError
                                 '(engine not loaded)'
                               end}",
                  '-' * 72]
        body = []

        model.start_operation("UCON probe #{name}", true)
        begin
          $stdout = buf
          load path
        rescue StandardError, ScriptError => e
          body << "RAISED: #{e.class}: #{e.message}"
          body.concat(e.backtrace.first(12).map { |l| "  #{l}" })
        ensure
          $stdout = old
          if armed
            model.commit_operation
          else
            model.abort_operation
          end
          @model = nil
        end

        if save_req
          raised = body.any? { |l| l.start_with?('RAISED:') }
          head.insert(4, raised ? 'SAVE    : NOT saved - the probe raised after the commit had opened; look at the model, then save or Edit > Undo by hand' :
                                  save_with_backup(model, name))
        end
        body.unshift(buf.string) unless buf.string.empty?
        after = fingerprint(model)
        if !armed && after != before
          head.insert(4, 'WARNING: THIS RUN APPLIED. THE ROLLBACK DID NOT HOLD.')
          head.insert(5, format('  entities %d -> %d, definitions %d -> %d, positions %d -> %d.',
                               before[0], after[0], before[1], after[1], before[2], after[2]))
          head.insert(6, '  The script committed an operation of its own - Generator.build does -')
          head.insert(7, '  and that commit closes the outer operation this bridge opened.')
        end

        write_out(head + body)
        File.rename(path, File.join(DONE, "#{@runs}_#{name}"))
        Sketchup.status_text = "UCON probe bridge: run #{@runs} - #{name}"
        puts "UCON probe bridge: ran #{name} -> #{OUT}"
      end

      # One SAVE line for the outbox. Copy first, then save, then check the save happened.
      def save_with_backup(model, name)
        path = model.path.to_s
        return 'SAVE    : NOT saved - the model has no file yet (never saved); save it by hand' if path.empty? || !File.file?(path)

        dir = File.join(BAK, File.basename(path, '.skp'))
        FileUtils.mkdir_p(dir)
        bak = File.join(dir, "#{Time.now.strftime('%Y%m%d-%H%M%S')}_before_#{File.basename(name, '.rb')}.skp")
        FileUtils.cp(path, bak)
        return "SAVE    : NOT saved - the backup copy is incomplete (#{File.size(bak)} of #{File.size(path)} bytes): #{bak}" unless File.size(bak) == File.size(path)

        t0 = File.mtime(path)
        ok = model.save
        t1 = File.mtime(path)
        if ok && t1 > t0 && !model.modified?
          "SAVE    : saved #{File.basename(path)} (#{File.size(path)} bytes, #{t1.strftime('%H:%M:%S')}); before-copy #{bak} (#{File.size(bak)} bytes)"
        else
          "SAVE    : FAILED (save=#{ok.inspect}, mtime #{t0.strftime('%H:%M:%S')} -> #{t1.strftime('%H:%M:%S')}, modified?=#{model.modified?}) - save by hand; before-copy #{bak}"
        end
      rescue StandardError => e
        "SAVE    : FAILED #{e.class}: #{e.message} - save by hand"
      end

      # COUNTS ALONE MISS A MOVE, and the first version of this method said so in
      # its own comment and then shipped anyway - which is the shape of bug this
      # bridge exists to catch, so it is fixed rather than noted. The third
      # figure is the summed origin of every top-level instance, rounded to the
      # millimetre: a build or an erase moves the counts, a MOVE moves this.
      #
      # Rounded, and to a coarse unit on purpose. An exact float sum would differ on
      # nothing at all and cry wolf on every run; a millimetre is finer than any
      # move anybody makes on purpose and coarser than any noise.
      def fingerprint(model)
        pos = 0.0
        model.entities.each do |e|
          next unless e.is_a?(Sketchup::ComponentInstance) || e.is_a?(Sketchup::Group)

          o = e.transformation.origin
          pos += o.x.to_f + o.y.to_f + o.z.to_f
        end
        [model.entities.length, model.definitions.length, (pos * 25.4).round]
      end

      def write_out(lines)
        text = lines.join("\n")
        File.open(OUT, 'w') { |f| f.puts(text) }
        File.open(LOG, 'a') { |f| f.puts(text); f.puts("\n#{'=' * 72}\n") }
      end
    end
  end
end

require 'stringio'
require 'fileutils'
UCON::ProbeBridge.start
