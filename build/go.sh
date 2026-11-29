#!/bin/sh
set -e

# THE SCRIPT DOES NOT KNOW WHERE THE REPOSITORY IS, AND MUST NOT.
# It was written on 2026-08-28 with an absolute path in it - ~/mnt/... - which
# is the path the CLOUD SESSION sees the repository at, over the device bridge.
# Andriy's own terminal sees the same repository at ~/dev/..., so the script
# died on its third line. Two machines, two names for one directory, and the
# only honest answer is to ask neither: cd to where THIS FILE is, which is
# <repo>/build wherever the repository happens to be sitting.
cd "$(dirname "$0")/.."

echo "===== 1. the suites, under the Ruby macOS ships ====="
/usr/bin/ruby -v
# The count line, found by what it SAYS rather than by where it sits: two of
# the three suites end with a blank line and one does not, so a tail -1 printed
# an empty line for the seam on 2026-08-28 and looked like a suite that had not
# run at all.
printf 'test_contract        '; /usr/bin/ruby tools/test_contract.rb      | grep 'checks,' | tail -1
printf 'test_appliances      '; /usr/bin/ruby tools/test_appliances.rb    | grep 'checks,' | tail -1
printf 'test_appliance_seam  '; /usr/bin/ruby tools/test_appliance_seam.rb | grep 'checks,' | tail -1
printf 'test_wallpanels      '; /usr/bin/ruby tools/test_wallpanels.rb    | grep 'checks,' | tail -1
# 2026-10-29, SketchUp -> Metron stage 2: the Ruby half (core/87_metron.rb) and the laptop half
# (room_from_skp.py + rit_build.py, byte for byte against the two .rit already in the Metron database).
printf 'test_metron          '; /usr/bin/ruby tools/test_metron.rb        | grep 'checks,' | tail -1
printf 'test_room_from_skp   '; python3 metron/laptop/gen/test_room_from_skp.py | grep 'checks,' | tail -1
printf 'test_mep             '; /usr/bin/ruby tools/test_mep.rb           | grep 'checks,' | tail -1

# AND THE SUMMARY LINES ABOVE ARE NOT THE CHECK. A tail cannot fail a build:
# the pipe swallows the exit status, so the suites are RUN AGAIN for their
# status, silently, and set -e stops here if any of them is red.
/usr/bin/ruby tools/test_contract.rb      > /dev/null
/usr/bin/ruby tools/test_appliances.rb    > /dev/null
/usr/bin/ruby tools/test_appliance_seam.rb > /dev/null
/usr/bin/ruby tools/test_wallpanels.rb    > /dev/null
/usr/bin/ruby tools/test_metron.rb        > /dev/null
python3 metron/laptop/gen/test_room_from_skp.py > /dev/null
/usr/bin/ruby tools/test_mep.rb           > /dev/null

