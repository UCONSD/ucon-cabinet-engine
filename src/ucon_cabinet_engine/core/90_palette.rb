# frozen_string_literal: true
#
# UCON Cabinet Engine — core/90_palette.rb
#
# Floating tool palette. Lives in core, so unlike the Extensions menu it is
# fully reload-safe: new buttons appear after Reload core, no SketchUp restart
# ever needed. The menu stays as a cold entry point; day to day, this palette
# is the front door.

module UCON
  module CabinetEngine
    module Palette
      module_function

      def show
        @dialog&.close rescue nil
        # RESIZABLE, and tall enough for its own content. It was fixed at
        # 240x360 and not resizable, which was fine until the palette grew a
        # row: the buttons fell off the bottom and there was no way to get them
        # back. A window that cannot be resized has to be right forever, and
        # nothing here is finished enough for that.
        #
        # The preferences_key is bumped with the size. SketchUp remembers the
        # last geometry PER KEY, so a stale 240x360 would be restored over any
        # new default and the fix would look like it had not worked.
        @dialog = UI::HtmlDialog.new(
          dialog_title: 'UCON Cabinet Engine', preferences_key: 'UCONPalette2',
          style: UI::HtmlDialog::STYLE_UTILITY,
          width: 260, height: 470,
          min_width: 230, min_height: 260,
          resizable: true
        )
        @dialog.set_html(html)
        @dialog.add_action_callback('build_by_code') { |_| show_picker }
        @dialog.add_action_callback('panel')  { |_| Panel.show }
        # Named export_order, not export: `export` is a reserved word in
        # JavaScript, and sketchup.export() is the kind of thing that works
        # until a browser engine decides it should not.
        @dialog.add_action_callback('export_order') { |_| ExportRun.run }
        # SketchUp -> Metron, stage 2 (2026-10-29): one room JSON per room group carrying UCON_METRON. core/89_metron_run.
        @dialog.add_action_callback('export_metron') { |_| MetronRun.run }
        # B6. The span between two cabinets where a freestanding machine stands.
        # The list comes from the appliance module when it is installed, because
        # nobody should have to type a model number the other tree already
        # holds; with no module there is nothing to offer and the button says so
        # rather than opening an empty box.
        # THE WORKTOP. Everything about it is measured except the thickness,
        # which no model can be measured for - core/08_project.rb. If it has not
        # been stated, ask once here rather than defaulting: a slab drawn at a
        # number nobody chose is a wrong elevation that looks like a right one.
        @dialog.add_action_callback('worktop') { |_| stamp_tops_from_dialog }
        @dialog.add_action_callback('sink') { |_| mark_sink_from_dialog }
        # THE TAGS. A model whose bodies are all on Layer0 has exactly one
        # drawing in it - 2026-08-29, 56 of 59. The pass is re-runnable and
        # refuses more than it does; core/66_retag.rb carries the reasons.
        @dialog.add_action_callback('retag') do |_|
          begin
            result = Retag.run
            UI.messagebox("UCON - Retag model\n\n" + Retag.report(result))
          rescue StandardError => e
            UI.messagebox("Retag failed and nothing was changed.\n\n#{e.class}: #{e.message}")
          end
        end
        # THE OTHER HALF OF THE RETAG QUESTION, 2026-08-31. Retag asks "what of
        # OURS is untagged"; this asks "what is here at all that no rule owns",
        # which is the question that would have found the fridge plinth in one
        # click instead of a day. Read-only: it opens a window and selects what
        # you click, and writes nothing anywhere.
        @dialog.add_action_callback('orphans') do |_|
          begin
            Report.show
          rescue StandardError => e
            UI.messagebox("The report could not be built.\n\n#{e.class}: #{e.message}")
          end
        end
        @dialog.add_action_callback('reserve_run_gap') do |_|
          begin
            models = ApplianceCheck.run_gap_models
            if models.empty?
              why = ApplianceCheck.run_gap_reason ||
                    'it knows no machine that stands in a run'
              UI.messagebox("Nothing to reserve.\n\n#{why.to_s.capitalize}.\n\n" \
                            'The width of a run gap is the appliance maker\'s number, ' \
                            'and this extension does not hold it.')
            else
              su = Sketchup.active_model
              # The worktop is a PROJECT number: no model here draws one, so it
              # cannot be measured, and it is not the same for two kitchens. It
              # is asked once and kept on the model - core/08_project.rb.
              stated = Project.worktop_t_mm(su)
              answer = UI.inputbox(
                ['Machine standing in the gap', 'Worktop thickness, mm — stated, nothing draws it'],
                [models.first, stated ? stated.round.to_s : ''],
                [models.join('|'), ''], 'Reserve a run gap'
              )
              if answer
                Project.worktop_t_mm!(answer[1], su)
                Generator.build_run_gap(answer[0], su)
              end
            end
          rescue StandardError => e
            UI.messagebox("Nothing was reserved.\n\n#{e.message}")
          end
        end
        @dialog.add_action_callback('reserve_wall') do |_|
          begin
            models = ApplianceCheck.wall_reservation_models
            if models.empty?
              why = ApplianceCheck.wall_reservation_reason ||
                    'it knows no machine that hangs on a wall'
              UI.messagebox("Nothing to reserve.\n\n#{why.to_s.capitalize}.\n\n" \
                            'The envelope of a hood and the height it hangs at are the ' \
                            'appliance maker\'s numbers, and this extension does not hold them.')
            else
              su = Sketchup.active_model
              # THE RANGE IS OFFERED AND NOT PRE-ANSWERED. Wolf printed p.144
              # gives 762 to 914 from the bottom of the hood to the countertop,
              # and the field opens EMPTY on purpose: a prefilled 762 is a
              # default wearing a question's clothes, and 152 mm of decision
              # would then be made by whoever pressed OK without reading.
              answer = UI.inputbox(
                ['Machine hanging on the wall',
                 'Bottom above the countertop, mm — 762 to 914, printed as a range'],
                [models.first, ''],
                [models.join('|'), ''], 'Reserve a wall volume'
              )
              if answer
                if answer[1].to_s.strip.empty?
                  UI.messagebox("Nothing was reserved.\n\n" \
                                'Wolf printed p.144 gives the mounting height as a RANGE, ' \
                                '762 to 914 above the countertop. A range is a decision, so ' \
                                'nothing here chooses it for you.')
                else
                  Generator.build_wall_reservation(answer[0], su,
                                                   bottom_above_top_mm: answer[1].to_f)
                end
              end
            end
          rescue StandardError => e
            UI.messagebox("Nothing was reserved.\n\n#{e.message}")
          end
        end
        # CUSTOM ELEMENTS BY UCON (core 1.9.37, spec 2026-11-27 S6 row 9). The
        # palette builds only in the "awaiting factory estimate" mode, and says
        # so in the one choice it offers: an estimate maps every piece to a row,
        # which an input box cannot hold - that build goes through
        # Generator.build_custom with rows:. Nothing is pre-answered: W, H, D
        # open empty, as the hood reservation's height does.
        @dialog.add_action_callback('custom_hood') do |_|
          begin
            inserts = CustomUcon.insert_models
            answer = UI.inputbox(
              ['Insert (appliance catalog)', 'Width W, mm (600-1219)', 'Height H, mm (600-1300)',
               'Depth D, mm (390-650)', 'Front', 'Bottom above the floor, mm', 'Codes'],
              [inserts.first.to_s, '', '', '', 'clips', '', 'awaiting factory estimate'],
              [inserts.join('|'), '', '', '', 'clips|hinged_2', '', 'awaiting factory estimate'],
              'Hood box (custom insert) - Custom elements by UCON'
            )
            if answer
              Generator.build_custom('UCON-CUSTOM-HOOD', Sketchup.active_model,
                                     insert: answer[0], width_mm: answer[1], height_mm: answer[2],
                                     depth_mm: answer[3], front: answer[4],
                                     mount_bottom_mm: (answer[5].to_s.strip.empty? ? nil : answer[5].to_f),
                                     estimate: CustomUcon::PENDING)
            end
          rescue StandardError => e
            UI.messagebox("Nothing was built.\n\n#{e.message}")
          end
        end
        # The tool lives in core, so it arrives with a Reload core - no restart.
        @dialog.add_action_callback('place') do |_|
          begin
            PlaceTool.start
          rescue StandardError => e
            UI.messagebox("Placement failed:\n\n#{e.message}")
          end
        end
        @dialog.add_action_callback('symbols') do |_, mode|
          Symbols.show_mode(Sketchup.active_model, mode.to_sym)
        end
        @dialog.add_action_callback('thin') do |_|
          Symbols.toggle_thin_lines(Sketchup.active_model)
        end
        # THE PAIR. `Reload core` kills the bridge's timer, so the button that
        # puts it back sits beside the button that breaks it. Never arms - see
        # core/95_dev_bridge.rb for why that is not an oversight.
        @dialog.add_action_callback('reload_bridge') do |_|
          begin
            DevBridge.reload!
            # REPORTED FROM THE TIMER, NOT FROM THE RETURN VALUE. `load` returning
            # true says the file was read, not that a timer is ticking.
            # Learned rule 13: a record of an outside action is only true if
            # something checks it.
            #
            # AND IT IS NOT A MESSAGEBOX. A modal blocks SketchUp's timer loop,
            # and the thing being reported IS a timer - the first press left the
            # queued probe unrun for four minutes behind a dialog that said the
            # bridge was on. Status bar and console; see core/95_dev_bridge.rb.
            DevBridge.announce
          rescue StandardError => e
            UI.messagebox("The probe bridge was not reloaded.\n\n#{e.message}")
          end
        end
        # THE CONFIRMED ARM (2026-10-07). Shows the one waiting *_ARMED.rb.hold,
        # asks Yes/No, and only on Yes arms and releases THAT file. The question
        # comes before anything changes, so the modal cannot hold up a run.
        # See core/95_dev_bridge.rb.
        @dialog.add_action_callback('apply_probe') do |_|
          begin
            hold = DevBridge.waiting_probe
            if UI.messagebox(DevBridge.confirm_text(hold), MB_YESNO) == IDYES
              DevBridge.arm_and_release!(hold)
            end
          rescue StandardError => e
            UI.messagebox("Nothing was applied.\n\n#{e.message}")
          end
        end
        @dialog.add_action_callback('reload') do |_|
          begin
            files = CabinetEngine.load_core
            @dialog.execute_script("setVersion(#{CabinetEngine.version_line.inspect})")
            UI.messagebox("Core reloaded — #{CabinetEngine.version_line}\n#{files.length} file(s).")
          rescue StandardError => e
            UI.messagebox("Reload failed:\n\n#{e.message}")
          end
        end
        @dialog.show
        @dialog.execute_script("setVersion(#{CabinetEngine.version_line.inspect})")
        nil
      end

      NOT_DECIDED = 'not decided yet'

      # WHICH MACHINE STANDS BEHIND THIS FRONT, and asked ONLY where the answer
      # changes what gets drawn. A front that states a housing leaves a
      # remainder above it in a 2200 run - 66 mm behind a Designer column, 73
      # behind a Classic - and that height is the MACHINE'S, not ours. Without a
      # name there is nothing to draw, so the question is worth one dialog.
      # Every other code is built exactly as before and is never asked.
      #
      # "not decided yet" is a real answer and it is the DEFAULT, deliberately:
      # a run is usually drawn before the appliance is chosen, and a forced pick
      # would put a number on the sheet nobody has agreed to. Cancel means the
      # same thing. The niche note still says what is missing and why.
      def appliance_for(code)
        unit  = Registry.lookup(code)
        niche = unit['appliance_niche']
        return nil unless unit['object_class'] == 'appliance_front' && niche && niche['top_mm']

        models = ApplianceCheck.housing_models
        return nil if models.empty?

        answer = UI.inputbox(
          ['Machine standing in this housing'], [NOT_DECIDED],
          [([NOT_DECIDED] + models).join('|')],
          'Which machine? — it decides the filler above it'
        )
        return nil unless answer && answer[0] != NOT_DECIDED

        answer[0]
      rescue StandardError
        # An unknown code, an absent appliance module, a dialog that could not
        # open: none of them is a reason not to build the front. The remainder
        # simply goes undrawn, which is what happened before this existed.
        nil
      end

      def show_picker
        require 'json'
        @picker&.close rescue nil
        @picker = UI::HtmlDialog.new(
          dialog_title: 'UCON — Build unit', preferences_key: 'UCONPicker',
          style: UI::HtmlDialog::STYLE_UTILITY, width: 360, height: 470,
          resizable: true
        )
        @picker.set_html(picker_html(picker_catalog, picker_gaps, @picker_inches))
        # The switch survives a reopen. Nothing about it reaches the model or
        # an order - it is a way of READING sizes, not a property of them.
        @picker.add_action_callback('units') do |_, on|
          @picker_inches = (on == 'on')
        end
        # The second argument is the ORDERED width, empty for everything the
        # catalog dimensions itself. Empty becomes nil here and nowhere else,
        # so Registry.with_ordered_width sees one shape however the dialog
        # spells "nothing typed".
        # THREE ARGUMENTS SINCE 0.91.0, and the third exists because an article
        # can state neither dimension. A panel out of Linear Elements p.215-220
        # is priced by the square metre and cut to size: the picker asks for both
        # numbers or the build is refused for a height nothing could type.
        @picker.add_action_callback('build') do |_, code, width, height, side|
          begin
            Generator.build(
              code,
              width_mm: (width.to_s.strip.empty? ? nil : width.to_s.strip),
              height_mm: (height.to_s.strip.empty? ? nil : height.to_s.strip),
              appliance: appliance_for(code),
              side: side.to_s.empty? ? nil : side.to_s
            )
          rescue StandardError => e
            UI.messagebox("Build failed:\n\n#{e.message}")
          end
        end
        # THE FILLER GAP, MEASURED (core 1.9.14). The answer goes back into the
        # picker's width box; nothing is built until Build is pressed.
        @picker.add_action_callback('measure_gap') do |_, lo, hi|
          r = begin
            Generator.measure_filler_gap(Sketchup.active_model, hi.to_f.positive? ? hi.to_f : Placement::FILLER_REACH_MM)
          rescue StandardError => e
            { 'error' => e.message }
          end
          r['lo'] = lo.to_f
          r['hi'] = hi.to_f
          @picker.execute_script("measured(#{r.to_json})")
        end
        # TANGRAM, 2026-09-27: the picker places a Tangram module through the
        # SAME tool the menu uses - tools/tangram_place.rb - with the choices
        # its dialog asks for. The engine's builder makes boxes and is never
        # asked to draw a curve.
        @picker.add_action_callback('tangram') do |_, code, hand, hinge, grip|
          begin
            TangramTool.place(code, hand.to_s == 'mirrored',
                              hinge.to_s == 'rh' ? 'rh' : 'lh',
                              grip.to_s == 'none' ? 'none' : 'l_grip')
          rescue StandardError => e
            UI.messagebox("Tangram place failed:\n\n#{e.message}")
          end
        end
        @picker.show
      end

      # What the picker is fed. The registry's rows, and - when the Tangram
      # tool is on disk - every Tangram row marked to be placed by it, plus F,
      # which the book does not print and the registry therefore does not hold
      # (domain rule 1). Without the tool the picker is what it always was.
      def picker_catalog
        return in_chapters(Registry.catalog) unless TangramTool.available?

        TangramTool.ensure_loaded
        # F joins BEFORE the chapters are sorted, so it sits with its Tangram
        # rows in the book's order and not after the last chapter.
        in_chapters(Registry.catalog.map { |c| c['family'].to_s.start_with?('Tangram') ? c.merge('tangram_place' => true) : c } +
                    [TangramTool.f_row].compact)
      rescue StandardError => e
        warn "UCON picker: Tangram rows left out - #{e.class}: #{e.message}"
        in_chapters(Registry.catalog)
      end

      def picker_gaps
        in_chapters(Registry.gaps)
      end

      # A COLLECTION THE BOOK PRINTS AS ITS OWN CHAPTER IS ITS OWN HEADING, the
      # rule fillers and end panels already follow (see CLASS_LABELS). Andriy,
      # 2026-09-27: Tangram is a chapter of its own - Kitchen System printed
      # p.57-63, Project Guidelines printed p.105-123 - and was sitting inside
      # Base units and Tall units. Read from catalog_map -> collection, so the
      # book's structure decides and not a list of family names.
      #
      # DISPLAY ONLY, like every label here: the registry keeps 'base' and
      # 'tall', which are true element classes (the sideboard IS a tall unit),
      # and this regroups the picker's rows and nothing else.
      CHAPTER_COLLECTIONS = { 'Tangram' => 'tangram' }.freeze

      # ---- THE PICKER'S CHAPTERS ARE THE BOOK'S (2026-09-28) ----------------
      # Andriy, off the open units landing under Base / Wall / Tall while the
      # book prints them in 'Fillers, end elements and open units': the top
      # level of the picker is now the Kitchen System's own GENERAL INDEX
      # (printed p.3), in its order, with the Maxima-Intarsio chapter split the
      # way the book splits it - its own sub-indexes for base units (printed
      # p.19), tall units (p.79) and wall units (p.205). A section goes to the
      # chapter whose first page is the last one at or before the section's
      # first printed page - read off catalog_map, so the book decides and not a
      # list of names. The Linear Elements book is one chapter of its own.
      #
      # DISPLAY ONLY, like every label here: the registry keeps its element
      # classes, and each picker row carries its own as element_class.
      # [first printed page, key, label]. Keys that were classes before keep
      # their names (base, tall, wall, tangram, glass, filler).
      KS_CHAPTERS = [
        [19,  'base',          'Base units'],
        [57,  'tangram',       'Tangram'],
        [63,  'block',         'Block base units'],
        [79,  'tall',          'Tall units'],
        [175, 'revego',        'Revego receding door system'],
        [195, 'hide_seek',     'Hide & Seek'],
        [205, 'wall',          'Wall units'],
        [257, 'unit',          'Unit'],
        [305, 'glass',         'Glass display cabinet elements'],
        [321, 'nelle',         'N_Elle'],
        [397, 'nelle_framed',  'N_Elle with framed door'],
        [409, 'usa',           'USA elements'],
        [433, 'filler',        'Fillers, end elements and open units'],
        [457, 'thin',          'Thin'],
        [469, 'trilli',        'Trilli'],
        [483, 'accessories',   'Interior accessories, mechanisms and waste bins'],
        [527, 'lighting',      'Lighting'],
        [547, 'modifications', 'Modifications and customisations'],
        [577, 'handles',       'Handles, grip recesses and plinths']
      ].freeze
      LINEAR_CHAPTER = ['linear', 'Linear Elements (Volume 3)'].freeze
      # THE MIRRORS ARE IN THE BATHROOM BOOK, 2026-10-14. Their pages (181-185)
      # would otherwise fall into the Kitchen System's Revego chapter by page
      # number alone - a page number means nothing outside its own book.
      MIRROR_CHAPTER = ['mirror', 'Mirrors (Bathroom Collection)'].freeze
      # core 1.9.31: the integrated washbasins (printed p.132) - same reason.
      WASHBASIN_CHAPTER = ['washbasin', 'Washbasins (Bathroom Collection)'].freeze
      CHAPTER_ORDER = (KS_CHAPTERS.map { |c| c[1] } + [LINEAR_CHAPTER[0], WASHBASIN_CHAPTER[0], MIRROR_CHAPTER[0]]).freeze
      CHAPTER_LABELS = (KS_CHAPTERS.to_h { |c| [c[1], c[2]] }
                          .merge(LINEAR_CHAPTER[0] => LINEAR_CHAPTER[1], WASHBASIN_CHAPTER[0] => WASHBASIN_CHAPTER[1],
                                 MIRROR_CHAPTER[0] => MIRROR_CHAPTER[1])).freeze

      def first_printed_page(pages)
        m = pages.to_s.match(/\d+/)
        m && m[0].to_i
      end

      # [chapter key, section's first printed page] or nil.
      def chapter_of(sec)
        page = first_printed_page(sec['printed_pages'])
        return [LINEAR_CHAPTER[0], page || 0] if sec['source_pdf'].to_s.include?('Linear Elements')
        return [MIRROR_CHAPTER[0], page || 0] if sec['class'].to_s == 'mirror'
        return [WASHBASIN_CHAPTER[0], page || 0] if sec['class'].to_s == 'washbasin'
        return nil unless page

        ch = KS_CHAPTERS.select { |c| c[0] <= page }.last
        ch && [ch[1], page]
      end

      def in_chapters(rows)
        by_section = {}
        Registry.map_sections.each do |sec|
          ch = chapter_of(sec)
          by_section[sec['section']] = ch if ch
        end
        rows.each_with_index.map do |r, i|
          key, page = by_section[r['section']]
          out = key ? r.merge('class' => key, 'element_class' => r['element_class'] || r['class']) : r
          [out, [CHAPTER_ORDER.index(out['class']) || CHAPTER_ORDER.size, page || 0, i]]
        end.sort_by { |_r, k| k }.map(&:first)
      end

      # ---- THE SINK MARK, 2026-08-28 ---------------------------------------
      #
      # Andriy's spec: three or four sizes, drawn as a dashed rectangle 1 mm
      # above the stone. core/64_sink_mark.rb carries the reasoning; this is the
      # part that needs a model.
      #
      # IT REFUSES WITHOUT STONE, AND THAT IS NOT A CONVENIENCE CHECK. When
      # build_worktop lost its button, the model lost the only thing that
      # verified stone actually covered the cabinets. This cannot mark a sink
      # without finding a stamped top above the unit, so it is the first thing
      # since that change which will not pretend there is stone where there is
      # none. It looks at one cabinet and not at the kitchen - the report that
      # walks every run is still owed.
      def mark_sink_from_dialog
        su = Sketchup.active_model
        units = su.selection.grep(Sketchup::ComponentInstance).select do |i|
          a = (Contract.read(i.definition) rescue nil)
          a && a['code'] && %w[cabinet corner_unit].include?(a['object_class'].to_s)
        end
        unless units.length == 1
          UI.messagebox("Select ONE unit - the one the sink sits in.\n\n" \
                        'The mark centres on that unit, so a selection of two says ' \
                        'nothing about where the bowl goes.')
          return
        end

        unit  = units.first
        uattr = Contract.read(unit.definition)
        urow  = Generator.effective(Registry.lookup(uattr['code']), uattr)
        uw    = (uattr['width_mm'] || Generator.drawn_width_mm(urow)).to_f
        ud    = urow['depth_mm'].to_f

        # THE STONE ABOVE IT, found and not assumed. In plan the unit's centre
        # has to fall inside the piece; in section the piece has to start at or
        # above the carcass top. The 5 mm is for a slab somebody nudged, not for
        # a slab somebody put on the wrong run.
        c = unit.bounds.center
        tops = su.active_entities.select do |e|
          next false unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)

          a = (Contract.read(e) rescue nil)
          a = (Contract.read(e.definition) rescue nil) if a.nil? || a['object_class'].nil?
          next false unless a && a['object_class'].to_s == 'worktop'

          b = e.bounds
          b.min.x <= c.x && c.x <= b.max.x && b.min.y <= c.y && c.y <= b.max.y &&
            b.min.z >= unit.bounds.max.z - 5.mm
        end
        if tops.empty?
          UI.messagebox("There is no stone over #{uattr['code']}.\n\n" \
                        'A sink is a hole in a worktop, so the worktop has to exist and be ' \
                        "stamped before the hole can be marked or priced.\n\n" \
                        'Draw the top, stamp it, then mark the sink.')
          return
        end
        top  = tops.min_by { |e| e.bounds.min.z }
        tatr = (Contract.read(top) rescue nil)
        tatr = Contract.read(top.definition) if tatr.nil? || tatr['object_class'].nil?

        bowls = SinkMark.catalog_bowls
        answer = UI.inputbox(
          ['Sink', 'If your own: width mm', 'If your own: depth mm'],
          [SinkMark.options.first, '', ''],
          [SinkMark.options.join('|'), '', ''],
          "UCON - sink over #{uattr['code']}"
        )
        return unless answer

        chosen = bowls.find { |b| b['label'] == answer[0] }
        bowl   = chosen || SinkMark.client_bowl(answer[1], answer[2])
        notes  = SinkMark.fit(bowl, tatr)

        su.start_operation('UCON: mark sink', true)
        begin
          # THE ORDER FACT GOES ON THE TOP, because that is the line it is
          # charged on - printed p.110 prices a bowl beside the metres, and a
          # bowl has no code of its own.
          Contract.write!(top.is_a?(Sketchup::Group) ? top : top.definition,
                          tatr.merge('variants' =>
                            SinkMark.variants_with(tatr, bowl, uattr['code'])))

          # AND THE DRAWING FACT IS A LINE, NOT A HOLE. Nothing here cuts the
          # stone: a cutout is a workmanship on the unread table at printed
          # p.172, and cutting Andriy's geometry is not this engine's business
          # any more.
          z = top.bounds.max.z + SinkMark::LIFT_MM.mm
          pts = SinkMark.rect_mm(bowl, uw, ud).map do |x, y|
            w = Geom::Point3d.new(x.mm, y.mm, 0).transform(unit.transformation)
            Geom::Point3d.new(w.x, w.y, z)
          end
          g = su.active_entities.add_group
          g.entities.add_edges(pts + [pts.first])
          g.name = "UCON sink mark - #{bowl['label']} over #{uattr['code']}"
          layer = su.layers[SinkMark::MARK_TAG] || su.layers.add(SinkMark::MARK_TAG)
          if layer.respond_to?(:line_style=) && su.respond_to?(:line_styles)
            dash = su.line_styles['Dash']
            layer.line_style = dash if dash && layer.line_style != dash
          end
          g.layer = layer
          su.commit_operation
        rescue StandardError
          su.abort_operation
          raise
        end

        UI.messagebox("#{bowl['label']} marked over #{uattr['code']}.\n\n" \
                      "It is a surcharge on #{tatr['code']} - the top under it - and not a " \
                      "line of its own.#{notes.empty? ? '' : "\n\nNoted: #{notes.join('; ')}."}")
      rescue StandardError => e
        UI.messagebox("Nothing was marked:\n\n#{e.message}")
      end

      # ---- THE STAMP, 2026-08-28 -------------------------------------------
      #
      # THE BUTTON THAT DREW A WORKTOP IS GONE AND THIS ONE NAMES ONE. Andriy's
      # call, and the division of labour is better: he draws the stone, because
      # real kitchens have angled walls, scribes, mitres and 45-degree returns
      # and every rule that generated such a shape would have been inferred from
      # ONE kitchen. The engine names it - article, group, band, what it
      # measures, whether it comes out of a sheet - which is the half that is
      # invisible in geometry and is what the engine is for. core/62_top_stamp.rb
      # carries the reasoning and all of the arithmetic.
      #
      # TWO BUTTONS WOULD BE TWO WAYS TO BE WRONG, so Generator.build_worktop
      # keeps its code and its checks and loses its button.
      #
      # ONE STAMP IS ONE PIECE OF STONE IS ONE ORDER LINE. Several may be
      # selected at once - they all get the same article, which is the point of
      # a stamp - and each is measured on its own.
      #
      # NOTHING IS PRE-CHOSEN. Both dropdowns open on "— choose —" and the stamp
      # refuses if either comes back that way. A SketchUp inputbox selects its
      # first entry, so any real value put first is what somebody gets by
      # pressing OK without reading, and both of these carry a price.
      #
      # THE ARTICLE IS REMEMBERED AND THE BAND IS NOT. A kitchen has one top
      # material and several depths - 650 over the 620 runs, 380 for the 350
      # counter - so core/08_project.rb keeps the code, the group and the finish
      # and this asks the band every time.
      def stamp_tops_from_dialog
        su = Sketchup.active_model
        picked = su.selection.to_a.select do |e|
          e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
        end
        if picked.empty?
          UI.messagebox("Select the stone.\n\n" \
                        'A stamp names a piece somebody drew: select one group per piece ' \
                        'of stone, or several at once if they are all the same article.')
          return
        end

        tops = Registry.catalog.select { |c| c['class'] == 'worktop' }
        if tops.empty?
          UI.messagebox("No worktop article is held.\n\n" \
                        'The tops chapter has to be extracted before one can be ordered.')
          return
        end

        bands  = (tops.first['depth_bands_mm'] || []).map { |b| b.to_i.to_s }
        groups = (Registry.lookup(tops.first['code'])['points_per_lm_by_group_and_band'] || {})
                 .keys.sort
        # Double-quoted: in single quotes — is a backslash and a u, and the
        # dropdown would read literally "— choose —".
        chose = "— choose —"

        codes = tops.map { |c| "#{c['code']} - #{c['height_mm'].to_i} mm" }
        prev  = Project.worktop_code(su)
        answer = UI.inputbox(
          ['Article (the thickness is the code\'s)',
           'Depth band, mm - CHOSEN, not measured',
           'Finish group - not in the code, and it decides the price',
           'Finish name - an order field, may be left blank',
           'Visible side edges on each piece (0, 1 or 2)'],
          [codes.find { |c| prev && c.start_with?(prev) } || codes.first,
           chose,
           Project.worktop_finish_group(su) || chose,
           Project.worktop_finish(su).to_s,
           '0'],
          [codes.join('|'), ([chose] + bands).join('|'),
           ([chose] + groups).join('|'), '', '0|1|2'],
          "UCON - stamp #{picked.length} piece(s) of stone"
        )
        return unless answer

        code  = answer[0].to_s.split(' - ').first
        band  = answer[1]
        group = answer[2]
        if band == chose || group == chose
          UI.messagebox("Nothing was stamped.\n\n" \
                        'The depth band and the finish group are both choices with a price ' \
                        "behind them - the band is what the stone is ordered at, the group " \
                        'decides what it costs - and neither is this dialog\'s to guess.')
          return
        end

        article = Generator.worktop_article(code, band, group, answer[3])
        Project.worktop_article!(code, group, answer[3], su)
        Project.worktop_t_mm!(article[:thickness_mm], su) if Project.worktop_t_mm(su).nil?

        stamped = []
        su.start_operation('UCON: stamp worktops', true)
        begin
          picked.each do |e|
            # THE PIECE'S OWN BOX, NOT THE WORLD'S. definition.bounds is measured
            # in the group's own axes, so a piece drawn at an angle measures as
            # the sheet it is cut from IF its axes follow it. A group left on the
            # world axes measures its world box instead, which is bigger - which
            # is exactly why every number is reported back below rather than
            # written and forgotten.
            b = e.definition.bounds
            m = TopStamp.measure([b.width.to_mm, b.height.to_mm, b.depth.to_mm], band)
            TopStamp.verify(m, article)
            attrs = TopStamp.attributes_for(m, article,
                                            visible_side_edges: answer[4].to_i,
                                            drawn_on: Time.now.strftime('%Y-%m-%d'))
            Contract.write!(e, attrs)
            e.name = "UCON top #{code} - #{m[:length_mm].round} x #{article[:depth_mm].round} x " \
                     "#{m[:thickness_mm].round}, group #{group}"
            stamped << [e.name, TopStamp.remarks(m, article)]
          end
          su.commit_operation
        rescue StandardError
          su.abort_operation
          raise
        end

        # WHAT WAS WRITTEN, IN THE NUMBERS IT WAS WRITTEN IN. A stamp is silent
        # by nature - it changes no geometry and nothing on screen moves - so
        # without this there is no way to see that a piece measured its world box
        # instead of itself.
        lines = stamped.map do |name, notes|
          notes.empty? ? name : "#{name}\n    #{notes.join('; ')}"
        end
        UI.messagebox("Stamped #{stamped.length} piece(s):\n\n#{lines.join("\n")}")
      rescue StandardError => e
        UI.messagebox("Nothing was stamped:\n\n#{e.message}")
      end

      # 'filler' is OUR class, not one of the catalog's three element classes.
      # The book prints closing strips and fillers as their own chapter after
      # every collection, and their rows are base, wall and tall at once - see
      # catalog_map, the section note. The FAMILY still decides how each one
      # meets the room.
      # 'end_panel' is OURS for the same reason and one step further: a filler
      # is at least a unit-shaped thing that fills a run, while an end panel is
      # a board beside one. It spans base, wall and tall heights in a single
      # printed table, so it belongs to no element class the book has.
      # AND A CLASS THAT ONLY THE MAP HOLDS STILL NEEDS ONE, 2026-08-26. The
      # picker draws a heading for every class in the CATALOG MAP as well as
      # for every class in the registry - a chapter we have not extracted shows
      # as an inert CATALOG ONLY row, which is the whole point of the map. Three
      # of them were rendering as bare keys: 'glass' since the glass wall units
      # were mapped this morning, 'open_unit' and 'side_panel' since the panel
      # chapter was mapped this evening. Andriy saw it in the dialog. The check
      # meant to prevent exactly this looked only at the registry - a check can
      # only fail on what it looks at, and it was looking at half.
      CLASS_LABELS = {
        'base' => 'Base units', 'wall' => 'Wall units', 'tall' => 'Tall units',
        'filler' => 'Fillers and closing strips',
        'end_panel' => 'End panels',
        'glass' => 'Glass display units',
        'open_unit' => 'Open units',
        'side_panel' => 'Finishing side panels',
        # 2026-08-27, with the first Linear Elements section. NOT 'end_panel':
        # these are boards sold BY THE SQUARE METRE and cut to size, and a
        # person looking for one is not looking for the article that carries a
        # 45-degree edge into a door. Two classes because they are two articles.
        'panel_sheet' => 'Panels cut to size (per m²)',
        'shelf' => 'Shelves',
        # 2026-08-28, the first worktop this engine has ever held. NOT a panel
        # and not a shelf: a top is priced by the LINEAR METRE across a depth
        # band and a finish group, which is a different order line from anything
        # above it.
        'worktop' => 'Worktops',
        # 2026-09-27: a COLLECTION with a chapter of its own - see in_chapters.
        'tangram' => 'Tangram',
        # 2026-10-14 (core 1.9.30): Bathroom Collection mirrors, printed p.181-185.
        'mirror' => 'Mirrors (Bathroom Collection)',
        # 2026-10-16 (core 1.9.31): integrated washbasins, printed p.132.
        'washbasin' => 'Washbasins (Bathroom Collection)'
      }.freeze

      # Display labels only — UCON's own vocabulary for the picker. The
      # registry keeps the catalog's wording; this map never travels into data
      # or into an order. An unmapped type falls back to its key.
      TYPE_LABELS = {
        # THE LABELS ARE THE PRINTED PAGE HEADINGS AND NOTHING MORE, corrected
        # 2026-08-26. They first read as though the person were choosing between
        # two articles for the same end. They are not: the two pages of a
        # collection price DISJOINT depth groups, so the depth picks the code and
        # this level picks nothing. Labelling it as a choice invited a decision
        # that does not exist. What the second page's banner MEANS is Elda Q22.
        'end_panel_45'            => 'End panel — p. “with 45° vertical edge”',
        'end_panel_45_opposite_hinge' =>
          'End panel — p. “drawers / push-up / hinges opposite”',
        'filler_front'            => 'Filler, front only',
        'filler_base_unit'        => 'Base unit filler',
        'filler_wall_unit'        => 'Wall unit filler',
        # TANGRAM, 2026-09-26: the page names each unit by its module letter, so
        # the label is the printed name. Five of the seven are curved and not
        # buildable; the picker says so on the card.
        'tangram_module_a'        => 'Tangram Module A (curved)',
        'tangram_module_b'        => 'Tangram Module B (curved)',
        'tangram_module_c'        => 'Tangram Module C (curved)',
        'tangram_module_d'        => 'Tangram Module D (curved)',
        'tangram_module_e'        => 'Tangram Module E (curved)',
        'tangram_spice_rack'      => 'Tangram spice-rack unit',
        'tangram_module_a_h138'   => 'Tangram Module A H. 138 (curved)',
        'tangram_fixed_f'         => 'Tangram F - fixed end (no code)',
        'base_door'               => 'Door units',
        'base_doors'              => 'Two-door units',
        # BATHROOM COLLECTION, 2026-10-14 (7612 bathrooms): printed headings.
        'bath_washbasin_door'     => 'Washbasin units, one door',
        'mirror_rect_make_up'     => 'Rectangular Make Up mirror',
        'washbasin_mdi_central'   => 'Integrated washbasin, MDi / ceramic, central waste',
        'washbasin_mdi_slot'      => 'Integrated washbasin, MDi / ceramic, slot drain',
        'mirror_rect_make_up_other_sizes' => 'Rectangular Make Up mirror — other sizes (placeholder)',
        'mirror_round_make_up'    => 'Round Make Up mirror (placeholder)',
        'mirror_oval_make_up'     => 'Oval Make Up mirror (placeholder)',
        'mirror_riflesso'         => 'Riflesso round mirror (placeholder)',
        'bath_washbasin_doors'    => 'Washbasin units, two doors',
        'bath_washbasin_jumbo_shaped_interior' => 'Washbasin units, jumbo + shaped interior drawer',
        'washbasin_jumbo_shaped_drawer' => 'Washbasin units, shaped drawer + jumbo',
        'base_jumbo_drawers_equal_gola' => 'Jumbo drawer units (2 jumbo, equal gola fronts)',
        'base_drawers_jumbo'      => 'Drawer units (2 + jumbo)',
        'base_jumbo_drawers'      => 'Jumbo drawer units (2 jumbo)',
        'base_drawer_jumbo'       => 'Drawer + jumbo units',
        'base_pull_out_door'      => 'Pull-out door units',
        'base_laundry_basket'     => 'Laundry basket units',
        'base_waste_pone'         => 'Trash & Recycle (P-One)',
        'base_waste_xl'           => 'Trash & Recycle (XL / Envi Space)',
        'sink_base_door'          => 'Sink units, one door',
        'sink_base_doors'         => 'Sink units, two doors',
        'sink_base_jumbo_drawer'  => 'Sink units, jumbo drawer',
        'sink_base_jumbo_drawers' => 'Sink units, two jumbo drawers',
        # 2026-09-28, the H.84 perimeter (printed p.52, p.54, p.55-56, p.415):
        # every type key a new page brought is labelled with its page heading.
        'sink_base_corner'                   => 'Corner sink units',
        'base_oven_h60_drawer'               => 'Units for built-in oven H.60',
        'base_oven_h60_fixed_front_drawer'   => 'Units for built-in oven H.60, fixed front',
        'usa_base_countertop_hob'            => 'USA units for countertop hob',
        'usa_base_oven_drawer'               => 'USA units for built-in oven, with drawer',
        'usa_base_oven_open'                 => 'USA units for built-in oven',
        'usa_fridge_doors_base'              => 'USA doors for undercounter fridge',
        # 2026-09-28, tall for base H.84 (printed p.126-131, 146-150, 165-169, 422, 427).
        'tall_doors_jumbo_drawers'           => 'Tall units, two doors over jumbo drawers',
        'tall_door_drawers_jumbo'            => 'Tall units, door over drawers and jumbo drawer',
        'tall_doors_drawers_jumbo'           => 'Tall units, two doors over drawers and jumbo drawer',
        'tall_door_drawer_jumbo'             => 'Tall units, door over drawer and jumbo drawer',
        'tall_doors_drawer_jumbo'            => 'Tall units, two doors over drawer and jumbo drawer',
        'tall_oven_h60_doors'                => 'Tall units for oven H.60, doors',
        'tall_oven_h60_doors_pairs'          => 'Tall units for oven H.60, pairs of doors',
        'tall_dishwasher_in_column'          => 'Tall units for in-column dishwasher',
        'usa_tall_oven_h60_two_jumbo'        => 'USA tall units for oven, jumbo drawers',
        'usa_tall_oven_microwave_1door'      => 'USA tall units for oven and microwave',
        'usa_tall_oven_microwave_2doors'     => 'USA tall units for oven and microwave, two doors',
        # 2026-09-28, open units, printed p.455-456.
        'open_base_145'                      => 'Open base units, W.15-45',
        'open_base_190'                      => 'Open base units, W.45-90',
        'open_wall_145'                      => 'Open wall units, W.15-45',
        'open_wall_190'                      => 'Open wall units, W.45-90',
        'open_tall_145'                      => 'Open tall units, W.15-45',
        'open_tall_190'                      => 'Open tall units, W.45-90',
        # 2026-10-03 (S4): printed p.450-452. The '_double' rows span two runs
        # standing back to back (d.75-129) and are named so the picker says it.
        'open_end_unit_20'                   => 'Open end units, W.20',
        'open_end_unit_20_double'            => 'Open end units, W.20, back-to-back depth',
        # 2026-09-28, plain tall H.222, printed p.133-134 and p.136.
        'tall_pull_out_door'                 => 'Tall units with pull-out door',
        'tall_pull_out_dispensa'             => 'Tall units "Dispensa" with pull-out door',
        'tall_tandem'                        => 'Tall units "Tandem" with pull-out shelves',
        'tall_convoy'                        => 'Tall units "Convoy" with pull-out shelves',
        'tall_broom'                         => 'Tall broom cupboards',
        'tall_fridge_single_door'            => 'Tall units for fridge, single door',
        'tall_fridge_door'                   => 'Tall units for fridge, door (sliding hinges)',
        # 2026-09-28, Hide & Seek (printed p.196-202).
        'hs_module_accessory'                => 'Hide & Seek, accessory module A1',
        'hs_module_cupboard'                 => 'Hide & Seek, cupboard module A2',
        'hs_hallway_small'                   => 'Hide & Seek, small hallway module',
        'hs_hallway_large'                   => 'Hide & Seek, large hallway module',
        'hs_door'                            => 'Hide & Seek, door',
        'appliance_dishwasher_door' => 'Dishwasher door',
        'base_corner'             => 'Corner units',
        'wall_top_hung_door'      => 'Top-hung door units',
        'wall_bottom_hung_door'   => 'Bottom-hung door units',
        'wall_compound_2_top_hung' => 'Compound, 2 modules, top-hung',
        'wall_compound_2_push_up'  => 'Compound, 2 modules, push-up',
        'wall_compound_3_top_hung' => 'Compound, 3 modules, top-hung',
        'wall_compound_3_push_up'  => 'Compound, 3 compartments, push-up',
        # The page heading again, and the thickness with it, because thickness
        # is the ONLY thing that tells the three ceramic-top pages apart -
        # printed p.104 (1,2), p.107 (2,2) and p.110 (4 and 6) carry identical
        # headings. Only p.110 is held.
        'ceramic_top'             => 'Ceramic tops — 4 / 6 cm'
      }.freeze

      # JSON that is safe to paste inside an inline <script>: a literal
      # "</script>" anywhere in the data (a description, a section title)
      # would otherwise close the tag and kill the dialog.
      def script_json(obj)
        require 'json'
        obj.to_json.gsub('</', '<\/')
      end

      # Cascading picker: class > section > type > depth x width grid.
      # The tree is derived entirely from the registry catalog, so a newly
      # extracted section file appears here by itself. Levels with a single
      # option auto-advance; the breadcrumb steps back. Search jumps straight
      # to a code from any level.
      #
      # Gaps (Registry.gaps) are rendered as inert grey rows next to the real
      # ones, so the picker shows the whole printed catalog and is honest about
      # what is missing. They come from the registry map — nothing about them
      # is hardcoded here.
      def picker_html(catalog, gaps = [], inches = false)
        require 'json'
        <<~HTML
          <!DOCTYPE html><html><head><meta charset="utf-8"><style>
            body{font:13px -apple-system,Helvetica,Arial;margin:0;padding:12px;background:#f5f5f4;color:#222}
            #crumb{font-size:11px;color:#666;margin-bottom:8px;min-height:14px}
            #crumb a{color:#2563eb;cursor:pointer;text-decoration:none}
            .srow{display:flex;gap:6px;margin-bottom:8px}
            #search{flex:1;min-width:0;box-sizing:border-box;padding:5px 8px;
                    border:1px solid #ccc;border-radius:6px;font-size:12px}
            #units{flex:none;width:34px;padding:5px 0;border:1px solid #ccc;border-radius:6px;
                   background:#fff;color:#555;font-size:12px;cursor:pointer;line-height:1}
            #units:hover{background:#eef2ff;border-color:#93b4f5}
            #units.on{background:#2563eb;color:#fff;border-color:#2563eb}
            .item{display:block;width:100%;text-align:left;margin:0 0 6px;padding:8px 10px;
                  border:1px solid #d4d4d4;border-radius:6px;background:#fff;font-size:13px;cursor:pointer}
            .item:hover{background:#eef2ff;border-color:#93b4f5}
            .item small{color:#888}
            .ghost{display:block;width:100%;text-align:left;margin:0 0 6px;padding:8px 10px;
                   border:1px dashed #d4d4d4;border-radius:6px;background:#fafaf9;color:#9a9a9a;
                   font-size:13px;cursor:default}
            .ghost small{color:#b0b0b0}
            .ghost .page{margin:6px 0 0 10px;padding-left:8px;border-left:2px solid #e6e6e6}
            /* Each line is its own flex row so a badge stays pinned right and
               a long title wraps beside it instead of flowing underneath. */
            .ghost .row{display:flex;justify-content:space-between;align-items:baseline;gap:8px}
            .ghost .row span{min-width:0}
            .tag{flex:none;white-space:nowrap;font-size:10px;letter-spacing:.04em;
                 text-transform:uppercase;color:#9a9a9a;border:1px solid #e0e0e0;
                 border-radius:4px;padding:1px 5px;background:#fff}
            .drow{display:flex;align-items:center;gap:4px;margin-bottom:6px}
            .dlab{width:44px;color:#555;font-size:12px}
            .wbtn{flex:1;padding:6px 0;border:1px solid #d4d4d4;border-radius:5px;background:#fff;
                  font-size:11px;cursor:pointer;text-align:center}
            /* THE HEIGHT GRID STANDS UP, 2026-08-26. Laid out as rows it ran
               off the right edge: the end-panel chapter prints sixteen heights
               in one depth group and a flex row cannot wrap without lying about
               which depth a button belongs to. One COLUMN per depth, heights
               down it, so the whole article table is on screen at once. */
            .dcols{display:flex;gap:8px;align-items:flex-start;margin-bottom:6px}
            .dcol{flex:1;min-width:0;display:flex;flex-direction:column;gap:4px}
            .dcol .wbtn{flex:0 0 auto}
            .dch{color:#555;font-size:12px;text-align:center;padding-bottom:2px}
            .wbtn:hover{background:#eef2ff}
            .wbtn.sel{background:#2563eb;color:#fff;border-color:#2563eb}
            .wbtn small{display:block;color:#8a8a8a;font-size:10px;line-height:1.2;margin-top:1px}
            .wbtn.sel small{color:rgba(255,255,255,.85)}
            #card{background:#fff;border:1px solid #ddd;border-radius:6px;padding:10px;margin:8px 0;
                  font-size:12px;line-height:1.5;display:none}
            #card b{font-size:13px} .src{color:#888;font-size:11px}
            #buildBtn{width:100%;padding:9px;border:0;border-radius:6px;background:#2563eb;color:#fff;
                      font-size:13px;cursor:pointer;display:none}
          </style></head><body>
            <div class="srow">
              <input id="search" placeholder="Search code or description…" oninput="doSearch()">
              <button id="units" onclick="toggleUnits()"
                      title="Also show sizes in inches">in</button>
            </div>
            <div id="crumb"></div>
            <div id="content"></div>
            <div id="card"></div>
            <button id="buildBtn" onclick="doBuild()">Build</button>
            <script>
              var CAT = #{script_json(catalog)};
              var GAPS = #{script_json(gaps)};
              var INITIAL_INCH = #{inches ? 'true' : 'false'};
              var CLS = #{script_json(CLASS_LABELS.merge(CHAPTER_LABELS))};
              var ORDER = #{script_json(CHAPTER_ORDER)};
              var CHPAGE = #{script_json(KS_CHAPTERS.to_h { |c| [c[1], c[0]] })};
              var TYP = #{script_json(TYPE_LABELS)};
              var st = { cls:null, sec:null, typ:null, code:null };

              function uniq(a){ return a.filter(function(v,i){ return a.indexOf(v)===i; }); }

              // ---- inches -------------------------------------------------
              // Millimetres are the truth: the catalog is metric, INCLUDING
              // its US sizes, which it prints as centimetres (W. 76.2 = 30").
              // Inches here are a way of READING a size, never of storing one.
              //
              // A NOMINAL size is one the catalog itself built to an inch
              // figure. It is exact by definition and carries no tilde. Its
              // value is READ FROM THE ROW, never computed - 610 mm is the
              // catalog's rounding of 24" (609,6), so converting it back gives
              // 24 1/16" and that is not what anyone ordered. Same rule as the
              // width index: a lookup, never arithmetic.
              //
              // Everything else is a CONVERSION and says so with a tilde,
              // because 600 mm is NOT 24" - it is a centimetre short of it,
              // and a bare "23 5/8" would read as a size somebody chose.
              var INCH = INITIAL_INCH;
              function frac16(v){
                var whole = Math.floor(v);
                var n = Math.round((v - whole) * 16);
                if(n === 16){ whole += 1; n = 0; }
                if(n === 0) return String(whole);
                var d = 16;
                while(n % 2 === 0){ n = n / 2; d = d / 2; }
                return whole + ' ' + n + '/' + d;
              }
              function inchLabel(mm, nominal){
                if(nominal !== undefined && nominal !== null && nominal !== '')
                  return String(nominal) + '\u2033';
                return '\u2248' + frac16(mm / 25.4) + '\u2033';
              }
              function toggleUnits(){
                INCH = !INCH;
                document.getElementById('units').className = INCH ? 'on' : '';
                if(window.sketchup && sketchup.units) sketchup.units(INCH ? 'on' : 'off');
                var q = document.getElementById('search').value.trim();
                if(q.length >= 2){ doSearch(); } else { render(); }
              }
              // The class level is the one place the picker cannot be derived
              // from the registry alone. A whole element class we have not
              // started - the wall chapter, the tall chapter - exists only in
              // the catalog map, and if the class list came from CAT alone the
              // picker would auto-advance straight past it and its grey rows
              // would be unreachable. So: classes we HOLD first, then classes
              // the map names and we hold nothing in.
              function classes(){
                var have = uniq(CAT.map(function(c){return c['class'];}));
                var all = have.concat(uniq(GAPS.map(function(g){return g['class'];}))
                  .filter(function(v){ return v && have.indexOf(v) < 0; }));
                // The book's order (Palette::CHAPTER_ORDER), not the order found.
                var at = function(v){ var i = ORDER.indexOf(v); return i < 0 ? 999 : i; };
                return all.map(function(v,i){ return [v,i]; })
                  .sort(function(a,b){ return (at(a[0]) - at(b[0])) || (a[1] - b[1]); })
                  .map(function(p){ return p[0]; });
              }
              function holds(cls){
                return CAT.some(function(c){ return c['class'] === cls; });
              }
              function rows(){ return CAT.filter(function(c){
                return (!st.cls || c['class']===st.cls) && (!st.sec || c.section===st.sec) &&
                       (!st.typ || c.type_key===st.typ); }); }

              function setLevel(cls, sec, typ, code){
                st = { cls:cls, sec:sec, typ:typ, code:code || null };
                autoAdvance(); render();
              }
              function autoAdvance(){
                if(!st.cls){ var cs = classes();
                             if(cs.length===1) st.cls = cs[0]; else return; }
                if(!st.sec){ var ss = uniq(rows().map(function(c){return c.section;}));
                             if(ss.length===1) st.sec = ss[0]; else return; }
                if(!st.typ){ var ts = uniq(rows().map(function(c){return c.type_key;}));
                             if(ts.length===1) st.typ = ts[0]; }
              }

              // EACH CRUMB OPENS ITS OWN LEVEL (2026-09-28, Andriy: 'Base units H. 39'
              // threw him back to the start of the catalog). Two faults: every crumb
              // opened the level ABOVE its own, and the section and type crumbs
              // wrote JSON strings - double quotes - inside a double-quoted onclick,
              // which cut the handler short. The targets now live in CRUMBS and a
              // crumb carries only its index.
              var CRUMBS = [];
              function crumb(){
                CRUMBS = [[null,null,null]];
                var parts = [link('Catalog', 0)];
                if(st.cls){ CRUMBS.push([st.cls,null,null]); parts.push(link(CLS[st.cls]||st.cls, CRUMBS.length-1)); }
                if(st.sec){ CRUMBS.push([st.cls,st.sec,null]); parts.push(link(st.sec, CRUMBS.length-1)); }
                if(st.typ){ CRUMBS.push([st.cls,st.sec,st.typ]); parts.push(link(TYP[st.typ]||st.typ, CRUMBS.length-1)); }
                document.getElementById('crumb').innerHTML = parts.join(' › ');
              }
              function link(txt, i){ return '<a onclick="goCrumb('+i+')">'+esc(txt)+'</a>'; }
              function goCrumb(i){
                var c = CRUMBS[i];
                // setLevel auto-advances past a level with one choice - a crumb
                // must land exactly where it says, so this sets the level directly.
                st = { cls:c[0], sec:c[1], typ:c[2], code:null };
                render();
              }

              function render(){
                crumb();
                var el = document.getElementById('content'); el.innerHTML='';
                document.getElementById('card').style.display='none';
                document.getElementById('buildBtn').style.display='none';
                if(!st.cls){
                  // EVERY CHAPTER OF THE GENERAL INDEX, in the book's order. One
                  // we have not even mapped is shown too, inert, with its page -
                  // so the picker reads as the book does and a missing chapter
                  // is visible rather than absent.
                  var known = classes();
                  var full = ORDER.concat(known.filter(function(k){ return ORDER.indexOf(k) < 0; }));
                  full.forEach(function(v){
                    if(known.indexOf(v) >= 0){
                      list([v], function(x){return CLS[x]||x;}, function(x){ setLevel(x,null,null); },
                           function(x){ return holds(x) ? null : 'catalog only'; });
                    } else {
                      var g = document.createElement('div'); g.className='ghost';
                      g.innerHTML = row(esc(CLS[v]||v) + (CHPAGE[v] ? ' <small>· printed p.' + CHPAGE[v] + '</small>' : ''),
                                        'not mapped');
                      el.appendChild(g);
                    }
                  });
                  return; }
                if(!st.sec){ list(uniq(rows().map(function(c){return c.section;})),
                  function(v){return v;}, function(v){ setLevel(st.cls,v,null); });
                  ghosts(el, function(g){ return g.level==='section' && g['class']===st.cls; },
                         function(g){ return g.section; });
                  return; }
                if(!st.typ){
                  var ts = uniq(rows().map(function(c){return c.type_key;}));
                  ts.forEach(function(t){
                    var n = CAT.filter(function(c){return c.section===st.sec && c.type_key===t;}).length;
                    var d = CAT.find(function(c){return c.type_key===t;});
                    // A type whose geometry is not implemented is listed but
                    // never clickable: the codes must be findable, and a build
                    // that cannot be honest must not be offered.
                    // A TANGRAM TYPE IS PLACED, NOT BUILT: the engine makes
                    // boxes, the Tangram tool draws the curve. So it is a
                    // button like any other when the tool is on disk.
                    if(d.buildable === false && !d.tangram_place){
                      var g = document.createElement('div'); g.className='ghost';
                      g.innerHTML = row((TYP[t]||t) + ' <small>· ' + n + ' codes</small>', 'not buildable') +
                        '<small>' + esc(d.description) + '</small>' +
                        // A curve is not a box: one line pointing at the tool
                        // that draws it, not the registry's full reason.
                        (d.shape === 'curved'
                          ? '<br><small>Curved — place with Extensions › UCON › Tangram: place module</small>'
                          : (d.not_buildable_reason ? '<br><small>' + esc(d.not_buildable_reason) + '</small>' : '')) +
                        '<div class="page">' + CAT.filter(function(c){
                          return c.section===st.sec && c.type_key===t; })
                          .map(function(c){ return '<small>' + esc(c.code) +
                            (c.corner_geometry ? ' — ' + esc(c.corner_geometry) + ' mm' : '') +
                            '</small>'; }).join('<br>') + '</div>';
                      el.appendChild(g);
                      return;
                    }
                    var b = document.createElement('button'); b.className='item';
                    b.innerHTML = (TYP[t]||t) + ' <small>· ' + n + ' codes</small><br><small>' +
                                  d.description + '</small>' +
                                  (d.tangram_place ? '<br><small>' + (d.fixed
                                    ? 'Fixed \u2014 no door; no code in the book, brochure only'
                                    : 'Curved \u2014 placed by the Tangram tool') + '</small>' : '');
                    b.onclick = function(){ setLevel(st.cls, st.sec, t); };
                    el.appendChild(b);
                  });
                  ghosts(el, function(g){ return g.level==='type' && g.section===st.sec; },
                         function(g){ return g.printed; });
                  return;
                }
                sizeGrid(el);
              }
              // Inert rows for catalog entries we have not extracted. Never
              // clickable: there is nothing behind them yet, and pretending
              // otherwise would be worse than the gap itself.
              function esc(s){ return String(s==null?'':s)
                .replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;'); }
              function badge(s){ return '<span class="tag">' + esc(String(s).replace(/_/g,' ')) + '</span>'; }
              // A type carries its own badge only when a decision was made about
              // that position — p.47 excludes the fridge housings but keeps the
              // dishwasher door. Reasons live in the tooltip so the row stays a
              // row and not a paragraph.
              function row(inner, status, tip){
                return '<div class="row"' + (tip ? ' title="' + esc(tip) + '"' : '') + '>' +
                       '<span>' + inner + '</span>' + (status ? badge(status) : '') + '</div>';
              }
              function typeLines(types, parentStatus){
                return (types||[]).map(function(t){
                  var own = t.status && t.status !== parentStatus;
                  return row('<small>' + esc(t.title) + '</small>', own ? t.status : null, t.note);
                }).join('');
              }
              function ghosts(el, keep, title){
                GAPS.filter(keep).forEach(function(g){
                  var d = document.createElement('div'); d.className='ghost';
                  var html = row(esc(title(g)) +
                    (g.level==='type' ? '' : ' <small>· ' + esc(g.printed) + '</small>'), g.status);
                  if(g.note) html += '<small>' + esc(g.note) + '</small>';
                  html += typeLines(g.types, g.status);
                  // Pages we have read, nested under their section — the index
                  // names a section once, so the picker shows it once.
                  (g.pages||[]).forEach(function(p){
                    html += '<div class="page">' + row('<small>' + esc(p.printed) + '</small>', p.status) +
                            (p.note ? '<small>' + esc(p.note) + '</small>' : '') +
                            typeLines(p.types, p.status) + '</div>';
                  });
                  d.innerHTML = html;
                  el.appendChild(d);
                });
              }
              // A class row stays a BUTTON even when we hold nothing in it:
              // it is navigation, not a catalog entry. What is inert is what
              // lies inside - the section rows are ghosts and stay ghosts. The
              // badge says plainly that there is nothing behind this door yet.
              function list(vals, lab, go, tag){
                var el = document.getElementById('content');
                vals.forEach(function(v){
                  var b = document.createElement('button'); b.className='item';
                  var t = tag ? tag(v) : null;
                  b.innerHTML = esc(lab(v)) + (t ? ' ' + badge(t) : '');
                  b.onclick = function(){ go(v); };
                  el.appendChild(b);
                });
              }
              // A corner type has no single width: it is dimensioned by the
              // node it occupies, and each size exists in two EXECUTIONS that
              // are different articles. So it gets a list, not a grid.
              function cornerList(el){
                var rs = rows();
                var sizes = uniq(rs.map(function(c){return c.corner_geometry;}));
                sizes.forEach(function(geom){
                  var lab = document.createElement('div');
                  lab.className = 'dlab'; lab.style.width='auto'; lab.style.margin='8px 0 4px';
                  var any = rs.find(function(c){return c.corner_geometry===geom;});
                  lab.textContent = geom.replace('x',' × ') + ' mm · door ' + any.door_width_mm +
                                    ' · carcass ' + any.carcass_length_mm + ' · d.' + (any.depth_mm/10);
                  el.appendChild(lab);
                  // ONE button per size, not one per execution. S and D are
                  // different articles, but which one this is follows from the
                  // wall it gets placed against - the placement tool swaps it
                  // and rewrites the code. Asking here would be asking a
                  // question whose answer is not yet knowable.
                  var mates = rs.filter(function(c){return c.corner_geometry===geom;})
                                .sort(function(a,b){return a.execution < b.execution ? -1 : 1;});
                  var pick = mates[0];
                  var row = document.createElement('div'); row.className='drow';
                  var b = document.createElement('button'); b.className='wbtn';
                  if(mates.some(function(c){return st.code===c.code;})) b.className += ' sel';
                  b.style.width = 'auto';
                  b.innerHTML = pick.code + '<br><small>the wall picks the hand</small>';
                  b.onclick = function(){ st.code = pick.code; render(); };
                  row.appendChild(b);
                  el.appendChild(row);
                });
                if(st.code) showCard(CAT.find(function(c){return c.code===st.code;}));
              }
              // THE BUTTON MUST CARRY WHAT VARIES. Rows are depths either way;
              // this grid puts the HEIGHT on the button instead of the width.
              //
              // Written for FILLERS, which have no width in their code: one
              // article covers 2,3 to 15 cm and the number is stated when it is
              // ordered (printed p.434). PB0151 and PD0151 are both d.35 and
              // differ only in height, so a width grid read as two identical
              // rows labelled 'd. 35'.
              //
              // END PANELS NEED IT FOR THE OPPOSITE REASON, 2026-08-26. A panel
              // HAS a width and it is 22 - the 2,2 cm thickness, the same on
              // every code in the chapter. Andriy opened the picker and got
              // four rows of nine buttons all reading 22. The width was not
              // missing, it was constant, and a constant on a button is a
              // button that says nothing. So the routing rule below is not
              // 'is it a filler' but 'does the width distinguish anything'.
              // THE W AND H WIDGETS, LIFTED OUT OF heightGrid 2026-08-27.
              // They were written inside it because only a filler ever reached
              // them; the sheet grid needs the same two rows and copying them
              // would have been two places to change one behaviour.
              function dimRows(el, c){
                if(!c.width_range_mm) return;
                var lo = c.width_range_mm[0], hi = c.width_range_mm[1];
                var wrap = document.createElement('div'); wrap.className='drow';
                var wlab = document.createElement('div'); wlab.className='dlab';
                wlab.textContent = 'W mm';
                wrap.appendChild(wlab);
                // PRESETS, then a box for anything else. 5 cm is not a round
                // number chosen for tidiness: printed p.11 asks for a closing
                // strip of AT LEAST 5 cm, so it is the size this article is
                // reached for most. A preset outside the range is not offered.
                //
                // AND THEY ARE A FILLER'S PRESETS, NOT EVERY ARTICLE'S, 2026-08-27.
                // A shelf covers 1 to 3000 and nobody reaches for a 5 cm one, so
                // three buttons offering it were three wrong answers taking up
                // the row. Andriy: "не нужны предустановленные опции, это для
                // филлеров". Keyed on the CLASS, because that is what the presets
                // were chosen for.
                (((c.element_class||c['class']) === 'filler') ? [50, 100, 150] : [])
                  .filter(function(mm){ return mm >= lo && mm <= hi; })
                  .forEach(function(mm){
                    var pb = document.createElement('button'); pb.className='wbtn';
                    pb.style.cssText = 'flex:0 0 auto;min-width:52px';
                    if(parseInt(st.w, 10) === mm) pb.className += ' sel';
                    pb.textContent = (mm/10) + ' cm';
                    pb.onclick = function(){ st.w = String(mm); render(); };
                    wrap.appendChild(pb);
                  });
                var inp = document.createElement('input');
                inp.type = 'number';
                inp.value = (st.w == null ? '' : st.w);
                inp.min = lo; inp.max = hi;
                inp.placeholder = lo + '\u2013' + hi;
                inp.style.cssText = 'flex:1;min-width:60px;padding:6px;font-size:11px;' +
                                    'border:1px solid #d4d4d4;border-radius:5px;text-align:center';
                // NO re-render on input - it would take the focus away between
                // two digits. Only the Build button and the hint are touched.
                // A PRESET may re-render, because the click has already ended.
                inp.oninput = function(){ st.w = inp.value; st.side = null; syncBuild(c); };
                wrap.appendChild(inp);
                // MEASURE (core 1.9.14): the gap beside the selected unit, read
                // off the model, fills the box. A filler only.
                if((c.element_class||c['class']) === 'filler'){
                  var mb = document.createElement('button'); mb.className='wbtn';
                  mb.style.cssText = 'flex:0 0 auto;min-width:64px';
                  mb.textContent = 'Measure';
                  mb.title = 'Measure the gap from the selected unit to the nearest wall or unit';
                  mb.onclick = function(){ sketchup.measure_gap(String(lo), String(hi)); };
                  wrap.appendChild(mb);
                }
                el.appendChild(wrap);
                if(st.measure_note){
                  var mn = document.createElement('div'); mn.className='hint';
                  mn.style.cssText = 'font-size:11px;margin:2px 0 6px;color:' + (st.measure_bad ? '#c62828' : '#555');
                  mn.textContent = st.measure_note;
                  el.appendChild(mn);
                }
                // AND A HEIGHT, WHEN THE ARTICLE STATES NONE. A filler has a
                // height from its family and only the width is asked. A sheet
                // out of Linear Elements p.215-220 has neither: it is priced by
                // the square metre and cut, and the page prints only the board
                // it comes off. No presets here - 88 is this kitchen's number,
                // not the article's, and a preset is a recommendation.
                if(c.height_range_mm){
                  var hlo = c.height_range_mm[0], hhi = c.height_range_mm[1];
                  var hrow = document.createElement('div'); hrow.className='drow';
                  var hlab = document.createElement('div'); hlab.className='dlab';
                  hlab.textContent = 'H mm';
                  hrow.appendChild(hlab);
                  var hinp = document.createElement('input');
                  hinp.type = 'number';
                  hinp.value = (st.h == null ? '' : st.h);
                  hinp.min = hlo; hinp.max = hhi;
                  hinp.placeholder = hlo + '\u2013' + hhi;
                  hinp.style.cssText = 'flex:1;min-width:60px;padding:6px;font-size:11px;' +
                                       'border:1px solid #d4d4d4;border-radius:5px;text-align:center';
                  hinp.oninput = function(){ st.h = hinp.value; syncBuild(c); };
                  hrow.appendChild(hinp);
                  el.appendChild(hrow);
                  var note = document.createElement('div');
                  note.className='src'; note.style.margin='4px 0 0';
                  note.textContent = 'per m\u00b2, minimum 0,5 m\u00b2 \u2014 ' +
                    'a board off a ' + (hhi/10) + ' cm sheet, cut to what you type';
                  el.appendChild(note);
                }
                var hint = document.createElement('div');
                hint.className='src'; hint.id='whint'; hint.style.margin='6px 0 0';
                el.appendChild(hint);
                showCard(c);
                syncBuild(c);
              }
              // THE SHEET GRID. Columns are THICKNESSES, because that is the one
              // dimension a sheet states and the page groups its blocks by. The
              // button carries the price group and the number of faced sides -
              // 'B / 2 sides' - with the code and the rate under it, because
              // those are the only things that tell one of these codes from
              // another. Points are shown here and nowhere else: they are
              // commercial data and never reach the object (Contract v2 1.2).
              function sheetGrid(el){
                var rs = rs_by_depth(rows());
                var cols = document.createElement('div'); cols.className='dcols';
                rs.depths.forEach(function(d){
                  var col = document.createElement('div'); col.className='dcol';
                  var head = document.createElement('div'); head.className='dch';
                  head.textContent = d ? String(d/10).replace('.', ',') + ' cm' : 'sheet';
                  col.appendChild(head);
                  rs.by[d].forEach(function(c){
                    var b = document.createElement('button'); b.className='wbtn';
                    if(st.code===c.code) b.className += ' sel';
                    var lab = (c.price_group ? c.price_group + ' \u00b7 ' : '') +
                              (c.faced_sides === 1 ? '1 side' : '2 sides');
                    b.innerHTML = esc(lab) + '<small>' + esc(c.code) +
                                  (c.points_per_m2 ? ' \u00b7 ' + c.points_per_m2 + ' pt/m\u00b2' : '') +
                                  '</small>';
                    b.onclick = function(){ st.w = null; st.h = null; st.code = c.code; render(); };
                    col.appendChild(b);
                  });
                  cols.appendChild(col);
                });
                el.appendChild(cols);
                if(!st.code) return;
                var c = CAT.find(function(x){ return x.code===st.code; });
                if(!c) return;
                showCard(c);
                syncBuild(c);
                dimRows(el, c);
              }
              function heightGrid(el){
                var rs = rs_by_depth(rows());
                var cols = document.createElement('div'); cols.className='dcols';
                rs.depths.forEach(function(d){
                  var col = document.createElement('div'); col.className='dcol';
                  var head = document.createElement('div'); head.className='dch';
                  head.textContent = d ? 'd. ' + (d/10) : 'front';
                  col.appendChild(head);
                  rs.by[d].forEach(function(c){
                    var b = document.createElement('button'); b.className='wbtn';
                    if(st.code===c.code) b.className += ' sel';
                    b.innerHTML = 'H. ' + (c.height_mm/10) +
                                  '<small>' + esc(c.code) + '</small>';
                    b.onclick = function(){ st.w = null; st.code = c.code; render(); };
                    col.appendChild(b);
                  });
                  cols.appendChild(col);
                });
                el.appendChild(cols);
                if(!st.code) return;
                var c = CAT.find(function(x){ return x.code===st.code; });
                if(!c) return;
                // THE CARD AND THE BUILD BUTTON COME FIRST, and until 2026-08-26
                // they came LAST - after a `return` that only a filler ever got
                // past. This function was written for fillers, where the width
                // widget below always runs and ends by calling both. An end
                // panel states no width range, so it took the early return and
                // reached neither: Andriy picked B90030 and had nothing to press.
                // A selected code is a selected code, whatever else the article
                // still needs asked.
                showCard(c);
                syncBuild(c);
                dimRows(el, c);
              }
              // Depths in order, and the codes under each in height order.
              function rs_by_depth(rs){
                var by = {}, depths = [];
                rs.slice().sort(function(a,b){ return a.height_mm-b.height_mm; })
                  .forEach(function(c){
                    var d = c.depth_mm || 0;
                    if(!by[d]){ by[d] = []; depths.push(d); }
                    by[d].push(c);
                  });
                depths.sort(function(a,b){ return a-b; });
                return { by: by, depths: depths };
              }
              function syncBuild(c){
                var ok = true, why = '';
                if(c && c.width_range_mm){
                  var w = parseInt(st.w, 10);
                  if(!(w >= c.width_range_mm[0] && w <= c.width_range_mm[1])){
                    ok = false;
                    why = 'This article is made from ' + c.width_range_mm[0] + ' to ' +
                          c.width_range_mm[1] + ' mm \u2014 type the width to order.';
                  }
                }
                // BOTH DIMENSIONS, since a sheet states neither. The width hint
                // wins when both are missing: one instruction at a time is what
                // a person can act on.
                if(ok && c && c.height_range_mm){
                  var hh = parseInt(st.h, 10);
                  if(!(hh >= c.height_range_mm[0] && hh <= c.height_range_mm[1])){
                    ok = false;
                    why = 'Cut to size, up to ' + c.height_range_mm[1] +
                          ' mm on this axis \u2014 type the height to order.';
                  }
                }
                document.getElementById('buildBtn').style.display = ok ? 'block' : 'none';
                var h = document.getElementById('whint');
                if(h) h.textContent = why;
              }
              // A HELD CODE IS NOT OFFERED A BUILD (core 1.9.15). Search and the
              // type list already grey it out; the size and depth grids did not,
              // so BI0150 (held for Elda Q38) was measured, pressed and refused
              // by a dialog (Andriy, 2026-09-30). The reason goes in the hint.
              var syncBuildSized = syncBuild;
              syncBuild = function(c){
                if(c && c.buildable === false && !c.tangram_place){
                  document.getElementById('buildBtn').style.display = 'none';
                  var h = document.getElementById('whint');
                  if(h) h.textContent = 'Held, not buildable yet' +
                    (c.not_buildable_reason ? ' \u2014 ' + c.not_buildable_reason : '.');
                  return;
                }
                syncBuildSized(c);
              };
              function sizeGrid(el){
                var rs = rows();
                if(rs.length && rs[0].corner_geometry){ cornerList(el); return; }
                // The width is worth a button only when it tells the codes
                // apart. A filler states a RANGE and no width at all; an end
                // panel states the same 22 on every row while the height is the
                // whole article. Both go one dimension over.
                var ws = uniq(rs.map(function(c){return c.width_mm;}));
                var hs = uniq(rs.map(function(c){return c.height_mm;}));
                // A SHEET FIRST, because it breaks the rule the two grids below
                // share: they both put a printed DIMENSION on the button, and a
                // sheet has none. Sent to heightGrid it drew one button per code
                // reading 'H. 0'. What separates its codes is the lacquer or
                // veneer group and how many sides are faced.
                if(rs.length && rs[0].height_range_mm){ sheetGrid(el); return; }
                if(rs.length && (rs[0].width_range_mm ||
                                 (ws.length === 1 && hs.length > 1))){
                  heightGrid(el); return;
                }
                var depths = uniq(rs.map(function(c){return c.depth_mm;})).sort(function(a,b){return a-b;});
                depths.forEach(function(d){
                  var row = document.createElement('div'); row.className='drow';
                  var lab = document.createElement('div'); lab.className='dlab';
                  lab.textContent = 'd. ' + (d/10);
                  row.appendChild(lab);
                  rs.filter(function(c){return c.depth_mm===d;})
                    .sort(function(a,b){return a.width_mm-b.width_mm;})
                    .forEach(function(c){
                      var b = document.createElement('button'); b.className='wbtn';
                      if(st.code===c.code) b.className += ' sel';
                      b.innerHTML = INCH
                        ? esc(String(c.width_mm)) + '<small>' +
                          esc(inchLabel(c.width_mm, c.nominal_in)) + '</small>'
                        : esc(String(c.width_mm));
                      b.onclick = function(){ st.code = c.code; render(); };
                      row.appendChild(b);
                    });
                  el.appendChild(row);
                });
                if(st.code) showCard(CAT.find(function(c){return c.code===st.code;}));
              }
              function showCard(c){
                if(!c) return;
                var el = document.getElementById('card');
                var dims = c.width_range_mm
                  ? 'W ' + c.width_range_mm[0] + '\u2013' + c.width_range_mm[1] +
                    ' mm, stated per order \u00b7 H ' + c.height_mm + ' mm' +
                    (c.depth_mm ? ' \u00b7 D ' + c.depth_mm + ' mm'
                                : ' \u00b7 no depth printed') +
                    '<br><i>the catalog gives the range and not the width \u2014 ' +
                    'the same kind of axis as the hinge side</i>'
                  : c.corner_geometry
                  ? 'node ' + c.corner_geometry.replace('x',' × ') + ' mm · carcass ' +
                    c.carcass_length_mm + ' × ' + c.depth_mm + ' · door ' + c.door_width_mm +
                    '<br><i>' + c.execution + ' execution — the mirror is a different code; ' +
                    'the door hand is set in the properties panel</i>'
                  : (c.element_class||c['class']) === 'end_panel'
                  ? 'H ' + c.height_mm + ' × D ' + c.depth_mm + ' mm, ' +
                    c.width_mm + ' mm thick' +
                    '<br><i>the depth is the catalog\u2019s DRAWN d. \u2014 the carcass ' +
                    'depth it serves is the smaller number on the page</i>'
                  : 'W ' + c.width_mm + ' × H ' + c.height_mm + ' × D ' + c.depth_mm + ' mm' +
                    (INCH ? '<br><span class="src">' +
                            esc(inchLabel(c.width_mm, c.nominal_in)) + ' × ' +
                            esc(inchLabel(c.height_mm, c.nominal_h_in)) + ' × ' +
                            esc(inchLabel(c.depth_mm, c.nominal_d_in)) + '</span>' : '');
                el.innerHTML = '<b>' + c.code + '</b> · ' + c.family + '<br>' + c.description +
                  (c.variant_note ? '<br><b>' + esc(c.variant_note) + '</b>' : '') +
                  (c.picker_warning ? '<br><b style="color:#c62828">' + esc(c.picker_warning) + '</b>' : '') +
                  '<br>' + dims + '<br>' +
                  '<span class="src">' + c.source_ref + ' · PRELIMINARY</span>';
                el.style.display='block';
                // A BUTTON THAT ALWAYS REFUSES IS A BAD BUTTON, 2026-08-28.
                // Generator.build refuses a worktop in a sentence about the
                // run, which is the right refusal - but it arrives AFTER the
                // press, and the press was invited by a Build button that
                // looked like every other one. A top is still worth showing
                // here (its code, its thickness, its price groups are what
                // somebody came to read); what it is not is buildable from a
                // list. So the card says where it IS built and the button goes
                // away, and the refusal behind it stays as the backstop for
                // anything that reaches build another way.
                if(c.tangram_place){
                  // THE PICKER PLACES THE ARTICLE AND NOTHING ELSE (2026-09-27,
                  // domain rule 6): hinge side, hand and opening are chosen in
                  // the Unit Properties panel, as for every other unit. It is
                  // placed hinged left, as drawn, on the L grip edging where the
                  // family has one - the 7612 island's choice - and changed there.
                  el.innerHTML += '<i>' + (c.fixed ? 'A fixed element: no door. ' : '') +
                    (c.type_key === 'tangram_module_c' ? 'Two doors, left and right. ' : '') +
                    'Hinge side, hand and opening: in the Unit Properties panel. ' +
                    'Drawn by the Tangram tool from the brochure plan \u2014 PRELIMINARY, ' +
                    'the curve is confirmed by Cesar.</i>';
                }
                var top = (c.element_class||c['class']) === 'worktop';
                if(top){
                  el.innerHTML += '<br><i>A top is not built from a list: it is as ' +
                    'long as the run it covers and its depth is a band chosen against ' +
                    'it. Select the run and press Worktop.</i>';
                }
                document.getElementById('buildBtn').style.display = top ? 'none' : 'block';
              }
              function doSearch(){
                var q = document.getElementById('search').value.trim().toUpperCase();
                if(q.length < 2){ render(); return; }
                var el = document.getElementById('content'); el.innerHTML='';
                document.getElementById('crumb').innerHTML = 'Search results';
                document.getElementById('card').style.display='none';
                document.getElementById('buildBtn').style.display='none';
                CAT.filter(function(c){
                  return c.code.indexOf(q) >= 0 ||
                         c.description.toUpperCase().indexOf(q) >= 0;
                }).slice(0, 20).forEach(function(c){
                  var size = c.buildable === false && c.corner_geometry
                    ? c.corner_geometry + ' mm · d.' + (c.depth_mm/10)
                    : c.width_mm + '×' + c.height_mm + '×' + c.depth_mm;
                  if(c.buildable === false && !c.tangram_place){
                    var g = document.createElement('div'); g.className='ghost';
                    g.innerHTML = row(esc(c.code) + ' <small>— ' + esc(size) + '</small>', 'not buildable') +
                                  '<small>' + esc(c.description) + '</small>';
                    el.appendChild(g);
                    return;
                  }
                  var b = document.createElement('button'); b.className='item';
                  b.innerHTML = c.code + ' <small>— ' + size + ' · ' + c.description + '</small>';
                  b.onclick = function(){
                    document.getElementById('search').value='';
                    st = { cls:c['class'], sec:c.section, typ:c.type_key, code:c.code };
                    render();
                  };
                  el.appendChild(b);
                });
              }
              function doBuild(){
                if(!st.code) return;
                var c = CAT.find(function(x){ return x.code===st.code; });
                if(c && c.tangram_place){
                  sketchup.tangram(st.code, 'as_drawn', 'lh', c.height_mm === 840 ? 'l_grip' : 'none');
                  return;
                }
                sketchup.build(st.code,
                  (c && c.width_range_mm)  ? String(parseInt(st.w, 10)) : '',
                  (c && c.height_range_mm) ? String(parseInt(st.h, 10)) : '',
                  st.side || '');
              }
              // The measurement, back from Ruby (core 1.9.14).
              function measured(r){
                st.measure_bad = false;
                if(r.error){ st.measure_note = r.error; st.measure_bad = true; render(); return; }
                var rd = r.reading;
                if(!r.side || !rd){
                  st.measure_note = 'No wall or unit within ' + r.hi + ' mm of ' + r.code + ' on either side.';
                  st.measure_bad = true; render(); return;
                }
                var w = r.width_mm;
                st.side = r.side;
                st.measure_note = 'Gap ' + r.side + ' of ' + r.code + ': ' + w + ' mm' +
                  (rd.spread_mm > 2 ? '  (the wall runs ' + Math.round(rd.min_mm) + '\u2013' + Math.round(rd.max_mm) +
                                       ' - the smallest is taken)' : '') +
                  '  \u00b7 ' + rd.hits + ' of ' + rd.of + ' readings';
                if(w < r.lo){ st.measure_note += '. Below ' + r.lo + ' mm: no strip that narrow is made.'; st.measure_bad = true; }
                if(w > r.hi){ st.measure_note += '. Above ' + r.hi + ' mm: another article or two fillers.'; st.measure_bad = true; }
                st.w = String(w);
                render();
              }
              window.onload = function(){
                if(INCH) document.getElementById('units').className = 'on';
                setLevel(null, null, null);
              };
            </script>
          </body></html>
        HTML
      end

      def html
        <<~HTML
          <!DOCTYPE html><html><head><meta charset="utf-8"><style>
            body{font:13px -apple-system,Helvetica,Arial;margin:0;padding:12px;background:#f5f5f4;color:#222}
            button{display:block;width:100%;margin:0 0 8px;padding:9px;border:0;border-radius:6px;
                   background:#fff;border:1px solid #d4d4d4;font-size:13px;cursor:pointer;text-align:left}
            button:hover{background:#eef2ff;border-color:#93b4f5}
            .primary{background:#2563eb;color:#fff;border-color:#2563eb}
            .primary:hover{background:#1d4ed8}
            #ver{color:#999;font-size:10px;margin-top:6px;text-align:center}
            .grp{color:#777;font-size:11px;margin:6px 0 4px}
            .row{display:flex;gap:4px}
            .seg{flex:1;margin:0;padding:6px 2px;text-align:center;font-size:12px}
          </style></head><body>
            <button class="primary" onclick="sketchup.build_by_code()">Build by code…</button>
            <button onclick="sketchup.place()">Place selected unit…</button>
            <button onclick="sketchup.panel()">Unit Properties panel</button>
            <button onclick="sketchup.export_order()">Order schedule (CSV)…</button>
            <button onclick="sketchup.export_metron()">Export to Metron</button>
            <button onclick="sketchup.reserve_run_gap()">Reserve run gap…</button>
            <button onclick="sketchup.reserve_wall()">Reserve wall volume (hood)…</button>
            <button onclick="sketchup.worktop()">Stamp article on drawn top…</button>
            <button onclick="sketchup.sink()">Sink over selected unit…</button>
            <button onclick="sketchup.retag()">Retag model for LayOut…</button>
            <button onclick="sketchup.orphans()">Bodies no rule owns…</button>
            <div class="grp">Custom elements by UCON</div>
            <button onclick="sketchup.custom_hood()">Hood box (custom insert)…</button>
            <button onclick="sketchup.reload()">Reload core</button>
            #{DevBridge.available? ? '<button onclick="sketchup.reload_bridge()">Reload probe bridge (dev)</button><button onclick="sketchup.apply_probe()">Apply waiting probe… (dev)</button>' : ''}
            <div class="grp">Opening symbols</div>
            <div class="row">
              <button class="seg" onclick="sketchup.symbols('plan')">Plan</button>
              <button class="seg" onclick="sketchup.symbols('front')">Elevation</button>
              <button class="seg" onclick="sketchup.symbols('door')">Open door</button>
            </div>
            <div class="row" style="margin-top:4px">
              <button class="seg" onclick="sketchup.symbols('all')">All</button>
              <button class="seg" onclick="sketchup.symbols('off')">Off</button>
            </div>
            <button onclick="sketchup.thin()" style="margin-top:8px">Thin / thick lines</button>
            <div id="ver"></div>
            <script>
              function setVersion(v){document.getElementById('ver').textContent=v;}
              window.onload=function(){};
            </script>
          </body></html>
        HTML
      end
    end

    # ---- the Tangram placer, as an OPTIONAL door ---------------------------
    # The same shape as DevBridge: tools/tangram_place.rb is a dev tool that
    # never ships in an .rbz, so nothing here requires it. Asked at call time;
    # absent, the picker simply shows Tangram as it did before.
    module TangramTool
      module_function

      def path
        File.expand_path(File.join('..', '..', '..', 'tools', 'tangram_place.rb'), __dir__)
      end

      def available?
        File.file?(path)
      end

      def ensure_loaded
        load path unless defined?(::UCON::TangramPlace)
        true
      end

      def place(code, mirrored, hinge, grip)
        raise ArgumentError, "The Tangram tool is not on disk:\n#{path}" unless available?

        # LOADED FRESH ON EVERY PLACE: the file on disk is the truth, and a copy
        # loaded before an edit would place yesterday's module. `load`, not
        # `require`, so it is read again; its menu item is guarded and is not
        # added twice.
        load path
        ::UCON::TangramPlace.place(code, mirrored, hinge, grip)
      end

      # F as a picker row. NO CODE: 'F' is the brochure's letter, not an
      # article, and the row says so everywhere it is shown.
      def f_row
        return nil unless defined?(::UCON::TangramPlace)

        f = ::UCON::TangramPlace.catalogue['F'] or return nil
        { 'code' => 'F', 'family' => 'Tangram H.84', 'type_key' => 'tangram_fixed_f',
          'section' => 'Tangram base units H. 84', 'class' => 'tangram', 'element_class' => 'base',
          'description' => 'Tangram F - fixed rounded end, NO CODE in the book (brochure only)',
          'source_ref' => "#{f['geometry']['source']} - no code, no price",
          'width_mm' => 300, 'depth_mm' => 620, 'height_mm' => f['height'],
          'buildable' => false, 'shape' => 'curved', 'tangram_place' => true, 'fixed' => true }
      end
    end
  end
end
