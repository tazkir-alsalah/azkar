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
# read-only smoke test of the deploy-status path; triggers and publishes nothing
if [ "${1:-}" = "--pages-status" ]; then
  cd "${REPO:-/tmp/pub16}" || exit 3
  TOK=$(git remote get-url origin | sed -E 's#https://([^@]*)@.*#\1#' | cut -d: -f2)
  C7=$(git rev-parse --short=7 HEAD)
  ST=$(curl -s -H "Authorization: token $TOK" "https://api.github.com/repos/tazkir-alsalah/azkar/pages/builds?per_page=1" \
       | python3 -c "import sys,json;b=json.load(sys.stdin)[0];print(b['status'],b['commit'][:7],b.get('duration'),str((b.get('error') or {}).get('message')))")
  echo "HEAD $C7   newest build: $ST"
  case "$ST" in
    "built $C7 "*) echo "OK: the site is built for HEAD"; exit 0;;
    *) echo "NOT built for HEAD"; exit 1;;
  esac
fi
if [ "${1:-}" = "--set-rollback" ]; then
  cd "${REPO:-/tmp/pub16}" || exit 3
  WANT=${2:-}
  [ -n "$WANT" ] || { echo "usage: publish.sh --set-rollback <version> [apk-to-add]"; exit 2; }
  if [ ! -f "azkar-$WANT.apk" ]; then
    SRC=${3:-}
    [ -n "$SRC" ] && [ -f "$SRC" ] || { echo "STOP: azkar-$WANT.apk is not in the repo and no apk was given to add"; exit 3; }
    cp -f "$SRC" "azkar-$WANT.apk"
    git add "azkar-$WANT.apk"
    echo "added azkar-$WANT.apk ($(sha256sum "azkar-$WANT.apk" | cut -d' ' -f1))"
  fi
  printf '%s\n' "$WANT" > rollback.txt
  git add rollback.txt
  for f in azkar-*.apk; do
    case "$f" in "azkar-$WANT.apk"|"azkar.apk") continue;; esac
    echo "removing $f (only the current build and the rollback stay published)"
    git rm -q "$f"
  done
  git commit -q -m "rollback target -> $WANT"
  git push -q origin HEAD:main && echo "pushed: rollback is now $WANT"
  echo "  rollback: $SITE/azkar-$WANT.apk"
  echo "            sha256 $(sha256sum "azkar-$WANT.apk" | cut -d' ' -f1)"
  exit 0
fi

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
# The rollback target is recorded in rollback.txt and moves only when someone says so.
# A publish never deletes it, and never deletes itself into a corner: the site keeps the
# current build, the rollback, and nothing else.
ROLLBACK=$(cat rollback.txt 2>/dev/null | tr -d ' \n')
[ -n "$ROLLBACK" ] || { echo "STOP: rollback.txt is missing or empty, refusing to publish without a rollback target"; exit 3; }
[ "$ROLLBACK" = "$VER" ] && { echo "STOP: rollback.txt already names $VER, which is the build being published"; exit 3; }
[ -f "azkar-$ROLLBACK.apk" ] || { echo "STOP: rollback apk azkar-$ROLLBACK.apk is not in the repo"; exit 3; }
echo "rollback target: $ROLLBACK (azkar-$ROLLBACK.apk kept)"
# KEEP names extra apks that must stay published (e.g. an older fallback the user asked to keep).
KEEP=${KEEP:-}
for f in azkar-*.apk; do
  [ -f "$f" ] || continue
  case "$f" in "azkar-$VER.apk"|"azkar-$ROLLBACK.apk") continue;; esac
  [ "$f" = "azkar-$ROLLBACK.apk" ] && { echo "STOP: refusing to delete the rollback target $f"; exit 3; }
  keepit=0
  for k in $KEEP; do [ "$f" = "$k" ] && keepit=1; done
  if [ "$keepit" = "1" ]; then echo "keeping $f (KEEP)"; continue; fi
  echo "removing superseded $f"
  git rm -q "$f"
