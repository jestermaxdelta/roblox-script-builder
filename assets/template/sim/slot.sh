#!/usr/bin/env bash
# Queue for every heavy command (simulator runs, full test runs): at most SLOTS at once on this PC, the player's game runs here too.
# usage: bash sim/slot.sh lune run sim/run_sim.luau 3 1 state.json
# SLOTS=4 is for 8 threads; 6 kept all 8 at 100 percent. All copies of a project share one queue (SLOT_DIR).
# No "nice" in here: the shells of an agent already run below normal priority, one step lower and the runs got no processor time at all.
set -u
D="${SLOT_DIR:-${TMPDIR:-/tmp}/script_slots}"; N="${SLOTS:-4}"; mkdir -p "$D"
mine=""
free() { [ -n "$mine" ] && rm -rf "$mine"; }
trap free EXIT
child=""
trap '[ -n "$child" ] && kill "$child" 2>/dev/null; exit 130' INT TERM # stopping the queue stops its command too
while [ -z "$mine" ]; do
	for ((i = 1; i <= N; i++)); do
		s="$D/$i"
		if mkdir "$s" 2>/dev/null; then mine="$s"; echo $$ > "$s/pid"; break; fi
		# the owner is dead: a killed command never cleans up. A slot without a pid is a second old, or a leftover
		p="$(cat "$s/pid" 2>/dev/null)"
		if [ -n "$p" ]; then kill -0 "$p" 2>/dev/null || rm -rf "$s"
		elif [ -n "$(find "$s" -maxdepth 0 -mmin +1 2>/dev/null)" ]; then rm -rf "$s"; fi
	done
	[ -z "$mine" ] && sleep $((1 + RANDOM % 3))
done
"$@" &
child=$!
wait "$child"
