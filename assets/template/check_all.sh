#!/usr/bin/env bash
# The full check: put the parts together, type check, every test in tests/. Exit code 0 = all good.
# usage: bash check_all.sh [name...]     only these tests: bash check_all.sh farm brain
#   JOBS=4 tests at once    LIMIT=300 seconds per test    SKIP="sim ui" leaves tests out
#   GLOBAL_TYPES=path of globalTypes.d.luau (about 1 MB, the Roblox names for the type checker)
#   EXECUTOR="name name"    more functions of the executor the script asks for, see below
set -u
cd "$(dirname "$0")" || exit 1
export LIMIT="${LIMIT:-300}"
OUT=build/script.luau
EXECUTOR="getgenv gethui isfile readfile writefile setclipboard toclipboard setthreadidentity setidentity queue_on_teleport queueonteleport request http_request setfpscap getfpscap gethiddenproperty sethiddenproperty syn fireproximityprompt firesignal getconnections firetouchinterest fireclickdetector ${EXECUTOR:-}"
EXECUTOR="$(echo $EXECUTOR)"
mkdir -p build tests/out
command -v lune > /dev/null && command -v luau-lsp > /dev/null || { echo "lune and luau-lsp are missing: install rokit, then run 'rokit install' in $(pwd)"; exit 1; }
bad=0

python assemble.py "$OUT" || exit 1

echo "== type check"
types="${GLOBAL_TYPES:-}"
if [ -z "$types" ]; then # here, or in one of the folders above
	d=.
	for _ in 1 2 3 4 5 6 7; do
		[ -s "$d/globalTypes.d.luau" ] && { types="$d/globalTypes.d.luau"; break; }
		d="$d/.."
	done
fi
if [ -z "$types" ]; then
	url="https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau"
	echo "globalTypes.d.luau not found, getting it from the luau-lsp repository: $url"
	if curl -fsSL --max-time 120 -o globalTypes.d.luau.part "$url" && grep -q "^declare" globalTypes.d.luau.part; then
		mv globalTypes.d.luau.part globalTypes.d.luau
		types=globalTypes.d.luau
	else
		rm -f globalTypes.d.luau.part
		echo "FAIL no type definitions: download that file into $(pwd) by hand, or set GLOBAL_TYPES"
		bad=1
	fi
fi
if [ -n "$types" ]; then
	# functions of the executor are not in the definitions; the script asks for them at run time. Any OTHER unknown global is a
	# misspelt variable, and that is nil in the game: it must not disappear with them
	luau-lsp analyze --definitions=@roblox="$types" "$OUT" > build/types_raw.txt 2>&1
	known="$(echo "$EXECUTOR" | sed "s/ /'|'/g")"
	grep -v "^\[INFO\]" build/types_raw.txt | grep -v "^$" | grep -vE "Unknown global '$known'" > build/types.txt
	# "nothing printed" must mean "looked and found nothing": a script with a planted mistake has to be reported
	printf 'local x: number = "text"\nreturn x\n' > build/planted.luau
	if ! luau-lsp analyze --definitions=@roblox="$types" build/planted.luau 2>&1 | grep -q "TypeError"; then echo "FAIL the type checker does not find a planted mistake"; bad=1; fi
	n=$(wc -l < build/types.txt)
	if [ "$n" -gt 0 ]; then
		bad=1
		echo "FAIL $n lines, all in build/types.txt:"
		head -8 build/types.txt | cut -c1-300 | while IFS= read -r l; do
			echo "$l"
			at=$(echo "$l" | sed -n 's/.*script\.luau[(:]\([0-9]*\).*/\1/p')
			[ -n "$at" ] && echo "   $(python assemble.py --where "$OUT" "$at")"
		done
	else echo "PASS type check"; fi
fi

echo "== tests"
one() {
	t="$1"; b=$(basename "$t" .luau); out="tests/out/$b.txt"; t0=$SECONDS
	timeout "$LIMIT" lune run "$t" > "$out" 2>&1; rc=$?
	last=$(grep -E "[0-9]+ passed, [0-9]+ failed" "$out" | tail -1)
	# a test that ends without its summary line did not finish: that is a failure, whatever the exit code says. So is "0 passed"
	if [ $rc -eq 0 ] && echo "$last" | grep -qE "(^|[^0-9])[1-9][0-9]* passed, 0 failed"; then echo "PASS $last ($((SECONDS - t0)) s)"
	else
		[ $rc -eq 124 ] && last="stopped after $LIMIT s"
		echo "FAIL $b (exit $rc): ${last:-no summary line, the test stopped early}"
		# an error of the test itself is no FAIL line: it stands at the end, above the stack
		sed -E '/^.Stack Begin.$/,/^.Stack End.$/d; s#^[A-Za-z]:.*[\\/](tests[\\/]test_)#\1#; /^ *$/d' "$out" > "$out.short"
		{ grep -E "^FAIL|error" "$out.short" | head -8; tail -6 "$out.short"; } | awk '!seen[$0]++' | cut -c1-400 | sed 's/^/   /'
		rm -f "$out.short"
	fi
}
export -f one
list=""
if [ $# -gt 0 ]; then for n in "$@"; do list="$list tests/test_$n.luau"; done
else for t in tests/test_*.luau; do case " ${SKIP:-} " in *" $(basename "$t" .luau | sed s/^test_//) "*) ;; *) list="$list $t";; esac; done; fi
printf '%s\n' $list | xargs -P "${JOBS:-4}" -I{} bash -c 'one {}' | tee tests/out/_summary.txt
grep -q "^FAIL" tests/out/_summary.txt && bad=1
grep -q "^PASS" tests/out/_summary.txt || { echo "FAIL no test passed at all"; bad=1; }
ran=$(grep -c "^PASS" tests/out/_summary.txt) all=$(ls tests/test_*.luau | wc -l)
if [ $bad -ne 0 ]; then echo "NOT GOOD"
elif [ "$ran" -lt "$all" ]; then echo "GOOD SO FAR: only $ran of $all test files ran, run all of them before installing"
else echo "ALL GOOD: $all test files, $OUT is ready"; fi
exit $bad
