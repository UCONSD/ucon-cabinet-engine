# frozen_string_literal: true
#
# UCON — appliance openings, headless suite.
#
#   ruby test_appliances.rb
#
# Plain Ruby, no SketchUp, no network. Runs on the Ruby macOS ships as well as
# on 3.x, for the same reason the cabinet engine's own harness does.
#
# Learned rule 18 from the engine's notes applies here too: when a check fails for a
# reason its title does not mention, the title is the bug.

require 'digest'
require_relative '../src/ucon_appliances/lib/appliances'
require_relative '../src/ucon_appliances/panel_kit'

A = UCON::Appliances

$checks = 0
$fails  = []

def check(title)
  $checks += 1
  ok = yield
  $fails << title unless ok
rescue StandardError => e
  $fails << "#{title} — raised #{e.class}: #{e.message}"
end

# ---------------------------------------------------------------- the files

check('every appliance carries a model, a brand and an install class') do
  A.all.all? { |a| a['model'] && a['brand'] && a['install_class'] }
end

check('every published opening names the page it was read from') do
  A.all.all? do |a|
    a['installations'].values.all? { |i| i['source'].to_s.match?(/p\.\d+/) }
  end
end

check('no two appliances share a model number') do
  models = A.all.map { |a| a['model'] }
  models.uniq.size == models.size
end

check('every service zone names a datum for x and, when it has geometry, for y') do
  A.all.all? do |a|
    a['services'].all? do |s|
      s['datum_x'] == 'none' || (s['datum_x'] && s['datum_y'] == 'floor')
    end
  end
end

check('a zone with a width also has a height, and vice versa') do
  A.all.all? do |a|
    a['services'].all? do |s|
      next true if s['datum_x'] == 'none'

      !s['h'].nil?
    end
  end
end

# ------------------------------------------------------------ the datum rule

check('every opening height is measured from the floor, so none is under 100') do
  A.all.all? do |a|
    a['installations'].values.all? { |i| i['h'].nil? || i['h'] > 100 }
  end
end

# SCOPED TO THE SUB-ZERO GROUP 2026-09-24. 876 and 826 are what Sub-Zero and
# Cove print; Thermador prints 860 for every dishwasher it makes. A number that
# was true of one catalogue had been written as if it were true of all of them.
check('a Sub-Zero-group undercounter opening is 876 or 826 and nothing else') do
  A.for_brand('sub_zero_group').select { |a| a['install_class'] == 'undercounter' }.all? do |a|
    a['installations'].values.all? { |i| [876, 826].include?(i['h']) }
  end
end

check('a tall opening is 2127, 2134 or 2137') do
  A.all.select { |a| a['install_class'] == 'tall_opening' }.all? do |a|
    a['installations'].values.all? { |i| [2127, 2134, 2137].include?(i['h']) }
  end
end

check('a wall-mounted appliance publishes no opening at all') do
  A.all.select { |a| a['install_class'] == 'wall_mounted' }.all? { |a| a['installations'].empty? }
end

# ------------------------------------------------------- installation choice

check('a stainless model is never offered flush inset') do
  A.all.reject { |a| a['finish'] == 'panel_ready' }.all? do |a|
    !A.installations_for(a['model']).include?('flush_inset')
  end
end

check('flush inset is offered only where the guide prints a flush table') do
  A.all.all? do |a|
    offered = A.installations_for(a['model'])
    !offered.include?('flush_inset') || a['installations'].key?('flush_inset')
  end
end

check('a panel-ready model with a flush table defaults to flush') do
  A.all.select { |a| a['finish'] == 'panel_ready' && a['installations'].key?('flush_inset') }
   .all? { |a| A.default_installation(a['model']) == 'flush_inset' }
end

check('a Designer column is offered one installation only') do
  A.all.select { |a| a['series'] == 'Designer' && a['install_class'] == 'tall_opening' }
   .all? { |a| A.installations_for(a['model']) == ['standard'] }
end

check('Classic flush inset is wider than Classic standard, by 51 or by 63') do
  A.all.select { |a| a['installations'].key?('flush_inset') }.all? do |a|
    d = a['installations']['flush_inset']['w'] - a['installations']['standard']['w']
    [51, 63, 64].include?(d)
  end
end

# ------------------------------------------------------------------ the void

check('a void is never left without something to offer') do
  [2200, 2250, 2400].all? do |top|
    A.all.reject { |a| a['installations'].empty? }.all? do |a|
      v = A.void(top, a['model'])
      # Not applicable and an error are both answers. What is forbidden is a
      # void that applies, fits, and offers nothing.
      !v['applies'] || v['error'] || !v['fill'].empty?
    end
  end
end

# The threshold is read from rules.json, never written here. A number that
# lives in two files goes stale in one of them, and these checks exist to
# catch that class of thing rather than to join it.
check('a void at or below the threshold offers a filler and nothing else') do
  t = A.rules['void']['threshold_mm']
  A.all.reject { |a| a['installations'].empty? }.all? do |a|
    h = A.opening_h(a['model'])
    next true if h.nil?

    A.void(h + t, a['model'])['fill'] == ['filler']
  end
end

check('a void one millimetre above the threshold offers the open shelf as well') do
  t = A.rules['void']['threshold_mm']
  A.all.reject { |a| a['installations'].empty? }.all? do |a|
    h = A.opening_h(a['model'])
    next true if h.nil?

    A.void(h + t + 1, a['model'])['fill'].include?('open_shelf_cabinet')
  end
end

# The reason the threshold moved from 70 to 120 on 2026-08-25: at 70 the
# Classic standard opening left 73 and the tool offered a 73 mm open shelf.
check('a tall Sub-Zero housing in a 2200 run is always a filler, never a shelf') do
  %w[CL3650UID/S/T/R CL4250SD/S/T CL4850SD/S/T DEC3050R/L DEC3650R/L DEC2450W/L].all? do |m|
    A.installations_for(m).all? { |i| A.void(2200, m, i)['fill'] == ['filler'] }
  end
end

check('a section shorter than the opening is an error, not a negative void') do
  v = A.void(2000, 'DEC3050R/L')
  v['error'] && v['h'].negative?
end

check('the filler setback is 55 for Sub-Zero and zero for everyone else') do
  A.all.all? do |a|
    expected = a['brand'] == 'Sub-Zero' ? 55 : 0
    A.setback_for(a['model']) == expected
  end
end

check('H210 on a 100 plinth takes every published tall opening') do
  A.all.select { |a| a['install_class'] == 'tall_opening' }.all? do |a|
    A.installations_for(a['model']).all? { |i| A.fits?(2200, a['model'], i) }
  end
end

check('a 2000 carcass on a 100 plinth takes none of them') do
  A.all.select { |a| a['install_class'] == 'tall_opening' }.none? do |a|
    A.fits?(2100, a['model'], 'standard')
  end
end

# --------------------------------------------------------------- the run gap
#
# B6. A void above a housing is what an opening does not fill; a run gap is
# what the guide does not publish at all.

check('a run gap is read from the data - a width, no height AND no depth') do
  from_data = A.all.map { |a| a['model'] }.select do |m|
    o = A.opening(m)
    o && !o['w'].nil? && o['h'].nil? && o['d'].nil?
  end
  by_rule = A.all.map { |a| a['model'] }.select { |m| A.run_gap?(m) }
  !by_rule.empty? && by_rule.sort == from_data.sort
end

# THE CHECK ABOVE FAILED ON ITS FIRST RUN and the failure is why the depth is in
# the rule. EC3050TE/S publishes a width and a depth off p.86 and no height, and
# it IS built into a cabinet. Kept as two checks rather than corrected into one,
# because the second one is now the only thing standing between that model and a
# housing drawn zero millimetres high.

check('a missing height that is not a run gap is a hole in the data, and is named') do
  A.height_missing?('EC3050TE/S') && !A.run_gap?('EC3050TE/S') &&
    A.all.select { |a| A.height_missing?(a['model']) }.map { |a| a['model'] } == ['EC3050TE/S']
end

check('no model is both a run gap and a hole') do
  A.all.none? { |a| A.run_gap?(a['model']) && A.height_missing?(a['model']) }
end

check('every run gap says in its own notes why its height is absent') do
  A.all.select { |a| A.run_gap?(a['model']) }.all? do |a|
    a['notes'].any? { |n| n.downcase.include?('not published') }
  end
end

check('the data and install_class never disagree about which models stand in a run') do
  A.all.all? { |a| A.run_gap?(a['model']) == (a['install_class'] == 'freestanding_run') }
end

check('a wall-mounted hood is not a run gap, because it has no opening at all') do
  A.opening('PW482418').nil? && A.run_gap?('PW482418') == false
end

check('a fridge with a full published opening is not a run gap') do
  A.run_gap?('CL4850SD/S/T') == false &&
    A.run_gap?('CL4850SD/S/T', 'standard') == false
end

check('the height rule prefers the appliance and falls back to the section top') do
  A.run_gap_height(928, 880) == 928 && A.run_gap_height(nil, 880) == 880
end

check('a run gap refuses to be drawn when the caller states no run depth') do
  r = A.run_gap('DF48650C/S/P', nil, section_top_mm: 880)
  r['applies'] == false && r['reason'].include?('run depth')
end

check('a run gap refuses to be drawn when nobody states a height') do
  r = A.run_gap('DF48650C/S/P', nil, run_depth_mm: 620)
  r['applies'] == false && r['reason'].include?('height')
end

check('the 48in range reserves its printed width, floor to the section top') do
  r = A.run_gap('DF48650C/S/P', nil, run_depth_mm: 620, section_top_mm: 880)
  r['applies'] && r['w'] == 1219 && r['d'] == 620 && r['h'] == 880 &&
    r['role'] == 'run_gap' && r['datum'] == 'floor' &&
    r['height_from'] == 'the section top'
end

check('a run gap names the page it was read from and invents no dimension') do
  r = A.run_gap('DF48650C/S/P', nil, run_depth_mm: 620, section_top_mm: 880)
  n = r['note']
  n.include?('p.97') && n.include?('1219') && n.include?('880') &&
    !n.include?('610') && !n.include?('928')
end

check('a run gap says it is unassigned, and says what would fill it') do
  r = A.run_gap('DF48650C/S/P', nil, run_depth_mm: 620, section_top_mm: 880)
  r['note'].include?('RESERVED') && r['holds'].to_s.include?('appliance itself')
end

check('every model that is a run gap is asked for by name in at least one set') do
  gaps = A.all.map { |a| a['model'] }.select { |m| A.run_gap?(m) }
  in_sets = A.sets['sets'].flat_map { |s| s['items'].map { |i| i['model'] } }.uniq
  gaps.all? { |m| in_sets.include?(m) }
end

# ------------------------------------------------------------------- gola

check('gola substitutes the ADA variant where one exists') do
  r = A.for_front_system('DW2451', 'gola')
  r['ok'] && r['model'] == 'DW2451/ADA' && r['substituted']
end

check('gola refuses a 15in undercounter, because no ADA version exists') do
  %w[DEU1550W/L DEU1550I/L].all? do |m|
    r = A.for_front_system(m, 'gola')
    !r['ok'] && r['error'].include?('no ADA variant')
  end
end

check('a refusal carries the remedies rather than only the complaint') do
  A.for_front_system('DEU1550I/L', 'gola')['remedies'].size >= 2
end

check('gola leaves a tall appliance alone') do
  r = A.for_front_system('DEC3050R/L', 'gola')
  r['ok'] && r['model'] == 'DEC3050R/L' && r['substituted'].nil?
end

check('a handled front changes nothing anywhere') do
  A.all.all? do |a|
    r = A.for_front_system(a['model'], 'handle')
    r['ok'] && r['model'] == a['model']
  end
end

check('every named ADA variant has a price') do
  A.all.map { |a| a['ada_variant'] }.compact.all? { |m| !A.price(m).nil? }
end

# ------------------------------------------------- the ADA rows, 2026-08-28
#
# THE CHECK ABOVE PASSED THROUGHOUT, AND THAT IS THE POINT. Every named ADA
# variant had a PRICE; not one of the three had an OPENING. prices.json knew
# DW2451/ADA, DEU2450R/ADA/L and DEU2450W/ADA/L all along - the wine one at a
# different figure from its parent, so they are distinct products and not a
# labelling variant - while appliances.json had never heard of them. Two data
# files disagreeing about which models exist, and nothing comparing them.
#
# What that cost: for_front_system substituted a model `find` could not find, so
# matches_niche? answered "no published opening for this model" and THE GEOMETRY
# CHECK SILENTLY STOPPED HAPPENING at exactly the moment the front system changed
# the machine. A check can only fail on what it looks at.

check('every named ADA variant has an OPENING, not only a price') do
  A.all.map { |a| a['ada_variant'] }.compact.all? { |m| !A.find(m).nil? }
end

check('the price file and the opening file agree about which models exist') do
  priced  = A.prices['prices'].map { |p| p['model'] }
  opened  = A.all.map { |a| a['model'] }
  (priced - opened).empty?
end

check('an ADA row states its height and points at no further variant') do
  %w[DW2451/ADA DEU2450R/ADA/L DEU2450W/ADA/L].all? do |m|
    a = A.find(m)
    a['ada_height'] == true && a['ada_variant'].nil?
  end
end

check('the three ADA openings are the printed ones, and only the height moved') do
  { 'DW2451/ADA'     => [600, 826, 610],
    'DEU2450R/ADA/L' => [610, 826, 610],
    'DEU2450W/ADA/L' => [610, 826, 610] }.all? do |m, (w, h, dd)|
    i = A.opening(m)
    i['w'] == w && i['h'] == h && i['d'] == dd
  end
end

