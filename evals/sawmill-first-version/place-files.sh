#!/usr/bin/env bash
# The dump is over 100 MB and stays out of the skill. Set SAWMILL_DUMP to its folder, or keep it in the executor's workspace.
set -eu
dump="${SAWMILL_DUMP:-}"
if [ -z "$dump" ] && [ -n "${LOCALAPPDATA:-}" ]; then
	for d in "$LOCALAPPDATA/Potassium/workspace/game dumps/"*"Run a Giant Sawmill_"*; do
		if [ -d "$d/scripts" ]; then dump="$d"; fi
	done
fi
if [ -z "$dump" ] || [ ! -d "$dump/scripts" ]; then
	echo "no Sawmill dump found: set SAWMILL_DUMP to the folder that holds scripts/ and remotes.txt" >&2
	exit 1
fi
mkdir -p dump
for part in scripts data interesting remotes.txt summary.txt tree.txt; do
	if [ -e "$dump/$part" ]; then cp -R "$dump/$part" dump/; fi
done
