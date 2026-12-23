"""Copies the game's own modules from a client dump into game/, where the bench loads them.
usage: python pull_modules.py "<dump folder>" ReplicatedStorage/Shared [ReplicatedStorage/Packages/Bignum ...]
       python pull_modules.py "<dump folder>" --list          every ModuleScript folder of the dump with its number of modules
       python pull_modules.py "<dump folder>" ReplicatedStorage/Shared/Config=scripts/0101_Config.lua ...
Takes ModuleScripts, folders, value objects and attributes below each given path (games keep prices in all four) and writes
game/manifest.json. Running it again replaces what was pulled before, so name all paths in one call.
Path=file is for a dump that is only a few scripts, or for one module by hand: it adds or replaces this module and keeps the rest of game/."""
import collections, glob, json, os, re, shutil, sys

here = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.join(here, 'game')
MANIFEST = os.path.join(GAME, 'manifest.json')
PLAIN = {'Folder', 'Configuration', 'ModuleScript'}


def value(text):
    """a property as version 1 of the dumper writes it: numbers, true/false and quoted texts; anything else is left out"""
    if text in ('true', 'false'):
        return text == 'true'
    if re.match(r'^".*"$', text or '', re.S):
        return re.sub(r'\\(.)', lambda m: {'n': '\n', 't': '\t'}.get(m.group(1), m.group(1)), text[1:-1], flags=re.S)
    try:
        n = float(text)
        return int(n) if n == int(n) and abs(n) < 1e15 else n
    except (TypeError, ValueError, OverflowError):
        return None


def lines(files):
    for file in files:
        with open(file, encoding='utf-8', errors='replace') as f:
            for line in f:
                if line.strip():
                    yield json.loads(line)


def nodes(dump):
    """every instance of the dump as (path, class, id, value, attributes). Three layouts, the same that scripts/dump_index.py reads"""
    old = os.path.join(dump, 'data', 'nodes.ndjson')
    new = sorted(glob.glob(os.path.join(glob.escape(dump), 'nodes', 'nodes_*.ndjson')))
    if os.path.isfile(old):
        records = lines([old])
    elif new:  # version 2: a record names its parent by id
        paths = {}
        for d in lines(new):
            path = paths[d['id']] = paths.get(d.get('p'), ()) + (str(d.get('n')),)
            v = (d.get('props') or {}).get('Value')
            yield path, d.get('c'), d['id'], v if isinstance(v, (int, float, bool, str)) else None, d.get('attrs')
        return
    else:  # version 1, stopped before the end: one file for each instance
        data = os.path.join(dump, 'data')
        names = [n for n in os.listdir(data) if re.match(r'\d+_.*\.json$', n)] if os.path.isdir(data) else []
        files = [os.path.join(data, n) for n in sorted(names, key=lambda n: int(n.split('_', 1)[0]))]
        if not files:
            sys.exit('%s has no list of instances (data/nodes.ndjson, nodes/nodes_*.ndjson or data/<id>_<name>.json).\n'
                     'Is this the dump folder itself? When it is only a few scripts, name the place in the game and the file for each module:\n'
                     '  python pull_modules.py "<dump folder>" ReplicatedStorage/Shared/Config=scripts/0101_Config.lua' % dump)
        records = (dict(d, Id=os.path.basename(f).split('_', 1)[0]) for f in files for d in lines([f]))
    for d in records:
        if d.get('ClassName') and d.get('Path'):
            yield tuple(d['Path']), d['ClassName'], d['Id'], value((d.get('Props') or {}).get('Value')), d.get('Attributes')


def save(out):
    out.sort(key=lambda m: len(m['path']))  # parents first, the order of the dump inside one level
    with open(MANIFEST, 'w', encoding='utf-8', newline='\n') as f:
        f.write('[\n' + ',\n'.join(json.dumps(m, ensure_ascii=False) for m in out) + '\n]\n')
    print('game/: %d modules, %d other things' % (sum(1 for m in out if m['file']), sum(1 for m in out if not m['file'])))