echo
echo "===== 2. stage, BY NAME ====="
# CLAUDE.md JOINED THE LIST 2026-09-24. It is the onboarding file every session
# reads first, and this script had never staged it: its last commit (a171615,
# 2026-08-30) was made by hand. The appliance-link note written that day would
# have sat uncommitted with nothing saying so.
# AND THIS SCRIPT STAGES ITSELF, 2026-08-28. It was not in the repository at
# all - .gitignore said `build/` while its own stated reason was only ever about
# .rbz archives, a rule wider than the reason above it. It surfaced the first
# time the laptop was opened: the one command Andriy types on every machine did
# not travel with the repository. .gitignore is here for the same reason - it
# was never in the staging list either, so a change to it could not be committed
# by the script that reads it.
# 2026-10-02 (core 1.9.21): FILES, NOT DIRECTORIES - every file this change
# touched, the README index line, the new spec and the two notes that ride
# along, by name, nothing else. `git add -A <dir>` swept an untracked spec
# into 18ee014 in silence (see below); a list cannot.
# 2026-10-03: the four open-units specs, by name. They missed 13b3871 because the
# list above was still the 1.9.21 list - the session predicted 7 files and the
# commit carried 3. The README already names them; this commit makes that true.
# 2026-10-03, S4 review fixes: the H.60 reason and the end-unit grammar text
# corrected, the 39-row table check, the grammar exemption narrowed, the
# back-to-back limits written down. 6 files predicted; the list printed 6.
# 2026-10-03, 7612-S8 (core 1.9.23): open units drawn as boards, not a solid
# block. 7 files predicted; the list printed 7.
# 2026-10-03, core 1.9.24: gola fixes found on 7612 Elevation B. 5 files
# predicted; the list printed 5.
# 2026-10-03, core 1.9.25: P-One waste bins drawn dashed. 4 files predicted;
# the list printed 4.
# 2026-10-03, docs only: Q44 revised. 2 files predicted; the list printed 2.
# 2026-10-03, core 1.9.26: finish panels in the front colour. 4 printed 4.
# 2026-10-03, evening housekeeping: the 7612 card brought up to date.
# 2 files predicted; the list must print 2. (Never run - folded into the next.)
# 2026-10-03, night: 7612 estimate request, stages 1-3 (docs only) plus the
# card entries of the evening. 6 files predicted; the list must print 6.
# 2026-10-05: the 7612 drawing set writer v1.6 and the estimate request, plus the
# two lines the suite asked for (Q52 in the status table, the handoff in
# claude/README.md). 6 files predicted; the list must print 6.
# The 2026-10-05 drawing-set commit printed 6 and is pushed (16d7497).
# 2026-10-05, core 1.9.27: catalog recon group 1, 230 codes (1332 -> 1562).
# tools/probe_inbox/ is git-ignored, so probes 1016/1017 are not staged.
# 18 files predicted; the list must print 18.
# 2026-10-07: palette button "Apply waiting probe... (dev)" - 4 printed 4 (38ecf69).
# 2026-10-07, housekeeping: "Claude outputs/" ignored. 2 files predicted;
# the list must print 2.
# 2026-10-07, housekeeping commit printed 2 and is pushed (f6e1600).
# 2026-10-07, AP Capital: the LayOut set writer for the REC-LAU wall (16 sheets,
# run by read-only probe 598). 2 files predicted; the list must print 2.
# 2026-10-07 AP Capital commit printed 2 and is pushed (5a4352b).
# 2026-10-08, AP Capital: the REC-LAU wall tools made general - generators
# (tools/wallpanels/), one JSON per wall, the general LayOut writer, the suite
# test_wallpanels (joined the suites above), the note and its README line.
# 12 files predicted; the list must print 12.
# 2026-10-14, core 1.9.29: 7612 bathrooms - Bathroom Collection pilot BA60987
# checked, p.85 and p.90-91 extracted (74 codes, the third book), Apply keeps a
# stated hanging height, picker labels, census/book checks moved. 11 files
# predicted. The tall_h210.json pull-out PILOT of 2026-10-05 is still parked in
# build/parked/ and NOT in this commit.
# 2026-10-14 core 1.9.30 mirrors pushed (91fd27f).
# 2026-10-14: 7612 baths + laundry set v0.3 + v0.4 - pushed (d4f1db3).
# 2026-10-16, core 1.9.31: integrated washbasins (Bathroom Collection p.132) as
# engine objects with their codes, the workmanship table p.41, the plumbing of
# a sink role following the sink, recon + handoff for Tom, Elda BL-20..23.
# 22 files predicted; the list must print 22.
# 2026-10-29, core 1.9.32: SketchUp -> Metron stage 2, pure half - pushed (2973a0b).
# 2026-10-29, core 1.9.33: stage 2 closed. core/89_metron_run.rb (glue) + the palette button "Export to Metron";
# 87_metron: a top is found by its UPPER face (the basin hangs below), coded bodies with no mapping are LISTED
# (not_exported); panels 495 flush with the fronts (Andriy); the first real export of L-BA3 from the model
# (metron/export/7612/7612_BA3.export.json, = the fixture; -> .rit differs from T_00019_v2 only in the 2 panel X).
# .gitignore: __pycache__/. 11 files predicted; the list must print 11.
# 2026-11-02, core 1.9.34: 7612 baths R02 - the exporter learns the designer's selection (countertop basin LAVABO +
# article, FOG1.SP, top finish / th checked, room master + finishes, unit master MAX2.2, fixed fronts), the four R02
# exports from the model (ARMED 41 + 44 on the office Mac), room_from_skp.py carries the new keys, the finding, and
# two README lines the suite asked for (the AP Master Bedroom handoff of c749153 and the 2026-10-23 Cesar-DB finding,
# which rides along - it was untracked since 2026-10-23). The four MEP files in the tree are NOT in this commit.
# R02b the same day (ARMED 48): upstand (10 cm backsplash, ALZATINA), a panel marked along the wall, the Bath 2 mirror
# back. Same 12 files.
# 12 files predicted; the list must print 12.
# 2026-11-08, laptop: 1791 Bath 1 v0.2 data - pushed (0b1bb2d).
# 2026-11-08, laptop: 1791 Primary Bath as-is data (set v0.1) - pushed (8692b9d).
# 2026-11-08, laptop: 1791 Primary Bath v0.2 - B4 blocking under the open shelf - pushed (705a71c).
# 2026-11-08, laptop: 1791 Family Room Bar v0.1 + v0.2 and Primary Bath v0.3 - a shelf inside the band of an existing
# blocking row extends that row (blocking_extend), no second axis next to it. Bar v0.4: electrical zones in the
# engine (zone label / tag / color; boxes inside drawn without leader or dimension). 4 files predicted; the list must print 4.
# 2026-11-08, laptop: 1728 Kitchen set v0.1-v0.3 - project JSON (manufacturer zones vs AS-IS) and the blocking detail
# option bottom: false (wall units under 500 mm deep: top row only). 3 files predicted; the list printed 3 - pushed (9e8f813).
# 2026-11-08, laptop: 1728 Kitchen v0.4 - sink 2 drain routed along the wall, not moved. 2 files predicted; the list must print 2.
# 2026-11-11, Mac Mini: 1791 sinks from the client's fixture order under a 2 cm slab - Primary Bath v0.6/v0.7, ADU v0.11,
# Bath 1 v0.3, Bar v0.6 (probes 95..102, shared P-trap page, open_front). probe_bridge.rb: watchdog + front document only.
# 16 files predicted; the list must print 16.
# 2026-11-11, Mac Mini: commit 6ea48c5 (16 files above) pushed.
# 2026-11-11, Mac Mini: 1791 Primary Bath v0.8 (study, +3/4", not released) and v0.9 - back to the KPS height,
# drains stay (left drain measured by Andriy = right, 23 1/4"), sink drain bodies modelled and centred on the trap.
# 7 files predicted; the list must print 7.
# 2026-11-27, Mac (LA Demo Kitchen): core 1.9.35 - engine story S1 of claude/spec-2026-11-27-engine-la-backlog.md:
# PJ0151 (wall filler H.120, p.434) in the registry, filler takes its family neighbour's reduced height (HEIGHT REDUCTION).
# PE1299 NOT added (no printed page) - see claude/findings-2026-11-27-s1-pj0151-pe1299.md.
# NOT in this commit, other sessions' work: tools/wallpanels/room_extras.rb, tools/glb_export.rb, tools/wallpanels/walls/AP_ML_Foyer_v2*.json.
# 9 files predicted; the list must print 9.
# 2026-11-27, laptop: S1 + S5 pushed after the branches were joined (merge a320f38 = origin/main).
# 2026-11-27, laptop (LA Demo Kitchen): core 1.9.37 + appliances 0.6.4 - engine story S6 of
# claude/spec-2026-11-27-engine-la-backlog.md: Custom elements by UCON - the hood box UCON-CUSTOM-HOOD built from
# Cesar panels (custom_ucon/catalog.json, core/59_custom_ucon.rb, Generator.build_custom), pending-estimate mode in the
# order export, palette section; VCIN36GWS in the Thermador catalog (install_class hood_insert, p.136 / p.113).
# The planning session's recon and proposal ride along, and the spec with its S5b/S6 sections.
# NOT in this commit, other sessions' work: tools/wallpanels/room_extras.rb, tools/glb_export.rb, tools/wallpanels/walls/AP_ML_Foyer_v2*.json.
# build/commit-msg.txt is git-ignored (build/*) and is read by git commit -F, never staged.
# 19 files predicted; the list must print 19.
# 2026-11-27, laptop (LA Demo Kitchen): appliances 0.7.0 - A1 of claude/spec-2026-11-27-appliances-a1-bodies-swap.md:
# appliance bodies (body block on every Thermador model, put_body / swap_body / bodies, probe-safe), PCG366W, TCMTK30RS.
# Core untouched. The S6 list above is pushed (288ce43).
# NOT in this commit, other sessions' work: tools/wallpanels/room_extras.rb, tools/glb_export.rb,
# tools/wallpanels/walls/AP_ML_Foyer_v2*.json, docs/Cesar_Estimate_Teardown_v0.1.md,
# claude/proposal-2026-11-27-cesar-usa-elements-hood-box.md (modified before this session).
# build/ucon-appliances-0.7.0.rbz is git-ignored (build/*).
# 9 files predicted; the list must print 9.
# 2026-11-28, laptop (LA Demo Kitchen): appliances 0.8.0 - A2 of claude/spec-2026-11-28-appliances-a2-vendor-bodies-specs.md:
# two bodies per model (planning box / manufacturer 3D), documents blocks, column-opening and base-unit hosts after
# probe 1020, rangetop on the backsplash plane, set_body_mode, panel Body section. Core untouched. A1 is pushed (98c09ce).
# NOT in this commit, other sessions' work: tools/wallpanels/room_extras.rb, tools/glb_export.rb,
# tools/wallpanels/walls/AP_ML_Foyer_v2*.json, docs/Cesar_Estimate_Teardown_v0.1.md,
# claude/proposal-2026-11-27-cesar-usa-elements-hood-box.md (modified before this session).
# build/commit-msg.txt is git-ignored (build/*) and read by git commit -F, never staged.
# 11 files predicted; the list must print 11.
# 2026-11-28, laptop (LA Demo Kitchen): core 1.9.38 - S7 of claude/spec-2026-11-28-engine-s7-column-door-hood-duct.md:
# the custom-sized door of CR7744 / CK7744 fitted to the appliance's cut-out (seam column_opening, remembered through
# Apply), duct holes in the UCON-CUSTOM-HOOD horizontal and top. UCON Appliances untouched. A2 is pushed (470a667).
# NOT in this commit, other sessions' work: everything under src/ucon_appliances/ and
# claude/spec-2026-11-28-appliances-a3-light-vendor-bodies.md (session A3, in progress), tools/wallpanels/room_extras.rb,
# tools/glb_export.rb, tools/wallpanels/walls/AP_ML_Foyer_v2*.json, docs/Cesar_Estimate_Teardown_v0.1.md,
# claude/proposal-2026-11-27-cesar-usa-elements-hood-box.md.
# THE SUITES STOP THIS while A3's spec is not named in claude/README.md (test_contract "every working note is named")
# and while test_appliances is red on A3's work in progress - commit S7 after A3 has indexed its spec, or index it.
# build/commit-msg.txt is git-ignored (build/*) and read by git commit -F, never staged.
# 14 files predicted; the list must print 14.
git add registry/cesar/usa_tall_h210_base84.json \
        registry/cesar/usa_tall_h222_base84.json \
        custom_ucon/catalog.json \
        src/ucon_cabinet_engine/core/00_version.rb \
        src/ucon_cabinet_engine/core/59_custom_ucon.rb \
        src/ucon_cabinet_engine/core/60_generator.rb \
        src/ucon_cabinet_engine/core/80_panel.rb \
        src/ucon_cabinet_engine/core/88_appliance_check.rb \
        tools/test_contract.rb \
        tools/test_appliance_seam.rb \
        claude/spec-2026-11-28-engine-s7-column-door-hood-duct.md \
        claude/findings-2026-11-28-s7-column-door-hood-duct.md \
        claude/README.md \
        build/go.sh

