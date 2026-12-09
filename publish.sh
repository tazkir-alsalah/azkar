#!/usr/bin/env bash
# Publish an apk to the site, but only if the gate passed for that exact file.
#
#   ./publish.sh <apk> [gate-pass.json]
#
# The gate writes gate-pass.json next to the apk it checked, recording the sha256 of the
# file it verified. This script recomputes the sha256 of the file being published and
# refuses unless it is the same file the gate passed. A build cannot reach the site by
# any path that skips the gate: no record, a failed record, or a different file all stop
# here, and the record is committed next to the apk so the checks behind a published
# build stay auditable.
set -u
APK=${1:-}
REC=${2:-}
[ -n "$APK" ] || { echo "usage: publish.sh <apk> [gate-pass.json]"; exit 2; }
[ -f "$APK" ] || { echo "STOP: no such apk: $APK"; exit 2; }
[ -n "$REC" ] || REC="$(dirname "$APK")/gate-pass.json"
[ -f "$REC" ] || { echo "STOP: no gate pass record at $REC. Run gate/gate.sh on this apk first."; exit 3; }

SIZE=$(stat -c%s "$APK")
SHA=$(sha256sum "$APK" | cut -d' ' -f1)
echo "apk    $APK"
echo "size   $SIZE"
echo "sha256 $SHA"
echo "record $REC"

python3 - "$REC" "$SHA" "$SIZE" <<'PY'
import json, sys
rec_path, sha, size = sys.argv[1], sys.argv[2], int(sys.argv[3])
r = json.load(open(rec_path, encoding='utf-8'))
if r.get('gate') != 'PASS':
    sys.exit('STOP: gate record says %r, not PASS' % r.get('gate'))
fails = [c for c in r.get('checks', []) if str(c.get('result', '')).startswith('FAIL')]
if fails:
    sys.exit('STOP: gate record has failing checks: %s' % ', '.join(c['check'] for c in fails))
if r.get('sha256') != sha:
    sys.exit('STOP: this apk is not the file the gate checked.\n  record sha256 %s\n  actual sha256 %s' % (r.get('sha256'), sha))
if int(r.get('size', -1)) != size:
    sys.exit('STOP: size differs from the gated file: record %s, actual %s' % (r.get('size'), size))
print('gate record matches this file exactly')
PY
[ $? -eq 0 ] || exit 3

VER=$(python3 -c "import json,sys;print(json.load(open(sys.argv[1]))['versionName'])" "$(dirname "$APK")/version.json" 2>/dev/null)
[ -n "$VER" ] || { echo "STOP: no version.json next to the apk"; exit 3; }
VJSON="$(dirname "$APK")/version.json"
python3 - "$VJSON" "$SHA" "$SIZE" <<'PY'
import json, sys
v = json.load(open(sys.argv[1], encoding='utf-8'))
if v.get('sha256') != sys.argv[2]:
    sys.exit('STOP: version.json sha256 %s != apk %s' % (v.get('sha256'), sys.argv[2]))
if int(v.get('size', -1)) != int(sys.argv[3]):
    sys.exit('STOP: version.json size %s != apk %s' % (v.get('size'), sys.argv[3]))
print('version.json matches: %s (%s)' % (v.get('versionName'), v.get('versionCode')))
PY
[ $? -eq 0 ] || exit 3

REPO=${REPO:-/tmp/pub16}
cd "$REPO" || exit 3
cp -f "$APK" "azkar-$VER.apk"
cp -f "$APK" azkar.apk
cp -f "$VJSON" version.json
cp -f "$REC" "gate-pass-$VER.json"
git add "azkar-$VER.apk" azkar.apk version.json "gate-pass-$VER.json"
git commit -q -m "publish $VER (versionCode $(python3 -c "import json;print(json.load(open('version.json'))['versionCode'])")) gated sha256 $SHA"
echo "committed: $(git log --oneline -1)"
git push -q origin HEAD:main && echo "pushed"
TOK=$(git remote get-url origin | sed -E 's#https://([^@]*)@.*#\1#' | cut -d: -f2)
curl -s -X POST -H "Authorization: token $TOK" "https://api.github.com/repos/tazkir-alsalah/azkar/pages/builds" \
  | python3 -c "import sys,json;d=json.load(sys.stdin);print('pages build:', d.get('status'))"
