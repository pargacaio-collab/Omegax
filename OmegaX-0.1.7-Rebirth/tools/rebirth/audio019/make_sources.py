"""Gera sources_019.py: caminho -> SHA-256 das fontes CC0 citadas em cc0.py.

Uso: python make_sources.py CATALOG.csv
(CATALOG.csv da coleção github.com/Robj1925/free-sfx-library)
"""
import csv
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
text = open(os.path.join(HERE, "cc0.py"), encoding="utf-8").read()
consts = dict(re.findall(r'^([A-Z0-9_]+) = (?:LAV \+ )?"([^"]+)"', text, re.M))
lav = consts.pop("LAV")
for key, value in list(consts.items()):
    if re.search(r'^%s = LAV \+' % key, text, re.M):
        consts[key] = lav + value
patterns = set()
for const, name in re.findall(r'\b([A-Z0-9_]+) \+ "([^"]+)"', text):
    if const in consts:
        patterns.add(consts[const] + name)
for name in re.findall(r'[(,] ?LAV \+ "([^"]+)"', text):
    patterns.add(lav + name)
for name in re.findall(r'\("([a-z_]+_\d{3}\.ogg)", [0-9.]+\)', text):
    patterns.add(consts["K_UI"] + name)
regexes = [re.compile("^" + re.escape(p).replace("%d", r"\d").replace("%02d", r"\d\d") + "$") for p in patterns]
rows = list(csv.DictReader(open(sys.argv[1], encoding="utf-8")))
found = {}
for row in rows:
    path = row["path"][len("sounds/"):]
    if any(r.match(path) for r in regexes):
        found[path] = row["sha256"]
missing = [p for p, r in zip(patterns, regexes) if not any(r.match(f) for f in found)]
if missing:
    raise SystemExit("sem fonte no catálogo: " + ", ".join(sorted(missing)))
with open(os.path.join(HERE, "sources_019.py"), "w", encoding="utf-8") as out:
    out.write('"""Gerado por make_sources.py: fontes CC0 (caminho em free-sfx-library/sounds) e SHA-256."""\n')
    out.write("SOURCES = {\n")
    for path in sorted(found):
        out.write("    %r: %r,\n" % (path, found[path]))
    out.write("}\n")
print(len(found), "fontes")