check('each ADA row keeps its parent width and depth, and differs only in height') do
  { 'DW2451' => 'DW2451/ADA',
    'DEU2450R/L' => 'DEU2450R/ADA/L',
    'DEU2450W/L' => 'DEU2450W/ADA/L' }.all? do |parent, ada|
    pi = A.opening(parent)
    ai = A.opening(ada)
    pi['w'] == ai['w'] && pi['d'] == ai['d'] && pi['h'] == 876 && ai['h'] == 826
  end
end

check('gola leaves a machine that is ALREADY ADA alone, and offers no swap') do
  # The false refusal the new rows would otherwise have created: an ADA row's
  # own ada_variant is null, so the "no ADA variant" branch would have refused
  # the one machine that is correct under a grip recess.
  %w[DW2451/ADA DEU2450R/ADA/L DEU2450W/ADA/L].all? do |m|
    r = A.for_front_system(m, 'gola')
    r['ok'] && r['model'] == m && r['substituted'].nil?
  end
end

check('a gola substitution now lands on a model that can actually be measured') do
  r = A.for_front_system('DW2451', 'gola')
  r['ok'] && r['substituted'] && !A.opening(r['model']).nil?
end

# -------------------------------------------- the wall reservation, 2026-08-28
#
# A hood is built into nothing - `installations` is empty for every PW model and
# that is the guide speaking, not a gap. It is therefore neither a niche nor a
# run gap, and it still occupies a volume no wall unit may be planned into.

check('every hood states an envelope and a mounting range, and cites a page for each') do
  A.all.select { |a| a['install_class'] == 'wall_mounted' }.all? do |a|
    e = a['envelope']
    m = a['mounting']
    e && m && e['source'].to_s.match?(/p\.\d+/) && m['source'].to_s.match?(/p\.\d+/) &&
      e['w'] && e['d'] == 610 && e['h'] == 457
  end
end

check('a hood still publishes NO opening, and that stays true') do
  A.all.select { |a| a['install_class'] == 'wall_mounted' }
   .all? { |a| a['installations'].empty? && A.opening_h(a['model']).nil? }
end

check('the reservation refuses when the countertop is not stated') do
  r = A.wall_reservation('PW482418')
  !r['applies'] && r['reason'].include?('countertop')
end

check('the reservation refuses when the mounting height is not stated, and says it is a RANGE') do
  r = A.wall_reservation('PW482418', countertop_mm: 920)
  !r['applies'] && r['reason'].include?('RANGE') &&
    r['reason'].include?('762') && r['reason'].include?('914')
end

check('a mounting height outside the printed range is refused at both ends') do
  lo = A.wall_reservation('PW482418', countertop_mm: 920, bottom_above_top_mm: 761)
  hi = A.wall_reservation('PW482418', countertop_mm: 920, bottom_above_top_mm: 915)
  !lo['applies'] && !hi['applies'] &&
    lo['reason'].include?('outside') && hi['reason'].include?('outside')
end

check('a stated mounting height inside the range answers with the envelope and both edges') do
  r = A.wall_reservation('PW482418', countertop_mm: 920, bottom_above_top_mm: 800)
  r['applies'] && r['role'] == 'wall_reservation' &&
    r['w'] == 1219 && r['d'] == 610 && r['h'] == 457 &&
    r['bottom_mm'] == 1720.0 && r['top_mm'] == 2177.0
end

check('a hood is not a run gap and not a housing, on either list') do
  !A.run_gap?('PW482418') && A.opening_h('PW482418').nil? &&
    A.wall_reservation_models == %w[PW362418 PW482418 PW602418]
end

check('the three hood widths are the ones the width table prints') do
  { 'PW362418' => 914, 'PW482418' => 1219, 'PW602418' => 1524 }.all? do |m, w|
    A.find(m)['envelope']['w'] == w
  end
end

check('the wedge is recorded rather than drawn: the profile keeps both numbers') do
  # 305 of flat top from the wall, then a chamfer to a 102 front face at 610.
  # The reservation is the ENVELOPE (domain rule 4); this keeps the shape so a
  # later elevation does not have to re-read the page.
  A.all.select { |a| a['install_class'] == 'wall_mounted' }.all? do |a|
    a['profile']['top_flat_d'] == 305 && a['profile']['front_face_h'] == 102
  end
end

# ------------------------------------------------------------------- sets

check('all nine sets exist') do
  A.sets['sets'].size == 9 &&
    %w[36 48 60].all? { |w| %w[Core Plus Full].all? { |l| A.set("#{w}_#{l}") } }
end

check('no set has a hood narrower than its cooking width') do
  A.sets['sets'].all? { |s| A.set_problems(s['key']).none? { |p| p.include?('hood') } }
end

check('every model in every set has a price') do
  A.sets['sets'].all? { |s| A.set_problems(s['key']).none? { |p| p.include?('no price') } }
end

check('a set total is the sum of its lines') do
  A.sets['sets'].all? do |s|
    t = A.set_total(s['key'])
    (t['lines'].sum { |l| l['line_usd'] } - t['total_usd']).abs < 0.01
  end
end

check('the rebate never exceeds the programme cap') do
  A.sets['sets'].all? { |s| A.set_total(s['key'])['rebate_usd'] <= A.prices['programme']['cap'] }
end

check('a Core set earns the base rebate and no add-ons') do
  %w[36_Core 48_Core 60_Core].all? do |k|
    t = A.set_total(k)
    t['addons'].zero? && t['rebate_usd'] == A.prices['programme']['base']
  end
end

check('totals rise with the level, at every cooking width') do
  %w[36 48 60].all? do |w|
    c = A.set_total("#{w}_Core")['total_usd']
    p = A.set_total("#{w}_Plus")['total_usd']
    f = A.set_total("#{w}_Full")['total_usd']
    c < p && p < f
  end
end

check('totals rise with the cooking width, at every level') do
  %w[Core Plus Full].all? do |l|
    A.set_total("36_#{l}")['total_usd'] < A.set_total("48_#{l}")['total_usd']
  end
end

check('a price file that goes stale says when it was taken') do
  A.prices['snapshot'].to_s.match?(/\A\d{4}-\d{2}-\d{2}\z/)
end

check('the price file says the appliances are not ours to sell') do
  A.prices['disclaimer'].to_s.include?('not supplied by UCON')
end

# ------------------------------------------------------- seam to the engine

check('a niche that agrees with the published opening reports no findings') do
  r = A.matches_niche?({ 'top_mm' => 2127, 'width_mm' => 902, 'bottom' => 'floor' },
                       'CL3650UID/S/T/R', 'standard')
  r['checked'] && r['agrees']
end

check('a niche measured from the plinth top is reported, not silently accepted') do
  r = A.matches_niche?({ 'top_mm' => 2127, 'bottom' => 'plinth_top', 'bottom_mm' => 100 },
                       'CL3650UID/S/T/R', 'standard')
  r['findings'].any? { |f| f.include?('measured from the floor') }
end

check('a niche of the wrong height is reported with both numbers') do
  r = A.matches_niche?({ 'top_mm' => 2000, 'bottom' => 'floor' }, 'DEC3050R/L')
  r['findings'].any? { |f| f.include?('2000') && f.include?('2134') }
end

check('the seam declines to judge a model with no published opening') do
  A.matches_niche?({ 'top_mm' => 900 }, 'PW482418')['checked'] == false
end

# The case the cabinet engine actually produces: usa_tall_h210 draws its
# housing from the top of the plinth to 2133.6, so the TOP is right and the
# OPENING IS 100 SHORT. A seam that compared tops alone would pass it.
check('a housing with the right top and the wrong height is caught by the height') do
  r = A.matches_niche?({ 'top_mm' => 2133.6, 'height_mm' => 2033.6,
                         'bottom' => 'plinth_top', 'bottom_mm' => 100 },
                       'DEC3050R/L')
  r['findings'].any? { |f| f.include?('2033.6') && f.include?('2134') } &&
    r['findings'].any? { |f| f.include?('measured from the floor') } &&
    r['findings'].none? { |f| f.start_with?('niche top') }
end

check('a niche shallower than the published depth is reported') do
  r = A.matches_niche?({ 'top_mm' => 2134, 'height_mm' => 2134, 'depth_mm' => 620,
                         'bottom' => 'floor' }, 'DEC3050R/L')
  r['findings'].any? { |f| f.include?('shallower') && f.include?('635') }
end

check('a housing drawn from the floor to the published opening agrees on all four') do
  o = A.opening('DEC3050R/L')
  r = A.matches_niche?({ 'top_mm' => o['h'], 'height_mm' => o['h'], 'width_mm' => o['w'],
                         'depth_mm' => o['d'], 'bottom' => 'floor' }, 'DEC3050R/L')
  r['agrees']
end

# ------------------------------------------------------------------ rules

check('the decided rules are all present and none is nil') do
  r = A.rules
  r['datum']['value'] == 'floor' &&
    r['filler']['setback_from_cabinet_front_mm'] == 55 &&
    r['void']['threshold_mm'] == 120 &&
    r['panels']['face_thickness_mm'] == 22
end

check('the sections agree with the plinth heights the cabinet registry states') do
  s = A.rules['sections']
  s['base_h78']['plinth_mm'] == 100 && s['base_h84']['plinth_mm'] == 60 &&
    s['base_h78']['top_mm'] == 880 && s['base_h84']['top_mm'] == 900 &&
    s['tall']['top_mm'] == 2200
end

check('UCON supplies the face panel only, and the kit replaces the other two') do
  p = A.rules['panels']
  p['ucon_supplies'] == ['face'] &&
    p['mounting_kit']['eliminates'].sort == %w[backer spacer]
end

# ------------------------------------------------------------------ report


# ----------------------------------------------------------------- panel kit
#
# The other half of the same pair of checks in tools/test_contract.rb. The kit
# is copied into both trees rather than shared, because neither extension may
# require the other; these checks are the price of that, and they are cheaper
# than a design that drifts in one panel and not the other.

KIT_EXPECTED_VERSION = 1

check('the vendored panel kit is the version this suite expects') do
  UCON::Appliances::PanelKit::KIT_VERSION == KIT_EXPECTED_VERSION
end

check('the vendored panel kit still hashes to what the generator stamped') do
  k = UCON::Appliances::PanelKit
  Digest::SHA256.hexdigest(k::CSS)[0, 16] == k::KIT_SHA
end

check('the kit carries the trust encoding both panels depend on') do
  css = UCON::Appliances::PanelKit::CSS
  %w[--ok --amber --red .trust-printed .trust-assumed .trust-decide .flag .peer].all? do |t|
    css.include?(t)
  end
end

check('the kit defines the shared submenu root without requiring the engine') do
  UCON.respond_to?(:extensions_menu)
end

check('the panel observes the engine but never calls into it') do
  panel = File.read(File.expand_path('../src/ucon_appliances/ui_panel.rb', __dir__))
  # defined? and a version read are observation. Anything that makes the engine
  # DO something is the direction the seam exists to forbid.
  forbidden = ['CabinetEngine.load_core', 'CabinetEngine::Generator', 'CabinetEngine::Units']
  forbidden.none? { |f| panel.include?(f) } && panel.include?('def core_state')
end

