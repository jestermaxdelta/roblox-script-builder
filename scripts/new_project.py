#!/usr/bin/env python3
r"""Starts a script project from a client dump: copies assets/template, fills in the game, proves that the copy builds.

    python new_project.py --dump "<dump folder>" --work "<new folder>" [--name "Game Name"] [--slug short]
                          [--place 123,456] [--potassium "%LOCALAPPDATA%\Potassium"] [--no-check]

Name and place id are read from the dump (folder name, summary.txt or meta.json); what is not in there has to be given. The work folder must be new or empty: nothing is overwritten.
"""
import argparse, json, os, re, shutil, subprocess, sys
from pathlib import Path

TEMPLATE = Path(__file__).resolve().parent.parent / "assets" / "template"


STAMP = re.compile(r"_\d{4}-\d\d-\d\d_\d\d-\d\d-\d\d$")


def game_name(text: str) -> str:
    n = STAMP.sub("", text)
    n = re.sub(r"[\[(][^\])]*[\])]", " ", n)  # "[XMAS] Rarity RNG" -> "Rarity RNG"
    n = re.sub(r"[^\w\s&'!.-]", " ", n, flags=re.ASCII)
    return re.sub(r"\s+", " ", n).strip(" .-_")


def read_header(dump: Path) -> tuple:
    """(place id, name) as texts: summary.txt of version 1 or meta.json of version 2, empty when the dump has neither"""
    summary, meta = dump / "summary.txt", dump / "meta.json"
    if summary.is_file():
        found = re.search(r"^PlaceId:\s*(\d+)", summary.read_text("utf-8", "replace"), re.M)
        return (found.group(1) if found else ""), ""
    if meta.is_file():
        try:
            d = json.loads(meta.read_text("utf-8", "replace"))
            return str(d.get("placeId") or ""), str(d.get("game") or "")
        except (ValueError, AttributeError):
            pass
    return "", ""


def short(name: str) -> str:
    skip = {"a", "an", "the", "of", "to", "my", "your", "become", "run", "be"}
    words = [w for w in re.findall(r"[a-z0-9]+", name.lower())]
    keep = [w for w in words if w not in skip] or words
    return (keep[0] if keep else "game")[:12]


