# UCON-MODEL: LA_Demo_Kitchen
# A5.3 - WHY THE SAFE MERGE BREAKS GEOMETRY. A diagnostic probe, read-only for the model.
#
# Written 2026-11-28 by the A5 session, which could not run SketchUp. Probe 1030r: all five light copies went
# smooth_only, unsafe 0 on all of them, edges that could not be put back 1714 / 157 / 60 / 14 / 11
# (PCG366W / TCM24PS / VCIN36GWS / DWHD660EPR / MEDMC301WS). The A4 reading (a ring of triangles round a hole)
# did not hold. This probe does not repair anything: it runs the SAME merge_coplanar_safe! the light copy runs, on a
# working copy of the manufacturer file, with a trace, and prints - per merge that did not heal - the two faces
# before (area, normal, vertices, loops), the angle and plane gap between them, what was found after the erase, and
# what add_line gave back. Then the operation is ABORTED: the model is as it was (the definition count is printed).
#
# Copy into tools/probe_inbox/ as NN_1033x_merge_diagnose.rb. MODEL below: DWHD660EPR (610 faces, 14 broken) by
# default - the lightest; TCM24PS is the second to run (erased 0, broken 157).
#
# What to look for (the session's reading, NOT verified):
#   * why_not_healed = no_face and add_line faces 0 on most rows, with angle > 0 and plane gap > 0: SketchUp did not
#     take the two faces as one plane and DELETED both on the erase (it merges only what IS coplanar by its own test,
#     far tighter than coplanar_deg 0.5). Then the healed merges should show angle / gap ~ 0 and the failed ones not.
#   * two_faces_one_matches: the merge healed, the check refused it (both probe edges border a face merged in the
#     same batch) - a false refusal, put back fine; not a cause of broken edges.
MODEL = 'DWHD660EPR'
SHOW  = 40 # rows printed in full; the rest summarised

m = UCON::ProbeBridge.model
ov = $VERBOSE; $VERBOSE = nil
root = File.join(UCON::Appliances::REPO_ROOT, 'src', 'ucon_appliances')
%w[lib/appliances.rb bodies.rb vendor_light.rb].each { |f| load File.join(root, f) }
$VERBOSE = ov
A = UCON::Appliances
A.reset! if A.respond_to?(:reset!)
puts "appliances #{A::VERSION} | core #{UCON::CabinetEngine::CORE_VERSION} | model #{m.title}"
raise 'appliances older than 0.11 - this probe needs the A5 trace' unless Gem::Version.new(A::VERSION) >= Gem::Version.new('0.11.0')

v = A.vendor_spec(MODEL) or raise "#{MODEL}: no vendor body"
src = File.join(A::REPO_ROOT, v['file'])
raise "#{MODEL}: file missing #{src}" unless File.file?(src)

defs0 = m.definitions.size
mats0 = m.materials.size
findings = []
trace = []
stat = A.new_merge_stat
m.start_operation("A5 merge diagnose #{MODEL}", true)
begin
  vdef = A.load_vendor_file(m, src, findings)
  raise 'nothing loaded' unless vdef

  work = A.unique_copy(m, vdef)
  tree = A.defs_in(work)
  puts "#{MODEL}: #{v['file']} - #{tree.size} definitions in the tree, faces #{A.mesh_stats(work)['faces']}"
  tree.each_with_index do |d, i|
    n0 = trace.size
    A.merge_coplanar_safe!(d, nil, stat, trace)
    puts "  def #{i} #{d.name}: #{trace.size - n0} failed merges traced" if trace.size > n0
  end
ensure
  m.abort_operation
end

puts
puts "STAT #{stat.inspect}"
puts A.light_mode_words(MODEL, stat['broken'].zero? ? 'merged' : 'smooth_only', stat)
puts
trace.first(SHOW).each_with_index do |r, i|
  b = r['before']
  puts format('#%d round %d  %s -> %s  deg %.6f  gap %.6f mm  not healed: %s  probe edges valid: %s',
              i + 1, r['round'], r['from_mm'].inspect, r['to_mm'].inspect, r['deg'], r['plane_gap_mm'], r['why_not_healed'],
              r['probe_edges_valid'])
  puts "    before f1 #{b[0].inspect}"
  puts "    before f2 #{b[1].inspect}"
  puts "    after (faces at both probe edges) #{r['after'].inspect}"
  puts "    add_line #{r['add_line'].inspect}"
end
if trace.size > SHOW
  puts "... #{trace.size - SHOW} more rows"
end
puts
by = trace.group_by { |r| [r['why_not_healed'], r['add_line'][:why]] }
by.each { |k, rows| puts format('  %-24s put back: %-18s %4d  deg %.6f..%.6f  gap mm %.6f..%.6f', k[0], k[1].inspect, rows.size,
                                 rows.map { |r| r['deg'] }.min, rows.map { |r| r['deg'] }.max,
                                 rows.map { |r| r['plane_gap_mm'] }.min, rows.map { |r| r['plane_gap_mm'] }.max) }
findings.each { |l| puts "  finding: #{l[0, 240]}" }
puts format('definitions %d -> %d, materials %d -> %d after the abort (equal = the model is as it was)',
            defs0, m.definitions.size, mats0, m.materials.size)
