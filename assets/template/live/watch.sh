#!/bin/bash
# watch.sh: watches the farm from outside and prints ONE line per event, nothing else. Made for the Monitor tool:
#   bash <work>/live/watch.sh            (timeout_ms 1800000, start it again when it expires)
# It remembers what it reported in live/watch_state.json: a new start repeats nothing and still reports what happened in between.
# Reads ../project.json, besides slug and potassium these patterns (Python, all optional):
#   "find"      log line worth a message        "find": "found the .* rune|rebirth \\d+ done"
#   "progress"  status line with one ( ) group: a number that only the farm's own work moves   "progress": "^Clicks: (\\S+)"
#               without it only the line "Calls:" is watched: a farm that sends but gains nothing goes unseen
#   "place"     log line that says the farm went to another place
# Environment, for tests: STEP 15, STALE 75, STALL 900, HOPS 10 in HOPTIME 300, MINUTES 35 (ends by itself), PROC (process name)
here=$(cd "$(dirname "$0")" && (pwd -W 2>/dev/null || pwd))
for py in python python3 py; do "$py" -c 1 >/dev/null 2>&1 && break; done # python3 can be the empty Microsoft Store stub
exec "$py" -u - "${1:-$here/../project.json}" "$here/watch_state.json" <<'PY'
import collections, json, os, re, subprocess, sys, time
sys.stdout.reconfigure(encoding="utf-8", errors="replace", newline="\n")
project, memory = sys.argv[1:3]
env = lambda name, default: float(os.environ.get(name) or default)
STEP, STALE, STALL = env("STEP", 15), env("STALE", 75), env("STALL", 900)
HOPS, HOPTIME, MINUTES = env("HOPS", 10), env("HOPTIME", 300), env("MINUTES", 35)
QUIET = env("QUIET", 1800)  # the same text again only after this many seconds
PROC = os.environ.get("PROC", "RobloxPlayerBeta.exe")
p = json.load(open(project, encoding="utf-8-sig"))
folder = os.path.join(os.path.expandvars(p["potassium"]), "workspace")
name = lambda end: os.path.join(folder, p["slug"] + end)
STATUS, BOOTS, BOOTERR = name("_status.txt"), name("_boots.txt"), name("_booterror.txt")
rx = lambda key, default: re.compile(p.get(key) or default, re.I)
FIND = rx("find", "") if p.get("find") else None
PROGRESS = rx("progress", r"^Calls: (.*)")
PLACE = rx("place", r"^(?:stand at|go to|walk to|teleport to) ")
ERROR = re.compile(r"\berror\b|lacking capability|attempt to |\bfailed\b|the server ignores|section .* is switched off|the game changed"
    r"|stuck (?:for|on)\b|do not stick|cannot write|^noticed: ", re.I)
AGAIN = re.compile(r" \(\d+ times\)$")  # Ctx.log counts the same text up behind the last line
DISCORD = re.compile(r"\b(?:discord|webhook)\b.*(?:\bnot?\b|fail|refus|error|wrong|\b[45]\d\d\b)", re.I)

def read(path):
    try:
        return open(path, encoding="utf-8", errors="replace").read().replace("\r\n", "\n")
    except OSError:
        return ""

def age(path):
    try:
        return time.time() - os.path.getmtime(path)
    except OSError:
        return None

def running():  # reads the process list, nothing else
    try:
        out = subprocess.run(["tasklist", "/FI", "IMAGENAME eq " + PROC], capture_output=True, text=True, errors="replace").stdout
        return "Roblox running: %d" % out.count(PROC[:20])
    except OSError:
        return "Roblox running: unknown"

try:
    st = json.load(open(memory, encoding="utf-8"))
    fresh = st.get("slug") != p["slug"]
except (OSError, ValueError):
    fresh = True
if fresh:
    st = {"slug": p["slug"]}
for key, value in dict(boot="", err=0, log=[], stale=False, off=False, problems={}, value=None, since=time.time(), stalled=False, hops=[], hopping=False, told={}).items():
    st.setdefault(key, value)
token = "%d %f" % (os.getpid(), time.time())
st["token"] = token

def save():
    tmp = memory + ".%d" % os.getpid()
    try:
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(st, f)
        os.replace(tmp, memory)
    except OSError:
        pass  # locked for a moment: the next round saves again

def say(kind, text, again=None):  # again: the same text (numbers do not count) is told once, then only after QUIET seconds
    now = time.time()
    if again:
        key = kind + " " + re.sub(r"\d+", "#", AGAIN.sub("", again))
        st["told"] = {k: t for k, t in st["told"].items() if now - t < QUIET}
        if key in st["told"]:
            return
        st["told"][key] = now
    print((kind + ": " + " ".join(text.split()))[:400], flush=True)

