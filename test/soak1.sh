#!/bin/sh
# soak1.sh NAME WX WY SEED TRAJ MODEL FIELDS [SCRMODE]
#
# One soak run: builds the demo starting at (WX, WY) with trajectory TRAJ (0 the
# script, 1 a random walk from SEED) and window mode SCRMODE (1, the default, or 2)
# into build/soak/NAME, and runs it in elkh for FIELDS fields on ULA model MODEL --
# real: the CLK fork's real-ULA model (realula 1) in the real schedule, the demo's
# default; fpga: the FPGA model, with comma pressed to select the FPGA schedule --
# with SPACE pressed to start the motion, under the store audit.  elkh's soak checks
# each field against BUILD/gen/model.bin at the position read from the label wx (the
# labels from BUILD/elk.lbl).  Prints one summary line; the details are in
# build/soak/NAME/soak.txt, the audit's store counts in build/soak/NAME/audit.txt.
# Exit status 0 if the run is clean (as test/soak.sh defines it).
#
# Needs build-emu/elkh (make emu) and the ROMs (ELK_ROMS, default ./roms).
set -u
NAME=$1 WX=$2 WY=$3 SEED=$4 TRAJ=$5 MODEL=$6 FIELDS=$7 SCRMODE=${8:-1}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
ROMS=${ELK_ROMS:-$ROOT/roms}
B=$ROOT/build/soak/$NAME
make -s -C "$ROOT" BUILD="$B" START_WX="$WX" START_WY="$WY" SEED="$SEED" TRAJ="$TRAJ" SCRMODE="$SCRMODE" "$B/elkscroll" >/dev/null 2>&1 \
	|| { echo "$NAME: build failed"; exit 1; }
WXA=$(awk '$3==".wx"{print substr($2,3)}' "$B/elk.lbl")
GCA=$(awk '$3==".gch"{print substr($2,3)}' "$B/elk.lbl")
if [ "$MODEL" = real ]; then PRE="realula 1"; SCH=""
else PRE=""; SCH="key COMMA down fields 4 key COMMA up fields 4"; fi
"$ROOT/build-emu/elkh" --rompath "$ROMS" $PRE boot 2.5 load "$B/elkscroll" 2000 type 'CALL &2000\n' boot 2 \
	$SCH audit key SPACE down fields 4 key SPACE up fields 4 \
	soak "$FIELDS" "$B/gen/model.bin" "$B/soak" "$WXA" "$GCA" auditdump "$B/audit.txt" > "$B/soak.txt" 2>&1
S=$(grep '^soak:' "$B/soak.txt" | tail -1)
A=$(grep '^audit:' "$B/soak.txt" | tail -1)
# An elkh built from other sources than this tree's emu/ (an older checkout's) checks
# for other things: its audit line has no leak byte count.  Say so, rather than
# report the fields it misjudges.
case "$A" in
	audit:*"non-zero leak"*|"") ;;
	*) A="$A (elkh is not built from this tree's emu/: make emu)" ;;
esac
echo "$NAME mode $SCRMODE $MODEL start $WX,$WY seed $SEED traj $TRAJ: ${S:-no result} | ${A:-no audit}"
case "$S|$A" in
	*" 0 bad, 0 unlocked, 0 late, 0 pad, 0 blip;"*"| audit: 0 stray main RAM stores, 0 non-zero leak"*) exit 0 ;;
	*) exit 1 ;;
esac