def lua(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def write(file: Path, title: str, blocks: list) -> None:
    file.write_text("\n\n".join([title] + blocks) + "\n", "utf-8")


def main() -> int:
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument("--dump", required=True)
    a.add_argument("--work", required=True)
    a.add_argument("--name")
    a.add_argument("--slug")
    a.add_argument("--place", help="place ids, comma separated; the first one is the start place")
    a.add_argument("--potassium", default=r"%LOCALAPPDATA%\Potassium")
    a.add_argument("--no-check", action="store_true")
    o = a.parse_args()

    dump, work = Path(o.dump).resolve(), Path(o.work).resolve()
    if not (dump / "scripts").is_dir():
        return fail(f"no scripts folder in {dump}: not a finished dump")
    if work.exists() and any(work.iterdir()):
        return fail(f"{work} is not empty")
    if dump == work or dump in work.parents:
        return fail("the work folder must not lie inside the dump")
    place, called = read_header(dump)
    places = [int(x) for x in re.findall(r"\d+", o.place or place)]
    if not places or not places[0]:
        return fail("this dump holds no place id (no summary.txt or meta.json with one, the dumper was stopped or only a few scripts were copied). "
                    "Give it: --place 123456, the number in the address of the game, roblox.com/games/123456")
    # version 1 of the dumper names the folder after the game and the time; the folder of version 2 can have any name
    name = o.name or game_name(dump.name if STAMP.search(dump.name) or not called else called)
    if not name:
        return fail("no name to read from the dump, give --name \"Game Name\"")
    if not o.name and name.lower() in ("dump", "dumps", "game", "scripts", "place", "place1", "new", "test", "data"):
        return fail(f"the dump calls it \"{name}\", that is no game name: give --name \"Game Name\" (and --slug)")
    slug = re.sub(r"[^a-z0-9_]", "", (o.slug or short(name)).lower())
    if not slug:
        return fail("the slug needs a-z or 0-9, give --slug")

    shutil.copytree(TEMPLATE, work, dirs_exist_ok=True, ignore=shutil.ignore_patterns("__pycache__", "*.pyc", "build", "out"))
    skeleton = work / "parts" / "00_skeleton.luau"
    src = skeleton.read_text("utf-8")
    table = "local GAME = { name = %s, slug = %s, version = \"0.1.0\", places = { %s }, prefix = %s }" % (
        lua(name), lua(slug), ", ".join(f"[{p}] = true" for p in places), lua(f"[{name}]"))
    src, n = re.subn(r"^local GAME = \{.*\}[^\n]*$", lambda _: table, src, count=1, flags=re.M)
    if n != 1:
        return fail("the GAME table was not found in parts/00_skeleton.luau")
    skeleton.write_text(src, "utf-8", newline="\n")

    probe = work / "tools" / "probe.luau"
    if probe.is_file():
        old = probe.read_text("utf-8")
        probe.write_text(re.sub(r'^(local SLUG = )"[^"]*"', lambda m: m.group(1) + lua(slug), old, count=1, flags=re.M), "utf-8", newline="\n")

    project = {"slug": slug, "name": name, "placeId": places[0], "work": work.as_posix(), "potassium": o.potassium, "dump": dump.as_posix()}
    (work / "project.json").write_text(json.dumps(project, indent=2, ensure_ascii=False) + "\n", "utf-8")
    (work / "NOTES.md").write_text(
        f"# {name}: decisions and measurements\n\nNewest at the bottom, each line with a time. Read it first after a break.\n\n"
        "## Goal of the player\n\n## Facts of the game (file and line in the dump)\n\n## Log\n", "utf-8")

    write(work / "FACTS.md", f"# {name}: facts from the dump", [
        "One line per fact with its source (script:line). \"Unknown\" is a good answer, a guess is not.",
        "## Player's own state (paths, value now)", "## Remotes: name, exact payload, call site, what the client checks before",
        "## Purchases and other calls that are never sent", "## Prices, caps, chances (module and formula)",
        "## Places: position, size, rotation", "## Resets: what each one takes and gives", "## Idle kick, rejoin, teleports",
        "## Leaderboards: top values in the dump", "## Contract: who owns which part, what 80_brain gets from each"])
    write(work / "LIVE_FACTS.md", f"# {name}: measured in the running game", [
        "Beats FACTS.md, the strategy and the simulator. Each line with a time.",
        "- Answer time per call:", "- Distance from which a call or touch counts:", "- Teleports hold:", "- Standing on a pad repeats:",
        "- Income per second of each place against the formula:", "- What a reset really takes:", "- A bonus stays after leaving:",
        "- Price per item or per press:", "- Idle player after 20 minutes:"])

    print(f"project  {work}\ngame     {name} (slug {slug}, place {', '.join(map(str, places))})")
    index = Path(__file__).with_name("dump_index.py")
    if index.is_file():
        r = subprocess.run([sys.executable, str(index), str(dump), "--out", str(work / "FACTS_DRAFT.md")], cwd=work, capture_output=True, text=True, encoding="utf-8", errors="replace")
        print("index    " + (r.stdout.strip().replace("\n", "\n         ") if r.returncode == 0 else "failed: " + r.stderr.strip()[-300:]))
    if o.no_check:
        return 0
    if not (shutil.which("lune") and shutil.which("luau-lsp")):
        print("lune or luau-lsp is missing: run `rokit install` in the project folder (rokit: github.com/rojo-rbx/rokit)")
    (work / "build").mkdir(exist_ok=True)
    r = subprocess.run([sys.executable, "assemble.py", "build/script.luau"], cwd=work, capture_output=True, text=True, encoding="utf-8", errors="replace")
    print("build    " + (r.stdout + r.stderr).strip()[-600:])
    if r.returncode:
        return fail("the fresh copy does not build")
    print("next     read FACTS_DRAFT.md, move what you checked into FACTS.md, then the game itself: parts/05_game.luau, parts/20_farm.luau, gamelib.luau, game/, sim/server.luau")
    print("         they still play the toy game. The delivered tests always do: they check the engine with the copy in tests/toy/, leave that alone")
    return 0


def fail(why: str) -> int:
    print("STOPPED: " + why, file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
