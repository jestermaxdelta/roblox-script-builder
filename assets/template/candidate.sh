#!/usr/bin/env bash
# Freezes the current state of the project in a folder of its own and runs every check there. What gets installed is
# <folder>/build/script.luau of a green candidate, never a file from the folder people are still editing.
# usage: bash candidate.sh cand1          SAME=1 bash candidate.sh cand1   checks the folder again as it is
#        SAME=1 bash candidate.sh cand1 farm    only some tests; JOBS, LIMIT, SKIP as in check_all.sh
set -u
here="$(cd "$(dirname "$0")" && pwd)"
d="${1:-}"
[ -n "$d" ] || { echo "which folder?  bash candidate.sh cand1"; exit 1; }
shift
case "$d" in /*|[A-Za-z]:*) ;; *) d="$here/$d";; esac
if [ -z "${SAME:-}" ]; then
	# never over an existing version: it may be the one that is running, and a later "the old one fails" needs it untouched
	[ -e "$d" ] && { echo "$d exists already: take a new name, or SAME=1 to check it again"; exit 1; }
	mkdir -p "$d" || exit 1
	for x in parts tests game sim ui_preview live tools; do [ -d "$here/$x" ] && cp -r "$here/$x" "$d/"; done
	rm -rf "$d/tests/out" "$d"/tests/_asm_*.luau
	cp "$here"/*.luau "$here"/*.py "$here"/*.sh "$here"/rokit.toml "$d/"
	for x in "$here"/*.md "$here"/project.json; do [ -e "$x" ] && cp "$x" "$d/"; done
fi
cd "$d" || exit 1
bash check_all.sh "$@"
rc=$?
# a run of only some tests is no proof for an install: live/install.sh looks for "exit 0 <md5>" in the last line
some=""; [ $# -gt 0 ] || [ -n "${SKIP:-}" ] && some="(only: $* skipped: ${SKIP:-nothing}) "
echo "$(date '+%Y-%m-%d %H:%M') exit $rc $some$(md5sum build/script.luau 2> /dev/null)" | tee -a candidate.txt
exit $rc