def one_by_one(dump, pairs):
    """path=file: these modules join what is already in game/"""
    out = []
    if os.path.isfile(MANIFEST):
        with open(MANIFEST, encoding='utf-8') as f:
            out = json.load(f)
    os.makedirs(GAME, exist_ok=True)
    for pair in pairs:
        place, file = pair.split('=', 1)
        path = place.strip('/').split('/')
        source = next((p for p in (os.path.join(dump, file), file) if os.path.isfile(p)), None)
        if len(path) < 2:
            sys.exit('%s: the path starts with the service, for example ReplicatedStorage/Shared/Config' % place)
        if not source:
            sys.exit('no file %s, neither in %s nor here' % (file, dump))
        was = next((m for m in out if m.get('root', 'ReplicatedStorage') == path[0] and m['path'] == path[1:]), None)
        m = {'root': path[0], 'path': path[1:], 'class': 'ModuleScript', 'file': '_'.join(path[1:]) + '.lua'}
        if was and was.get('attrs'):
            m['attrs'] = was['attrs']
        shutil.copyfile(source, os.path.join(GAME, m['file']))
        if was:
            out[out.index(was)] = m
            if was['file'] and not any(x['file'] == was['file'] for x in out):
                os.remove(os.path.join(GAME, was['file']))
        else:
            out.append(m)
        print('%s %s' % ('replaced' if was else 'added', place))
    save(out)


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    dump, args = sys.argv[1], sys.argv[2:]
    if all('=' in a for a in args):
        return one_by_one(dump, args)
    if any('=' in a for a in args):
        sys.exit('either paths or path=file, not both in one call: first the paths, they replace game/, then the single files')
    wanted = [tuple(p.strip('/').split('/')) for p in args]
    if args[0] == '--list':
        count = collections.Counter('/'.join(path[:-1][:4]) for path, cls, _, _, _ in nodes(dump) if cls == 'ModuleScript')
        for path, n in sorted(count.items()):
            print('%4d  %s' % (n, path))
        return
    files = {}
    for f in os.listdir(os.path.join(dump, 'scripts')):
        m = re.match(r'(\d+)_.*\.lua$', f)  # .luac = only the bytecode came out, nothing to load
        if m:
            files[int(m.group(1))] = f
    out, seen, notes = [], set(), []
    hits = collections.Counter()
    for path, cls, ident, val, attributes in nodes(dump):
        root = next((w for w in wanted if path[:len(w)] == w), None)
        if len(path) < 2 or not root or not (cls in PLAIN or cls.endswith('Value')):
            continue
        if path in seen:
            notes.append('two things are called %s, only the first is used' % '/'.join(path))
            continue
        seen.add(path)
        hits[root] += 1
        m = {'root': path[0], 'path': list(path[1:]), 'class': cls, 'file': None}
        if cls == 'ModuleScript':
            m['file'] = files.get(int(ident))
            if not m['file']:
                notes.append('no source for %s: it needs a stub in gamelib.luau (G.STUBS)' % '/'.join(path[1:]))
        elif cls.endswith('Value'):
            m['value'] = val
        attrs = {k: v for k, v in attributes.items() if isinstance(v, (int, float, bool, str))} if isinstance(attributes, dict) else {}
        if attrs:
            m['attrs'] = attrs
        out.append(m)
    for w in wanted:
        if not hits[w]:
            sys.exit('nothing below %s in this dump (--list shows the folders)' % '/'.join(w))
    shutil.rmtree(GAME, ignore_errors=True)
    os.makedirs(GAME)
    for m in out:
        if m['file']:
            shutil.copyfile(os.path.join(dump, 'scripts', m['file']), os.path.join(GAME, m['file']))
    save(out)
    for n in notes[:20]:
        print('note:', n)


main()