def look():
    now, old = time.time(), age(STATUS)
    # starts. The file keeps only its last 4000 characters, so its number of lines says nothing: compare with the last known line
    lines = [l for l in read(BOOTS).split("\n") if l.strip()]
    if lines and lines[-1] != st["boot"]:
        new = lines[lines.index(st["boot"]) + 1:] if st["boot"] in lines else lines[-1:]
        if not fresh:
            for l in new:
                say("NEW START", l)
        st["boot"], st["since"], st["hops"], st["problems"] = lines[-1], now, [], {}
    t = age(BOOTERR)
    if t is not None and now - t > st["err"] + 1:
        if not fresh or t < 3600:
            say("START FAILED", read(BOOTERR))
        st["err"] = now - t
    if old is None or old > STALE:
        if not st["stale"]:
            say("STALE", "there is no status file, " + running() if old is None else "status file is %d s old, %s" % (old, running()))
        st["stale"], st["since"] = True, now
        return
    text = read(STATUS)
    head, _, log = text.partition("\n\n")
    if "\nProblems:" not in head and not ("NOT running" in head and "\nphase:" in head):  # that is the short text of a script that gave up
        return  # caught while it was being written: the next look sees it whole
    if st["stale"]:
        say("BACK", "status is written again")
        st["stale"], st["since"] = False, now
    rows = head.split("\n")
    # farm stopped or running again
    off = "NOT running" in rows[0]
    if off != st["off"]:
        phase = next((r for r in rows if r.startswith("phase:")), "")
        say("FARM STOPPED" if off else "FARM RUNS AGAIN", rows[0] + " " + phase if off else phase)
        st["off"], st["since"] = off, now
    # the line "Problems: errors: 3, BuyUpgrade refused 2x": a new entry, or ten times as many as told
    line = next((r[9:].strip() for r in rows if r.startswith("Problems:")), "none")
    found = {}
    for part in line.split(", ") if line != "none" else []:
        n = re.findall(r"\d+", part)
        found[re.sub(r"\d+", "#", part)] = int(n[-1]) if n else 1
    if any(found.get(k, 0) < n for k, n in st["problems"].items()):
        st["problems"] = {}  # the counters started again: another copy of the script runs
    if any(n >= 10 * st["problems"].get(k, 0.1) for k, n in found.items()):
        say("PROBLEM", line)
        st["problems"] = found
    # new log lines
    log = [l for l in log.split("\n") if re.match(r"\d\d:\d\d:\d\d ", l)]
    known = set(st["log"])
    for l in log if not fresh else []:
        if l in known:
            continue
        body = l[9:]
        if DISCORD.search(body):
            say("DISCORD", l, body)
        elif ERROR.search(body):
            say("ERROR LINE", l, body)
        elif FIND and FIND.search(body) and not AGAIN.search(body):
            say("FIND", l)
        if PLACE.search(body) and not AGAIN.search(body):
            st["hops"].append([now, body])
    st["log"] = log
    # to and fro between places
    st["hops"] = [h for h in st["hops"] if now - h[0] < HOPTIME]
    if len(st["hops"]) >= HOPS and not st["hopping"]:
        st["hopping"] = True
        top = collections.Counter(re.sub(r" \(.*", "", h[1]) for h in st["hops"]).most_common(3)
        say("HOPPING", "%d changes of place in %d s: %s" % (len(st["hops"]), HOPTIME, ", ".join("%s %dx" % t for t in top)))
    elif len(st["hops"]) < HOPS / 2:
        st["hopping"] = False
    # nothing gained
    if not off:
        m = next((m for m in map(PROGRESS.search, rows) if m), None)
        value = (m.group(1) if m.groups() else m.group(0)) if m else "no line fits the progress pattern"
        if value != st["value"]:
            if st["stalled"]:
                say("GAINS AGAIN", "%s -> %s" % (st["value"], value))
            st["value"], st["since"], st["stalled"] = value, now, False
        elif now - st["since"] >= STALL and not st["stalled"]:
            st["stalled"] = True
            say("NOTHING GAINED" if p.get("progress") else "NOTHING SENT", "%s for %d min, %s" % (value, (now - st["since"]) / 60, next((r for r in rows if r.startswith("phase:")), "")))

end = time.time() + MINUTES * 60 if MINUTES > 0 else float("inf")
save()
while time.time() < end:
    try:
        now_there = json.load(open(memory, encoding="utf-8")).get("token")
    except (OSError, ValueError):
        now_there = token
    if now_there != token:
        break  # a newer watch took over: two of them would report everything twice
    try:
        look()
    except Exception as e:  # one bad read must not end the watch
        say("WATCH ERROR", "%s: %s" % (type(e).__name__, e), str(e))
    fresh = False
    save()
    time.sleep(STEP)
PY
