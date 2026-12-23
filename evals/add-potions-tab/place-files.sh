#!/usr/bin/env bash
# toy/ = a fresh copy of the template of this skill, plus the potions of the updated game
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
template="$here/../../assets/template"
if [ ! -d "$template/parts" ]; then
	echo "the template is missing: $template" >&2
	exit 1
fi
mkdir -p toy
cp -R "$template/." toy/
cp -R "$here/files/." .