echo
# tools/probe_bridge.rb JOINED THE LIST, 2026-08-30, and it had been TRACKED and
# unstageable since the list was written: a dated correction to its header - what
# its applied-detector can and cannot prove - would have sat in the working tree
# forever, because the one command Andriy runs never staged it. Same shape as
# go.sh itself, which was not in the repository at all until 2026-08-28.
#
# tools/ is still staged BY NAME and not as a directory, on purpose: eight more
# tracked probes live there (build_panel_kit, corner_probe, kitchen_probe,
# side_probe, ucon_probe, void_probe, wall_probe, build_rbz) and an edit to any
# of them is invisible to this script too. That is a KNOWN gap, stated rather
# than half-fixed - `git add -A tools` would close it and open the stowaway hole
# the paragraph below exists to watch for.
# AND READ WHAT IS ABOUT TO GO. `git add -A <dir>` is scoped to directories, not
# to file names, so anything untracked inside them is swept up in silence. On
# 2026-08-30 commit 18ee014 carried docs/spec-template.md, placed by a different
# session, and its message says nothing about it. The file belonged here; the
# silence did not.
echo "  staged, BY NAME - a stowaway lands in this list:"
git diff --cached --name-only | sed 's/^/    /'

echo
echo "===== 3. commit ====="
git commit -F build/commit-msg.txt

