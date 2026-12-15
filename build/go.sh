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
# 2026-11-28 (A4): the suites read UTF-8 source; a shell with no LANG made /usr/bin/ruby read it as US-ASCII and
# 72 checks fell over on "invalid byte sequence" - not on the code. Andriy's zsh sets it; this makes it not matter.
export LANG=en_US.UTF-8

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
# 25 files predicted; the list must print 25. jl_kit.json: hood CFM text (no unsourced 900 cfm; audit 12.13).
# v0.4 (Andriy's review 13.12): probes 1093-1096d - finishes from the dealer model by ray test, boxes painted F1-F6,
# windows in the shell, bar tags, pale RI style, one 3D per zone, status ladder, finish schedule with samples, IZ1, Q15.
echo "  --- one commit: sheet standard v1.1 + JL v0.3 / v0.4 probes ---"
git add tools/layout/ucon_sheet_template.rb \
        tools/layout/ucon_drawing_set.rb \
        tools/layout/mep_drawing_set.rb \
        tools/mep/probes/jl/1086_jl_boxes_scenes.rb \
        tools/mep/probes/jl/1087_jl_dealer_fronts_dump.rb \
        tools/mep/probes/jl/1088_jl_box_fronts.rb \
        tools/mep/probes/jl/1089_jl_box_fronts_b.rb \
        tools/mep/probes/jl/1090_jl_box_tags.rb \
        tools/mep/probes/jl/1091h_jl_sets_v03.rb \
        tools/mep/projects/jl_kit.json \
        tools/mep/probes/jl/1092_jl_ciso_noshell.rb \
        tools/mep/probes/jl/1093_jl_dump_finishes.rb \
        tools/mep/probes/jl/1094_jl_front_finish_ray.rb \
        tools/mep/probes/jl/1094b_jl_box_finish_ray.rb \
        tools/mep/probes/jl/1095_jl_v04_model.rb \
        tools/mep/probes/jl/1095b_jl_v04_model_fix.rb \
        tools/mep/probes/jl/1095c_jl_v04_cam_pale.rb \
        tools/mep/probes/jl/1095d_jl_v04_pale_fog.rb \
        tools/mep/probes/jl/1095e_jl_v04_bar_tags_faces.rb \
        tools/mep/probes/jl/1095f_jl_v04_cam_s.rb \
        tools/mep/probes/jl/1096f_jl_sets_v04.rb \
        tools/mep/probes/jl/1097_jl_v04_marks.rb \
        tools/mep/probes/jl/1096_make_sheets_v04.py \
        tools/mep/probes/jl/1096_make_sheets_v04b.py \
        build/go.sh
echo "  staged, BY NAME - a stowaway lands in this list:"
git diff --cached --name-only | sed 's/^/    /'

echo
echo "===== 3. commit JL v0.3 + v0.4 ====="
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

# 2026-11-28 (planning session): step 5 "SECOND COMMIT: A3" removed - A3 is committed (015a054); left in place it would
# run `git commit` with nothing staged and stop the script with an error after the S7b push.
