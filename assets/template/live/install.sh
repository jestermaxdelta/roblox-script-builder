#!/bin/bash
# install.sh: puts a tested version into the executor's folders. It never touches Roblox: the new version runs from the next start on.
#   bash live/install.sh cand5 [--note "why"] [--autoexec] [--dry]     a candidate folder of candidate.sh, or a built file
#   bash live/install.sh --list            the versions that were installed
#   bash live/install.sh --back <n>        installs version n again (rollback)
# --autoexec writes the start file again after somebody deleted it. --dry checks everything and changes nothing.
# A candidate whose last check was not green is refused; --untested skips that.
# Reads ../project.json: slug, name, placeId, work, potassium.
here=$(cd "$(dirname "$0")" && (pwd -W 2>/dev/null || pwd))
project=${PROJECT:-$here/../project.json}
for py in python python3 py; do "$py" -c 1 >/dev/null 2>&1 && break; done # python3 can be the empty Microsoft Store stub

built="" note="" autoexec="" dry="" back="" list="" untested=""
while [ $# -gt 0 ]; do
	case $1 in
	--note) note=$2; shift ;;
	--autoexec) autoexec=1 ;;
	--dry) dry=1 ;;
	--untested) untested=1 ;;
	--list) list=1 ;;
	--back) back=$2; shift; [ -n "$back" ] || list=1 ;;
	-*) echo "unknown option $1"; exit 2 ;;
	*) built=$1 ;;
	esac
	shift
done
stop() { echo "NOT INSTALLED: $1"; exit 1; }

mapfile -t cfg < <("$py" - "$project" <<'PY' | tr -d '\r'
import json, os, re, sys
try:
    p = json.load(open(sys.argv[1], encoding="utf-8-sig"))
    for key in ("slug", "name", "placeId", "work", "potassium"):
        if not p.get(key):
            raise ValueError('"%s" is missing' % key)
    if not re.fullmatch(r"[a-z0-9_]+", p["slug"]):
        raise ValueError("the slug may only hold a-z, 0-9 and _")
    path = lambda s: os.path.expandvars(s).replace("\\", "/").rstrip("/")
    print("ok")
    print(p["slug"])
    print(re.sub(r'[<>:"/\\|?*]', "", p["name"]).strip(". "))
    print(int(p["placeId"]))
    print(path(p["work"]))
    print(path(p["potassium"]))
except Exception as e:
    print("%s: %s" % (sys.argv[1], e))
PY
)
[ "${cfg[0]}" = ok ] || stop "project.json: ${cfg[0]:-no answer from python}"
slug=${cfg[1]} name=${cfg[2]} place=${cfg[3]} work=${cfg[4]} pot=${cfg[5]}
versions=$work/backup

if [ -n "$list" ]; then
	for v in "$versions"/v[0-9]*/; do [ -f "$v/info.txt" ] && echo "$(basename "$v"): $(head -1 "$v/info.txt")"; done
	exit 0
fi
[ -d "$pot/workspace" ] || stop "no folder $pot/workspace. Start the executor once, or correct \"potassium\" in project.json"

parts=""
if [ -n "$back" ]; then
	from=$versions/v$(printf %03d "$((10#${back#v}))")
	built=$from/script.luau parts=$from
	[ -f "$built" ] || stop "there is no version $back, see --list"
	note="version $back again. $note"
fi
[ -d "$built" ] || [ -e "$built" ] || [ ! -d "$work/$built" ] || built=$work/$built
[ -d "$built" ] && built=$built/build/script.luau
[ -s "$built" ] || stop "no built script \"$built\""
if [ -z "$parts" ]; then # the parts that belong to the built file (candidate folder), otherwise those of the project
	parts=$(cd "$(dirname "$built")/.." && (pwd -W 2>/dev/null || pwd))
	[ -d "$parts/parts" ] || parts=$work
	sum=$(md5sum < "$built" | cut -c1-32)
	if [ -f "$parts/candidate.txt" ]; then
		if [ -z "$untested" ]; then
			tail -1 "$parts/candidate.txt" | grep -q "exit 0 $sum" || stop "the last line of $parts/candidate.txt is not a green check of exactly this file"
			# a check of only some tests ends with exit 0 too
			[ "$(grep -c "^PASS" "$parts/tests/out/_summary.txt" 2>/dev/null)" = "$(ls "$parts"/tests/test_*.luau 2>/dev/null | wc -l)" ] || stop "not every test file ran and passed in $parts, see tests/out/_summary.txt"
		fi
	else
		echo "note: not from a candidate folder, so nothing proves that this very file was tested"
	fi
fi