echo
echo "===== 4. push, and then READ THE REFS BACK ====="
git push
LOCAL=$(cat .git/refs/heads/main)
REMOTE=$(cat .git/refs/remotes/origin/main)
echo "  local  main : $LOCAL"
echo "  origin main : $REMOTE"
if [ "$LOCAL" != "$REMOTE" ]; then
  echo "  THE PUSH DID NOT LAND. The refs still differ."
  exit 1
fi
echo "  refs agree - it is pushed."
echo
git log --oneline -1

echo
echo "===== 5. SECOND COMMIT: A3 (appliances 0.9.0) ====="
# 2026-11-28, laptop (LA Demo Kitchen): appliances 0.9.0 - A3 of claude/spec-2026-11-28-appliances-a3-light-vendor-bodies.md:
# light copies of the manufacturer 3D (vendor_light.rb, prepare_vendor), detail light / original, converted RFA files
# as vendor bodies (two already on disk), the TCMTK30RS frame on the cutout floor, purge of what the module brought.
# Core untouched.
# TWO SESSIONS, ONE FOLDER, ONE COMMAND. S7 (core 1.9.38) and A3 (appliances 0.9.0) finished the same evening. S7
# wrote steps 2-4 above; A3 APPENDED this step instead of rewriting the script, so `sh build/go.sh` makes two commits
# in order and Andriy still types one line. The suites in step 1 ran on the working tree with BOTH changes in it.
# claude/README.md: step 2 stages it whole, and by then it already holds A3's two lines (spec + findings) - they ride
# in the S7 commit, two index lines ahead of their files by one commit. If step 2 ever runs without README, the three
# lines below put exactly A3's two lines into the INDEX copy (never S7's), so nobody else's work is swept up.
# NOT in this commit: everything of S7 (committed above), tools/wallpanels/room_extras.rb, tools/glb_export.rb,
# tools/wallpanels/walls/AP_ML_Foyer_v2*.json, docs/Cesar_Estimate_Teardown_v0.1.md,
# claude/proposal-2026-11-27-cesar-usa-elements-hood-box.md.
# build/commit-msg-a3.txt and build/a3-readme-*.{txt,rb} are git-ignored (build/*), never staged.
# 9 files predicted (10 if README was not in the S7 commit); the list must print that.
git add src/ucon_appliances/data/brands/thermador.json \
        src/ucon_appliances/data/rules.json \
        src/ucon_appliances/lib/appliances.rb \
        src/ucon_appliances/bodies.rb \
        src/ucon_appliances/vendor_light.rb \
        tools/test_appliances.rb \
        claude/spec-2026-11-28-appliances-a3-light-vendor-bodies.md \
        claude/findings-2026-11-28-a3-light-vendor-bodies.md \
        claude/appliance-rules-decided.md
git show :claude/README.md | LANG=en_US.UTF-8 /usr/bin/ruby build/a3-readme-insert.rb build/a3-readme-lines.txt > build/README.a3
git update-index --cacheinfo "100644,$(git hash-object -w build/README.a3),claude/README.md"
rm -f build/README.a3
echo "  staged, BY NAME - a stowaway lands in this list:"
git diff --cached --name-only | sed 's/^/    /'
git commit -F build/commit-msg-a3.txt
git push
LOCAL=$(cat .git/refs/heads/main)
REMOTE=$(cat .git/refs/remotes/origin/main)
echo "  local  main : $LOCAL"
echo "  origin main : $REMOTE"
if [ "$LOCAL" != "$REMOTE" ]; then
  echo "  THE PUSH DID NOT LAND. The refs still differ."
  exit 1
fi
echo "  refs agree - it is pushed."
echo
git log --oneline -2
