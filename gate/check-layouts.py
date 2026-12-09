#!/usr/bin/env python3
"""Fail when a resource the dex looks up by name is not in the packaged resources.

Reads the apk's resources.arsc through aapt2 and the dex through baksmali:
  * every getIdentifier("<name>", "<type>", pkg) call in the dex must resolve to a
    <type>/<name> entry in the packaged resources
  * every 0x7f...... resource id constant in the dex must exist in the packaged resources
  * every R$<type>.<name> field in the dex must exist in the packaged resources under
    the same name and carry the same id
  * every @0x7f...... reference inside a packaged binary XML must exist

usage: check-layouts.py <apk> [<baksmali.jar> <java>]
exit 0 pass, 1 fail
"""
import os, re, subprocess, sys, tempfile, zipfile, shutil

AAPT2 = '/tmp/tools/android-14/aapt2'


def dump_resources(apk):
    out = subprocess.run([AAPT2, 'dump', 'resources', apk], capture_output=True, text=True)
    if out.returncode:
        sys.exit('aapt2 dump failed: ' + out.stderr[-800:])
    byid, byname = {}, {}
    for line in out.stdout.splitlines():
        m = re.match(r'\s+resource (0x[0-9a-f]{8}) (\S+/\S+)', line)
        if m:
            rid, full = m.group(1), m.group(2)
            byid[rid] = full
            byname[full] = rid
    return byid, byname, out.stdout


def disassemble(apk, workdir):
    jar = sys.argv[2] if len(sys.argv) > 2 else '/tmp/gate-tools/baksmali.jar'
    java = sys.argv[3] if len(sys.argv) > 3 else shutil.which('java') or '/tmp/gate-tools/jdk/bin/java'
    z = zipfile.ZipFile(apk)
    dex = os.path.join(workdir, 'classes.dex')
    open(dex, 'wb').write(z.read('classes.dex'))
    out = os.path.join(workdir, 'out')
    r = subprocess.run([java, '-jar', jar, 'd', dex, '-o', out], capture_output=True, text=True)
    if r.returncode:
        sys.exit('baksmali failed: ' + r.stderr[-800:])
    return out


def main():
    if len(sys.argv) < 2:
        sys.exit('usage: check-layouts.py <apk>')
    apk = sys.argv[1]
    byid, byname, raw = dump_resources(apk)
    work = tempfile.mkdtemp()
    try:
        smali = disassemble(apk, work)
        fails = []

        # 1. getIdentifier("name", "type", pkg)
        lookups = []
        for root, _, files in os.walk(smali):
            for f in files:
                if not f.endswith('.smali'):
                    continue
                lines = open(os.path.join(root, f), encoding='utf-8', errors='replace').read().splitlines()
                for i, line in enumerate(lines):
                    if 'getIdentifier(' not in line:
                        continue
                    window = lines[max(0, i - 12):i]
                    names = []
                    for w in window:
                        m = re.search(r'const-string(?:/jumbo)? [vp]\d+, "(.*)"', w)
                        if m:
                            names.append(m.group(1))
                    if len(names) >= 2:
                        name, typ = names[-2], names[-1]
                        if typ in ('layout', 'drawable', 'id', 'string', 'color', 'dimen', 'raw', 'xml'):
                            lookups.append((typ, name, os.path.basename(f)))
        seen = set()
        for typ, name, where in lookups:
            key = '%s/%s' % (typ, name)
            if key in seen:
                continue
            seen.add(key)
            if key not in byname:
                fails.append('looked up by name but not packaged: %s (%s)' % (key, where))

        # 2. raw resource id constants 0x7f......
        id_literals = {}
        for root, _, files in os.walk(smali):
            for f in files:
                if not f.endswith('.smali'):
                    continue
                text = open(os.path.join(root, f), encoding='utf-8', errors='replace').read()
                for m in re.finditer(r'\bconst(?:/high16)? [vp]\d+, (0x7f[0-9a-f]{6})\b', text):
                    id_literals.setdefault(m.group(1), set()).add(os.path.basename(f))
        for rid, where in sorted(id_literals.items()):
            # 0x7fPPTTEEEE: a type id above 0x1f is not a real resource type (colour masks and
            # other packed values share the 0x7f prefix), so those literals are not ids.
            if (int(rid, 16) >> 16) & 0xff > 0x1f:
                continue
            if rid not in byid:
                fails.append('id constant %s in %s is not in the packaged resources' % (rid, ','.join(sorted(where))[:80]))

        # 3. R$type.name fields
        rfields = {}
        for root, _, files in os.walk(smali):
            for f in files:
                if not f.startswith('R$') or not f.endswith('.smali'):
                    continue
                typ = f[2:-6]
                text = open(os.path.join(root, f), encoding='utf-8', errors='replace').read()
                for m in re.finditer(r'\.field public static final (\w+):I = (0x7f[0-9a-f]{6})', text):
                    rfields['%s/%s' % (typ, m.group(1))] = m.group(2)
        for full, rid in sorted(rfields.items()):
            if full not in byname:
                fails.append('R field %s (=%s) is not in the packaged resources' % (full, rid))
            elif byname[full] != rid:
                fails.append('R field %s id changed: dex %s, packaged %s' % (full, rid, byname[full]))

        # 4. references inside packaged binary XML
        z = zipfile.ZipFile(apk)
        xmls = [n for n in z.namelist() if n.startswith('res/') and n.endswith('.xml')]
        for n in xmls:
            out = subprocess.run([AAPT2, 'dump', 'xmltree', '--file', n, apk], capture_output=True, text=True)
            for m in re.finditer(r'@(0x7f[0-9a-f]{6})', out.stdout):
                if m.group(1) not in byid:
                    fails.append('%s references %s which is not in the packaged resources' % (n, m.group(1)))

        print('  resources packaged: %d' % len(byid))
        print('  layouts packaged: %s' % ', '.join(sorted(k.split('/')[1] for k in byname if k.startswith('layout/'))))
        print('  by-name lookups in dex: %d, resource id constants: %d, R fields: %d, xml refs checked in %d files'
              % (len(seen), len(id_literals), len(rfields), len(xmls)))
        if fails:
            for f in fails:
                print('  FAIL ' + f)
            print('  RESULT FAIL')
            return 1
        print('  RESULT PASS')
        return 0
    finally:
        shutil.rmtree(work, ignore_errors=True)


if __name__ == '__main__':
    sys.exit(main())