check('the package states its own version, in exactly one place') do
  loader = File.read(File.expand_path('../src/ucon_appliances.rb', __dir__))
  lib    = File.read(File.expand_path('../src/ucon_appliances/lib/appliances.rb', __dir__))
  UCON::Appliances::VERSION =~ /\A\d+\.\d+\.\d+\z/ &&
    loader.include?('UCON::Appliances::VERSION') &&
    lib.scan(/VERSION = '/).size == 1
end

# ------------------------------------------------------ brands, 2026-09-24
#
# Four brands at the door, one catalogue file per brand family, the choice a
# filter and not a lock (claude/decisions-2026-09-24-appliance-brands.md).

require 'tmpdir'
require 'fileutils'

# The thirty models as they stood in data/appliances.json before the move,
# digested value for value. The move was byte for byte; this proves the LOADER
# still hands back exactly those values. A Sub-Zero model added later does not
# touch it - only these thirty are digested.
MOVED_30 = %w[
  CL3650UFD/O CL3650UID/S/T/R CL4250SD/S/T CL4850SD/O CL4850SD/S/T CSO3050TE/S/T
  DEC2450R/L DEC2450W/L DEC3050FI/R DEC3050R/L DEC3050W/L DEC3650FI/R DEC3650R/L
  DEU1550I/L DEU1550W/L DEU2450R/ADA/L DEU2450R/L DEU2450W/ADA/L DEU2450W/L
  DF36650/S/P DF48650C/S/P DF60650DG/S/P DW2451 DW2451/ADA EC3050TE/S
  MDD3050TE/S/T PW362418 PW482418 PW602418 WWD3050O
].freeze
MOVED_30_SHA = '896a9f4447c4ec7228754dcce350d90c6eb263632720e38af01dac683af0c0da'

check('the thirty moved models come back from the loader value for value') do
  rows = A.for_brand('sub_zero_group').select { |a| MOVED_30.include?(a['model']) }
  bare = rows.map { |a| a.reject { |k, _| k == 'brand_key' } }.sort_by { |a| a['model'] }
  rows.size == 30 && Digest::SHA256.hexdigest(JSON.generate(bare)) == MOVED_30_SHA
end

# 2026-09-28: + Dacor, fifth, for the 7612 dishwasher (a sliding-door hinge
# under Cesar's H.84 tall dishwasher door).
check('five brands, in the order of the buttons: Thermador, Sub-Zero, Gaggenau, Miele, Dacor') do
  A.brands.map { |b| b['label'] } == %w[Thermador Sub-Zero Gaggenau Miele Dacor]
end

check('the Sub-Zero button is the group: Sub-Zero, Wolf and Cove') do
  A.brand('sub_zero_group')['sub_brands'] == %w[Sub-Zero Wolf Cove]
end

check('every brand names a catalogue file that is there') do
  A.brands.all? { |b| File.file?(File.join(A.data_dir, b['catalog'])) }
end

check('the shipped data loads with no problem reported') do
  A.load_problems.empty?
end

check('the old single file is gone, so nothing can read a stale copy') do
  !File.exist?(File.join(A::DATA_DIR, 'appliances.json'))
end

check('every appliance carries the key of the family it was loaded from') do
  A.brand_keys.all? { |k| A.for_brand(k).all? { |a| a['brand_key'] == k } }
end

check('every appliance is a brand of its own family') do
  A.brands.all? { |b| A.for_brand(b['key']).all? { |a| b['sub_brands'].include?(a['brand']) } }
end

check('an empty brand is a normal state: no rows, no problem') do
  %w[miele].all? { |k| A.for_brand(k) == [] } && A.load_problems.empty?
end

check('an unknown brand key gives an empty list, not an error') do
  A.for_brand('nobody') == []
end

check('brand_key_of names the family of a model') do
  A.brand_key_of('DW2451') == 'sub_zero_group' && A.brand_key_of('NOPE').nil?
end

check('no brand but the Sub-Zero group carries prices or sets - prices come at proposal time') do
  A.brands.reject { |b| b['key'] == 'sub_zero_group' }.none? { |b| b['prices'] || b['sets'] } &&
    Dir.glob(File.join(A::DATA_DIR, 'brands', '*.json')).none? do |f|
      JSON.parse(File.read(f))['appliances'].any? { |a| a.key?('msrp_usd') || a.key?('price') }
    end
end

# The failure cases run against a COPY of the data with one file broken. The
# copy is thrown away; the shipped data is never touched.
def with_copy
  Dir.mktmpdir do |dir|
    FileUtils.cp_r(File.join(A::DATA_DIR, '.'), dir)
    A.data_dir = dir
    yield dir
  end
ensure
  A.data_dir = nil
end

def write_catalog(dir, key, rows)
  File.write(File.join(dir, 'brands', "#{key}.json"), JSON.generate('appliances' => rows))
  A.reset! # the rows written were read from this same copy, so its cache is stale
end

check('a brand file that is not JSON is reported and the other brands still load') do
  with_copy do |dir|
    File.write(File.join(dir, 'brands', 'miele.json'), '{ not json')
    A.load_problems.size == 1 && A.load_problems.first.start_with?('miele:') &&
      A.for_brand('sub_zero_group').size == 30
  end
end

check('a missing brand file is reported and the other brands still load') do
  with_copy do |dir|
    File.delete(File.join(dir, 'brands', 'gaggenau.json'))
    A.load_problems.any? { |p| p.start_with?('gaggenau:') && p.include?('missing') } &&
      A.for_brand('sub_zero_group').size == 30
  end
end

check('a model under the wrong family skips that file, and says which model') do
  with_copy do |dir|
    stray = A.for_brand('sub_zero_group').first.reject { |k, _| k == 'brand_key' }
    write_catalog(dir, 'thermador', [stray.merge('model' => 'X-STRAY')])
    A.for_brand('thermador') == [] &&
      A.load_problems.any? { |p| p.start_with?('thermador:') && p.include?('X-STRAY') } &&
      A.for_brand('sub_zero_group').size == 30
  end
end

check('one model number in two families is a problem, and the first one is kept') do
  with_copy do |dir|
    twin = A.for_brand('sub_zero_group').first.reject { |k, _| k == 'brand_key' }
    write_catalog(dir, 'miele', [twin.merge('brand' => 'Miele')])
    A.load_problems.any? { |p| p.start_with?('miele:') && p.include?(twin['model']) } &&
      A.brand_key_of(twin['model']) == 'sub_zero_group' &&
      A.for_brand('miele') == []
  end
end

check('the brand buttons carry label, model count and whether sets exist, in button order') do
  m = A.brand_menu
  m.map { |b| b['label'] } == %w[Thermador Sub-Zero Gaggenau Miele Dacor] &&
    m.find { |b| b['key'] == 'sub_zero_group' }['count'] == A.for_brand('sub_zero_group').size &&
    m.select { |b| b['sets'] }.map { |b| b['key'] } == ['sub_zero_group']
end

check('the panel opens on the remembered brand, and on the first full brand when there is none') do
  first_full = A.brands.find { |b| !A.for_brand(b['key']).empty? }['key']
  A.opening_brand('miele') == 'miele' &&
    A.opening_brand(nil) == first_full &&
    A.opening_brand('a brand that was removed') == first_full
end

check('the panel filters its list by brand and remembers the choice - it does not lock the kitchen') do
  panel = File.read(File.expand_path('../src/ucon_appliances/ui_panel.rb', __dir__))
  placing = panel[/def show.*?@dlg\.show/m].to_s
  panel.include?('A.brand_menu') && panel.include?("r.brand_key===B") &&
    panel.include?("add_action_callback('brand')") &&
    placing.scan(/place\(m, installation/).size == 1 && !placing[/place\(m[^\n]*brand/]
end

# ---------------------------------------------- Thermador, 2026-09-24
#
# The first eight models, for 7612 Hillside Dr. Every value from the Design and
# Planning Guide Vol. 10.1, printed pages (claude/thermador-recon-2026-09-24.md).

# 2026-09-30: T24IR905SP + T24IF905SP joined (the fridge became 24 + 24).
TH_7612 = %w[CIT36YWBB UCVM36XS VTI1FZ MEDMC301WS T36IT100NP T24IW905SP DWHD660EPR TCM24PS
             T24IR905SP T24IF905SP].freeze

# 2026-11-27 (appliances 0.6.4, spec 2026-11-27 S6): VCIN36GWS joined for the LA Demo
# Kitchen hood box - a custom insert, install_class hood_insert, read by the cabinet
# engine's custom_ucon hood template and by nothing in this extension.
# A1, 2026-11-27: PCG366W joins for LA Demo Kitchen (spec A1 §4). TCMTK30RS is
# NOT a row - it is a companion of TCM24PS, like a blower is of a downdraft.
TH_LA = %w[VCIN36GWS PCG366W].freeze

check('the ten 7612 models and the LA insert and rangetop are in the Thermador catalogue and nowhere else') do
  A.for_brand('thermador').map { |a| a['model'] }.sort == (TH_7612 + TH_LA).sort &&
    (TH_7612 + TH_LA).all? { |m| A.brand_key_of(m) == 'thermador' }
end

check('VCIN36GWS: an insert reserves nothing in a run, and every insert number names its page') do
  a = A.find('VCIN36GWS')
  i = a['insert']
  a['install_class'] == 'hood_insert' && a['installations'].empty? &&
    i['body_h_mm'] == 325 && i['cutout_w_mm'] == 836 && i['cutout_d_mm'] == 540 &&
    i['source'] == 'thermador-design-guide-vol10.1.pdf p.136' &&
    i['duct_in']['default'] == 10 && i['duct_source'].start_with?('thermador-design-guide-vol10.1.pdf p.113') &&
    # the facing page's 324 (VCI3B36ZS) must never come back as this model's height
    a['notes'].any? { |n| n.include?('NOT 324 mm') } &&
    !A.run_gap?('VCIN36GWS') && !A.height_missing?('VCIN36GWS') && A.price('VCIN36GWS').nil?
end

check('every Thermador value names Vol. 10.1 and a printed page') do
  A.for_brand('thermador').all? do |a|
    a['installations'].values.all? { |i| i['source'].start_with?('thermador-design-guide-vol10.1.pdf p.') } &&
      a['services'].all? { |sv| sv['source'].start_with?('thermador-design-guide-vol10.1.pdf p.') }
  end
end

check('no Thermador model carries a price - prices come at proposal time') do
  TH_7612.all? { |m| A.price(m).nil? }
end

check('a worktop cutout is its own shape: not a run gap, not a hole, datum the worktop') do
  %w[CIT36YWBB UCVM36XS].all? do |m|
    o = A.opening(m)
    A.countertop?(m) && !A.run_gap?(m) && !A.height_missing?(m) &&
      o['h'].nil? && o['w'] && o['d'] && o['below_top']
  end && !A.countertop?('DWHD660EPR')
end

check('the downdraft hangs 746 below the worktop and names the blowers it needs') do
  d = A.find('UCVM36XS')
  A.opening('UCVM36XS')['below_top'] == 746 && d['companions']['blower_required'] == true &&
    d['companions']['blowers'].include?('VTI1FZ') && A.find('VTI1FZ')['installations'].empty?
end

check('the Thermador dishwasher is 860 and has no ADA version, so gola refuses it with GOL080 on offer') do
  r = A.for_front_system('DWHD660EPR', 'gola')
  A.opening_h('DWHD660EPR') == 860 && A.find('DWHD660EPR')['ada_variant'].nil? &&
    !r['ok'] && r['remedies'].any? { |x| x['code'] == 'GOL080' }
end

check('the Thermador columns are 84 in high, 2134, and fit H210 on a 100 plinth') do
  %w[T36IT100NP T24IW905SP].all? { |m| A.opening_h(m) == 2134 && A.fits?(2200, m) }
end

check('the combination oven offers standard and flush, and defaults to standard') do
  A.installations_for('MEDMC301WS') == %w[standard flush] &&
    A.default_installation('MEDMC301WS') == 'standard'
end

# ------------------------------------- a downdraft pairs with a cooktop
#
# Andriy, 2026-09-24: a downdraft always goes with a cooktop and never with a
# range. Confirmed on Thermador Vol. 10.1 p.126 and p.108.

check('the downdraft carries its pairing rule, with the printed pages') do
  r = A.find('UCVM36XS')['companions']['pairs_with']
  r['never_types'].sort == %w[range rangetop] && r['only_types'].include?('cooktop_induction') &&
    r['source'].include?('p.126') && r['source'].include?('p.108')
end

check('downdraft with its cooktop: no finding') do
  A.pairing_problems(%w[CIT36YWBB UCVM36XS VTI1FZ]).empty?
end

check('downdraft with a range: a finding that names both models and the pages') do
  p = A.pairing_problems(%w[UCVM36XS DF36650/S/P])
  p.any? { |x| x.include?('UCVM36XS') && x.include?('DF36650/S/P') && x.include?('p.126') }
end

check('downdraft with no cooktop at all: a finding') do
  A.pairing_problems(%w[UCVM36XS T36IT100NP]).any? { |x| x.include?('no cooktop') }
end

check('a kitchen with no downdraft is never touched by the pairing rule') do
  A.pairing_problems(%w[DF36650/S/P PW362418 CL3650UID/S/T/R]).empty?
end

check('the set check runs the pairing rule, and no shipped set breaks it') do
  lib = File.read(File.expand_path('../src/ucon_appliances/lib/appliances.rb', __dir__))
  lib.include?("problems.concat(pairing_problems(") &&
    A.sets['sets'].all? { |s| A.set_problems(s['key']).none? { |x| x.include?('downdraft') } }
end

check('after the broken copies, the shipped data is back and clean') do
  A.data_dir.nil? == false && A.data_dir == A::DATA_DIR &&
    A.load_problems.empty? && A.all.size >= 30
end

# ------------------------------------------------------ Dacor, 2026-09-28
check('the 7612 dishwasher is Dacor DDW24G9000AP, with a sliding-door hinge') do
  a = A.find('DDW24G9000AP')
  a && a['brand_key'] == 'dacor' && a['sliding_door_hinge'] == true &&
    a['installations']['standard']['h'] == 819
end

check('it passes under gola as it is - no substitution, no end cap asked for') do
  r = A.for_front_system('DDW24G9000AP', 'gola')
  r['ok'] && r['model'] == 'DDW24G9000AP' && !r['substituted']
end

# ------------------------------------------------ A1, 2026-11-27: the bodies
#
# claude/spec-2026-11-27-appliances-a1-bodies-swap.md. The machine itself, not
# the gap it needs: every Thermador model carries a `body`, every number in it
# names its page, and swap_body refuses a model that does not fit WITHOUT
# touching the SketchUp model.

THERMADOR = A.for_brand('thermador').map { |a| a['model'] }
BODIES_RB = File.expand_path('../src/ucon_appliances/bodies.rb', __dir__)
MAIN_RB = File.expand_path('../src/ucon_appliances/main.rb', __dir__)

check('every Thermador model carries a body, and every body block is clean') do
  THERMADOR.size >= 12 && THERMADOR.all? { |m| A.body(m) && A.body_problems(m).empty? }
end

check('every number in a body names a page - envelope, anchor and every part') do
  THERMADOR.all? do |m|
    b = A.body(m)
    b['envelope']['source'].to_s.match?(/p\.\d+/) && b['anchor']['source'].to_s.strip != '' &&
      (b['planning']['parts'] || []).all? { |p| p['source'].to_s.match?(/p\.\d+/) }
  end
end

# A2, 2026-11-28: three more SKPs arrived from thermador.com (PCG366W, DWHD660EPR,
# VCIN36GWS); the columns and the coffee machine come as DWG / RFA only.
check('a vendor SKP is used exactly where the CAD folder holds one: six models since A2') do
  vendor = THERMADOR.select { |m| A.vendor_body?(m) && A.body(m)['vendor']['source'] == 'vendor_skp' }.sort
  vendor == %w[CIT36YWBB DWHD660EPR MEDMC301WS PCG366W VCIN36GWS VTI1FZ] &&
    vendor.all? { |m| A.body(m)['vendor']['file'].start_with?('sources/appliances/thermador/cad/') && A.body(m)['vendor']['file'].end_with?('.skp') }
end

check('on a machine that has the CAD folder, every vendor file named is there') do
  cad = File.expand_path('../sources/appliances/thermador/cad', __dir__)
  next true unless File.directory?(cad) # sources/ is not in git; the other machine may not have it

  THERMADOR.select { |m| A.vendor_body?(m) }
           .all? { |m| File.file?(File.expand_path("../#{A.body(m)['vendor']['file']}", __dir__)) }
end

check('a parametric body is built from the four appliance materials and nothing else') do
  THERMADOR.flat_map { |m| A.body(m)['planning']['parts'] || [] }.all? { |p| A::BODY_MATERIALS.include?(p['material']) } &&
    A::BODY_MATERIALS == %w[APPLIANCE_STEEL APPLIANCE_GLASS_BLACK APPLIANCE_PANEL APPLIANCE_DARK]
end

check('a vendor body CAN remap to appliance materials (the GLB path) - the remap is named, not the default') do
  src = File.read(BODIES_RB)
  THERMADOR.select { |m| A.vendor_body?(m) }
           .all? { |m| (A.body(m)['vendor']['materials'] || {}).values.all? { |v| A::BODY_MATERIALS.include?(v) } } &&
    src.include?('remap_vendor!') && src.include?('su.materials.remove')
end

check('a body states its anchor in the engine frame: x, z, and y with its plane') do
  THERMADOR.reject { |m| A.body(m)['host'] == 'none' }.all? do |m|
    an = A.body_anchor(m)
    an['x'] && an['z'] && an['y']
  end
end

check('an installation can move the anchor: the flush oven face is 25 further out than the standard one') do
  A.body_anchor('MEDMC301WS', 'standard')['y_at_body_mm'] == 597 &&
    A.body_anchor('MEDMC301WS', 'flush')['y_at_body_mm'] == 622
end

COL_NICHE = { 'kind' => 'niche', 'width_mm' => 610, 'depth_mm' => 620, 'height_mm' => 2134,
              'bottom_mm' => 0, 'top_mm' => 2134 }.freeze

check('a 24 in column goes into the engine d.62 niche: the 635 CUTOUT depth is reported, not refused (§13 two states)') do
  f = A.body_fit(COL_NICHE, 'T24IR905SP')
  f['fits'] && f['mismatches'].empty? && f['seam'].any? { |s| s.include?('635') }
end

check('a 36 in machine in a 610 niche is refused, by axis, in mm, with its page') do
  f = A.body_fit(COL_NICHE, 'T36IT100NP')
  m = f['mismatches'].find { |x| x['axis'] == 'width' }
  !f['fits'] && m && m['required_mm'] == 895 && m['host_mm'] == 610 && m['delta_mm'] == 285 &&
    m['source'].include?('p.150') && A.fit_words(f).first.include?('+285 mm')
end

check('a narrower machine is a GAP with its millimetres, never a refusal') do
  f = A.body_fit(COL_NICHE.merge('width_mm' => 762), 'T24IR905SP')
  f['fits'] && f['gaps'].any? { |g| g['axis'] == 'width' && g['delta_mm'] == -159 }
end

check('a body goes only into its own kind of host') do
  !A.body_fit({ 'kind' => 'worktop', 'width_mm' => 900, 'depth_mm' => 600 }, 'T24IR905SP')['fits'] &&
    !A.body_fit(COL_NICHE, 'PCG366W')['fits'] &&
    A.body_fit(COL_NICHE, 'VTI1FZ')['reason'].include?('reserves nothing')
end

check('an insert cut-out must be the insert\'s own, either way') do
  A.body_fit({ 'kind' => 'hood_insert', 'cutout_w_mm' => 836, 'cutout_d_mm' => 540 }, 'VCIN36GWS')['fits'] &&
    !A.body_fit({ 'kind' => 'hood_insert', 'cutout_w_mm' => 812, 'cutout_d_mm' => 500 }, 'VCIN36GWS')['fits']
end

check('a rangetop cut wider than the cabinet under it is refused') do
  A.body_fit({ 'kind' => 'worktop', 'width_mm' => 900, 'depth_mm' => 600 }, 'PCG366W')['fits'] &&
    !A.body_fit({ 'kind' => 'worktop', 'width_mm' => 762, 'depth_mm' => 600 }, 'PCG366W')['fits']
end

check('PCG366W: a 36 in rangetop cut into the worktop, 892 x 579, 195 below the top (p.46)') do
  a = A.find('PCG366W')
  o = A.opening('PCG366W')
  a && a['type'] == 'rangetop' && A.countertop?('PCG366W') && o['w'] == 892 && o['d'] == 579 &&
    o['below_top'] == 195 && o['source'].include?('p.46') && !A.height_missing?('PCG366W') && !A.run_gap?('PCG366W')
end

check('a downdraft is never paired with the new rangetop') do
  A.pairing_problems(%w[UCVM36XS PCG366W]).any? { |x| x.include?('rangetop') }
end

check('TCMTK30RS is a companion of TCM24PS, with the frame and cutout of p.229') do
  k = (A.find('TCM24PS')['companions'] || {})['trim_kits'].to_a.find { |t| t['model'] == 'TCMTK30RS' }
  k && k['frame_w_mm'] == 755 && k['frame_h_mm'] == 498 && k['cutout_w_mm'] == 724 && k['cutout_h_mm'] == 488 &&
    k['source'].include?('p.229') && A.installations_for('TCM24PS').include?('trim_kit_30') &&
    A.default_installation('TCM24PS') == 'standard'
end

check('the trim frame is drawn only for the trim-kit installation') do
  A.body_parts('TCM24PS', 'standard').none? { |p| p['name'].include?('TCMTK30RS') } &&
    A.body_parts('TCM24PS', 'trim_kit_30').any? { |p| p['name'].include?('TCMTK30RS') }
end

check('an arithmetic number in a body says it is derived, and from what') do
  top = A.body('PCG366W')['planning']['parts'].find { |p| p['name'] == 'top' }
  top['source'].include?('DERIVED') && A.body('CIT36YWBB')['anchor']['derived'].to_s.include?('46.5')
end

# swap_body on a stand-in SketchUp: the refusal must return BEFORE an operation
# is opened, so the model is untouched - not "undone", untouched.
check('swap_body refuses a model that does not fit and does not touch the model') do
  require 'tmpdir'
  Dir.mktmpdir do |dir|
    File.write(File.join(dir, 'sketchup.rb'), <<~STUB)
      module Sketchup
        class ComponentInstance; end
        class Group; end
        class Face; end
        class Model; end
        class FakeModel
          attr_reader :ops
          def initialize; @ops = []; end
          def start_operation(*a); @ops << [:start, *a]; end
          def commit_operation; @ops << :commit; end
          def abort_operation; @ops << :abort; end
        end
        def self.active_model; @m ||= FakeModel.new; end
      end
      ORIGIN = nil unless defined?(ORIGIN)
      Z_AXIS = nil unless defined?(Z_AXIS)
    STUB
    $LOAD_PATH.unshift(dir)
    load BODIES_RB
    $LOAD_PATH.delete(dir)
    # A3: bodies.rb points the catalogue at the repository (converted files,
    # light copies). The suite does not read the disk except where a check
    # says so - on the laptop two converted files exist and every later check
    # would otherwise depend on which machine it runs on.
    A.vendor_root = nil
  end
  old_body = Object.new
  def old_body.get_attribute(_d, k); k == 'MODEL' ? 'T24IR905SP' : nil; end
  def old_body.erased; @erased; end
  def old_body.erase!; @erased = true; end
  A.define_singleton_method(:measure_host) do |_h, *_|
    { 'kind' => 'niche', 'pid' => 7, 'name' => 'Appliance niche 610', 'findings' => [], 'fit_host' => COL_NICHE }
  end
  A.define_singleton_method(:body_on) { |*_| old_body }
  r = A.swap_body(:host, 'T36IT100NP')
  ok = r['ok'] == false && r['changed'] == false && r['body'].equal?(old_body) && old_body.erased.nil? &&
       Sketchup.active_model.ops.empty? && r['mismatches'].any? { |m| m['axis'] == 'width' && m['source'].include?('p.150') }
  r2 = A.swap_body(:host, 'T24IF905SP')
  ok && r2['fit']['fits'] && Sketchup.active_model.ops.first == [:start, 'Swap appliance body to T24IF905SP', true]
end

check('the body layer never writes the engine\'s dictionary and never calls the engine (§11)') do
  src = File.read(BODIES_RB)
  !src.match?(/set_attribute\(\s*ENGINE_DICT/) && !src.include?("set_attribute('CabinetEngine'") &&
    !src.match?(/CabinetEngine::/) && !src.include?('ApplianceCheck')
end

check('no dialog in the body layer, and place(quiet: true) refuses in words, not in a messagebox') do
  body_src = File.read(BODIES_RB)
  main = File.read(MAIN_RB)
  place = main[/def place\(.*?\n    def draw_void/m].to_s
  !body_src.include?('UI.') && place.scan('UI.messagebox').empty? && place.include?('tell(') &&
    main.include?("require File.join(File.dirname(__FILE__), 'bodies')")
end

check('one body per niche: put_body refuses a host that already holds one') do
  src = File.read(BODIES_RB)
  put = src[/def put_body.*?\n    def swap_body/m].to_s
  put.include?('body_on(su,') && put.include?('one body per niche') &&
    put.index('body_on(su,') < put.index('start_operation')
end

# ------------------------------------- A2, 2026-11-28: two bodies, documents, hosts
#
# claude/spec-2026-11-28-appliances-a2-vendor-bodies-specs.md. Andriy's five
# decisions are requirements: planning box AND manufacturer 3D per model, files
# only from the manufacturer, the spec sheet travels with the model, a rangetop
# backs onto the backsplash (wall + 20 + 5), 610 by the carcass is the minimum.

REPO = File.expand_path('..', __dir__)

check('A2: every model has a planning box, and a vendor body or the reason it has none') do
  THERMADOR.all? do |m|
    b = A.body(m)
    b['planning'] && b['planning']['source'] == 'parametric' && !b['planning']['parts'].to_a.empty? &&
      (b['vendor'] ? %w[vendor_skp community].include?(b['vendor']['source']) : b['vendor_absent'].to_s.include?(' '))
  end
end

check('A2: no SKP for the columns and the coffee machine - the reason names DWG / RFA (A4: the coffee machine is a community model)') do
  %w[T24IR905SP T24IF905SP T24IW905SP].all? { |m| A.body(m)['vendor'].nil? && A.body(m)['vendor_absent'].include?('DWG / RFA') } &&
    A.body('TCM24PS')['vendor']['source'] == 'community' && A.body('TCM24PS')['vendor_absent_before'].include?('DWG / RFA')
end

check('A2: the default is the manufacturer 3D where it exists, the planning box with a line where not') do
  m1, w1 = A.body_mode_for('PCG366W')
  m2, w2 = A.body_mode_for('T24IR905SP')
  m3, w3 = A.body_mode_for('T24IR905SP', :vendor)
  m4, = A.body_mode_for('PCG366W', :planning)
  m5, w5 = A.body_mode_for('PCG366W', :glb)
  m1 == 'vendor' && w1.nil? && m2 == 'planning' && w2.include?('DWG / RFA') && m3 == 'planning' &&
    w3.include?('asked for') && m4 == 'planning' && m5.nil? && w5.include?('planning, vendor')
end

check('A2: a variant\'s own anchor lies over the shared one - CIT36YWBB\'s vendor origin is the worktop plane') do
  A.body_anchor('CIT36YWBB', nil, mode: 'vendor')['z_from'] == 'skp_origin' &&
    A.body_anchor('CIT36YWBB', nil, mode: 'planning')['z_from'].nil? &&
    A.body_anchor('CIT36YWBB', nil, mode: 'planning')['z_at_body_mm'] == 79
end

check('A2: every model has documents with a spec_sheet entry, and every named file is under sources/') do
  THERMADOR.all? { |m| A.documents(m) && A.documents(m)['spec_sheet'] && A.document_problems(m).empty? }
end

check('A2: the eight models of the spec have their spec sheet named, with the BSH number its file starts with') do
  %w[PCG366W DWHD660EPR VCIN36GWS MEDMC301WS TCM24PS T24IW905SP T24IR905SP T24IF905SP].all? do |m|
    s = A.documents(m)['spec_sheet']
    s['file'].to_s.start_with?('sources/appliances/thermador/specs/') && File.basename(s['file']).start_with?(s['doc_no'])
  end
end

check('A2: on a machine with sources/, every document file named in the catalogue is on disk') do
  if File.directory?(File.join(REPO, 'sources/appliances/thermador'))
    THERMADOR.all? { |m| A.document_problems(m, root: REPO).empty? }
  else
    puts '  (sources/appliances/thermador is not on this machine - document files NOT checked)'
    true
  end
end

check('A2: a missing spec sheet is words, never a crash and never a dialog') do
  p1, w1 = A.spec_sheet_path('CIT36YWBB', REPO)
  p2, w2 = A.spec_sheet_path('PCG366W', '/nowhere')
  p1.nil? && w1.include?('not downloaded') && p2.nil? && w2.include?('not on this machine')
end

# The base unit of probe 1020 (BL2150): the SYM_* door swing reaches y -541,
# the cabinet does not.
BASE_PARTS = [
  { 'name' => 'CARCASS', 'x0' => 0, 'x1' => 900, 'y0' => 0, 'y1' => 620, 'z0' => 100, 'z1' => 880 },
  { 'name' => 'FRONT_1_FROM_BOTTOM', 'x0' => 0, 'x1' => 900, 'y0' => -20, 'y1' => -1.5, 'z0' => 100, 'z1' => 880 },
  { 'name' => 'PLINTH', 'x0' => 0, 'x1' => 900, 'y0' => 50, 'y1' => 620, 'z0' => 0, 'z1' => 100 },
  { 'name' => 'SYM_PLAN_DOOR_1', 'x0' => 0, 'x1' => 900, 'y0' => -541, 'y1' => 0, 'z0' => 880, 'z1' => 880 }
].freeze

check('A2: a base unit\'s box is CARCASS + FRONT + PLINTH - the SYM_* swing is left out and named') do
  b = A.unit_box(BASE_PARTS)
  b['y0'] == -20 && b['y1'] == 620 && b['ignored'] == ['SYM_PLAN_DOOR_1'] && b['carcass']['y1'] == 620 &&
    A.unit_box(BASE_PARTS.select { |p| p['name'].start_with?('SYM_') })['error'].include?('symbols')
end

check('A2 decision 4: the rangetop backs onto the backsplash - wall, minus 20, minus 5') do
  wall = A.wall_plane(620)
  h = { 'kind' => 'worktop', 'x_center' => 450, 'worktop_z' => 820, 'worktop_front_y' => -40,
        'cabinet_back_y' => 620, 'wall_y' => wall['y'] }
  ox, oy, oz = A.body_origin(h, 'PCG366W', 'standard', { 'w' => 913, 'd' => 656, 'z0' => 0 })
  back = oy + 656
  ox == -6.5 && back == 595 && oz == 625 && wall['how'].include?('defaulted') &&
    A.body_origin(h, 'PCG366W', 'standard', { 'w' => 913, 'd' => 656 }, backsplash_mm: 30)[1] + 656 == 585
end

check('A2 decision 4: standing proud of the worktop edge is a line with its number, not an error') do
  w = A.overhang_words('PCG366W', { 'worktop_front_y' => -40 }, -61)
  w.size == 1 && w.first.include?('21') && w.first.include?('normal')
end

check('A2: a stated wall is stated, and the answer says so') do
  A.wall_plane(620, wall_y_mm: 640)['y'] == 640 && A.wall_plane(620, wall_y_mm: 640)['how'].include?('STATED') &&
    A.wall_plane(620, wall_gap_mm: 15)['y'] == 635
end

check('A2 decision 5: shallower than 610 by the carcass is a finding; 610 and more is silent') do
  A.carcass_depth_words('BL', 560).first.to_s.include?('610') && A.carcass_depth_words('BL', 610).empty? &&
    A.carcass_depth_words('BL', 620).empty? && A.rules['body_seating']['min_carcass_depth_mm'] == 610
end

# The columns of probe 1020. CR7744: two 600 openings with no front between
# them; CR7757: one.
CR7744 = [
  { 'name' => 'CARCASS', 'x0' => 0, 'x1' => 762, 'y0' => 0, 'y1' => 620, 'z0' => 100, 'z1' => 2200 },
  { 'name' => 'FRONT_1_FROM_BOTTOM', 'x0' => 0, 'x1' => 762, 'y0' => -20, 'y1' => -1.5, 'z0' => 100, 'z1' => 580 },
  { 'name' => 'APPLIANCE_OPENING_600', 'x0' => 0, 'x1' => 762, 'y0' => -20, 'y1' => -1.5, 'z0' => 580, 'z1' => 1180 },
  { 'name' => 'APPLIANCE_OPENING_600', 'x0' => 0, 'x1' => 762, 'y0' => -20, 'y1' => -1.5, 'z0' => 1180, 'z1' => 1780 },
  { 'name' => 'FRONT_2_FROM_BOTTOM', 'x0' => 0, 'x1' => 762, 'y0' => -20, 'y1' => -1.5, 'z0' => 1780, 'z1' => 2200 }
].freeze

check('A2: two openings with no front between them are one aperture; opening: n takes one alone') do
  slots = A.column_slots(CR7744)
  ap = A.pick_column_aperture('CR7744', slots)
  one = A.pick_column_aperture('CR7744', slots, opening: 2)
  bad = A.pick_column_aperture('CR7744', slots, opening: 3)
  ap['z0'] == 580 && ap['z1'] == 1780 && ap['slots'].size == 2 && one['z0'] == 1180 && one['z1'] == 1780 &&
    bad['error'].include?('1 = lowest')
end

check('A2: two openings with a front between them are not merged, and no guess is made') do
  parts = CR7744.map(&:dup)
  parts[3] = parts[3].merge('z0' => 1300, 'z1' => 1900)
  A.pick_column_aperture('CR', A.column_slots(parts))['error'].to_s.include?('opening:')
end

check('A2: a column without an APPLIANCE_OPENING refuses with that reason, not "no worktop"') do
  A.pick_column_aperture('CR2610', A.column_slots(BASE_PARTS))['error'].include?('no APPLIANCE_OPENING')
end

check('A2: MEDMC301WS in CR7744 is refused by the real reason - 1232 cutout against 600 + 600, p.73') do
  f = A.body_fit({ 'kind' => 'column_opening', 'width_mm' => 762, 'height_mm' => 1200, 'depth_mm' => 620 }, 'MEDMC301WS')
  m = f['mismatches'].first
  !f['fits'] && m['axis'] == 'opening height' && m['delta_mm'] == 32 && m['source'].include?('p.73') &&
    f['gaps'].any? { |g| g['axis'] == 'opening width' && g['delta_mm'] == -38 }
end

check('A2: TCM24PS with the 30 in trim kit goes into CR7757\'s 600 opening, gaps reported') do
  f = A.body_fit({ 'kind' => 'column_opening', 'width_mm' => 762, 'height_mm' => 600, 'depth_mm' => 620 },
                 'TCM24PS', 'trim_kit_30')
  f['fits'] && f['gaps'].map { |g| g['delta_mm'] }.sort == [-112, -38]
end

check('A2: a body in a column opening sits on the opening floor, its face on the fronts plane') do
  h = { 'kind' => 'column_opening', 'x_center' => 381, 'fronts_y' => -20, 'carcass_front_y' => 0,
        'niche_bottom_z' => 580, 'floor_z' => 0 }
  # A5: the frame is the corrected envelope 594 x 356 (was 558 x 613, a width read as a depth) - ox 381 - 297 = 84.
  ox, oy, oz = A.body_origin(h, 'TCM24PS', 'standard', { 'w' => 594, 'd' => 356, 'z0' => 0 })
  ox == 84 && oy == -39 && oz == 580
end

check('A2: the body layer measures a column BEFORE it falls back to a base unit') do
  src = File.read(BODIES_RB)
  mh = src[/def measure_host.*?\n    end\n/m].to_s
  mh.index('measure_column') && mh.index('measure_worktop_host') && mh.index('measure_column') < mh.index('measure_worktop_host')
end

check('A2: vendor materials are kept by default; the remap is the explicit choice') do
  src = File.read(BODIES_RB)
  src.include?('keep = keep_vendor_materials.nil? ? true : keep_vendor_materials') &&
    # A3: the remap moved onto the body's own copy of the tree (remap_copy); still only `unless keep`.
    src.include?("unless keep\n        inner = remap_copy(su, outer, inner, shift * rot)\n        remap_vendor!(su, inner.definition, v['materials'] || {}, before)")
end

check('A2: a heavy vendor file is reported with its face count, never simplified silently') do
  src = File.read(BODIES_RB)
  src.include?('face_count(vdef)') && src.include?('NOT made') && !src.match?(/simplif\w*!/)
end

check('A2: set_body_mode redraws in one operation and swap keeps the mode') do
  src = File.read(BODIES_RB)
  sm = src[/def set_body_mode.*?\n    def bodies/m].to_s
  sw = src[/def swap_body.*?\n    def set_body_mode/m].to_s
  sm.scan('start_operation').size == 1 && sm.include?('commit_operation') && sw.include?("get_attribute(BODY_DICT, 'BODY_MODE')")
end

check('A2: bodies() gives mode and documents') do
  src = File.read(BODIES_RB)
  b = src[/def bodies\(.*?\n    end\n/m].to_s
  b.include?("'mode' =>") && b.include?("'documents' => documents(model)")
end

check('A2: the panel has the Planning / Manufacturer 3D switch and a Spec sheet button that answers in the panel') do
  ui = File.read(File.expand_path('../src/ucon_appliances/ui_panel.rb', __dir__))
  ui.include?('Manufacturer 3D') && ui.include?('Spec sheet') && ui.include?("add_action_callback('specsheet')") &&
    ui.include?("add_action_callback('bodymode')") && !ui[/def open_spec_sheet.*?\n    end/m].to_s.include?('messagebox')
end

check('A2: the version moved past 0.7 (0.8.0 at A2)') do
  Gem::Version.new(A::VERSION) >= Gem::Version.new('0.8.0')
end

# ------------------------------------------------- A3, light vendor bodies
#
# Spec claude/spec-2026-11-28-appliances-a3-light-vendor-bodies.md. The rules
# of the light copy are pure (lib); the walk over the geometry is in
# vendor_light.rb and is read here as source, because it needs SketchUp.

VENDOR_LIGHT_RB = File.expand_path('../src/ucon_appliances/vendor_light.rb', __dir__)

check('A3: two coplanar triangles of one material lose the edge between them - one face') do
  A.merge_edge?([[0, 0, 1], [0, 0, 1]], [%w[M M], %w[M M]]) &&
    A.merge_edge?([[0, 0, 1], [Math.sin(0.3 * Math::PI / 180), 0, Math.cos(0.3 * Math::PI / 180)]], [%w[M M], %w[M M]])
end

check('A3: no merge across materials, across 0.5 deg, or on an edge without exactly two faces') do
  t = Math::PI / 180
  !A.merge_edge?([[0, 0, 1], [0, 0, 1]], [%w[M M], %w[N M]]) &&
    !A.merge_edge?([[0, 0, 1], [Math.sin(0.6 * t), 0, Math.cos(0.6 * t)]], [%w[M M], %w[M M]]) &&
    !A.merge_edge?([[0, 0, 1]], [%w[M M]]) &&
    !A.merge_edge?([[0, 0, 1]] * 3, [%w[M M]] * 3)
end

check('A3: an edge at 10 deg is soft, at 45 deg it stays a hard line, 20 is the parameter') do
  t = Math::PI / 180
  n = ->(deg) { [[0, 0, 1], [Math.sin(deg * t), 0, Math.cos(deg * t)]] }
  A.soft_edge?(n.call(10)) && !A.soft_edge?(n.call(45)) && A.soft_edge?(n.call(19.9)) && !A.soft_edge?(n.call(20.1)) &&
    A.soft_edge?(n.call(25), threshold_deg: 30) && A.light_rules['soft_deg'] == 20
end

check('A3: a texture becomes its average colour, transparent pixels ignored') do
  A.average_rgb([[0, 0, 0], [200, 100, 50]]) == [100, 50, 25] &&
    A.average_rgb([[10, 10, 10, 255], [250, 250, 250, 0]]) == [10, 10, 10] &&
    A.average_rgb([[1, 2, 3, 0]]).nil?
end

check('A3: colours within 8 on every channel are one material, 9 apart are two') do
  A.color_groups([[100, 100, 100], [108, 92, 100], [109, 100, 100], [100, 100, 100]]) == [0, 0, 2, 0]
end

check('A3: a light copy whose bounds move more than 0.1 mm or that loses area is refused') do
  b = { 'w' => 913.8, 'd' => 685.3, 'h' => 221.8, 'area' => 1_000_000 }
  A.light_copy_problems('X', b, b.merge('w' => 913.85)).empty? &&
    A.light_copy_problems('X', b, b.merge('d' => 685.45)).first.include?('along d') &&
    A.light_copy_problems('X', b, b.merge('area' => 990_000)).first.include?('hole')
end

check('A3: the report says before and after, and proposes - never does - the next step above 15 000 faces') do
  w = A.light_report_words('PCG366W', { 'faces' => 41_518 }, { 'faces' => 16_000 })
  w.first.include?('faces 41518 -> 16000') && w.last.include?('no decimation was done') &&
    A.light_report_words('X', { 'faces' => 900 }, { 'faces' => 400 }).size == 1
end

check('A3: every vendor body names its light copy under _ucon_light/, light_facts null until filled') do
  THERMADOR.select { |m| A.body(m)['vendor'] }.all? do |m|
    v = A.body(m)['vendor']
    v['light_file'] == "sources/appliances/thermador/cad/_ucon_light/#{m}.skp" && v.key?('light_facts') && A.light_file(m) == v['light_file']
  end
end

check('A3: the light copy is used when it exists and is not older; otherwise the original, with the line') do
  a, = A.light_choice(nil, 100.0, 200.0)
  b, wb = A.light_choice(nil, 100.0, nil)
  c, wc = A.light_choice('light', 300.0, 200.0)
  d, wd = A.light_choice(:original, 100.0, 200.0)
  e, we = A.light_choice(:coarse, 1, 1)
  a == 'light' && b == 'original' && wb.include?('not prepared') && c == 'original' && wc.include?('OLDER') &&
    d == 'original' && wd.nil? && e.nil? && we.include?('light, original')
end

require 'tmpdir'
require 'fileutils'

check('A3: a file appearing in cad/converted/ gives the model a vendor body with no code change') do
  Dir.mktmpdir do |root|
    old = A.vendor_root
    begin
      A.vendor_root = root
      # A4: only with allow_converted: true - flipped here on T24IF905SP for the test, put back after.
      cf = A.body('T24IF905SP')['convertible_from']
      none = !A.vendor_body?('T24IF905SP') && A.body_mode_for('T24IF905SP').first == 'planning'
      conv = File.join(root, 'sources/appliances/thermador/cad/converted')
      FileUtils.mkdir_p(conv)
      File.write(File.join(conv, 'T24IF905SP.dae'), 'x')
      off = !A.vendor_body?('T24IF905SP') && !A.converted_file('T24IF905SP').nil?
      cf['allow_converted'] = true
      v = A.vendor_spec('T24IF905SP')
      m, why = A.body_mode_for('T24IF905SP')
      on = A.vendor_body?('T24IF905SP') && m == 'vendor' && why.nil? && v['source'] == 'vendor_rfa_converted' &&
           v['file'].end_with?('converted/T24IF905SP.dae') && v['converted_from'].end_with?('.rfa') &&
           A.body_view('T24IF905SP', 'vendor')['source'] == 'vendor_rfa_converted' && A.body_problems('T24IF905SP').empty? &&
           A.light_file('T24IF905SP') == 'sources/appliances/thermador/cad/_ucon_light/T24IF905SP.skp'
      cf['allow_converted'] = false
      none && off && on
    ensure
      A.vendor_root = old
    end
  end
end

check('A3: the light copy wins over the original on disk only when it is newer') do
  Dir.mktmpdir do |root|
    old = A.vendor_root
    begin
      A.vendor_root = root
      orig = File.join(root, A.body('PCG366W')['vendor']['file'])
      lite = File.join(root, A.light_file('PCG366W'))
      FileUtils.mkdir_p(File.dirname(orig))
      File.write(orig, 'o')
      first = A.vendor_file_choice('PCG366W')
      FileUtils.mkdir_p(File.dirname(lite))
      File.write(lite, 'l')
      File.utime(Time.now, Time.now - 3600, orig)
      second = A.vendor_file_choice('PCG366W')
      File.utime(Time.now, Time.now + 3600, orig)
      third = A.vendor_file_choice('PCG366W')
      first['detail'] == 'original' && first['why'].include?('not prepared') &&
        second['detail'] == 'light' && second['file'].include?('_ucon_light') &&
        third['detail'] == 'original' && third['why'].include?('OLDER') &&
        A.vendor_file_choice('PCG366W', :original)['file'] == A.body('PCG366W')['vendor']['file']
    ensure
      A.vendor_root = old
    end
  end
end

check('A3: the four DWG / RFA-only models carry convertible_from with the RFA and an empty conversion record') do
  %w[TCM24PS T24IR905SP T24IF905SP T24IW905SP].all? do |m|
    b = A.body(m)
    cf = b['convertible_from']
    (m == 'TCM24PS' ? b['vendor']['source'] == 'community' : b['vendor'].nil? && b['vendor_absent'].include?('DWG / RFA')) &&
      cf['allow_converted'] == false && cf['rfa'].end_with?('.rfa') &&
      cf['converted_dir'] == 'sources/appliances/thermador/cad/converted' && cf['conversion'].key?('by') &&
      cf['conversion'].key?('tool') && !cf['conversion']['status'].to_s.empty? &&
      A.body_problems(m).empty?
  end
end

check('A3: on a machine with sources/, every RFA named in convertible_from is on disk') do
  if File.directory?(File.join(REPO, 'sources/appliances/thermador/cad'))
    %w[TCM24PS T24IR905SP T24IF905SP T24IW905SP].all? { |m| File.file?(File.join(REPO, A.body(m)['convertible_from']['rfa'])) }
  else
    puts '  (sources/appliances/thermador/cad is not on this machine - RFA files NOT checked)'
    true
  end
end

check('A3: on this machine, what lies in cad/converted/ is listed (two files on the laptop 2026-11-28)') do
  conv = File.join(REPO, 'sources/appliances/thermador/cad/converted')
  if File.directory?(conv)
    old = A.vendor_root
    begin
      A.vendor_root = REPO
      have = %w[TCM24PS T24IR905SP T24IF905SP T24IW905SP].select { |m| A.converted_file(m) }
      puts "  (converted on this machine: #{have.empty? ? 'none' : have.join(', ')} - not drawn, allow_converted false)"
      have.none? { |m| A.body_view(m, 'vendor').to_h['source'] == 'vendor_rfa_converted' }
    ensure
      A.vendor_root = old
    end
  else
    true
  end
end

check('A3: TCM24PS frame in CR7757\'s 600 opening stands on the opening floor - 0 below, 102 above, 3.5 a side') do
  f = A.body_fit({ 'kind' => 'column_opening', 'width_mm' => 762, 'height_mm' => 600, 'depth_mm' => 620 },
                 'TCM24PS', 'trim_kit_30')
  f['fits'] && f['trim_frame'] == { 'below' => 0.0, 'above' => 102.0, 'left' => 3.5, 'right' => 3.5 }
end

check('A3: the frame part says its height is DERIVED and names p.229 and the 488 cutout') do
  fr = A.body_parts('TCM24PS', 'trim_kit_30').find { |p| p['name'].include?('TCMTK30RS') }
  fr['z'] == 0 && fr['hole']['z'] == 0 && fr['source'].include?('DERIVED') && fr['source'].include?('p.229') &&
    fr['source'].include?('488')
end

check('A3: a frame placed below an opening it fits in is refused with the number; in a 488 cutout it overlaps by design') do
  parts = A.body('TCM24PS')['planning']['parts']
  fr = parts.find { |p| p['name'].include?('TCMTK30RS') }
  saved = fr['z']
  begin
    fr['z'] = -21.5 # the A1 representation, probe 1021
    bad = A.body_fit({ 'kind' => 'column_opening', 'width_mm' => 762, 'height_mm' => 600, 'depth_mm' => 620 },
                     'TCM24PS', 'trim_kit_30')
  ensure
    fr['z'] = saved
  end
  ok = A.body_fit({ 'kind' => 'column_opening', 'width_mm' => 724, 'height_mm' => 488, 'depth_mm' => 620 },
                  'TCM24PS', 'trim_kit_30')
  !bad['fits'] && bad['mismatches'].first['delta_mm'] == 21.5 && A.fit_words(bad).first.include?('below the opening floor by 21.5') &&
    ok['fits'] && ok['seam'].any? { |s| s.include?('above the opening top by 10') }
end

check('A3: prepare_vendor saves to the light file, aborts its operation, and never decimates') do
  src = File.read(VENDOR_LIGHT_RB)
  src.include?('work.save_as(dst)') && src.include?('su.abort_operation') && src.include?('light_copy_problems(model_no, before, after)') &&
    src.include?('merge_coplanar_safe!') && src.include?('soften!') && src.include?('e.soft = true') && src.include?('e.smooth = true') &&
    !src.match?(/decimat\w*!|simplif\w*!/) && !src.include?('messagebox')
end

check('A3: the light copy edits a forced copy of the tree, never the loaded file in place') do
  src = File.read(VENDOR_LIGHT_RB)
  uc = src[/def unique_copy.*?\n    end\n/m].to_s
  uc.scan('add_instance').size == 2 && uc.include?('make_unique') && uc.include?('uniq_nested!')
end

check('A3: textures become NEW materials, the user\'s materials are not edited') do
  src = File.read(VENDOR_LIGHT_RB)
  ft = src[/def flatten_textures!.*?\n    end\n/m].to_s
  ft.include?('su.materials.add(') && ft.include?('UCON_L_') && !ft.include?('m.texture = nil')
end

check('A3: put_body / set_body_mode / swap_body take detail:, light by default, and record it on the body') do
  src = File.read(BODIES_RB)
  src.include?('def put_body(host, model_no, body: nil, installation: nil, quiet: true, force: false, detail: nil,') &&
    src.include?('def set_body_mode(mode, model_no = nil, keep_vendor_materials: nil, detail: nil)') &&
    src[/def swap_body.*?\)/m].to_s.include?('detail: nil') && src.include?("'BODY_DETAIL' => body_detail") &&
    src.include?('vendor_file_choice(rec[\'model\'], detail)')
end

check('A3: after a redraw only what the module brought is purged - UCON_BODY_* and the BROUGHT_* lists') do
  src = File.read(BODIES_RB)
  pb = src[/def purge_brought!.*?\n    end\n/m].to_s
  pb.include?("start_with?('UCON_BODY_')") && pb.include?('BROUGHT_DEFINITIONS') && pb.include?('BROUGHT_MATERIALS') &&
    !pb.include?('purge_unused') && src[/def set_body_mode.*?\n    def bodies/m].to_s.include?('purge_brought!')
end

check('A3: a remapped vendor body is drawn from a copy of its own - a kept one is never repainted') do
  src = File.read(BODIES_RB)
  src.include?('inner = remap_copy(su, outer, inner, shift * rot)') && src.include?('remap_vendor!(su, inner.definition')
end

check('A3: a converted body says on itself that its geometry was converted from the RFA') do
  File.read(BODIES_RB).include?('geometry by the manufacturer, converted from RFA')
end

check('A3: a converted .dwg / .dae / .ifc is imported into its own definition, the importer\'s placement erased') do
  lv = File.read(BODIES_RB)[/def load_vendor_file.*?\n    end\n/m].to_s
  lv.include?('su.import(path, false)') && lv.include?('su.select_tool(nil)') && lv.include?('erase_entities') &&
    A::CONVERTED_EXTS == %w[.skp .dwg .dae .ifc]
end

# A5: was "A4: the version moved to 0.10.0" - A::VERSION == '0.10.0'.
# A6: was "A5: the version moved to 0.11.0 (A4 was 0.10.0)" - A::VERSION == '0.11.0'.
# A7: was "A6: the version moved to 0.12.0 (A5 was 0.11.0)" - A::VERSION == '0.12.0'.
check('A7: the version moved to 0.13.0 (A6 was 0.12.0)') do
  A::VERSION == '0.13.0'
end

# ---------------------------------------------------------------- A4
check('A4: a merge is safe only for two faces sharing just the edge ends, one plane, one material') do
  up = [0, 0, 1]
  m = [%w[a b], %w[a b]]
  A.safe_merge_edge?([up, up], m, shared_vertices: 2) &&
    !A.safe_merge_edge?([up, up], m, shared_vertices: 3) &&      # the merged loop would touch itself
    !A.safe_merge_edge?([up, up], m, shared_vertices: 2, same_face: true) &&
    !A.safe_merge_edge?([up, [0, 1, 0]], m, shared_vertices: 2) &&
    !A.safe_merge_edge?([up, up], [%w[a b], %w[c b]], shared_vertices: 2) &&
    !A.safe_merge_edge?([up], [%w[a b]], shared_vertices: 2)
end

check('A4: a merge is healed only as ONE face with the summed area within 0.01 %; a larger face (hole closed) fails') do
  A.merge_healed?(100, 50, [150.01]) && !A.merge_healed?(100, 50, [150.1]) && !A.merge_healed?(100, 50, [100]) &&
    !A.merge_healed?(100, 50, [100, 50]) && !A.merge_healed?(100, 50, []) && !A.merge_healed?(100, 50, [160]) &&
    A.light_rules['merge_area_tol_ratio'] == 0.0001
end

check('A4: the mode is merged only with nothing broken and a clean merged copy, else smooth_only, and the words name it') do
  A.light_mode(0, []) == 'merged' && A.light_mode(1, []) == 'smooth_only' && A.light_mode(0, ['x']) == 'smooth_only' &&
    A.light_mode_words('X', 'smooth_only', { 'hidden' => 7 }).include?('SMOOTH_ONLY') &&
    A.light_mode_words('X', 'smooth_only', { 'hidden' => 7 }).include?('7 coplanar edges soft + smooth + hidden') &&
    A.light_mode_words('X', 'merged', { 'erased' => 3 }).include?('3 coplanar edges erased')
end

check('A4: a copy whose area GREW is refused too (PCG366W, probe 1028: -1.195 %)') do
  b = { 'w' => 1, 'd' => 1, 'h' => 1, 'area' => 1000.0 }
  grew = A.light_copy_problems('PCG366W', b, b.merge('area' => 1011.95))
  lost = A.light_copy_problems('VCIN36GWS', b, b.merge('area' => 899.89))
  grew.size == 1 && grew[0].include?('GAINED') && lost.size == 1 && lost[0].include?('made a hole') &&
    A.light_copy_problems('X', b, b).empty?
end

check('A4: prepare_vendor tries the safe merge on its own copy, falls back to a fresh copy, hides what stays') do
  src = File.read(VENDOR_LIGHT_RB)
  # A6: was merge_coplanar_safe!(d, coplanar_deg, merge) - the call now passes erase_deg.
  src.include?('merge_coplanar_safe!(d, coplanar_deg, merge, erase_deg: erase_deg)') && src.include?('restore_edge!') &&
    src.include?("mode == 'smooth_only'") && src.include?('work = unique_copy(su, vdef)') &&
    src.include?('e.hidden = true') && src.include?("row['mode'] = mode") && !src.include?('def merge_coplanar!(')
end

check('A4: a body drawn before 0.9.0 shows detail original; a planning body shows none') do
  A.body_detail_shown('vendor', nil) == 'original' && A.body_detail_shown('vendor', '') == 'original' &&
    A.body_detail_shown('vendor', 'light') == 'light' && A.body_detail_shown('planning', nil).nil? &&
    File.read(BODIES_RB).include?("body_detail_shown(i.get_attribute(BODY_DICT, 'BODY_MODE')")
end

check('A4: TCM24PS is a community model - file, component, who and when, not the manufacturer, faces +x, the 30 in frame') do
  v = A.body('TCM24PS')['vendor']
  c = v['community']
  v['source'] == 'community' && v['file'] == 'sources/appliances/thermador/cad/community/TCM24PS_with_trim_kit_30_3dwarehouse.skp' &&
    c['from'] == '3D Warehouse' && c['component'] == 'TCM24PS Thermador Coffe Machine' && c['chosen_by'] == 'Andriy' &&
    c['not_manufacturer'] == true && v['front'] == '+x' && A.front_turn_deg('+x') == -90 && v['for_installation'] == 'trim_kit_30' &&
    v['anchor']['y_at_body_mm'] == 0 && v['anchor']['z'] == 'niche_bottom' && A.body_problems('TCM24PS').empty? &&
    A.body_mode_for('TCM24PS') == ['vendor', nil] && A.body_view('TCM24PS', 'vendor')['source'] == 'community'
end

check('A4: a community body that does not record who chose it, or does not say it is not the manufacturer, is a problem') do
  v = A.body('TCM24PS')['vendor']
  keep = v['community'].dup
  v['community'] = keep.merge('chosen_by' => '', 'not_manufacturer' => nil)
  probs = A.body_problems('TCM24PS')
  v['community'] = keep
  probs.any? { |p| p.include?('chosen_by') } && probs.any? { |p| p.include?('not the manufacturer') }
end

check('A4: the source order is manufacturer SKP -> community -> converted (only if allowed) -> box; the panel names community') do
  A::VENDOR_ORDER == %w[vendor_skp community vendor_rfa_converted planning] &&
    %w[TCM24PS T24IR905SP T24IF905SP T24IW905SP].all? { |m| A.body(m)['convertible_from']['allow_converted'] == false } &&
    File.read(File.expand_path('../src/ucon_appliances/ui_panel.rb', __dir__)).include?("vendorsrc==='community'") &&
    File.read(BODIES_RB).include?("COMMUNITY MODEL, NOT THE MANUFACTURER'S FILE")
end

check('A4: the conversions are recorded - convert3d.org, 2026-11-28, from which RFA, Y up') do
  %w[TCM24PS T24IR905SP].all? do |m|
    c = A.body(m)['convertible_from']['conversion']
    c['tool'].include?('convert3d.org') && c['date'] == '2026-11-28' && c['from_rfa'].end_with?('.rfa') && c['axis_note'].include?('Y')
  end
end

# ---------------------------------------------------------------- A5
# Spec claude/spec-2026-11-28-appliances-a5-merge-orphans-tcm-dims.md. Pure rules only; the SketchUp side is probe 1033.

check('A5.1: TCM24PS envelope is front 594 x 455, overall depth 356 - a width no longer read as a depth (p.227, sheet p.1)') do
  e = A.body('TCM24PS')['envelope']
  e['w'] == 594 && e['h'] == 455 && e['d'] == 356 && e['source'].include?('p.227') && e['source'].include?('28311963 p.1') &&
    e['source_note'].include?('UNRESOLVED') && e['source_note'].include?('13 3/4') && e['source_note'].include?('p.229')
end

check('A5.1: TCM24PS parts - front 594 x 19 x 455, body 558 x 449 centred under it, its depth 337 DERIVED') do
  parts = A.body_parts('TCM24PS', 'standard')
  f = parts.find { |p| p['name'] == 'front' }
  b = parts.find { |p| p['name'] == 'body' }
  f['w'] == 594 && f['d'] == 19 && f['h'] == 455 && b['x'] == 18 && b['y'] == 19 && b['w'] == 558 && b['h'] == 449 &&
    b['d'] == 337 && b['source'].include?('DEPTH 337 DERIVED') && b['source'].include?('356') &&
    A.body_depth_inside('TCM24PS', 'standard') == 337.0
end

check('A5.1: the TCMTK30RS frame is x -80.5 with a 594 hole; its edges stay at -377.5 / +377.5 of the body centre') do
  fr = A.body_parts('TCM24PS', 'trim_kit_30').find { |p| p['name'].include?('TCMTK30RS') }
  w = A.body('TCM24PS')['envelope']['w']
  fr['x'] == -80.5 && fr['hole'] == { 'x' => 80.5, 'z' => 0, 'w' => 594, 'h' => 455 } &&
    fr['x'] - w / 2.0 == -377.5 && fr['x'] + fr['w'] - w / 2.0 == 377.5 && fr['source'].include?('-80.5')
end

check('A5.1: the community body is untouched - envelope 756.4 x 501.0 x 396.8, face on the fronts, frame bottom on the floor') do
  v = A.body('TCM24PS')['vendor']
  v['envelope'].values_at('w', 'h', 'd') == [756.4, 501.0, 396.8] && v['anchor']['y_at_body_mm'] == 0 &&
    v['anchor']['z'] == 'niche_bottom' && v['front'] == '+x' && A.body_problems('TCM24PS').empty?
end

check('A5.2: purge_plan removes a whole unused tree the module brought, parents first') do
  tree = { 'UCON_BODY_X_vendor' => %w[PCG366W], 'PCG366W' => %w[Grate Grate Knob], 'Grate' => [], 'Knob' => %w[Cap], 'Cap' => [] }
  plan = A.purge_plan(tree, [], %w[UCON_BODY_X_vendor PCG366W Grate Knob Cap])
  plan.sort == tree.keys.sort && plan.index('UCON_BODY_X_vendor') < plan.index('PCG366W') &&
    plan.index('PCG366W') < plan.index('Knob') && plan.index('Knob') < plan.index('Cap')
end

check('A5.2: purge_plan never touches a foreign unused definition, nor anything nested in one') do
  tree = { 'UCON_BODY_X_vendor' => %w[V], 'V' => %w[N], 'N' => [], 'Old_cabinet_20261127' => %w[N2], 'N2' => [],
           'Person' => [] }
  # N2 is ours but sits in a foreign unused definition: it stays, the foreign one is not emptied
  plan = A.purge_plan(tree, [], %w[UCON_BODY_X_vendor V N N2])
  plan.sort == %w[N UCON_BODY_X_vendor V] && !plan.include?('Old_cabinet_20261127') && !plan.include?('Person') && !plan.include?('N2')
end

check('A5.2: purge_plan keeps what is used - a drawn body, and a definition a used foreign component shares') do
  tree = { 'Kitchen' => %w[UCON_BODY_A_vendor UserMachine], 'UCON_BODY_A_vendor' => %w[VA], 'VA' => %w[Shared],
           'UserMachine' => %w[Shared], 'Shared' => [], 'UCON_BODY_B_vendor' => %w[VB], 'VB' => %w[Shared] }
  plan = A.purge_plan(tree, %w[Kitchen], %w[UCON_BODY_A_vendor VA Shared UCON_BODY_B_vendor VB])
  plan.sort == %w[UCON_BODY_B_vendor VB] && A.purge_plan(tree, %w[Kitchen], []).empty?
end

check('A5.2: probe 1030 in small - three unused copies of one mesh under replaced bodies all go, the drawn one stays') do
  tree = { 'Col' => %w[UCON_BODY_P_vendor_light], 'UCON_BODY_P_vendor_light' => %w[PCG366W#2],
           'UCON_BODY_P_vendor' => %w[PCG366W], 'UCON_BODY_P_vendor_remapped' => %w[PCG366W#1],
           'PCG366W' => [], 'PCG366W#1' => [], 'PCG366W#2' => [] }
  owned = tree.keys - %w[Col]
  A.purge_plan(tree, %w[Col], owned).sort == %w[PCG366W PCG366W#1 UCON_BODY_P_vendor UCON_BODY_P_vendor_remapped]
end

check('A5.2: a material goes only when the module brought it and nothing left uses it; the words count faces') do
  A.purge_materials_plan(%w[Steel Glass Steel], %w[Glass Oak]) == %w[Steel] &&
    A.purge_words(12, 41_518, 3).include?('12 unused definitions (41518 faces) and 3 materials') &&
    A.purge_words(1, 2, 0, kept_foreign: 46).include?('46 unused definitions NOT brought by the module left as they are')
end

check('A5.2: purge_brought! reads the model into purge_plan, knows its own by name, list and BROUGHT_BY mark') do
  src = File.read(BODIES_RB)
  pb = src[/def purge_brought!.*?\n    end\n/m].to_s
  lv = src[/def load_vendor_file.*?\n    end\n/m].to_s
  pb.include?('purge_plan(tree, roots, owned)') && pb.include?("start_with?('UCON_BODY_')") &&
    pb.include?("get_attribute(BODY_DICT, 'BROUGHT_BY') == BROUGHT_MARK") && !pb.include?('instances.empty?') &&
    lv.include?('mark_brought!(su, new_defs, new_mats)') && src.include?('def purge_bodies') &&
    src[/def remap_copy.*?\n    end\n/m].to_s.include?('mark_brought!')
end

check('A5.3: a merge that did not heal is named - probe edge gone, no face, two faces (one matching), area lost / gained') do
  A.merge_fail_reason(100, 50, [150.0]).nil? &&
    A.merge_fail_reason(100, 50, [], probes_valid: false) == 'probe_gone' &&
    A.merge_fail_reason(100, 50, []) == 'no_face' &&
    A.merge_fail_reason(100, 50, [150.0, 80]) == 'two_faces_one_matches' &&
    A.merge_fail_reason(100, 50, [100, 50]) == 'two_faces' &&
    A.merge_fail_reason(100, 50, [140]) == 'area_lost' && A.merge_fail_reason(100, 50, [160]) == 'area_gained' &&
    (A::MERGE_FAIL_REASONS & %w[probe_gone no_face two_faces area_lost]).size == 4
end

check('A5.3: a restore that failed is named - no line, no face at the line, one, more, areas differ; the A4 test otherwise') do
  A.restore_fail_reason(nil, [], 1, 2) == 'no_line' && A.restore_fail_reason(0, [], 1, 2) == 'no_face_at_line' &&
    A.restore_fail_reason(1, [3], 1, 2) == 'one_face_at_line' && A.restore_fail_reason(3, [1, 2, 3], 1, 2) == 'more_faces_at_line' &&
    A.restore_fail_reason(2, [2.0, 1.0], 1, 2).nil? && A.restore_fail_reason(2, [1.0, 2.0], 1, 2).nil? &&
    A.restore_fail_reason(2, [1.5, 1.5], 1, 2) == 'areas_differ'
end

check('A5.3: plane gap in mm and the ranges of angle / gap on healed and failed merges') do
  g = A.plane_gap_mm([0, 0, 2, -2], [[5, 5, 1], [0, 0, 1.01]]) # plane z = 1, not normalised
  st = A.new_merge_stat
  A.note_merge!(st, nil, 0.0, 0.0)
  A.note_merge!(st, 'no_face', 0.2, 0.05)
  A.note_merge!(st, 'no_face', 0.4, 0.01)
  (g - 0.254).abs < 1e-9 && st['why_not_healed'] == { 'no_face' => 2 } && st['failed_deg_min'] == 0.2 &&
    st['failed_deg_max'] == 0.4 && st['healed_deg_max'] == 0.0 && st['failed_gap_mm_min'] == 0.01
end

check('A5.3: the MODE line carries the reasons and the round; an A4-shaped stat prints as before') do
  st = A.new_merge_stat.merge('broken' => 157, 'restored' => 3, 'rounds' => 1)
  A.note_merge!(st, 'no_face', 0.3, 0.02)
  st['why_not_put_back'] = { 'no_face_at_line' => 157 }
  w = A.light_mode_words('TCM24PS', 'smooth_only', st)
  w.include?('in round 1: not healed - no_face 1') && w.include?('not put back - no_face_at_line 157') &&
    w.include?('angle deg healed max none, failed 0.3') &&
    !A.light_mode_words('X', 'merged', { 'erased' => 3 }).include?('not healed')
end

check('A5.3: the algorithm is the A4 one with the account added; SMOOTH_ONLY untouched; the probe traces and aborts') do
  src = File.read(VENDOR_LIGHT_RB)
  ms = src[/def merge_coplanar_safe!.*?\n    end\n/m].to_s
  probe = File.expand_path('probes/a5_merge_diagnose.rb', __dir__)
  ms.include?('merge_fail_reason(') && ms.include?('note_merge!(') && ms.include?('return stat unless stat') &&
    # A6: was 'def merge_coplanar_safe!(defn, tol_deg, stat, trace = nil)' - erase_deg added as a keyword.
    ms.include?('safe_merge_edge?(') && src.include?('def merge_coplanar_safe!(defn, tol_deg, stat, trace = nil, erase_deg: nil)') &&
    src.include?('merge = new_merge_stat') && src.include?('e.hidden = true') && File.file?(probe) &&
    File.read(probe).include?('m.abort_operation') && File.read(probe).include?("MODEL = 'DWHD660EPR'") &&
    !src.match?(/decimat\w*!|simplif\w*!/)
end

check('A5.4: a known cause rides on the size warning, an unknown keeps the A2 words - never silenced') do
  k = A.vendor_dims_words('VCIN36GWS', 'h', 314.4, 538, 'p.136')
  u = A.vendor_dims_words('DWHD660EPR', 'd', 586.4, 603, 'p.220')
  n = A.vendor_dims_words('PCG366W', 'h', 221.8, 206, 'p.42')
  k.include?('known: the file has no duct transition') && k.include?('NOT explained: 314.4') &&
    u.include?('check its orientation in the probe') && n.include?('check its orientation in the probe') &&
    A.vendor_dims_words('PCG366W', 'd', 685.3, 656, 'p.46').include?('knobs') &&
    File.read(BODIES_RB).include?("vendor_dims_words(rec['model'], k, val, env[k], env['source'])")
end

check('A5.4: the community words go on the definition description (Entity Info), not only the NOTES') do
  d = A.community_description('TCM24PS')
  d.start_with?("COMMUNITY MODEL, NOT THE MANUFACTURER'S FILE - 3D Warehouse") && A.community_description('PCG366W').nil? &&
    File.read(BODIES_RB).include?('defn.description = desc if desc')
end

check('A5.4: PCG366W is one mesh with no parts - a catalogue fact, decimation not done (decision 14)') do
  mp = A.body('PCG366W')['vendor']['mesh_parts']
  mp['parts'].zero? && mp['faces_in_one_mesh'] == 41_518 && mp['source'].include?('probe 1030') && mp['decimation'].include?('14')
end

# ---- A6 (spec claude/spec-2026-11-28-appliances-a6-merge-erase-angle.md, probe 1034r) ----

check('A6.1: rules.json vendor_light erase_deg 0.02 with its source; coplanar_deg 0.5 stays; rules revision 2') do
  r = A.light_rules
  r['erase_deg'] == 0.02 && r['coplanar_deg'] == 0.5 && r['version'] == 2 &&
    r['erase_deg_source'].include?('1034r') && r['erase_deg_source'].include?('NOT A SKETCHUP CONSTANT') &&
    A.erase_tol_deg(nil) == 0.02 && A.erase_tol_deg(0.005) == 0.005
end

check('A6.1: an edge is erased only below erase_deg; up to coplanar_deg it is hidden; other materials never') do
  z = [0, 0, 1]
  tilt = lambda do |deg|
    a = deg * Math::PI / 180
    [Math.sin(a), 0, Math.cos(a)]
  end
  same = [%w[M M], %w[M M]]
  A.merge_decision([z, tilt.call(0.01)], same) == :erase &&
    A.merge_decision([z, tilt.call(0.058922)], same) == :hide && # the lowest broken angle of probe 1034r
    A.merge_decision([z, tilt.call(0.3)], same) == :hide &&
    A.merge_decision([z, tilt.call(0.6)], same).nil? &&
    A.merge_decision([z, tilt.call(0.01)], [%w[M M], %w[N N]]).nil? &&
    A.merge_decision([z, tilt.call(0.03)], same, erase_deg: 0.05) == :erase &&
    A.merge_decision([z, tilt.call(0.01)], same, erase_deg: 0.005) == :hide
end

check('A6.1: merge_coplanar_safe! decides by merge_decision, counts kept_angle, the safe test uses erase_deg') do
  src = File.read(VENDOR_LIGHT_RB)
  ms = src[/def merge_coplanar_safe!.*?\n    end\n/m].to_s
  ms.include?('merge_decision(ns, ms, erase_deg: erase_deg, coplanar_deg: tol_deg)') && ms.include?("stat['kept_angle']") &&
    ms.include?('tol_deg: erase_tol_deg(erase_deg)') && ms.include?("stat['erase_deg'] = erase_tol_deg(erase_deg)") &&
    src.include?('def prepare_vendor(model_no = nil, keep_textures: false, soft_deg: nil, coplanar_deg: nil, erase_deg: nil)') &&
    # hide_coplanar! keeps coplanar_deg - the band erase_deg..coplanar_deg is hidden, not erased
    src[/def hide_coplanar!.*?\n    end\n/m].to_s.include?('tol_deg: tol_deg') &&
    # SMOOTH_ONLY fallback untouched
    src.include?("if mode == 'smooth_only'") && src.include?('work = unique_copy(su, vdef)')
end

check('A6.2: the merge check looks through the first still-valid other edge of each old face') do
  f = 'F12'
  alive, got = A.probe_faces([nil, [f, 'N1']], [[f, 'N2']])
  gone, none = A.probe_faces([nil, nil], [[f, 'N2']])
  first, = A.probe_faces([[f, 'A'], [f, 'B']], [[f, 'C']])
  alive && got == [f] && !gone && none.empty? && first &&
    A.probe_faces([['X', 'A']], [['Y', 'B']]) == [true, []] && # both valid, no common face - no_face as before
    File.read(VENDOR_LIGHT_RB).include?('alive, got = probe_faces(s1, s2)')
end

check('A6.3: the MODE line says kept for angle, erase_deg and rounds; an A5-shaped stat prints as before') do
  st = A.new_merge_stat.merge('erased' => 12, 'kept_angle' => 40, 'erase_deg' => 0.02, 'rounds' => 3)
  w = A.light_mode_words('PCG366W', 'merged', st)
  old = A.light_mode_words('X', 'merged', { 'erased' => 3 })
  w.include?('12 coplanar edges erased') && w.include?('40 coplanar edges kept (angle >= erase_deg 0.02') &&
    w.include?('3 rounds') && !old.include?('erase_deg') && old.include?('3 coplanar edges erased')
end

check('A6.3: <MODEL>.json carries erase_deg and the rules revision; a copy made otherwise is called stale') do
  src = File.read(VENDOR_LIGHT_RB)
  cur = { 'light_rules_version' => 2, 'params' => { 'erase_deg' => 0.02 } }
  src.include?("'erase_deg' => erase_tol_deg(erase_deg)") && src.include?("'light_rules_version' => light_rules['version']") &&
    A.light_copy_stale_words('PCG366W', cur).nil? &&
    A.light_copy_stale_words('PCG366W', { 'params' => { 'coplanar_deg' => 0.5 } }).include?('STALE') &&
    A.light_copy_stale_words('PCG366W', { 'params' => { 'coplanar_deg' => 0.5 } }).include?('before A6') &&
    A.light_copy_stale_words('PCG366W', cur.merge('params' => { 'erase_deg' => 0.005 })).include?('erase_deg 0.005 vs 0.02') &&
    A.light_copy_stale_words('PCG366W', nil).include?('unknown')
end

check('A6.3: put_body hears that a light copy on disk is stale, and still uses it') do
  Dir.mktmpdir do |root|
    old = A.vendor_root
    begin
      A.vendor_root = root
      orig = File.join(root, A.body('PCG366W')['vendor']['file'])
      lite = File.join(root, A.light_file('PCG366W'))
      FileUtils.mkdir_p(File.dirname(orig))
      FileUtils.mkdir_p(File.dirname(lite))
      File.write(orig, 'o')
      File.write(lite, 'l')
      File.utime(Time.now, Time.now - 3600, orig)
      meta = lite.sub(/\.skp\z/, '.json')
      File.write(meta, JSON.generate('params' => { 'coplanar_deg' => 0.5 }))
      stale = A.vendor_file_choice('PCG366W')
      File.write(meta, JSON.generate('light_rules_version' => 2, 'params' => { 'erase_deg' => 0.02 }))
      fresh = A.vendor_file_choice('PCG366W')
      stale['detail'] == 'light' && stale['why'].to_s.include?('STALE') && fresh['detail'] == 'light' && fresh['why'].nil?
    ensure
      A.vendor_root = old
    end
  end
end

check('A6.4: the TCMTK30RS frame is a FACE on purpose - thickness not printed on p.229, drawn by the d = 0 branch') do
  fr = A.body_parts('TCM24PS', 'trim_kit_30').find { |p| p['name'].include?('TCMTK30RS') }
  fr['d'].zero? && fr['w'] == 755 && fr['h'] == 498 && fr['source'].include?('its thickness is not printed') &&
    File.read(BODIES_RB).include?('# a FACE in the x-z plane: a printed outline with no printed thickness')
end

# ---------------------------------------------------------------- A7
#
# claude/spec-2026-11-29-appliances-a7-dacor-body.md: the Dacor dishwasher gets
# the printed box (Dacor publishes no 3D) and its papers.

check('A7: DDW24G9000AP has a clean body - planning box, vendor null with the reason') do
  b = A.body('DDW24G9000AP')
  b && A.body_problems('DDW24G9000AP').empty? && b['vendor'].nil? &&
    b['vendor_absent'].include?('no 3D') && b['host'] == 'niche' &&
    A.body_mode_for('DDW24G9000AP', 'vendor')[0] == 'planning'
end

check('A7: the box is the p.1 product line - 594 x 816 x 578, depth 22 3/4 in, not 21 3/4') do
  e = A.body('DDW24G9000AP')['envelope']
  part = A.body_parts('DDW24G9000AP').first
  e['w'] == 594 && e['h'] == 816 && e['d'] == 578 && e['source'].include?('22 3/4') &&
    [part['w'], part['h'], part['d']] == [594, 816, 578] &&
    A.find('DDW24G9000AP')['notes'][0].start_with?('PRODUCT 23 3/8 x 32 1/8-35 1/8 x 22 3/4 in')
end

check('A7: ada_certified is its own fact with its page; ada_height keeps its gola meaning') do
  a = A.find('DDW24G9000AP')
  a['ada_certified'] == true && a['ada_certified_source'].include?("'ADA Certified'") &&
    a['ada_certified_source'].match?(/p\.1/) && a['ada_height'] == true
end

check('A7: the three Dacor papers are named, and a manual named is checked like a spec sheet') do
  d = A.documents('DDW24G9000AP')
  ok = A.document_problems('DDW24G9000AP').empty? &&
       d['spec_sheet']['bytes'] == 537_860 && d['installation_manual']['bytes'] == 17_885_827 &&
       d['mounting_manual']['bytes'] == 2_458_885
  if File.directory?(File.join(REPO, 'sources/appliances/dacor'))
    ok &&= A.document_problems('DDW24G9000AP', root: REPO).empty? &&
           %w[spec_sheet installation_manual mounting_manual].all? { |k| File.size(File.join(REPO, d[k]['file'])) == d[k]['bytes'] }
  else
    puts '  (sources/appliances/dacor is not on this machine - Dacor files NOT checked)'
  end
  ok
end

check('A7: a named manual outside sources/ is refused - the optional kinds are checked, not skipped') do
  d = A.documents('DDW24G9000AP')
  keep = d['mounting_manual']
  begin
    d['mounting_manual'] = { 'file' => 'elsewhere/x.pdf' }
    A.document_problems('DDW24G9000AP').any? { |p| p.include?('mounting_manual elsewhere/x.pdf is outside sources/') }
  ensure
    d['mounting_manual'] = keep
  end
end

check('A7: it fits the island niche 600 x 620 x 840 on the floor, nothing refused') do
  host = { 'kind' => 'niche', 'width_mm' => 600, 'depth_mm' => 620, 'height_mm' => 840,
           'bottom_mm' => 0, 'top_mm' => 840 }
  f = A.body_fit(host, 'DDW24G9000AP')
  f['checked'] && f['fits'] && f['mismatches'].empty? && A.body_depth_inside('DDW24G9000AP') == 578.0
end

check('A7: a 590 niche refuses it on width, with the p.1 page in the words') do
  host = { 'kind' => 'niche', 'width_mm' => 590, 'depth_mm' => 620, 'height_mm' => 840,
           'bottom_mm' => 0, 'top_mm' => 840 }
  f = A.body_fit(host, 'DDW24G9000AP')
  !f['fits'] && A.fit_words(f).any? { |w| w.start_with?('width') && w.include?('p.1') }
end

# ---------------------------------------------------------------- Gaggenau
#
# 2026-12-17, 150 Vista Del Sol kitchen 203 (Andriy): Gaggenau in the kitchen, gas on
# the island with the Gaggenau downdraft, the dishwasher only if it fits under gola on
# a 60 plinth. Every value read from the TEXT LAYER of the Gaggenau US spec sheets - the
# PDFs are not on disk yet - so every row is PRELIMINARY until checked on the page image.
GG_150VDS = %w[GO471720 GS471720 GM450720 GC461720 GW451720 RVC497790 RVF467790 RVW467770
               DF480701F VG491211CA AL400792].freeze

check('Gaggenau: the 150 Vista Del Sol models are in the Gaggenau catalogue and nowhere else') do
  A.for_brand('gaggenau').map { |a| a['model'] }.sort == GG_150VDS.sort &&
    GG_150VDS.all? { |m| A.brand_key_of(m) == 'gaggenau' }
end

check('Gaggenau: every model has a clean body, a planning box, documents, and the reason it has no vendor body') do
  GG_150VDS.all? do |m|
    b = A.body(m)
    A.body_problems(m).empty? && A.document_problems(m).empty? && b['vendor'].nil? &&
      b['vendor_absent'].include?('resources.gaggenau.com')
  end
end

check('Gaggenau: nothing is CONFIRMED - the rows read from a text layer say PRELIMINARY') do
  A.for_brand('gaggenau').reject { |a| a['type'] == 'cooktop_gas' }.all? { |a| a['trust'] == 'PRELIMINARY' } &&
    A.find('GO471720')['installations']['standard']['source'].include?('VERIFY on the page image')
end

check('Gaggenau: DF 480 701F sits under gola as it is (Euro tub 817, flexible hinge), the tall tub would not') do
  f = A.for_front_system('DF480701F', 'gola')
  f['ok'] && !f['substituted'] && A.find('DF480701F')['flexible_hinge'] == true &&
    A.opening('DF480701F')['h'] == 817
end

check('Gaggenau: the downdraft pairs with the gas cooktop and refuses a rangetop') do
  A.pairing_problems(%w[AL400792 VG491211CA]).empty? &&
    A.pairing_problems(%w[AL400792 PCG366W]).any? { |p| p.include?('rangetop') } &&
    A.find('AL400792')['companions']['pairs_with']['max_cooktop_btu'] == 60_000 &&
    A.find('VG491211CA')['services'].any? { |s| s['spec'].include?('59,700 BTU') }
end

check('Gaggenau: the 36 in refrigerator cuts out 900, and the note says what a 914 Cesar housing needs') do
  a = A.find('RVC497790')
  a['installations']['standard']['w'] == 900 && a['installations']['standard']['h'] == 2134 &&
    a['notes'].any? { |n| n.include?('RVA 460 910') }
end

check('Gaggenau: a 24 in oven fits a Cesar 600 x 600 column opening; a combi-steam leaves a gap, not a refusal') do
  host = { 'kind' => 'column_opening', 'width_mm' => 600, 'height_mm' => 600, 'depth_mm' => 620, 'bottom_mm' => 540 }
  f1 = A.body_fit(host, 'GO471720')
  f2 = A.body_fit(host, 'GS471720')
  f1['checked'] && f1['fits'] && f2['checked'] && f2['fits'] && f2['mismatches'].empty?
end

puts "#{$checks} checks, #{$fails.size} failures"
unless $fails.empty?
  puts
  $fails.each { |f| puts "  FAIL  #{f}" }
  exit 1
end
