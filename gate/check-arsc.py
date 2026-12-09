#!/usr/bin/env python3
"""Cross-check resources.arsc against the apk's own file list.

    check-arsc.py <apk> <aapt2-dump-resources-output>

Fails when a file-backed resource entry points at a file that is not in the apk
(dangling), or when a res/ file in the apk is not referenced by resources.arsc
(orphan). Both mean the packaged resources and the packaged files disagree.
"""
import sys, re, zipfile

apk, dump = sys.argv[1], sys.argv[2]
refs = set()
for line in open(dump, encoding='utf-8', errors='replace'):
    for m in re.finditer(r'\(file\)\s+(\S+)', line):
        refs.add(m.group(1))
z = zipfile.ZipFile(apk)
names = set(z.namelist())
missing = sorted(r for r in refs if r not in names)
resfiles = sorted(n for n in names if n.startswith('res/') and not n.endswith('/'))
orphans = sorted(n for n in resfiles if n not in refs)
print('file-backed resource entries: %d' % len(refs))
print('res/ files in the apk:        %d' % len(resfiles))
if missing:
    print('DANGLING (in resources.arsc, no file in the apk): %s' % ', '.join(missing))
if orphans:
    print('ORPHAN (file in the apk, not in resources.arsc): %s' % ', '.join(orphans))
if missing or orphans:
    sys.exit(1)
print('every arsc file entry resolves to a packaged file, and no res/ file is unreferenced')
