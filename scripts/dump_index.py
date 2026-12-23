#!/usr/bin/env python3
"""Index a client dump of a Roblox game into one readable draft of facts.

    python dump_index.py "<dump folder>" [--out FACTS_DRAFT.md] [--full]

Reads three dump layouts:
  v1  summary.txt, remotes.txt, data/nodes.ndjson, scripts/<id>_<Name>.lua
  v1 partial (the dumper was stopped)  data/<id>_<Name>.json, scripts/, interesting/
  v2  meta.json, nodes/nodes_*.ndjson, scripts/<id>_<Name>.lua
Only reads. Everything it writes is a DRAFT: it reports what the client code says, not what the
server does. See references/dump-analysis.md for what still has to be looked up or measured.
--full lifts the limits on the lists (the file may then have thousands of lines).
"""
import argparse
import bisect
import datetime
import glob
import hashlib
import json
import math
import os
import re
import sys
import time
from collections import Counter, OrderedDict, defaultdict

T0 = time.time()

# ---------------------------------------------------------------- word lists

# scripts that Roblox itself ships into every place
CORE_PATH = re.compile(r"(^|\.)(PlayerModule|PlayerScriptsLoader|RbxCharacterSounds|CorePackages|CoreGui|RobloxGui|"
                       r"RobloxReplicatedStorage|BubbleChat|ChatScript|LuauLSP_Settings|TestService)(\.|$)")
CORE_NAME = {"Animate", "Health", "AtomicBinding", "PlayerModule", "RbxCharacterSounds", "PlayerScriptsLoader"}
# well known packages: scanned for the network layer, left out of every other list
LIB_NAME = re.compile(r"^(Promise|promise|Signal|GoodSignal|FastSignal|LemonSignal|Janitor|Maid|Trove|Icon|TestEZ|ProfileStore|ProfileService|"
                      r"WindShake|_WindShake|VectorMap|Roact|React|ReactRoblox|Fusion|Rodux|Cmdr|Flipper|spr|Sift|Llama|"
                      r"init\.test|wally|READ_ME|VERSION|t|Symbol|Comm|ByteNet|BridgeNet2?|Red|Net|Warp|Zap|Blink)$")
LIB_PATH = re.compile(r"\.(Icon|Janitor|Promise|TopbarPlus|_Index|Roact|React|Fusion|Cmdr|TestEZ|ProfileStore|ProfileService)\.")

DANGER = [
    ("ROBUX", re.compile(r"\b(robux|product|products|gamepass|gamepasses|pass|passes|premium|confirm purchase|prompt purchase|purchase id|gift user|"
                         r"donate|donation|donations|donor|starter|offer|offers|offered|bundle|vip|prompt|sponsor)\b")),
    ("PREMIUM CURRENCY", re.compile(r"\b(ruby|rubies|diamond|diamonds|premiumcurrency)\b")),
    ("SOCIAL", re.compile(r"\b(group|favorite|favourite|favorited|like|liked|likes|verify|verified|discord|follow|review|reviewed|"
                          r"notify|notification|invite|friend|friends|feedback|referral|social)\b")),
    ("ADMIN/DEV", re.compile(r"\b(admin|dev|developer|debug|test|testbuy|testpass|cheat|ban|kick|mod|command|console|fake|"
                             r"devfloor|devnew|devsales|devmeta)\b")),
    ("TELEMETRY", re.compile(r"\b(track|tracking|analytics|telemetry|log|report|funnel|metric|metrics|gfx|fps|device|error|failed|"
                             r"asked|seen|shown|impression)\b")),
    ("ACK", re.compile(r"\b(ack|acknowledge|ping|pong|heartbeat|handshake|loaded|ready|activity|integrity)\b")),
    ("TRAP?", re.compile(r"\b(honeypot|anticheat|detect|detected|exploit|flag|flagged|bait|suspicious)\b")),
]
HARD = {"ROBUX", "SOCIAL", "ADMIN/DEV", "TELEMETRY", "ACK", "TRAP?"}
MAYBE = re.compile(r"\b(purchase|purchased|purchases|bought|currency|gift)\b")
PROMPT = re.compile(r"Prompt(Product|GamePass|Premium|Bundle|Subscription|Bulk)?Purchase|PromptRobuxPurchase|PromptPremium")

PRICE_WORD = re.compile(r"(price|cost|growth|cap|max|limit|require|unlock|reward|chance|odds|mult|bonus|payout|income|rate|"
                        r"rebirth|prestige|tier|level|gain|capacity|weight|luck|goal)", re.I)
FN_WORD = re.compile(r"([cC]ost|[pP]rice|[mM]ult|[gG]ain|[rR]equire|[uU]nlock|[lL]ocked|can[A-Z]|[mM]ax|[cC]ap|[cC]hance|[rR]ate|[iI]ncome|"
                     r"[pP]ay|[rR]eward|[eE]arn|[vV]alue|[iI]nterval|[sS]peed|[lL]uck|[bB]onus|[dD]uration|[cC]ooldown|[gG]oal|[oO]dds)")
GATE_WORD = re.compile(r"(unlock|locked|require|can[A-Z]|isOpen|allowed|available|eligible|owned|hasPass|Done$|Ready$)")
BIGNUM = re.compile(r"^(Bignum|BigNum|BigNumber|BigInteger|InfiniteMath|EternityNum|OmegaNum|ExpantaNum|BreakInfinity|InfNum|"
                    r"GoogolNum|BigNum2|Decimal|LargeNumber|HugeNumber)$", re.I)
PLACE_WORD = {"pad", "pads", "button", "buttons", "sell", "zone", "zones", "collect", "collector", "teleport", "teleports", "teleporter",
              "portal", "portals", "spawn", "spawns", "rebirth", "prestige", "shop", "store", "board", "circle", "circles", "hitbox",
              "claim", "reward", "rewards", "chest", "daily", "crate", "egg", "eggs", "drop", "dropzone", "pickup", "station", "stand",
              "trigger", "touch", "machine", "npc", "lift", "elevator", "merchant", "leaderboard", "leaderboards", "vault", "silo"}
DECOR = {"brace", "lid", "edge", "beam", "plate", "green", "red", "text", "back", "base", "socket", "rim", "bracket", "arrow", "shadow", "sign", "glow", "trim", "frame", "wall", "panel", "top", "plinth", "screen", "post", "hub", "spoke", "wheel", "door", "label", "preview", "marker", "light"}
SOLID = {"Part", "MeshPart", "UnionOperation", "WedgePart", "CornerWedgePart", "TrussPart", "SpawnLocation", "Seat", "VehicleSeat", "IntersectOperation", "PartOperation"}
# client code that lives in ReplicatedStorage
CLIENT = re.compile(r"PlayerScripts|PlayerGui|StarterGui|StarterPlayer|ReplicatedFirst|\.Client\.|\.Controllers?\.|ServiceClient(\.|$)|Controller$|\.(UI|Gui|Interface)\.")
PLACE_ATTR = re.compile(r"(price|cost|button|zone|locked|owner|id$|kind|type|level|element|station|unlock|require|range)", re.I)


# ---------------------------------------------------------------- small helpers

def words(name):
    """'ChopAnimFailed' -> 'chop anim failed'"""
    s = re.sub(r"([a-z0-9])([A-Z])", r"\1 \2", name)
    s = re.sub(r"([A-Z]+)([A-Z][a-z])", r"\1 \2", s)
    return re.sub(r"[^A-Za-z0-9]+", " ", s).lower().strip()


def cut(s, n):
    s = re.sub(r"\s+", " ", s).strip()
    return s if len(s) <= n else s[: n - 3].rstrip() + "..."