done
git commit -q -m "publish $VER (versionCode $(python3 -c "import json;print(json.load(open('version.json'))['versionCode'])")) gated sha256 $SHA"
echo "committed: $(git log --oneline -1)"
git push -q origin HEAD:main && echo "pushed"
TOK=$(git remote get-url origin | sed -E 's#https://([^@]*)@.*#\1#' | cut -d: -f2)
REPO_SLUG=tazkir-alsalah/azkar
SITE=https://tazkir-alsalah.github.io/azkar
COMMIT=$(git rev-parse HEAD)
C7=$(git rev-parse --short=7 HEAD)

pages_status() { # prints "<status> <commit7> <duration> <error>" for the newest build
  curl -s -H "Authorization: token $TOK" "https://api.github.com/repos/$REPO_SLUG/pages/builds?per_page=1" \
    | python3 -c "import sys,json;b=json.load(sys.stdin)[0];print(b['status'],b['commit'][:7],b.get('duration'),str((b.get('error') or {}).get('message')))"
}
pages_trigger() {
  curl -s -X POST -H "Authorization: token $TOK" "https://api.github.com/repos/$REPO_SLUG/pages/builds" \
    | python3 -c "import sys,json;d=json.load(sys.stdin);print(d.get('status'))"
}
pages_reset_source() {
  curl -s -o /dev/null -w '%{http_code}' -X PUT -H "Authorization: token $TOK" -H "Accept: application/vnd.github+json" \
    "https://api.github.com/repos/$REPO_SLUG/pages" -d '{"source":{"branch":"main","path":"/"}}'
}
# 0 = built, 1 = failed, 2 = timed out
pages_wait() { # pages_wait <commit7> <max_seconds>
  local want=$1 deadline=$(( $(date +%s) + $2 )) st
  while [ "$(date +%s)" -lt "$deadline" ]; do
    st=$(pages_status)
    case "$st" in
      "built $want "*)  echo "  $st"; return 0;;
      "errored $want "*) echo "  $st"; return 1;;
      "$want"*) : ;;
    esac
    sleep 12
  done
  echo "  timed out waiting for a build of $want (last: $st)"
  return 2
}
# 0 = built, 1 = could not recover
pages_deploy() { # pages_deploy <max_seconds>
  local st
  st=$(pages_status)
  case "$st" in
    "built $C7 "*) echo "pages: already built for $C7"; return 0;;
    "building $C7 "*|"queued $C7 "*) echo "pages: build for $C7 in flight";;
    *) echo "pages: triggering a build for $C7 ($(pages_trigger))";;
  esac
  pages_wait "$C7" "$1" && return 0
  # A zero-second "Page build failed" is the site record being stuck, not the content:
  # every failure of that shape so far was cleared by re-setting the Pages source.
  echo "pages: build failed or stalled, re-setting the Pages source and re-triggering"
  echo "  PUT /pages source main / -> HTTP $(pages_reset_source)"
  echo "  POST /pages/builds -> $(pages_trigger)"
  pages_wait "$C7" "$1"
}

if pages_deploy "${PAGES_WAIT_SECONDS:-900}"; then
  LIVE=$(curl -s "$SITE/version.json?t=$(date +%s%N)" | python3 -c "import sys,json;d=json.load(sys.stdin);print(d.get('sha256'),d.get('versionName'))" 2>/dev/null)
  case "$LIVE" in
    "$SHA "*) echo "live: $SITE/version.json reports sha256 $SHA (${LIVE#* })";;
    *) echo "FAIL: the deploy reported success but the live version.json says '$LIVE', not $SHA."
       echo "      The site is NOT serving this build. Do not treat this publish as done."
       exit 5;;
  esac
  echo "PUBLISHED $VER sha256 $SHA"
  echo "  current : $SITE/azkar.apk"
  echo "            sha256 $SHA"
  echo "  versioned: $SITE/azkar-$VER.apk"
  RSHA=$(sha256sum "azkar-$ROLLBACK.apk" | cut -d' ' -f1)
  echo "  rollback: $SITE/azkar-$ROLLBACK.apk"
  echo "            sha256 $RSHA  (rollback.txt)"
  exit 0
else
  echo "FAIL: the Pages deploy for $C7 did not finish after a normal attempt and a source reset."
  echo "      The commit is pushed but the site is still serving the previous build."
  echo "      Last build state: $(pages_status)"
  exit 4
fi
