"""Puts parts/*.luau together into one script file.
usage: python assemble.py OUT [part files...]      no names = every file in parts/, sorted by name. A name with a folder in front
                                                   (tests/toy/parts/05_game.luau) is taken from there: the tests of the engine do that
       python assemble.py --where OUT LINE         which part a line number from an error message belongs to
A part may hold --<<PURE ... --PURE>> blocks: code without any Roblox service. They move into one LOGIC block at the marker
--@@LOGIC of 00_skeleton, in part order, so tests and the simulator can use them alone. The rest of a part runs inside
Ctx.part(name, function() ... end): a part that cannot start (the game renamed a module) must not take the others with it,
and each part gets its own 200 local variables."""
import os, re, sys

here = os.path.dirname(os.path.abspath(__file__))
pdir = os.path.join(here, 'parts')
SKELETON, MAIN = '00_skeleton.luau', '99_main.luau'
PURE = re.compile(r'^--<<PURE[^\n]*\n(.*?)^--PURE>>[^\n]*\n?', re.S | re.M)


def where_is(name):
    return os.path.join(here, name) if '/' in name else os.path.join(pdir, name)


def read(name):
    with open(where_is(name), encoding='utf-8') as f:
        return f.read()


def build(out, names):
    names = sorted(names or [f for f in os.listdir(pdir) if f.endswith('.luau')], key=os.path.basename)
    skeleton, pure, rest = read(SKELETON), [], []
    if skeleton.count('--@@LOGIC') != 1:
        sys.exit('parts/%s needs the marker --@@LOGIC exactly once' % SKELETON)
    for n in names:
        if n == SKELETON:
            continue
        if not os.path.exists(where_is(n)):
            sys.exit('no part ' + (n if '/' in n else 'parts/' + n))
        s, n = read(n), os.path.basename(n)
        if s.count('--<<PURE') != s.count('--PURE>>') or len(PURE.findall(s)) != s.count('--<<PURE'):
            sys.exit('parts/%s: every --<<PURE needs its --PURE>>, both at the start of a line' % n)
        pure += ['-- [%s]\n%s' % (n, b) for b in PURE.findall(s)]
        s = PURE.sub('', s).strip()
        if s:
            if n != MAIN:
                s = 'Ctx.part("%s", function()\n%s\nend)' % (n[:-5], s)
            rest.append('-- %s %s %s\n%s\n' % ('=' * 20, n, '=' * 20, s))
    head, tail = skeleton.split('--@@LOGIC')
    logic = ('--<<LOGIC\n-- Pure decision code: no Roblox services. Tests and the simulator load this block alone.\n'
             'local Logic = {}\n' + '\n'.join(pure) + '\n--LOGIC>>')
    with open(out, 'w', encoding='utf-8', newline='\n') as f:
        f.write(head + logic + tail.rstrip() + '\n\n' + '\n'.join(rest))
    print('wrote', out, 'parts:', len(rest), 'pure blocks:', len(pure))


def where(out, line):
    with open(out, encoding='utf-8') as f:
        lines = f.read().split('\n')
    text, part = lines[line - 1], SKELETON
    for l in reversed(lines[:line]):
        m = re.match(r'-- (?:\[(\w+\.luau)\]|=+ (\w+\.luau) =+)$', l)
        if m:
            part = m.group(1) or m.group(2)
            break
        if l.startswith('--LOGIC>>'):
            break
    # the same text can stand in a part more than once: name every place
    at = [str(i + 1) for i, l in enumerate(read(part).split('\n')) if l == text]
    print('parts/%s line %s: %s' % (part, ' or '.join(at) or '?', text.strip()[:200]))


if __name__ == '__main__':
    if len(sys.argv) == 4 and sys.argv[1] == '--where':
        where(sys.argv[2], int(sys.argv[3]))
    elif len(sys.argv) > 1 and not sys.argv[1].startswith('-'):
        build(sys.argv[1], sys.argv[2:])
    else:
        sys.exit(__doc__)