def read(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return ""


def human(n):
    return f"{n / 1e6:.1f} MB" if n >= 1e6 else f"{n / 1e3:.0f} KB" if n >= 1e3 else f"{n} B"


def uniq(xs):
    return list(OrderedDict.fromkeys(xs))


NUM = r"-?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?"
VEC = re.compile(r"\(\s*(" + NUM + r"),\s*(" + NUM + r"),\s*(" + NUM + r")")
FLOATS = re.compile(NUM)


def vec(v):
    if isinstance(v, dict):
        v = v.get("v")
    if isinstance(v, (list, tuple)) and len(v) >= 3:
        try:
            return tuple(float(x) for x in v[:3])
        except (TypeError, ValueError):
            return None
    if isinstance(v, str):
        m = VEC.search(v)
        if m:
            return tuple(float(x) for x in m.groups())
    return None


def yaw(v):
    """turn around Y in degrees out of a CFrame, None when it is a multiple of 90"""
    if isinstance(v, dict):
        f = v.get("v") or []
    elif isinstance(v, str):
        f = FLOATS.findall(v[v.find("("):])
    else:
        return None
    if len(f) < 12:
        return None
    try:
        a = math.degrees(math.atan2(float(f[5]), float(f[11])))
    except (TypeError, ValueError):
        return None
    return None if abs((a + 45) % 90 - 45) < 1 else round(a)


def fmt(p):
    return "(" + ", ".join(f"{x:.1f}".rstrip("0").rstrip(".") for x in p) + ")" if p else "(position ?)"


def unquote(v):
    if isinstance(v, str):
        if len(v) >= 2 and v[0] == '"' and v[-1] == '"':
            v = v[1:-1]
        return v.replace("\\n", " ").replace('\\"', '"')
    return "" if v is None else str(v)


# ---------------------------------------------------------------- one script

TOKEN = re.compile(r"--\[(=*)\[.*?\]\1\]|--[^\n]*|\"(?:\\.|[^\"\\\n])*\"|'(?:\\.|[^'\\\n])*'|`(?:\\.|[^`\\])*`|\[(=*)\[.*?\]\2\]", re.S)
BRACKET = re.compile(r"[()\[\]{}]")
BRACKET_COMMA = re.compile(r"[()\[\]{},]")


def _blank(m):
    s = m.group(0)
    if s.startswith("--"):
        return " " * len(s) if "\n" not in s else re.sub(r"[^\n]", " ", s)
    body = s[1:-1]
    return s[0] + ("~" * len(body) if "\n" not in body else re.sub(r"[^\n]", "~", body)) + s[-1]


FN_HEAD = re.compile(r"(?:(local)\s+)?function\s*([\w.:]*)\s*\(([^()]*(?:\([^()]*\)[^()]*)*)\)")
FN_FIELD = re.compile(r"(?:(local)\s+)?([\w.]+|\[[^\]]*\])\s*=\s*function\s*\(")
LOOP = re.compile(r"^\s*for\s+(.+?)\s+in\s+(.+?)\s+do\b")


class Fn:
    __slots__ = ("name", "kind", "recv", "params", "line", "script", "colon")


class Script:
    """Source text plus a masked copy (strings and comments blanked, same length) for safe matching.
    The decompiler indents every block by four spaces, so blocks are found by indentation."""

    def __init__(self, sid, name, file, path, src):
        self.id, self.name, self.file, self.path = sid, name, file, path
        self.src = src.replace("\r\n", "\n").replace("\t", "    ")
        self.lib = False
        self._m = None

    def prepare(self):
        if self._m is None:
            self._m = TOKEN.sub(_blank, self.src)
            self._lines = self.src.split("\n")
            self._mlines = self._m.split("\n")
            self.start = [0]
            for l in self._mlines:
                self.start.append(self.start[-1] + len(l) + 1)
            self._ind = [len(l) - len(l.lstrip()) if l.strip() else -1 for l in self._mlines]

    @property
    def m(self):
        self.prepare()
        return self._m

    @property
    def lines(self):
        self.prepare()
        return self._lines

    @property
    def mlines(self):
        self.prepare()
        return self._mlines

    @property
    def ind(self):
        self.prepare()
        return self._ind

    def line_of(self, pos):
        self.prepare()
        return bisect.bisect_right(self.start, pos) - 1

    def close(self, pos):
        """index of the bracket that closes the one at pos"""
        d = 0
        for mm in BRACKET.finditer(self.m, pos):
            d += 1 if mm.group() in "([{" else -1
            if d == 0:
                return mm.start()
        return len(self.m)

    def split(self, a, b):
        """top level comma parts of src[a:b]"""
        out, d, s = [], 0, a
        for mm in BRACKET_COMMA.finditer(self.m, a, b):
            c = mm.group()
            if c in "([{":
                d += 1
            elif c in ")]}":
                d -= 1
            elif d == 0:
                out.append(self.src[s:mm.start()].strip())
                s = mm.end()
        last = self.src[s:b].strip()
        if last or out:
            out.append(last)
        return out

    def chain(self, i):
        """[(line, came through else)] of the lines that open the blocks around line i, inner first"""
        out, ind, want_if = [], self.ind[i], None
        for j in range(i - 1, -1, -1):
            k = self.ind[j]
            if k < 0:
                continue
            t = self.mlines[j].lstrip()
            if want_if is not None and k == want_if and t.startswith(("if ", "elseif ")):
                out.append((j, True))
                if t.startswith("if "):
                    want_if = None
                continue
            if k < ind:
                ind = k
                if t.startswith("else") and not t.startswith("elseif"):
                    want_if = k
                    continue
                out.append((j, False))
                if k == 0:
                    break
        return out

    def fn_at(self, j):
        l = self.mlines[j]
        m = FN_HEAD.search(l)
        if not m:
            return None
        f = Fn()
        f.script, f.line, f.colon, f.recv = self, j, False, ""
        name = m.group(2)
        ps = [p.split(":")[0].strip() for p in m.group(3).split(",")]
        f.params = [p for p in ps if p]
        if name:
            f.kind = "local"
            f.name = name
            if re.search(r"[.:]", name):
                f.kind = "module"
                f.colon = ":" in name
                f.recv, f.name = re.split(r"[.:](?=\w+$)", name)
        else:
            mm = FN_FIELD.search(l)
            f.name = mm.group(2) if mm else ""
            f.kind = "anon"
            if mm and mm.group(1):
                f.kind = "local"
            elif mm and self.ind[j] == 0 and "." in f.name:
                f.kind = "module"
                f.recv, f.name = f.name.rsplit(".", 1)
        return f

    def fns(self, i):
        out = []
        for j, _ in self.chain(i):
            f = self.fn_at(j)
            if f:
                out.append(f)
        own = self.fn_at(i)          # function written on one line
        if own and re.search(r"\bend\b", self.mlines[i]):
            out.insert(0, own)
        return out

    def origin(self, name, i):
        """where a local variable got its value -> (right side, text). Right side None = a parameter"""
        pat = re.compile(r"^\s*(local\s+)?(?:\w+\s*(?::\s*[\w.?]+)?\s*,\s*)*" + re.escape(name) + r"\s*(?::\s*[\w.?]+)?\s*(?:,[\w\s,:.?]*)?(=(?!=).*)?;?\s*$")
        num = re.compile(r"^\s*for\s+" + re.escape(name) + r"\s*(?::\s*\w+)?\s*=\s*(.+?)\s+do\b")
        word = re.compile(r"\b" + re.escape(name) + r"\b")
        ind = self.ind[i] if self.ind[i] >= 0 else 0
        alts = []

        def said():
            return " / ".join(uniq(cut(a, 60) for a in alts[:3]))
        for j in range(i - 1, max(-1, i - 2500), -1):
            k = self.ind[j]
            if k < 0:
                continue
            l = self.mlines[j]
            if name in l and word.search(l):
                m = num.match(l)
                if m and k < ind:
                    return "", "loop " + self.lines[j].strip()[4:].rsplit(" do", 1)[0]
                m = LOOP.match(l)
                if m and k < ind and word.search(m.group(1)):
                    s = self.lines[j].strip()
                    return "", "each of " + cut(s[s.index(" in ") + 4:].rsplit(" do", 1)[0], 60)
                m = pat.match(l)
                if m:
                    rhs = self.lines[j].split("=", 1)[1].strip().rstrip(";") if m.group(2) else ""
                    if m.group(1) and k <= ind:
                        if rhs and not (rhs == "nil" and alts):
                            alts.insert(0, rhs)
                        return (alts[0] if alts else ""), said()
                    if rhs and not m.group(1):
                        alts.append(rhs)
                if k < ind:
                    f = self.fn_at(j)
                    if f and name in f.params:
                        return None, f"parameter {f.params.index(name) + 1} of {f.name or 'a callback'}()"
            if k < ind:
                ind = k
        return (alts[0] if alts else ""), said()


# ---------------------------------------------------------------- the dump

class Dump:
    def __init__(self, root):
        self.root = root
        self.place = self.gname = self.player = self.creator = self.placever = ""
        self.notes, self.names, self.display = [], set(), set()
        self.layout = "?"
        self.broken = self.count = 0
        self.header()
        self.nodes()
        self.load_scripts()

    def p(self, *a):
        return os.path.join(self.root, *a)

    def header(self):
        s = read(self.p("summary.txt"))
        if s:
            self.layout = "v1"

            def g(k):
                m = re.search(r"^" + k + r":[ \t]*(.*)$", s, re.M)
                return m.group(1).strip() if m else ""
            self.place, self.gname, self.player, self.creator = g("PlaceId"), g("Name"), g("Player"), g("Creator")
            self.placever = g("PlaceVersion")
            for k in ("Instances", "Truncated strings", "Errors", "Duration", "Decompiler"):
                if g(k):
                    self.notes.append(f"{k}: {g(k)}")
        elif os.path.exists(self.p("meta.json")):
            self.layout = "v2"
            try:
                d = json.loads(read(self.p("meta.json")))
            except ValueError:
                d = {}
            self.place, self.gname, self.player = str(d.get("placeId", "")), d.get("game", ""), d.get("player", "")
            self.creator, self.placever = str(d.get("creatorId", "")), str(d.get("placeVersion", ""))
            self.notes.append("counts: " + ", ".join(f"{k} {v}" for k, v in (d.get("counts") or {}).items()))
        else:
            self.layout = "v1 partial"
            self.notes.append("NO summary.txt and no meta.json: the dumper was stopped before the end, so the place id, the Workspace and the prompts may be missing")
        for line in read(self.p("players.txt")).splitlines():
            m = re.match(r"([A-Za-z0-9_]{3,20})\t", line)
            if m:
                self.names.add(m.group(1))
        if self.player:
            self.names.add(self.player)

    def records(self):
        """every layout as (id, path tuple, class, attributes, props, tags)"""
        f = self.p("data", "nodes.ndjson")
        shards = sorted(glob.glob(glob.escape(self.p("nodes")) + "/nodes_*.ndjson"))
        if os.path.exists(f):
            with open(f, encoding="utf-8", errors="replace") as h:
                for line in h:
                    try:
                        o = json.loads(line)
                        yield o.get("Id", -1), tuple(o["Path"]), o.get("ClassName") or "", o.get("Attributes") or {}, o.get("Props") or {}, o.get("Tags") or []
                    except (ValueError, KeyError):     # {} = the instance vanished while the dumper was running
                        self.broken += 1
        elif shards:
            paths = {0: ()}
            for s in shards:
                with open(s, encoding="utf-8", errors="replace") as h:
                    for line in h:
                        try:
                            o = json.loads(line)
                        except ValueError:
                            self.broken += 1
                            continue
                        path = paths.get(o.get("p"), ()) + (str(o.get("n", "?")),)
                        paths[o.get("id")] = path
                        yield o.get("id", -1), path, o.get("c") or "", o.get("attrs") or {}, o.get("props") or {}, o.get("tags") or []
        elif os.path.isdir(self.p("data")):
            files = []
            for e in os.scandir(self.p("data")):
                m = re.match(r"(\d+)_.*\.json$", e.name)
                if m:
                    files.append((int(m.group(1)), e.path))
            for i, fp in sorted(files):
                try:
                    o = json.loads(read(fp))
                    yield i, tuple(o["Path"]), o.get("ClassName") or "", o.get("Attributes") or {}, o.get("Props") or {}, o.get("Tags") or []
                except (ValueError, KeyError):
                    self.broken += 1

    def nodes(self):
        self.path_of, self.top, self.remotes = {}, Counter(), OrderedDict()
        self.places, self.guis, self.tags, self.streaming = [], [], Counter(), None
        self.gui_texts, self.world_texts, values, texts, scr = [], [], [], [], []
        attr_all = OrderedDict()
        pos, box, turn, attr_of, need = {}, {}, {}, {}, {}
        for nid, path, cls, attrs, props, tags in self.records():
            self.count += 1
            if not path:
                continue
            self.top[path[0]] += 1
            if not isinstance(attrs, dict):
                attrs = {}
            for t in tags:
                self.tags[t] += 1
            if cls in ("ModuleScript", "LocalScript", "Script"):
                self.path_of[nid] = path
            elif cls in ("RemoteEvent", "RemoteFunction", "UnreliableRemoteEvent"):
                self.remotes[".".join(path)] = cls
            if path == ("Workspace",):
                self.streaming = props.get("StreamingEnabled")
            if path[0] == "Players":
                if len(path) == 2 and cls == "Player":
                    self.names.add(path[1])
                    attr_all[path[1]] = attrs
                    if props.get("DisplayName"):
                        self.display.add(unquote(props["DisplayName"]))
                elif len(path) == 3 and path[2] == "PlayerScripts" and not self.player:
                    self.player = path[1]
                elif len(path) >= 3 and path[2] not in ("PlayerGui", "PlayerScripts", "Backpack", "StarterGear") and cls.endswith("Value"):
                    values.append((path, cls, unquote(props.get("Value"))))
                if cls == "ScreenGui":
                    scr.append(path)
            elif path[0] == "Workspace" or (path[0] == "ReplicatedStorage" and cls not in ("Folder", "ModuleScript")):
                p3 = (vec(props.get("Position")) or vec(props.get("CFrame"))) if cls in SOLID else None
                if p3:
                    pos[path], box[path], turn[path] = p3, vec(props.get("Size")), yaw(props.get("CFrame"))
                    for n in range(len(path) - 1, max(1, len(path) - 5), -1):
                        r = need.pop(path[:n], None)
                        if r:
                            r["pos"], r["note"] = p3, "its first part"
                else:
                    pos.pop(path, None)
                attr_of[path] = attrs
                self.place_of(path, cls, attrs, props, pos, box, turn, attr_of, need, p3)
            if cls in ("TextLabel", "TextButton", "TextBox"):
                t = unquote(props.get("Text"))
                if t and t != "Label" and len(t) < 200:
                    texts.append((path, cls, t))
        if not self.player and len(attr_all) == 1:
            self.player = next(iter(attr_all))
        me = self.player
        self.attrs = attr_all.get(me, {})
        self.others = {k: v for k, v in attr_all.items() if k != me}
        self.stats = [(p, c, v) for p, c, v in values if p[1] == me and "leaderstats" in p]
        self.values = [(p, c, v) for p, c, v in values if p[1] == me and "leaderstats" not in p]
        self.guis = [p[-1] for p in scr if p[1] == me]
        for path, cls, t in texts:
            if path[0] == "Players" and path[1] == me and len(path) > 3 and path[2] == "PlayerGui":
                self.gui_texts.append((path[3:], cls, t))
            elif path[0] == "Workspace":
                self.world_texts.append((path, cls, t))
        self.places = [r for r in self.places if len(r["path"]) > 1 and r["path"][1] not in self.names]
        # parts in ReplicatedStorage that already have a place in the world: the game puts them out after an unlock
        for r in self.places:
            if r["path"][0] == "ReplicatedStorage":
                r["prio"] += 0.5
                r["note"] = "hidden in ReplicatedStorage until an unlock"
        self.places = [r for r in self.places if r["path"][0] == "Workspace" or (r["pos"] and abs(r["pos"][0]) + abs(r["pos"][2]) > 30)]

    def place_of(self, path, cls, attrs, props, pos, box, turn, attr_of, need, p3):
        def add(kind, prio, target, note=""):
            q = target
            while q and q not in pos:
                q = q[:-1]
            a = attr_of.get(target) or {}
            if not a and kind != "name":          # the pad's model often carries the id
                a = attr_of.get(target[:-1]) or {}
            r = {"kind": kind, "prio": prio, "path": target, "pos": pos.get(q), "size": box.get(q), "yaw": turn.get(q), "attrs": a, "note": note}
            self.places.append(r)
            return r
        if cls in ("TouchTransmitter", "TouchInterest"):
            add("touch", 2, path[:-1])
        elif cls == "ProximityPrompt":
            txt = " ".join(unquote(props.get(k)) for k in ("ObjectText", "ActionText") if props.get(k))
            add("prompt", 1, path[:-1], txt + (" disabled in the dump" if str(props.get("Enabled")).lower() == "false" else ""))
        elif cls == "ClickDetector":
            add("click", 1, path[:-1])
        elif cls == "SpawnLocation":
            add("spawn", 3, path)
        elif p3 is not None or cls in ("Model", "Configuration"):
            useful = [k for k in attrs if PLACE_ATTR.search(k) and not k.startswith("RBX_")]
            if path[0] != "Workspace" and not re.search(r"price|cost|button", " ".join(useful), re.I):
                return
            if useful:
                kind, prio = "attribute", 1 if any(re.search(r"price|cost|button", k, re.I) for k in useful) else 3
            elif len(path) > 2 and re.fullmatch(r"(?:Player)?(Spawns|SpawnPoints|Teleports|TeleportPoints|Portals|Locations|Destinations|Waypoints)", path[-2]):
                kind, prio = "target", 3
            elif set(words(path[-1]).split()) & PLACE_WORD and not set(re.sub(r"\d", "", words(path[-1])).split()) & DECOR:
                kind, prio = "name", 4
            else:
                return
            r = add(kind, prio, path)
            if p3 is None:
                r["pos"], r["size"], r["yaw"] = None, None, None
                need[path] = r

    def load_scripts(self):
        self.scripts, self.core, self.empty, self.dups, self.failed = [], 0, 0, 0, []
        files = []
        if os.path.isdir(self.p("scripts")):
            for e in os.scandir(self.p("scripts")):
                m = re.match(r"(\d+)_(.*)\.(lua|luau)$", e.name)
                if m:
                    files.append((int(m.group(1)), m.group(2), e.name, e.path))
        files.sort()
        self.script_files = len(files)
        loaded = []
        for sid, name, fn, full in files:
            path = self.path_of.get(sid) or (name,)
            if CORE_PATH.search(".".join(path)) or name in CORE_NAME:
                self.core += 1
                continue
            src = read(full)
            if len(src) < 40 or "-- Empty bytecode" in src[:300]:
                self.empty += 1
                continue
            if re.search(r"(?i)fail(ed|ure) to decompile|decompil\w* (error|fail)|timed? ?out while decompil", src[:600]):
                self.failed.append(fn)
            mine = len(path) > 1 and path[0] == "Players" and path[1] == self.player
            loaded.append((0 if mine else 1, sid, name, fn, path, src))
        loaded.sort(key=lambda x: (x[0], x[1]))     # the running copy (Players.<me>) wins over the Starter copy
        seen, by_key = set(), {}
        twin = {"StarterPlayerScripts": "PlayerScripts", "StarterGui": "PlayerGui"}
        for _, sid, name, fn, path, src in loaded:
            h = hashlib.md5(src.encode("utf-8", "replace")).digest()
            p = path[2:] if path[0] == "Players" and len(path) > 2 else path[1:] if path[0] == "StarterPlayer" else path
            key = tuple(twin.get(x, x) for x in p)
            old = by_key.get(key)
            if h in seen or (len(key) > 1 and old and abs(old - len(src)) <= 0.03 * len(src) + 20):
                self.dups += 1
                continue
            seen.add(h)
            by_key[key] = len(src)
            s = Script(sid, name, fn, ".".join(path), src)
            s.lib = bool(LIB_NAME.match(name) or LIB_PATH.search(s.path + "."))
            self.scripts.append(s)
        self.scripts.sort(key=lambda s: s.id)
        self.own = [s for s in self.scripts if not s.lib]

    def hide(self, s):
        """no player names in the draft"""
        for n in self.names:
            if len(n) > 2 and n in s:
                s = re.sub(r"(?<![A-Za-z0-9])" + re.escape(n) + r"(?![A-Za-z0-9])", "<me>" if n == self.player else "<player>", s)
        return s


# ---------------------------------------------------------------- the network layer

class Net:
    LIBS = [  # name, in the code, in the instance paths, was the send pattern seen in a real dump
        ("ByteNet (typed packets)", re.compile(r"\.define(Packet|Namespace)\("), re.compile(r"ByteNet"), True),
        ("BridgeNet2", re.compile(r"\b(ReferenceBridge|ClientBridge|CreateBridge)\("), re.compile(r"BridgeNet"), False),
        ("Red", re.compile(r"\bRed\.(Client|Event|SharedEvent|Function)\("), re.compile(r"(^|\.)RedEvent"), False),
        ("Knit services", re.compile(r"\bKnit[.:]GetService\("), re.compile(r"Knit.*Services\."), False),
        ("RbxNet", re.compile(r":(SendToServer|CallServerAsync|CallServer)\("), re.compile(r"_NetManaged"), False),
        ("Net (sleitnick)", re.compile(r"\bNet:(RemoteEvent|RemoteFunction|UnreliableRemoteEvent)\("), re.compile(r"(^|\.)(RE|RF|URE)/"), False),
        ("Warp", re.compile(r"\bWarp\.Client\("), re.compile(r"(^|\.)Warp\."), False),
        ("Zap (generated)", None, re.compile(r"ZAP_(UN)?RELIABLE"), False),
        ("Blink (generated)", None, re.compile(r"BLINK_(UN)?RELIABLE"), False),
    ]
    PLAIN = re.compile(r"([:.])(FireServer|InvokeServer|fireServer|invokeServer|SendToServer|CallServerAsync|CallServer)\s*([(,])")
    BRIDGE = re.compile(r"\b(\w+)\s*=\s*[^\n]*?\b(ReferenceBridge|ClientBridge|CreateBridge|Red\.Client|Red\.Event|Warp\.Client|Knit[.:]GetService)\(\s*\"")

    def __init__(self, d):
        self.d = d
        self.remotes = OrderedDict((k, v) for k, v in d.remotes.items() if not k.startswith("RobloxReplicatedStorage") and ".DefaultChat" not in k)
        if not self.remotes:      # partial dump: the lists in interesting/
            for f in ("RemoteEvent", "RemoteFunction", "UnreliableRemoteEvent"):
                for line in read(d.p("interesting", f + ".txt")).splitlines():
                    p = line.split("\t")[0].strip()
                    if p and not p.startswith("RobloxReplicatedStorage"):
                        self.remotes[p] = f
        self.short = {k.rsplit(".", 1)[-1] for k in self.remotes}
        self.libs = []
        for name, code, inst, seen in self.LIBS:
            files = [s for s in d.scripts if (code.search(s.m) if code else inst.search(s.src))]
            insts = [k for k in self.remotes if inst.search(k)]
            if files or insts:
                self.libs.append((name, files, insts, seen))
        self.carrier = {k for _, _, insts, _ in self.libs for k in insts if not re.search(r"(^|\.)(RE|RF|URE)/|Knit|_NetManaged", k)}
        self.generated = [f for name, files, _, _ in self.libs if "generated" in name for f in files]
        self._callers = {}
        self.packet_modules()
        self.sites, self.wrappers, self.listen, self.entries = [], OrderedDict(), defaultdict(list), []
        for s in d.scripts:
            self.scan(s)
        for x in self.sites:
            self.expand(x, 0, [])
        self.group()

    def packet_modules(self):
        """ByteNet: names and payload types out of the module that defines them"""
        self.defs, self.pmods = OrderedDict(), []
        for s in self.d.scripts:
            if len(re.findall(r"\.define(?:Packet|Query)\(", s.m)) < 2:
                continue
            self.pmods.append(s)
            for m in re.finditer(r"(\w+)\s*=\s*[\w.]*\.define(Packet|Query)\(", s.m):
                ns = ""
                for j, _ in s.chain(s.line_of(m.start())):
                    mm = re.match(r"\s*(?:local\s+)?([\w.]+)\s*=\s*[\w.]*\.defineNamespace\(", s.mlines[j])
                    if mm:
                        ns = mm.group(1).split(".")[-1] + "."
                a = m.end() - 1
                body = re.sub(r"\b[A-Za-z_]\w*\.(?=[a-z])", "", s.src[a + 1:s.close(a)])
                body = re.sub(r"\s+", " ", body).strip()
                body = re.sub(r"^\{ ?(value = )?| ?\}$", "", body).replace("struct({ ", "{").replace(" })", "}")
                self.defs[ns + m.group(1)] = (m.group(2), cut(body, 130))

    def scan(self, s):
        m = s.m
        for mm in re.finditer(r"\.OnClientEvent\b|\.OnClientInvoke\b", m):
            for n in self.resolve(s, self.receiver(s, mm.start()), s.line_of(mm.start()), 0):
                self.listen[n].append(f"{s.file}:{s.line_of(mm.start()) + 1}")
        for mm in self.PLAIN.finditer(m):
            if re.search(r"function\s+[\w.:]*$", m[max(0, mm.start() - 80):mm.start()]):
                continue
            if mm.group(3) == ",":             # task.delay(t, Remote.FireServer, Remote, ...)
                d, e = 0, mm.end()
                while e < len(m):
                    if m[e] in "([{":
                        d += 1
                    elif m[e] in ")]}":
                        d -= 1
                        if d < 0:
                            break
                    e += 1
                args = s.split(mm.end(), e)[1:]
            else:
                args = s.split(mm.end(), s.close(mm.end() - 1))
            self.sites.append({"s": s, "i": s.line_of(mm.start()), "recv": self.receiver(s, mm.start()), "remote": None, "args": args})
        for meth in ("FireServer", "InvokeServer"):
            for left, i, e in self.aliases(s, meth) if meth in m else ():
                self.sites.append({"s": s, "i": i, "recv": left, "remote": None, "args": s.split(e, s.close(e - 1))[1:]})
        if self.pmods and s not in self.pmods:
            names = "|".join(re.escape(p.name) for p in self.pmods)
            for mm in re.finditer(r"\b(?:" + names + r")((?:\.\w+)+)\.(send|invoke|request|fire|call|listen|wait)\s*\(", m):
                n = re.sub(r"\.(packets|queries)(?=\.)", "", mm.group(1)).strip(".")
                if mm.group(2) in ("listen", "wait"):
                    self.listen[n].append(f"{s.file}:{s.line_of(mm.start()) + 1}")
                else:
                    self.sites.append({"s": s, "i": s.line_of(mm.start()), "recv": "", "remote": n, "args": s.split(mm.end(), s.close(mm.end() - 1))})
        for g in self.generated:           # Zap, Blink: Module.Event.Fire(...)
            v = re.search(r"\b(\w+)\s*=\s*require\([^\n]*\b" + re.escape(g.name) + r"\b", s.src)
            if v and s is not g:
                for mm in re.finditer(r"\b" + v.group(1) + r"((?:\.\w+)+)\.([fF]ire|[cC]all|[iI]nvoke|[sS]end)\s*\(", m):
                    self.sites.append({"s": s, "i": s.line_of(mm.start()), "recv": "", "remote": mm.group(1).strip("."), "args": s.split(mm.end(), s.close(mm.end() - 1))})
        for b in self.BRIDGE.finditer(m):
            a = b.end() - 1
            rn, knit = s.src[a + 1:m.index('"', a + 1)], "Knit" in b.group(2)
            pat = r"\b" + b.group(1) + (r"(?::(\w+)|\.(\w+):Fire)\s*\(" if knit else r":(Fire|Call|Invoke|InvokeServerAsync|Send)\s*\(")
            for mm in re.finditer(pat, m):
                if mm.group(1) in ("Connect", "Once", "Observe", "Wait"):
                    continue
                self.sites.append({"s": s, "i": s.line_of(mm.start()), "recv": "", "remote": f"{rn}.{mm.group(1) or mm.group(2)}" if knit else rn,
                                   "args": s.split(mm.end(), s.close(mm.end() - 1))})

    @staticmethod
    def receiver(s, pos):
        """the expression left of :FireServer"""
        m, d, i = s.m, 0, pos - 1
        while i >= 0:
            c = m[i]
            if c in ")]":
                d += 1
            elif c in "([":
                if d == 0:
                    break
                d -= 1
            elif d == 0 and not (c.isalnum() or c in "_.:"):
                break
            i -= 1
        return s.src[i + 1:pos]

    def resolve(self, s, expr, i, depth):
        """expression -> list of remote names (last part of the path)"""
        expr = expr.strip()
        q = re.findall(r"(?:WaitForChild|FindFirstChild|RemoteEvent|RemoteFunction|Get|Client|FindFirstDescendant)\(\s*[\"']([^\"']+)[\"']", expr)
        if q:
            return [q[-1]]
        if depth > 4 or not re.fullmatch(r"[\w.]+", expr):
            return []
        last = expr.rsplit(".", 1)[-1]
        if "." in expr:
            if last in self.short:
                return [last]
            m = re.search(r"\b" + re.escape(last) + r"\s*=\s*([^\n]*(?:WaitForChild|FindFirstChild)[^\n]*)", s.src)
            return self.resolve(s, m.group(1), i, depth + 1) if m else []
        rhs, note = s.origin(expr, i)
        if rhs:
            r = self.resolve(s, rhs, i, depth + 1)
            w = [x for x in re.findall(r"\w+", rhs) if x in self.short]
            if r or w:
                return r or [w[-1]]
        elif rhs is None:
            out = []
            for f in s.fns(i):
                if expr in f.params:
                    k = f.params.index(expr)
                    for cs, ci, cargs in self.callers(f):
                        if k < len(cargs):
                            out += self.resolve(cs, cargs[k], ci, depth + 1)
                    return uniq(out)
        return [expr] if expr in self.short else []

    def callers(self, f):
        """[(script, line, args)] of the calls to a named function"""
        key = (f.script.file, f.line)
        if key in self._callers:
            return self._callers[key]
        out = self._callers[key] = []
        if f.kind == "anon" or not f.name:
            return out
        if f.kind == "local":
            pat, pool = re.compile(r"(?<![\w.:])()()" + re.escape(f.name) + r"\s*\("), [f.script]
        else:
            pat, pool = re.compile(r"()([.:])" + re.escape(f.name) + r"\s*\("), self.d.scripts
        for s in pool:
            for m in pat.finditer(s.m):
                if s.m[max(0, m.start() - 9):m.start()] == "function ":
                    continue
                shift = 0
                if f.kind == "module":
                    left = re.search(r"[\w.]*$", s.m[max(0, m.start() - 80):m.start()]).group()
                    if s.m[max(0, m.start() - len(left) - 9):m.start() - len(left)] == "function ":
                        continue
                    if not (left.rsplit(".", 1)[-1] == f.script.name or (s is f.script and left == f.recv)):
                        continue
                    shift = 1 if m.group(2) == ":" and not f.colon else 0
                i = s.line_of(m.start())
                if s is f.script and any(g.line == f.line for g in s.fns(i)):
                    continue               # it calls itself
                out.append((s, i, ["self"] * shift + s.split(m.end(), s.close(m.end() - 1))))
            if f.kind == "module" and f.name in s.m:
                for left, i, e in self.aliases(s, f.name):
                    if left.rsplit(".", 1)[-1] == f.script.name or (s is f.script and left == f.recv):
                        out.append((s, i, s.split(e, s.close(e - 1))))
        return out

    @staticmethod
    def aliases(s, name):
        """local Fire = Utils.Fire; ... Fire("x", v8)  ->  (Utils, line of the call, start of its arguments)"""
        for m in re.finditer(r"\blocal (\w+) = ([\w.]+)\." + name + r";", s.m):
            j = s.line_of(m.start())
            stop = j + 1
            while stop < len(s.ind) and stop < j + 60 and (s.ind[stop] < 0 or s.ind[stop] >= s.ind[j]):
                stop += 1
            end = s.start[stop] if stop < len(s.start) else len(s.m)
            for c in re.finditer(r"(?<![\w.:])" + m.group(1) + r"\s*\(", s.m[m.end():end]):
                yield m.group(2), s.line_of(m.end() + c.start()), m.end() + c.end()

    def expand(self, x, depth, via):
        """follow a call through its helper functions to the place where the arguments are known"""
        s, i = x["s"], x["i"]
        idents = set(re.findall(r"\b[A-Za-z_]\w*\b|\.\.\.", " ".join(x["args"]) + " " + x["recv"]))
        names = [x["remote"]] if x["remote"] else self.resolve(s, x["recv"], i, 0)
        for f in s.fns(i) if depth < 3 else ():
            hit = [p for p in f.params if p in idents]
            calls = self.callers(f) if hit else []
            if not calls:
                continue
            w = f"{f.script.name}.{f.name}" if f.kind == "module" else f.name
            self.wrappers.setdefault((w, f"{s.file}:{f.line + 1}"), [", ".join(f.params), "/".join(names) or x["recv"], len(calls)])
            pat = re.compile(r"(?<![\w.\"])(" + "|".join(re.escape(p) for p in hit) + r")(?!\w)")
            for cs, ci, cargs in calls:
                sub = {p: (", ".join(cargs[k:]) if p == "..." else cargs[k] if k < len(cargs) else "nil") for k, p in enumerate(f.params)}

                def rep(t):
                    def put(m):
                        v = sub[m.group(1)]
                        return f"({v})" if t != m.group(1) and re.search(r"^[^\"(\[{]* (?:and|or|\.\.) ", v) else v
                    t = pat.sub(put, t)
                    return re.sub(r"\{[^{}]*?\b(\w+) = ([^,{}]+?)\s*(?:,[^{}]*)?\}\.(\w+)", lambda m: m.group(2) if m.group(1) == m.group(3) else m.group(0), t)
                rn = names if len(names) == 1 else self.resolve(cs, rep(x["recv"]), ci, 0)
                self.expand({"s": cs, "i": ci, "recv": "", "remote": rn[0] if rn else cut(x["recv"], 40) + " (not resolved)",
                             "args": [a for a in map(rep, x["args"]) if a]}, depth + 1, via + [w])
            return
        guards = self.guards(s, i)
        near = " ".join(s.lines[max(0, i - 12):i + 12])
        self.entries.append({"names": names or [cut(x["recv"] or "?", 60) + " (not resolved)"], "args": x["args"], "s": s, "i": i, "via": via,
                             "guards": guards, "robux": bool(PROMPT.search(near)), "studio": "IsStudio()" in " ".join(guards),
                             "wire": not x["remote"] and bool(re.search(r"\bbuffer\w*|\.\.\.", " ".join(x["args"]))) and (s.lib or ".Packages." in s.path or ".Packets." in s.path)})

    @staticmethod
    def guards(s, i):
        """conditions the client checks before it sends: ifs around the call, and early returns above it"""
        out, lo = [], 0
        for j, neg in s.chain(i):
            m = re.match(r"(?:else)?if (.*?)(?: then)?$", s.lines[j].strip())
            if m:
                out.append(("else of: " if neg else "") + m.group(1))
            f = s.fn_at(j)
            if f:
                lo = j
                if f.kind != "anon":
                    break
        base = s.ind[i]
        for j in range(i - 1, max(lo, i - 60), -1):       # if X then return end
            if s.ind[j] < 0:
                continue
            if s.ind[j] <= base and s.mlines[j].lstrip().startswith("if ") and re.match(r"\s*return\b", s.mlines[j + 1]):
                out.append("not (" + re.sub(r"^\s*if (.*?)(?: then)?$", r"\1", s.lines[j]) + ")")
            base = min(base, s.ind[j])
        return out[:4]

    @staticmethod
    def flags(e, name):
        out = []
        name = words(name.replace("(not resolved)", ""))
        text = " ".join(e["args"])
        lits = words(" ".join(re.findall(r"\"([^\"]*)\"", text)))
        keys = " ".join(words(k) for k in re.findall(r"(\w+)\s*=", text))
        first = words(" ".join(re.findall(r"^(?:\{ \w+ = )?\"([^\"]*)\"", " ".join(e["args"][:1])) + re.findall(r"^\"([^\"]*)\"", " ".join(e["args"][1:2]))))
        for label, pat in DANGER:
            if pat.search(name) or (label in HARD and pat.search(first)):
                out.append(label)
            elif pat.search(keys) or pat.search(lits):
                out.append(label.lower() + " in the arguments")
        if re.match(r"(dev|test|admin)\w", first) and "ADMIN/DEV" not in out:
            out.append("ADMIN/DEV")
        if MAYBE.search(name + " " + keys + " " + first) and "ROBUX" not in out:
            out.append("gift or purchase: what does it cost?")
        if e["studio"]:
            out.append("ONLY IN STUDIO")
        home = words(e["s"].name + " " + " ".join(f.name or "" for f in e["s"].fns(e["i"])))
        if "ADMIN/DEV" not in out and re.search(r"\b(dev|admin|debug|cheat|cheats|moderation|developer)\b", home):
            out.append("ADMIN/DEV")
        if e["wire"]:
            out.append("LIBRARY TRANSPORT")
        if e["robux"] and "ROBUX" not in out:
            out.append("next to a Robux prompt")
        return out

    def group(self):
        g = OrderedDict()
        for e in self.entries:
            args = cut(", ".join(e["args"]), 400)
            sig = re.sub(r"\b[uvpikn]\d*\b|\b[A-Z]\w*_ret\d*\b", "_", args)
            at = f"{e['s'].file}:{e['i'] + 1}"
            for n in e["names"]:
                if (n, sig) in g:
                    if at not in g[n, sig]["where"]:
                        g[n, sig]["where"].append(at)
                    continue
                e["wire"] = e["wire"] or n in {k.rsplit(".", 1)[-1] for k in self.carrier}
                g[n, sig] = dict(e, name=n, text=args, where=[at], flags=self.flags(e, n), origins=self.origins(e) + self.field_values(e))
        self.calls = sorted(g.values(), key=lambda e: (e["name"].lower(), e["s"].id, e["i"]))
        sent = {e["name"] for e in self.calls}
        self.unsent = [k for k in self.remotes if k.rsplit(".", 1)[-1] not in sent]

    @staticmethod
    def origins(e):
        out = []
        text = re.sub(r"\"[^\"]*\"", '""', " ".join(e["args"]))
        for n in uniq(re.findall(r"(?<![\w.\":])([A-Za-z_]\w*)\b(?!\s*(?:=[^=]|\())", text)):
            if n in ("nil", "true", "false", "and", "or", "not", "self", "string", "math", "workspace", "LocalPlayer", "Economy", "Config"):
                continue
            _, note = e["s"].origin(n, e["i"])
            if note.endswith("of send()"):       # an action queue hands the callback its own counter
                for j, _ in e["s"].chain(e["i"]):
                    m = re.search(r"([\w.:]+)\((?:\"[^\"]*\", )?\{$", e["s"].lines[j].rstrip())
                    if m:
                        note += f" given to {m.group(1)}"
                        break
            if note.startswith("{") and note.rstrip().endswith("{"):
                note = Net.table_text(e["s"], n, e["i"]) or note
                if note:
                    out.append(f"{n} = {cut(note, 200)}")
            elif note and note != "nil" and not note.startswith("require"):
                out.append(f"{n} = {cut(note, 80)}")
        return out[:3]

    @staticmethod
    def table_text(s, name, i):
        """local v8 = { manual = true }; v8.number = x;  ->  { manual = true } then .number = x"""
        for j in range(i - 1, max(-1, i - 80), -1):
            if re.match(r"\s*(?:local )?" + name + r" = \{", s.mlines[j]):
                a = s.start[j] + s.mlines[j].index("{")
                t = re.sub(r"\s+", " ", s.src[a:s.close(a) + 1])
                for k in range(j + 1, i):
                    m = re.match(r"\s*" + name + r"(\.\w+|\[[^\]]+\]) = (.*?);?$", s.lines[k])
                    if m:
                        t += f" then {m.group(1)} = {cut(m.group(2), 60)}"
                return t
        return ""

    def field_values(self, e):
        """Buy(u80.kind): every text the client gives to that field"""
        out = []
        for a in e["args"]:
            m = re.fullmatch(r"[\w.]*?(\w+)\.(\w+)", a)
            if not m:
                continue
            f = re.compile(r"\b" + m.group(2) + r"\s*=\s*\"([^\"\n]{1,30})\"")
            vals = f.findall(e["s"].src)
            if not vals and not re.fullmatch(r"[uvp]\d+|\w", m.group(1)):
                box = re.compile(r"\b" + m.group(1) + r"\s*=\s*\{([^{}]*)\}")
                for s in self.d.own:
                    if m.group(1) + " = {" in s.src:
                        for b in box.finditer(s.src):
                            vals += f.findall(b.group(1))
            if vals:
                out.append(f"{a} is one of: " + ", ".join(uniq(vals)[:16]))
        return out


# ---------------------------------------------------------------- config modules

class Module:
    """top level keys and functions of a module"""

    def __init__(self, s):
        self.s = s
        lines, raw = s.mlines, s.lines
        self.keys, self.fns, self.at = OrderedDict(), [], {}
        name = None
        for j in range(len(lines) - 1, -1, -1):
            if s.ind[j] == 0 and lines[j].startswith("return"):
                mm = re.match(r"return\s+(?:setmetatable\()?\s*(\w+)", lines[j])
                name = mm.group(1) if mm else None
                break
        tables = []          # (name, first line, last line) of table literals at the left edge
        for j, l in enumerate(lines):
            if s.ind[j] != 0:
                continue
            mm = re.match(r"(?:local\s+)?([\w.]+)\s*=\s*(?:[\w.]+\()?\{\s*$", l) or re.match(r"(return)\s+(?:[\w.]+\()?\{\s*$", l)
            if mm:
                e = j + 1
                while e < len(lines) and s.ind[e] != 0:
                    e += 1
                tables.append((mm.group(1), j, e))
            mm = re.match(r"function\s+(\w+)[.:](\w+)\s*\(", l) or re.match(r"(\w+)\.(\w+)\s*=\s*function\s*\(", l)
            if mm:
                if name is None or mm.group(1) == name:
                    self.fns.append((mm.group(2), j))
                continue
            mm = re.match(r"(\w+)\.(\w+)\s*=\s*(.*)$", l)
            if mm and mm.group(1) == name:
                self.keys.setdefault(mm.group(2), self.short(raw[j].split("=", 1)[1]))
                self.at.setdefault(mm.group(2), j)
        pick = [t for t in tables if t[0] in (name, "return")] or sorted(tables, key=lambda t: t[1] - t[2])[:1]
        for _, a, b in pick:
            for j in range(a + 1, b):
                if s.ind[j] == 4:
                    mm = re.match(r"\s+(\w+|\[[^\]]+\])\s*=\s*(.*)$", lines[j])
                    if mm:
                        k, v = (x.strip() for x in raw[j].split("=", 1))
                        if v.startswith("function"):
                            self.fns.append((k, j))
                        else:
                            self.keys.setdefault(k, self.short(v))
                            self.at.setdefault(k, j)
        self.numbers = len(re.findall(r"=\s*-?[\d.]+(?:e\+?\d+)?\s*[,;\n]", s.m))
        inner = Counter(w.lower() for w in re.findall(r"\b(\w+)\s*=\s*(?:-?[\d.]|\{|function)", s.m))
        self.score = sum(min(v, 30) for k, v in inner.items() if PRICE_WORD.search(k)) + 4 * sum(1 for f, _ in self.fns if FN_WORD.search(f))

    @staticmethod
    def short(v):
        v = v.strip().rstrip(",;")
        return v if re.fullmatch(r"-?[\d.]+(e\+?\d+)?|\"[^\"]{0,24}\"|true|false", v) else ""

    def nested(self, j, n=6):
        """names inside the table that opens on line j"""
        s, out = self.s, []
        if not s.mlines[j].rstrip().endswith("{"):
            return cut(s.lines[j].split("=", 1)[1].strip().rstrip(",;"), 48)
        for k in range(j + 1, len(s.mlines)):
            if s.ind[k] < 0:
                continue
            if s.ind[k] <= s.ind[j]:
                break
            if s.ind[k] == s.ind[j] + 4:
                m = re.match(r"\s+(\w+|\[\"[^\"]+\"\])\s*=\s*(.*)$", s.lines[k])
                if m:
                    out.append(m.group(1) + (f"={self.short(m.group(2))}" if self.short(m.group(2)) else ""))
        out = uniq(out)
        return "{" + ", ".join(out[:n]) + (f" +{len(out) - n}" if len(out) > n else "") + "}" if out else "{list}"

    def key_text(self, n):
        ks = list(self.keys.items())
        return ", ".join(k + (f"={v}" if v else "") for k, v in ks[:n]) + (f" (+{len(ks) - n})" if len(ks) > n else "")


# ---------------------------------------------------------------- the draft

class Draft:
    def __init__(self, d, full):
        self.d, self.full, self.out = d, full, []

    def w(self, s=""):
        self.out.append(self.d.hide(s))

    def lst(self, items, n, line=lambda x: x, what="more"):
        items = list(items)
        n = len(items) if self.full else n
        for x in items[:n]:
            self.w("- " + line(x))
        if len(items) > n:
            self.w(f"- ... {len(items) - n} {what} (--full shows all)")

    def grep(self, pat, pool, per=2, skip=None):
        """[(script, line index, text)] with at most `per` lines a file"""
        rx, out = re.compile(pat), []
        for s in pool:
            n, last = 0, -1
            for m in rx.finditer(s.m):
                j = s.line_of(m.start())
                if j != last and not (skip and re.search(skip, s.lines[j])):
                    last = j
                    out.append((s, j, cut(s.lines[j], 130)))
                    n += 1
                    if n >= per and not self.full:
                        break
        return out

    def build(self):
        d = self.d
        self.net = Net(d)
        client = [s for s in d.own if CLIENT.search(s.path)]
        self.mods = sorted((Module(s) for s in d.own if s not in client), key=lambda m: -m.score)
        shared = [m.s for m in self.mods]
        good = [m for m in self.mods if m.score >= 6 or (m.numbers > 5 and m.score > 2)]
        self.w(f"# Facts draft: {os.path.basename(os.path.normpath(d.root))}")
        self.w()
        self.w("Made by dump_index.py out of a client dump. NOT CHECKED: it says what the client code says. Server rules (price per bulk item, rate limits, distance checks) are in no dump.")
        self.w("`file:line` = `scripts/<file>`. `<me>` = the player who dumped. Copy what you verified into FACTS.md, never this file as a whole.")
        self.w()
        self.game()
        self.folder()
        self.network()
        self.config(good)
        self.state(client, shared)
        self.numbers(shared)
        self.world()
        self.timers(good)
        self.rest()
        return "\n".join(self.out).rstrip() + "\n"

    def game(self):
        d = self.d
        ver = []
        for s in d.own:
            m = re.search(r"^(?:\s{0,4}|\w+\.)(?:GameVersion|Version|VERSION|version|BuildVersion|UpdateVersion)\s*=\s*(\"[^\"\n]{1,30}\"|[\d.]+)", s.src, re.M)
            if m:
                ver.append(f"{m.group(1)} ({s.file}:{s.line_of(m.start(1)) + 1})")
        self.w("## 1. Game")
        self.w(f"- Place id: {d.place or 'NOT IN THIS DUMP'}; name of the place: {d.gname or '?'}; creator: {d.creator or '?'}; place version: {d.placever or 'not in the dump (read game.PlaceVersion live)'}")
        self.w(f"- Version text in the code: {'; '.join(ver[:4]) or 'none found'}")
        self.w(f"- Dump layout {d.layout}; " + "; ".join(d.notes))
        self.w(f"- Workspace.StreamingEnabled: {d.streaming if d.streaming is not None else 'not in the dump (when true, far parts are nil until you are near: read it live)'}")
        self.w()

    def folder(self):
        d = self.d
        self.w("## 2. What is in the folder")
        parts = []
        for e in sorted(os.scandir(d.root), key=lambda e: e.name):
            if e.is_dir():
                fs = list(os.scandir(e.path))
                parts.append(f"{e.name}/ {len(fs)} files, {human(sum(x.stat().st_size for x in fs if x.is_file()))}")
            else:
                parts.append(f"{e.name} {human(e.stat().st_size)}")
        self.w("- " + "; ".join(parts))
        self.w(f"- {d.count} instances ({d.broken} empty or broken records): " + ", ".join(f"{k} {v}" for k, v in d.top.most_common(8)))
        self.w(f"- {d.script_files} script files: {len(d.own)} of the game, {len(d.scripts) - len(d.own)} library, {d.core} Roblox standard, "
               f"{d.dups} second copies (the Starter copy of a running script), {d.empty} empty")
        if d.failed:
            self.w(f"- NOT DECOMPILED: {', '.join(d.failed[:10])}")
        self.w("- Biggest game scripts: " + ", ".join(f"{s.file} {len(s.src) // 1000}K" for s in sorted(d.own, key=lambda s: -len(s.src))[:18]))
        where = Counter(".".join(s.path.split(".")[:4 if s.path.startswith("Players") else 2]) for s in d.own)
        self.w("- Where they live: " + ", ".join(f"{k} {v}" for k, v in where.most_common(10)))
        self.w()

    def call_line(self, e, guard=True):
        t = f"`{e['name']}({cut(e['text'], 170)})` {e['where'][0]}" + (f" +{len(e['where']) - 1}" if len(e["where"]) > 1 else "")
        if e["flags"]:
            t = "**" + ", ".join(e["flags"]) + "** " + t
        ty = self.net.defs.get(e["name"])
        if ty and guard and "{" in ty[1] and "{" not in e["text"]:
            t += f" type {ty[1]}"
        if guard and e["origins"]:
            t += " | " + "; ".join(e["origins"])
        if guard and e["guards"]:
            t += " | if " + " AND ".join(cut(x, 90) for x in e["guards"][:3])
        if e["via"]:
            t += " | via " + " < ".join(e["via"])
        return cut(t, 440)

    def fold(self, calls):
        """a remote with many actions: at most two full lines for each first argument"""
        many = {n for n, k in Counter(e["name"] for e in calls).items() if k >= 8}
        out, seen = [], OrderedDict()
        for e in calls:
            v = re.match(r"(?:\{ \w+ = )?\"([^\"]+)\"(?:, \"([^\"]+)\")?", e["text"])
            if self.full or e["name"] not in many or not v:
                out.append(self.call_line(e))
                continue
            k = (e["name"], v.groups())
            seen.setdefault(k, []).append(e)
            if len(seen[k]) == 1:
                out.append(k)
        res = []
        for x in out:
            if isinstance(x, str):
                res.append(x)
                continue
            es = seen[x]
            res += [self.call_line(e) for e in es[:2]]
            if len(es) > 2:
                res[-1] += f" | {len(es) - 2} more with this first argument: " + cut(", ".join(e["where"][0] for e in es[2:]), 160)
        return res

    def network(self):
        d, net = self.d, self.net
        self.w("## 3. Network layer")
        for name, files, insts, seen in net.libs:
            own = [s.file for s in files if s in net.pmods] or [s.file for s in files]
            self.w(f"- LIBRARY: {name}" + ("" if seen else " (the pattern for this library was only tested on made-up code: check the calls)") +
                   (f"; code: {', '.join(own[:4])}" if own else "") + (f"; carrier remotes: {', '.join(insts[:4])}" if insts else ""))
        if not net.libs:
            self.w("- No packet library recognised: plain remotes.")
        if net.pmods:
            self.w("- Packet module: " + ", ".join(f"{s.file} (`{s.path}`)" for s in net.pmods) + f", {len(net.defs)} packets. Send through this module's own function, never through the carrier remote (it packs buffers).")
        c = Counter(net.remotes.values())
        self.w("- Remotes of the game: " + (", ".join(f"{v} {k}" for k, v in c.items()) or "none") + ". " + cut(", ".join(k.replace("ReplicatedStorage", "RS") for k in net.remotes), 700))
        rl = self.rates()
        if rl:
            self.w(f"- RATE LIMITS are written in the client, {len(rl)} entries (stay at 80 % of each): " + "; ".join(rl if self.full else rl[:60]) + ("" if self.full or len(rl) <= 60 else f" ... +{len(rl) - 60}"))
        if net.wrappers:
            self.w("- Send helpers (the calls below are already followed through them): " + cut("; ".join(f"{w}({p}) -> {r}, {at}" for (w, at), (p, r, n) in net.wrappers.items()), 900))
        bad = [e for e in net.calls if any(f.split(" in the")[0].isupper() for f in e["flags"])]
        look = [e for e in net.calls if e not in bad and e["flags"]]
        ok = [e for e in net.calls if not e["flags"]]
        self.w()
        self.w(f"### 3a. Client to server calls that look usable ({len(ok)})")
        self.w("Arguments exactly as the client sends them. `if` = what the client checks first: your script must check the same.")
        for n, k in Counter(e["name"] for e in ok).most_common(3):
            if k >= 8:
                self.w(f"- `{n}` carries {k} different calls: put them on the allow list by FIRST ARGUMENT, not only by name.")
        self.lst(self.fold(ok), 110, lambda x: x, "more calls")
        self.w()
        self.w(f"### 3b. Read the call site before use ({len(look)})")
        self.lst(look, 20, self.call_line)
        self.w()
        self.w(f"### 3c. NEVER send ({len(bad)}): Robux, premium currency, group, like, favourite, admin, telemetry, acknowledgements")
        by = OrderedDict()
        for e in bad:
            by.setdefault((e["name"], ", ".join(f for f in e["flags"] if f.isupper())), []).append(e)
        self.lst(by.items(), 40, lambda kv: cut(f"**{kv[0][1]}** `{kv[0][0]}`" + (f" {len(kv[1])} calls" if len(kv[1]) > 1 else "") + ": " +
                                                "; ".join(f"({cut(e['text'], 60)}) {e['where'][0]}" for e in kv[1]), 99999 if self.full else 420))
        lis = [k for k in net.unsent if k.rsplit(".", 1)[-1] in net.listen]
        non = [k for k in net.unsent if k not in lis and k not in net.carrier]
        self.w(f"- Server to client only (listen, never fire): {cut(', '.join(k.rsplit('.', 1)[-1] for k in lis), 500) or 'none'}")
        self.w(f"- In the game but in no client script (dead, or a trap: never fire): {cut(', '.join(non), 600) or 'none'}")
        if net.defs:
            sent = {e["name"] for e in net.calls}
            rest = [k for k in net.defs if k not in sent]
            self.w(f"- Packets the client never sends ({len(rest)}; + = it listens to them): {cut(', '.join(('+' if k in net.listen else '') + k for k in rest), 900)}")
        pr = self.grep(PROMPT.pattern, d.own, 1)
        self.w(f"- Robux prompts are opened in: {cut(', '.join(f'{s.file}:{j + 1}' for s, j, _ in pr), 400) or 'no script'}. Do not press the buttons or stand on the pads that lead there.")
        self.w()

    def rates(self):
        """remote tables that carry their own limits: Name = { kind = ..., rate = 2, burst = 4 }"""
        out = []
        for s in self.d.own:
            hits = list(re.finditer(r"\b[rR]ate\s*=\s*([\d.]+)", s.m))
            if len(hits) < 5 or not re.search(r"\b[bB]urst\s*=", s.m):
                continue
            for m in hits:
                j = s.line_of(m.start())
                own = re.match(r"\s*(\w+)\s*=\s*(?:[\w.]+\()?\{", s.mlines[j])
                a, b = j, j + 1
                if not own:
                    for k, _ in s.chain(j):
                        own = re.match(r"\s*(\w+)\s*=\s*(?:[\w.]+\()?\{", s.mlines[k])
                        if own:
                            a, b = k, k + 1
                            while b < len(s.mlines) and (s.ind[b] < 0 or s.ind[b] > s.ind[k]):
                                b += 1
                            break
                bu = re.search(r"\b[bB]urst\s*=\s*([\d.]+)", "\n".join(s.mlines[a:b]))
                if own:
                    out.append(f"{own.group(1)} {m.group(1)}/s" + (f" burst {bu.group(1)}" if bu else ""))
        return out

    @staticmethod
    def d_val(m, k):
        return m.keys[k] or m.nested(m.at[k])

    def config(self, good):
        self.w("## 4. Config modules (prices, growth, caps, requirements)")
        self.w("Sorted by how much price-like data they hold. Load the module (live or in the bench) instead of copying numbers.")

        def line(m):
            f = [n for n, _ in m.fns if FN_WORD.search(n)]
            return cut(f"{m.s.file} {max(1, len(m.s.src) // 1000)}K `{m.s.path}`: {m.key_text(14) or '(no plain table)'}" +
                       (f" | functions: {', '.join(f[:10])}" + (f" (+{len(f) - 10})" if len(f) > 10 else "") if f else ""), 420)
        self.lst(good, 40, line, "more modules")
        for m in good[:3]:
            f = [f"{n} :{j + 1}" for n, j in m.fns if FN_WORD.search(n)]
            if len(m.keys) > 40 or len(f) > 14:
                ks = [k for k in m.keys if PRICE_WORD.search(k)]
                self.w(f"- Price-like names of {m.s.file} (:line): " + cut("; ".join(f"{k} :{m.at[k] + 1} {self.d_val(m, k)}" for k in ks), 99999 if self.full else 2600))
                self.w(f"- Price-like functions of {m.s.file}: " + cut(", ".join(f), 99999 if self.full else 1300))
        self.w()
        self.w("### 4a. Formulas (powers) in shared code")
        pool, rx = [m.s for m in self.mods if not m.s.lib and not BIGNUM.match(m.s.name)], r"\^\s*[\w(]|math\.(?:pow|exp)\(|[.:](?:pow|powf|log)\("
        skip = r"\^ 2\b|10 \^ \(?math\.floor|btest|sqrt|^local math_log|Ease|Bounce"
        pw = [x for x in self.grep(rx, pool[:2], 12, skip) + self.grep(rx, pool[2:], 4, skip)
              if not re.search(r"Bignum|BigNum|Tween|Ease|Spring|RichText|\.(Short|Math|Format\w*|NumberFormat\w*)$", x[0].path)]
        self.lst(pw, 32, lambda x: f"{x[0].file}:{x[1] + 1} {x[2]}")
        self.w()
        self.w("### 4b. Unlock and requirement functions (hidden conditions)")
        gates = []
        for m in self.mods:
            f = [f"{n} :{j + 1}" for n, j in m.fns if GATE_WORD.search(n)]
            c = OrderedDict()
            for x in re.finditer(r"\b(requirement|required|unlock|unlocked|needs|condition|minLevel|\w*Requirement|Require\w*)\s*=\s*(?:function|\{|[\d\"])", m.s.m):
                c.setdefault(x.group(1), []).append(m.s.line_of(x.start()) + 1)
            f += [f"field {k} x{len(v)} (:{v[0]})" for k, v in c.items()]
            if f:
                gates.append(f"{m.s.file}: " + cut(", ".join(f), 200))
        self.lst(gates, 22)
        self.w()

    def state(self, client, shared):
        d = self.d
        self.w("## 5. Where the player's state lives")
        found = False
        store = [s for s in d.scripts if re.search(r"^(DataService|DataServiceClient|Replica|ReplicaController|ReplicaClient|ReplicaServiceClient|ClientData|PlayerData|DataController|DataClient|"
                                                  r"ProfileStore|ProfileService|Data|Template|DataTemplate|DefaultData|SaveTemplate|State|PlayerState)$", s.name)]
        for s in store[:8]:
            use = sum(1 for o in d.own if o is not s and re.search(r"\b" + s.name + r"\b", o.m))
            m = Module(s)
            self.w(f"- Data module {s.file} `{s.path}` (named in {use} scripts)" + (f": {cut(m.key_text(24), 330)}" if m.keys and not s.lib else ""))
            found = True
        t = [s for s in store if not s.lib and re.search(r"\btemplate\b", s.m, re.I) and len(self.template(s)) > 60]
        if t:
            self.w(f"- {', '.join(s.file for s in t[:3])} holds the template of a new player: every path and its start value. Read it whole, it is the list of paths for Ctx.val.")
            self.w("- Template paths: " + cut(self.template(t[0]), 99999 if self.full else 2600))
        if d.stats:
            found = True
            self.w("- leaderstats: " + ", ".join(f"{p[-1]} ({c}, {cut(v, 24)})" for p, c, v in d.stats) + ". A StringValue is display text (rounded): find the exact number elsewhere.")
        if d.values:
            found = True
            self.w(f"- Value objects under the player ({len(d.values)}): " + cut(", ".join(f"{'.'.join(p[2:])}={cut(v, 16)}" for p, c, v in d.values), 700))
        reads = Counter()
        for s in client + shared:
            for m in re.finditer(r"GetAttribute(?:ChangedSignal)?\(\s*\"([^\"]+)\"", s.src):
                reads[m.group(1)] += 1
        unset = Counter()
        for s in client + shared:
            for m in re.finditer(r"\b(?:LocalPlayer|[Pp]layer|plr):GetAttribute(?:ChangedSignal)?\(\s*\"([^\"]+)\"", s.src):
                if m.group(1) not in d.attrs:
                    unset[m.group(1)] += 1
        if d.attrs:
            found = found or len(d.attrs) > 6
            items = sorted(d.attrs.items(), key=lambda kv: (-reads[kv[0]], kv[0]))
            self.w(f"- Attributes on LocalPlayer ({len(items)}, value at dump time, most used first): " + cut(", ".join(f"{k}={cut(str(v), 18)}" for k, v in items), 99999 if self.full else 3000))
            if unset:
                self.w(f"- Player attributes the client reads that were not set in the dump ({len(unset)}): " + cut(", ".join(k for k, _ in unset.most_common()), 99999 if self.full else 700))
            js = [k for k, v in items if isinstance(v, str) and v[:1] in ("{", "[")]
            if js:
                self.w(f"- JSON text inside attributes (decode it): {', '.join(js[:20])}")

            def rich(a):
                return sum(math.log10(1 + abs(v)) for v in a.values() if isinstance(v, (int, float)) and not isinstance(v, bool))
            best = max(d.others.values(), key=rich, default=None)
            if best and len(best) > 6:
                diff = [k for k in best if best[k] != d.attrs.get(k) and str(best[k])[:1] not in ("{", "[")]
                self.w("- A more advanced player in the same dump, values that differ: " + cut(", ".join(f"{k}={cut(str(best[k]), 14)}" for k in sorted(diff, key=lambda k: -reads[k])), 700))
        if reads and len(d.attrs) <= 6:
            self.w("- Attribute names the scripts read: " + cut(", ".join(f"{k} x{v}" for k, v in reads.most_common(40)), 700))
        if d.guis:
            self.w("- ScreenGuis: " + cut(", ".join(uniq(d.guis)), 500))
        num = [(p, t) for p, c, t in d.gui_texts if re.search(r"\d", t) and len(t) < 40 and
               re.search(r"cash|coin|money|gem|token|level|rebirth|balance|currency|energy|power|strength|wins", ".".join(p), re.I)]
        if num:
            once = OrderedDict((t, p) for p, t in reversed(num) if "Template" not in p and "\\" not in t)
            self.w("- PlayerGui texts with numbers (last resort, rounded): " + "; ".join(f"{cut('.'.join(p), 70)} = {t}" for t, p in list(once.items())[::-1][:7]))
        if not found:
            self.w("- NOTHING FOUND by name: search the client scripts for the function that updates the money text, and follow it back.")
        self.w()

    @staticmethod
    def template(s):
        """top keys and their children of the biggest table at the left edge"""
        best = (0, 0)
        for j, l in enumerate(s.mlines):
            if s.ind[j] == 0 and re.search(r"\{\s*$", l):
                e = j + 1
                while e < len(s.mlines) and s.ind[e] != 0:
                    e += 1
                best = max(best, (e - j, j))
        n, a = best
        m, out = Module.__new__(Module), []
        m.s = s
        for j in range(a + 1, a + n):
            k = re.match(r" {4}(\w+) = (.*)$", s.lines[j])
            if k and not k.group(2).startswith("function"):
                out.append(k.group(1) + (m.nested(j, 60) if k.group(2).startswith("{") else "=" + k.group(2).rstrip(",")))
        return ", ".join(out)

    def numbers(self, shared):
        d = self.d
        self.w("## 6. Big numbers and number texts")
        hit = [s for s in d.scripts if BIGNUM.match(s.name)] or [s for s in d.scripts if all(x in s.m for x in ("__add", "__lt", "__mul")) and not re.search(r"CFrame|Vector", s.name)]
        for s in hit[:4]:
            fns = uniq(re.findall(r"function\s+\w+[.:](\w+)\s*\(", s.m) + [n for n, _ in Module(s).fns])
            self.w(f"- NUMBER CLASS {s.file} `{s.path}`: functions {cut(', '.join(fns), 300)}. Never compare its values with < or >; plug it into Ctx.num, Ctx.lg, Ctx.gte.")
        top, at = 0, ""
        for s in shared:
            for m in re.finditer(r"(?<![\w#.])\d+(?:\.\d+)?e\+?(\d{2,4})(?!\w)", s.src):
                if int(m.group(1)) > top and not (s.src[m.start() - 1] in "\"'" and len(m.group()) == 6 and not hit):
                    top, at = int(m.group(1)), f"{s.file}:{s.line_of(m.start()) + 1}"
        self.w(f"- Biggest exponent written in shared code: 1e{top} {at}" + (" (over 1e308: plain numbers overflow, work with log10)" if top > 308 else " (plain numbers are enough as far as the constants show)"))
        suf = [s for s in d.scripts if re.search(r"\"K\",\s*\"M\",\s*\"B\"|\"k\",\s*\"m\",\s*\"b\"|\bK\s*=\s*(1e3|1000)\b|\"Qa\"", s.src)]
        self.w("- Short number texts (K, M, B, Qa) come from: " + (", ".join(s.file for s in suf[:8]) or "nothing found; look for the function that writes the money label"))
        self.w()

    def world(self):
        d = self.d
        self.w("## 7. Places to stand, press or touch")
        if not d.top.get("Workspace"):
            self.w("- NO WORKSPACE in this dump: positions must come from a new dump or live.")
        mine = {f"{k}{v}" for k, v in d.attrs.items() if isinstance(v, (int, float)) and not isinstance(v, bool) and 0 < v < 100 and re.fullmatch(r"[A-Z][a-z]+", k)}
        g, raw = OrderedDict(), {}
        for r in d.places:
            p = r["path"]
            if r["size"] and max(r["size"]) > 400:
                continue
            tail = tuple(sorted((k, v) for k, v in r["attrs"].items() if isinstance(v, str) and len(v) < 30 and not k.startswith("RBX_")))
            same = raw.setdefault((r["kind"], p), tail) == tail
            k = (r["kind"], re.sub(r"\d+", "#", ".".join(p[:-1])) + "." + p[-1], "" if same else tail)
            own = bool(mine & set(p))
            if k in g:
                g[k]["n"] += 1
                if (r["pos"] and not g[k]["pos"]) or (own and not g[k]["own"]):
                    g[k].update({x: r[x] for x in ("pos", "size", "yaw", "path", "attrs", "note")}, own=own)
            else:
                g[k] = dict(r, n=1, own=own)
        have = {k[1] for k in g if k[0] not in ("name", "target")}
        def seen(r):
            return {k: v for k, v in r["attrs"].items() if not k.startswith("RBX_") and v is not None}
        inner = {}
        for r in g.values():
            if r["pos"] and r["size"] and seen(r):
                for n in range(2, len(r["path"])):
                    inner.setdefault(tuple(r["path"][:n]), []).append(r)
        rows = []
        for (kind, key, _), r in g.items():
            if kind == "attribute" and (r["note"] or not r["size"]):
                kid = next((c for c in inner.get(tuple(r["path"]), []) if seen(c).items() <= seen(r).items()), None)
                if kid:                    # the pad inside is listed: give it the attributes of its model
                    kid["attrs"] = seen(r)
                    continue
            if kind == "target":
                continue
            if kind == "name" and (key in have or any(key.startswith(h + ".") or h.startswith(key + ".") for h in have)):
                continue
            rows.append((r["prio"], -min(len(r["attrs"]), 3), len(r["path"]), r))
        rows.sort(key=lambda x: x[:3])
        per, keep, left = Counter(), [], 0
        for _, _, _, r in rows:
            zone = (r["kind"], re.sub(r"\d+", "#", ".".join(r["path"][:-1])[:60]), "Hitbox" in r["path"][-1] or "Price" in r["attrs"])
            per[zone] += 1
            if per[zone] <= (16 if r["prio"] < 3 else 10) or self.full:
                keep.append(r)
            else:
                left += 1
        if rows:
            n = Counter(r["kind"] for _, _, _, r in rows)
            self.w(f"- Found: {', '.join(f'{v} {k}' for k, v in n.items())}. Folders that differ only by a number are one line (xN; own = of the player who dumped). size = X, Y, Z of the part; turned = degrees around Y (a turned pad is a turned box).")

        def pl(r):
            a = {k: ("<user id>" if re.search(r"owner|user", k, re.I) and isinstance(v, (int, float)) and v > 1000 else v) for k, v in r["attrs"].items() if not k.startswith("RBX_")}
            t = f"[{r['kind']}] {'.'.join(r['path'][1:] if r['path'][0] == 'Workspace' else ('RS',) + r['path'][1:])}" + (f" x{r['n']}" if r["n"] > 1 else "") + (" (own)" if r["own"] else "") + f" {fmt(r['pos'])}"
            t += f" size {fmt(r['size'])}" if r["size"] else ""
            t += f" turned {r['yaw']}" if r["yaw"] is not None else ""
            t += " {" + cut(", ".join(f"{k}={v}" for k, v in a.items()), 110) + "}" if a else ""
            return cut(t + (f" ({r['note'].strip()})" if r["note"].strip() else ""), 300)
        self.lst(keep, 62, pl, f"more places, {left} left out next to similar ones")
        goal = OrderedDict()
        for r in d.places:
            if r["kind"] == "target" and r["pos"]:
                goal.setdefault(".".join(r["path"][1:-1]), OrderedDict()).setdefault(r["path"][-1], r["pos"])
        for k, v in list(goal.items())[:4]:
            self.w(f"- Teleport targets in {k}: " + cut(", ".join(f"{n} {fmt(p)}" for n, p in v.items()), 99999 if self.full else 900))
        self.w("- NOT in the dump: objects made later by client or server, reach and hold time of prompts (v1), the server's distance limits." + ("" if d.tags else " No CollectionService tags in this layout: names below come from the scripts."))
        tag = Counter()
        for s in d.own:
            for m in re.finditer(r"(?:GetTagged|GetInstanceAddedSignal|HasTag)\([^\"()]*\"([^\"]+)\"", s.src):
                tag[m.group(1)] += 1
        if tag or d.tags:
            self.w("- Tags: " + cut(", ".join(f"{k} x{v}" for k, v in (d.tags or tag).most_common(40)), 600))
        dist = [x for x in self.grep(r"Magnitude\s*[<>]=?\s*[\w.]+|DistanceFromCharacter\(|[<>]=?\s*[\w.]*(?:Range|RANGE|Radius|RADIUS|Reach|REACH)\b", d.own, 2) if not re.search(r"Camera|Sound|L[oO][dD]|Fade|Canvas|[<>]=? 0\.\d+\b|<=? 0 and|\.Unit\b", x[2]) and not re.search(r"Cutscene|Animation|Camera", x[0].name)]
        send = {e["s"].file for e in self.net.entries}
        dist.sort(key=lambda x: x[0].file not in send)
        self.w("- Distances the client checks" + (":" if dist else ": none found"))
        self.lst(dist, 14, lambda x: f"{x[0].file}:{x[1] + 1} {x[2]}")
        self.w()

    def timers(self, good):
        d = self.d
        self.w("## 8. Cooldowns, timers, dates")
        pri = [(re.compile(r"cool_?down", re.I), 0), (re.compile(r"(interval|every|refresh|respawn|restock|period)", re.I), 1),
               (re.compile(r"(minutes|hours|seconds|duration|timeout|lifetime|expire)", re.I), 2)]
        rows, score = [], {m.s.file: m.score for m in good}
        for s in d.own:
            if re.search(r"Anim|Camera|Sound|Tween|Effect|Clip|Look|Theme|Cinematic|Icon|Music", s.name):
                continue
            for m in re.finditer(r"\b(\w+)\s*=\s*(-?[\d.]+(?:e\d+)?(?:\s*\*\s*[\d.]+)*|\{\s*[\d.]+[^{}\n]{0,60}\})\s*[,;\n]", s.m):
                for pat, p in pri:
                    if pat.search(m.group(1)) and m.group(2) != "0" and not re.search(r"HoldDuration|^Lifetime|^LIFETIME", m.group(1)) and not (p == 2 and s.file not in score):
                        rows.append((p, s.file not in score, -score.get(s.file, 0), s.file, s.line_of(m.start(1)) + 1, m.group(1), m.group(2)))
                        break
        by = OrderedDict()
        for r in sorted(rows):
            by.setdefault(r[3], []).append(f"{r[5]}={r[6]} (:{r[4]})")
        self.lst(by.items(), 22, lambda kv: cut(f"{kv[0]}: " + ", ".join(kv[1]), 260), "more files")
        send = {e["s"].file for e in self.net.entries}
        clk = self.grep(r"(os\.clock|tick|time|GetServerTimeNow|os\.time)\(\)\s*-\s*[\w.\[\]]+\s*[<>]=?|[<>]=?\s*(os\.clock|tick)\(\)\s*-", [s for s in d.own if s.file in send], 2)
        self.w("- Time gates in scripts that send something (the client's own send limit)" + (":" if clk else ": none found"))
        self.lst(clk, 12, lambda x: f"{x[0].file}:{x[1] + 1} {x[2]}")
        dates = set()
        for s in d.own:
            for m in re.finditer(r"\b(1[78]\d{8})\b", s.m):
                j = s.line_of(m.start())
                if not re.search(r"time|date|end|start|until|event|expire|release|update|\bat\b|At\b|clock|since", s.lines[j], re.I) or re.search(r"\bid\b|asset|price", s.lines[j], re.I):
                    continue
                t = datetime.datetime.fromtimestamp(int(m.group(1)), datetime.timezone.utc)
                dates.add(f"{t:%Y-%m-%d %H:%M} UTC {s.file}:{j + 1} {cut(s.lines[j], 70)}")
        if dates:
            self.w("- Dates in the code (events that start or end):")
            self.lst(sorted(dates, reverse=True), 8)
        self.w()

    def rest(self):
        d, net = self.d, self.net
        self.w("## 9. Codes")
        for e in [e for e in net.calls if re.search(r"\bcodes?\b|redeem", words(e["name"] + " " + e["text"])) and not e["flags"]][:4]:
            self.w(f"- Sent as `{e['name']}({cut(e['text'], 100)})` {e['where'][0]}")
        self.lst(self.grep(r"\b(?:Codes|codes|CODES|PromoCodes)\s*=\s*\{", d.own, 2), 4, lambda x: f"{x[0].file}:{x[1] + 1} {x[2]}")
        say = []
        for p, c, t in d.gui_texts + d.world_texts:
            for m in re.finditer(r"\b[Cc](?:ODE|ode)s?\b[:\s\"'“]+([A-Z0-9][A-Za-z0-9_!]{3,20})\b", t):
                if re.search(r"\d", m.group(1)) or m.group(1).isupper():
                    say.append(f"\"{m.group(1)}\" in the text \"{cut(t, 80)}\"")
        self.lst(uniq(say), 6)
        self.w("- " + ("The words above are only what the screen says." if say else "No code words in the dump.") + " The list of valid codes is normally on the server only: give the player a text field, do not invent codes.")
        self.w()

        self.w("## 10. Offline and AFK")
        pool = [s for s in d.own if not re.search(r"Anim|Sound|Icon|Theme|Clip", s.name)]
        off = self.grep(r"\b\w*(?:Offline|offline|OFFLINE)\w*\s*(?:=|\()", pool, 2)
        self.w("- Offline rewards:" + ("" if off else " nothing found"))
        self.lst(off, 7, lambda x: f"{x[0].file}:{x[1] + 1} {cut(x[2], 110)}")
        afk = self.grep(r"\b(?:\w*(?:Afk|AFK|afk)\w*|Idled|VirtualUser|onActivity|TeleportToPlaceInstance)\b|LocalPlayer:Kick\(", pool, 2)
        self.w("- AFK, kick and rejoin:" + ("" if afk else " nothing in the client. Roblox disconnects after about 20 minutes without input, the server may act earlier: measure."))
        self.lst(afk, 9, lambda x: f"{x[0].file}:{x[1] + 1} {cut(x[2], 120)}")
        self.w()

        self.w("## 11. Automatic things the game itself offers")
        autos = defaultdict(set)
        for s in d.own:
            for m in re.finditer(r"\b((?:Auto|auto)[A-Z_]\w{2,28})\b", s.src):
                if not re.match(r"(auto(matic)?size|autobutton|autolocal|autorotate|autoassign|autojump|autoscale|autocorrect|automaticcanvas)", m.group(1).lower()):
                    autos[m.group(1)].add(s.file)
        for k in d.attrs:
            if re.search(r"auto", k, re.I):
                autos[k].add("attribute")
        rows = sorted(autos.items(), key=lambda kv: (-len(kv[1]), kv[0]))
        self.w("- " + (cut("; ".join(f"{k} ({', '.join(sorted(v)[:2])}" + (f" +{len(v) - 2}" if len(v) > 2 else "") + ")" for k, v in rows), 1500) or "none found"))
        self.w("- For each: is it switched on by a setting, an upgrade or a pass? Skip those that need a pass. The free ones save server calls: use them first.")
        self.w()

        self.w("## 12. Leaderboards")
        lb = [s for s in d.own if re.search(r"leaderboard|TopList|Ranking", s.name, re.I)]
        self.w("- Modules: " + (", ".join(f"{s.file} `{s.path}`" for s in lb[:8]) or "none by name"))
        for s in lb:
            v = uniq(re.findall(r"\b(?:stat|key|board|Stat|Key|Board)\s*=\s*\"([^\"]{2,30})\"", s.src))
            if v:
                self.w(f"- {s.file} ranks: {', '.join(v[:20])}")
        gb = uniq(p[0] for p, _, _ in d.gui_texts if re.search(r"leader|LB_|richest|top\b", p[0], re.I))
        if gb:
            self.w("- Boards drawn in PlayerGui: " + cut(", ".join(gb), 300))
        for m in [m for m in self.mods if m.s in lb and m.keys][:3]:
            self.w(f"- {m.s.file}: " + cut("; ".join(f"{k} {self.d_val(m, k)}" for k in m.keys), 500))
        for m in self.mods:
            for k in m.keys:
                if re.search(r"leaderboard|boards$", k, re.I) and m.s not in lb:
                    self.w(f"- {m.s.file} has a `{k}` table")
        obj = OrderedDict()
        for r in d.places:
            t = ".".join(r["path"][1:4])
            a = [v for v in r["attrs"].values() if isinstance(v, str) and re.search(r"leader|LB_|richest|donor", v, re.I)]
            if a or re.search(r"leader|LB_|richest|donor", t, re.I):
                obj.setdefault(a[0] if a else re.sub(r"\d+", "#", t), r["pos"])
        if obj:
            self.w("- In the world: " + cut(", ".join(f"{k} {fmt(v)}" for k, v in obj.items()), 400))
        for e in [e for e in net.calls if re.search(r"leader|\btop\b|rank", words(e["name"])) and not e["flags"]][:3]:
            self.w(f"- Asked with `{e['name']}({cut(e['text'], 80)})` {e['where'][0]}")
        self.w()

        self.w("## 13. Still open (fill in by hand)")
        un = [e for e in net.calls if "not resolved" in e["name"]]
        if un:
            self.w(f"- {len(un)} calls whose remote could not be named: " + cut(", ".join(e["where"][0] for e in un), 300))
        if d.layout == "v1 partial":
            self.w("- The dump is not complete: dump again before you plan movement.")
        par = [e for e in net.calls if any("parameter" in o for o in e["origins"]) and not e["flags"]]
        if par:
            self.w(f"- {len(par)} calls pass on a parameter of a callback (often a client-side sequence number or the clicked object): read the site before you send. First: " + cut(", ".join(e["where"][0] for e in par), 260))
        self.w("- Live only: answer time of the server, rate limits, real reach of each call, whether pads repeat while standing, price of a bulk buy (per item or per press), when idle players are kicked, how late the state arrives after a send.")
        self.w("- The goal: what does the player want to be best at, and which number decides it?")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("dump")
    ap.add_argument("--out", default="FACTS_DRAFT.md")
    ap.add_argument("--full", action="store_true", help="no limits on the lists")
    a = ap.parse_args()
    for s in (sys.stdout, sys.stderr):
        if hasattr(s, "reconfigure"):
            s.reconfigure(encoding="utf-8", errors="replace")
    root = os.path.abspath(a.dump)
    if not os.path.isdir(root):
        sys.exit(f"no such folder: {root}")
    if not os.path.isdir(os.path.join(root, "scripts")):
        subs = [e.path for e in os.scandir(root) if e.is_dir() and os.path.isdir(os.path.join(e.path, "scripts"))]
        if len(subs) != 1:
            sys.exit("no scripts/ folder in there" + (". Dumps found: " + "; ".join(os.path.basename(x) for x in subs) if subs else ""))
        root = subs[0]
    d = Dump(root)
    dr = Draft(d, a.full)
    text = dr.build()
    with open(a.out, "w", encoding="utf-8", errors="replace", newline="\n") as f:
        f.write(text)
    n = dr.net
    print(f"{a.out}: {text.count(chr(10))} lines, {len(text) // 1000} KB, {time.time() - T0:.1f} s")
    print(f"place {d.place or '?'} | {d.count} instances | {len(d.own)} game scripts | {len(n.remotes)} remotes | {len(n.calls)} different calls, "
          f"{sum('not resolved' in e['name'] for e in n.calls)} not resolved | {len(n.defs)} packets | {len(d.places)} places")


if __name__ == "__main__":
    main()