out=$(mktemp -d) || exit 1
trap 'rm -rf "$out"' EXIT
auto=${slug}_autostart.luau
if ! "$py" - "$built" "$here" "$slug" "$place" "$out/$auto" <<'PY'
import re, sys
built, here, slug, place, out = sys.argv[1:]
def read(f): return open(f, encoding="utf-8-sig").read().replace("\r\n", "\n")
text = read(built)
game = re.search(r"^\s*local GAME\b[^=\n]*=\s*(\{.*?places\s*=\s*\{[^}]*\}[^}]*\})", text, re.M | re.S)
places = {int(place)}
if game:
    has = re.search(r'\bslug\s*=\s*"([^"]*)"', game.group(1))
    if has and has.group(1) != slug:
        sys.exit("the script belongs to \"%s\", project.json to \"%s\"" % (has.group(1), slug))
    places = {int(n) for n in re.findall(r"\[\s*(\d+)\s*\]\s*=\s*true", re.search(r"places\s*=\s*\{([^}]*)\}", game.group(1)).group(1))}
    if int(place) not in places:
        sys.exit("place %s of project.json is not in GAME.places of the script" % place)
else:
    print("note: no GAME table in the script, only place %s is used" % place)
head, n = re.subn(r"(?m)^local BOOT = .*$", lambda m: 'local BOOT = { slug = "%s", places = { %s } }' % (slug, ", ".join("[%d] = true" % p for p in sorted(places))), read(here + "/boot_head.luau"))
if n != 1:
    sys.exit("the line \"local BOOT = \" is missing in boot_head.luau")
open(out, "w", encoding="utf-8", newline="\n").write(head + read(here + "/state_tail.luau") + "\n" + text)
PY
then stop "see the line above"; fi
cp "$built" "$out/script.luau"
# lune only runs below a folder with a rokit.toml that names it
(cd "$work" && lune run "$here/compile.luau" "$out/script.luau" "$out/$auto") > "$out/compile.txt" 2>&1 || { sed "s|$out/||" "$out/compile.txt"; stop "the compile check failed"; }

new=1
for v in "$versions"/v[0-9]*/; do [ -d "$v" ] && n=$(basename "$v") && n=$((10#${n#v})) && [ "$n" -ge "$new" ] && new=$((n + 1)); done
to=$versions/v$(printf %03d "$new")
script="$pot/scripts/$name.luau" start="$pot/autoexec/$name start.luau"
if [ -n "$dry" ]; then
	echo "DRY RUN, nothing changed. Would install $(wc -c < "$built") bytes as $(basename "$to"): $script and $pot/workspace/$auto"
	exit 0
fi

# 1. what is installed now, and the player's settings, before anything is overwritten
mkdir -p "$to/before" "$pot/scripts" "$pot/autoexec" || stop "cannot write to $to"
for f in "$script" "$start" "$pot/workspace/$auto" "$pot/workspace/${slug}_settings.json"; do
	[ -f "$f" ] && { cp -p "$f" "$to/before/" && cmp -s "$f" "$to/before/$(basename "$f")" || stop "the backup of $f failed"; }
done
# 2. the new version with its parts: a version whose parts are lost cannot be repaired
cp "$out/script.luau" "$to/script.luau" && cp "$out/$auto" "$to/autostart.luau" || stop "cannot write to $to"
for d in parts tests; do [ -d "$parts/$d" ] && cp -r "$parts/$d" "$to/"; done
echo "$(date '+%Y-%m-%d %H:%M:%S') $(md5sum < "$out/script.luau" | cut -c1-32) $(wc -c < "$out/script.luau") bytes. $note" > "$to/info.txt"
# 3. copy and compare
put() { cp "$1" "$2" && cmp -s "$1" "$2" || stop "$2 differs after copying. Copy the files of $to/before back"; }
put "$out/$auto" "$pot/workspace/$auto"
put "$out/script.luau" "$script"

if [ -n "$autoexec" ] || { [ ! -f "$start" ] && [ "$new" = 1 ]; }; then
	cat > "$start" <<LUA
-- Starts the $name farm when that game opens. Delete this file to switch that off.
local ok, err = pcall(function()
	assert(loadstring(readfile("$auto")))("autoexec")
end)
if not ok then -- without this a broken file is silent: the game opens and nothing happens
	pcall(writefile, "${slug}_booterror.txt", os.date("%Y-%m-%d %H:%M:%S") .. " " .. tostring(err))
end
LUA
elif [ ! -f "$start" ]; then
	echo "note: the start file in autoexec is gone, so nothing starts by itself. Somebody deleted it: ask before you use --autoexec"
fi
settings=$pot/workspace/${slug}_settings.json
if [ ! -f "$settings" ]; then
	printf '{"AutoStart":true}' > "$settings"
elif ! grep -Eq '"AutoStart" *: *true' "$settings"; then
	echo "note: AutoStart is not on in ${slug}_settings.json, the farm will wait for START"
fi
echo "INSTALLED $(cat "$to/info.txt")"
echo "$(basename "$to") in $to. It runs from the next start of the game on: live/restart.ps1"
