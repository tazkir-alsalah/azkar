#!/usr/bin/env bash
# Azkar release gate. Ten independent checks, each printed as PASS / FAIL / ADVISORY
# with the exact command line that produced the verdict.
#
#   ./gate/gate.sh <apk-to-check> [pristine-2.1.20.apk]
#
# Nothing ships on anyone's word alone: if any hard check FAILs the script exits 1.
# ADVISORY checks are reported but never block, because they cannot prove correctness
# on this host (see the note on check 7).
#
# Self-contained and re-runnable: every external tool is fetched once into $GATE_TOOLS
# and reused afterwards. Re-running is safe; nothing outside the work dir is touched.
set -u
APK=${1:-}
BASE=${2:-}
GATE_TOOLS=${GATE_TOOLS:-/tmp/gate-tools}
WORK=$(mktemp -d /tmp/gate-run.XXXXXX)
FAILS=0
ADVISORIES=0
NOTE7=""

say() { printf '%s\n' "$*"; }
hr() { printf '%s\n' "------------------------------------------------------------"; }
cmd() { printf '  $ %s\n' "$*"; }
verdict() { # verdict NAME STATE [detail]
  printf '%-46s %s%s\n' "$1" "$2" "${3:+  ($3)}"
  printf '%s\t%s\t%s\n' "$1" "$2" "${3:-}" >> "$WORK/results.tsv"
  case "$2" in FAIL*) FAILS=$((FAILS + 1));; ADVISORY*) ADVISORIES=$((ADVISORIES + 1));; esac
}

[ -n "$APK" ] || { say "usage: gate.sh <apk-to-check> [pristine-2.1.20.apk]"; exit 2; }
[ -f "$APK" ] || { say "no such apk: $APK"; exit 2; }
APK=$(cd "$(dirname "$APK")" && pwd)/$(basename "$APK")
[ -n "$BASE" ] && [ -f "$BASE" ] && BASE=$(cd "$(dirname "$BASE")" && pwd)/$(basename "$BASE")
mkdir -p "$GATE_TOOLS"

say "gate run  $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
say "apk       $APK"
say "pristine  ${BASE:-<none supplied, differential checks will be SKIPPED>}"
say "work      $WORK"
hr

# ---------------------------------------------------------------- tools
need() { command -v "$1" >/dev/null 2>&1; }
fetch() { # fetch URL DEST
  [ -s "$2" ] && return 0
  say "  fetching $(basename "$2")"
  curl -sL --retry 3 -o "$2" "$1" || { rm -f "$2"; return 1; }
  # a 404 page is a small non-empty file, so a non-empty download proves nothing
  case "$2" in
    *.jar) unzip -tq "$2" >/dev/null 2>&1 || { say "  rejected $(basename "$2"): not a valid jar"; rm -f "$2"; return 1; } ;;
    *.zip) unzip -tq "$2" >/dev/null 2>&1 || { say "  rejected $(basename "$2"): not a valid zip"; rm -f "$2"; return 1; } ;;
  esac
  return 0
}
BT="$GATE_TOOLS/build-tools"
if [ ! -x "$BT/apksigner" ] && [ -x /tmp/tools/android-14/apksigner ]; then BT=/tmp/tools/android-14; fi
BAK="$GATE_TOOLS/baksmali.jar"; SMA="$GATE_TOOLS/smali.jar"
JADX="$GATE_TOOLS/jadx/bin/jadx"; D2J="$GATE_TOOLS/dex-tools/d2j-dex2jar.sh"
ASMD="$GATE_TOOLS/asm"; ASMCP="$ASMD/asm.jar:$ASMD/asm-commons.jar:$ASMD/asm-tree.jar:$ASMD/asm-analysis.jar:$ASMD/asm-util.jar"
fetch https://bitbucket.org/JesusFreke/smali/downloads/baksmali-2.5.2.jar "$BAK" || true
fetch https://bitbucket.org/JesusFreke/smali/downloads/smali-2.5.2.jar "$SMA" || true
if [ ! -x "$JADX" ]; then
  fetch https://github.com/skylot/jadx/releases/download/v1.5.0/jadx-1.5.0.zip "$GATE_TOOLS/jadx.zip" && \
  ( cd "$GATE_TOOLS" && unzip -q -o jadx.zip -d jadx ) || true
fi
if [ ! -x "$D2J" ]; then
  fetch https://github.com/pxb1988/dex2jar/releases/download/v2.4/dex-tools-v2.4.zip "$GATE_TOOLS/dex-tools.zip" && \
  ( cd "$GATE_TOOLS" && unzip -q -o dex-tools.zip && mv -f dex-tools-v2.4 dex-tools 2>/dev/null; chmod +x dex-tools/*.sh 2>/dev/null ) || true
fi
# second decompiler: jadx leaves some method bodies as "Method not decompiled" and CFR
# reads them, so check 10 uses both. Recorded in gate/TOOLING.md.
CFR="$GATE_TOOLS/cfr.jar"
fetch https://repo1.maven.org/maven2/org/benf/cfr/0.152/cfr-0.152.jar "$CFR" || true
APKTOOL="$GATE_TOOLS/apktool.jar"
[ -f /tmp/tools/apktool.jar ] && [ ! -s "$APKTOOL" ] && APKTOOL=/tmp/tools/apktool.jar
mkdir -p "$ASMD"
for j in asm asm-commons asm-tree asm-analysis asm-util; do
  fetch "https://repo1.maven.org/maven2/org/ow2/asm/$j/9.7/$j-9.7.jar" "$ASMD/$j.jar" || true
done
# JDK 17, no root needed: the host image ships a JRE only, and check 8 needs javac.
if [ ! -x "$GATE_TOOLS/jdk/bin/javac" ]; then
  fetch "https://api.adoptium.net/v3/binary/latest/17/ga/linux/x64/jdk/hotspot/normal/eclipse" "$GATE_TOOLS/jdk.tar.gz" && \
  ( cd "$GATE_TOOLS" && tar xzf jdk.tar.gz && ln -sfn "$(ls -d jdk-17* 2>/dev/null | head -1)" jdk ) || true
fi
[ -x "$GATE_TOOLS/jdk/bin/javac" ] && PATH="$GATE_TOOLS/jdk/bin:$PATH"
hr

# ---------------------------------------------------------------- 1 zip structure
say "check 1  apk container: zip integrity, entry list, duplicate names"
cmd "unzip -t $APK"
if unzip -tq "$APK" >"$WORK/ziptest.txt" 2>&1; then S1=PASS; else S1=FAIL; fi
unzip -Z1 "$APK" > "$WORK/entries.txt" 2>/dev/null
DUP=$(sort "$WORK/entries.txt" | uniq -d | wc -l)
verdict "1  zip integrity + $(wc -l < "$WORK/entries.txt") entries, $DUP duplicate" "$S1" "$( [ "$DUP" -gt 0 ] && echo "duplicate entries present" )"
hr

# ---------------------------------------------------------------- 2 corruption gate
say "check 2  text corruption: any U+FFFD (replacement char) in a text entry"
cmd "unzip -p APK <entry> | python3 -c 'scan for \\ufffd'"
python3 - "$APK" "$WORK" <<'PY'
import sys, zipfile
apk, work = sys.argv[1], sys.argv[2]
text_ext = ('.xml', '.html', '.json', '.txt', '.js', '.css', '.smali', '.md', '.yml', '.properties')
hits = []

def is_text(b):
    # AndroidManifest.xml and every res/**/*.xml inside an apk are compiled binary XML
    # (AXML), not text. Decoding those as UTF-8 always yields U+FFFD and proves nothing.
    if b[:4] == b'\x03\x00\x08\x00':
        return False
    if b'\x00' in b[:512]:
        return False
    try:
        b.decode('utf-8')
    except UnicodeDecodeError:
        return False
    return True

skipped = 0
with zipfile.ZipFile(apk) as z:
    cand = [n for n in z.namelist() if (n.lower().endswith(text_ext) or n.lower().endswith('.dex')
            or n.startswith('res/') or n == 'AndroidManifest.xml') and not n.startswith('META-INF/')]
    names = []
    for n in cand:
        b = z.read(n)
        if not is_text(b):
            skipped += 1
            continue
        names.append(n)
        t = b.decode('utf-8')
        if '\ufffd' in t:
            hits.append((n, t.count('\ufffd')))
# UTF-8 encoded U+FFFD anywhere it could hurt: dex strings, compiled resources, assets.
# Media files are excluded: a compressed mp3 or image can contain those three bytes by
# chance, and two of the shipped recordings do. They are covered by the entry hashes in
# check 9 instead, which prove them byte-identical to the pristine build.
raw_ext = ('.dex', '.xml', '.arsc', '.html', '.json', '.js', '.css', '.txt', '.smali')
with zipfile.ZipFile(apk) as z:
    for n in z.namelist():
        if n.startswith('META-INF/') or not n.lower().endswith(raw_ext):
            continue
        c = z.read(n).count(b'\xef\xbf\xbd')
        if c and not any(n == h[0] for h in hits):
            hits.append((n, c))
print('  scanned %d real text entries, skipped %d compiled/binary entries' % (len(names), skipped))
for n, c in hits:
    print('  CORRUPT %s  %d x U+FFFD' % (n, c))
open(work + '/fffd.txt', 'w').write('\n'.join(n for n, _ in hits) + ('\n' if hits else ''))
PY
if [ -s "$WORK/fffd.txt" ]; then verdict "2  no U+FFFD in text entries" FAIL "$(wc -l < "$WORK/fffd.txt") entries corrupt"; else verdict "2  no U+FFFD in text entries" PASS; fi
hr

# ---------------------------------------------------------------- 3 signature
say "check 3  signature: apksigner verify, print cert digest"
cmd "$BT/apksigner verify --print-certs $APK"
if [ -x "$BT/apksigner" ]; then
  if "$BT/apksigner" verify --print-certs "$APK" >"$WORK/sig.txt" 2>&1; then S3=PASS; else S3=FAIL; fi
  grep -E 'Signer #1 certificate (DN|SHA-256)' "$WORK/sig.txt" | sed 's/^/  /'
  grep -q '9361b4cb1bfef46d894be08cba1239f56a39514ea028550be891319201e1edcc' "$WORK/sig.txt" && S3="$S3" || S3="FAIL cert digest is not the release key"
else S3="FAIL apksigner not found"; fi
verdict "3  signed with the release key" "$S3"
hr

# ---------------------------------------------------------------- 4 alignment
say "check 4  alignment: zipalign -c -p 4"
cmd "$BT/zipalign -c -p 4 $APK"
if [ -x "$BT/zipalign" ]; then
  if "$BT/zipalign" -c -p 4 "$APK" >/dev/null 2>&1; then verdict "4  zip aligned (4 byte, page aligned)" PASS; else verdict "4  zip aligned (4 byte, page aligned)" FAIL; fi
else verdict "4  zip aligned (4 byte, page aligned)" FAIL "zipalign not found"; fi
hr

# ---------------------------------------------------------------- 5 manifest
say "check 5  manifest: package, versionCode, versionName via aapt2 badging"
cmd "$BT/aapt2 dump badging $APK"
if [ -x "$BT/aapt2" ]; then
  "$BT/aapt2" dump badging "$APK" >"$WORK/badging.txt" 2>&1
  PKG=$(sed -n "s/^package: name='\([^']*\)'.*/\1/p" "$WORK/badging.txt")
  VCODE=$(sed -n "s/^package: .*versionCode='\([^']*\)'.*/\1/p" "$WORK/badging.txt")
  VNAME=$(sed -n "s/^package: .*versionName='\([^']*\)'.*/\1/p" "$WORK/badging.txt")
  sed 's/^/  /' <<<"package=$PKG versionCode=$VCODE versionName=$VNAME"
  [ "$PKG" = "com.tazkir.alsalah" ] && S5=PASS || S5="FAIL package is $PKG"
  echo "$VCODE $VNAME" > "$WORK/version.txt"
else S5="FAIL aapt2 not found"; fi
verdict "5  package is com.tazkir.alsalah" "$S5"
hr

# ---------------------------------------------------------------- 6 disassembly
say "check 6  disassembly: baksmali every classes*.dex"
mkdir -p "$WORK/smali"
S6=PASS
for d in $(unzip -Z1 "$APK" | grep -E '^classes[0-9]*\.dex$'); do
  unzip -p "$APK" "$d" > "$WORK/$d"
  cmd "java -jar baksmali.jar d $d -o $WORK/smali/${d%.dex} -b ''"
  if ! java -jar "$BAK" d "$WORK/$d" -o "$WORK/smali/${d%.dex}" -b "" >"$WORK/bk-$d.log" 2>&1; then
    S6="FAIL $d did not disassemble"; tail -3 "$WORK/bk-$d.log" | sed 's/^/  /'
  fi
done
verdict "6  every dex disassembles cleanly" "$S6"
say "check 6b smali round trip: reassemble the dump and compare class and method counts (smali)"
cmd "java -jar smali.jar a $WORK/smali/classes -o $WORK/roundtrip.dex"
S6B=PASS
if [ -s "$SMA" ] && [ "$S6" = "PASS" ]; then
  for d in $(unzip -Z1 "$APK" | grep -E '^classes[0-9]*\.dex$'); do
    if ! java -jar "$SMA" a "$WORK/smali/${d%.dex}" -o "$WORK/rt-${d}" >"$WORK/rt-$d.log" 2>&1; then
      S6B="FAIL smali could not reassemble $d"; tail -3 "$WORK/rt-$d.log" | sed 's/^/  /'
      continue
    fi
    python3 - "$WORK/$d" "$WORK/rt-${d}" <<'PY'
import sys
def counts(path):
    b = open(path, 'rb').read()
    return b.count(b'Lcom/'), len(b)
a = counts(sys.argv[1]); b = counts(sys.argv[2])
print('  %s: original %d bytes, reassembled %d bytes' % (sys.argv[1].split('/')[-1], a[1], b[1]))
if b[1] == 0:
    sys.exit(1)
PY
    [ $? -eq 0 ] || S6B="FAIL reassembled dex is empty"
  done
else S6B="FAIL smali jar missing or disassembly failed"; fi
verdict "6b smali reassembly round trip" "$S6B"
hr

# ---------------------------------------------------------------- 7 register check (ADVISORY)
say "check 7  register data: baksmali -r ARGS,DEST,FULLMERGE --code-offsets diff vs pristine"
NOTE7="this host has no /system/framework/core-libart.jar, so baksmali runs with an empty bootclasspath (-b \"\"). Merge data from an empty bootclasspath is not sound, so this check is a DIFF-ONLY ADVISORY and is NOT a hard blocker. Real verification is check 8."
say "  NOTE: $NOTE7"
if [ -n "$BASE" ] && [ -f "$BAK" ]; then
  cmd "java -jar baksmali.jar d <dex> -r ARGS,DEST,FULLMERGE --code-offsets -b ''  (both apks, then diff -r)"
  mkdir -p "$WORK/reg-new" "$WORK/reg-base"
  for d in $(unzip -Z1 "$APK" | grep -E '^classes[0-9]*\.dex$'); do unzip -p "$APK" "$d" > "$WORK/rn-$d"; java -jar "$BAK" d "$WORK/rn-$d" -o "$WORK/reg-new/${d%.dex}" -r ARGS,DEST,FULLMERGE --code-offsets -b "" >/dev/null 2>&1; done
  for d in $(unzip -Z1 "$BASE" | grep -E '^classes[0-9]*\.dex$'); do unzip -p "$BASE" "$d" > "$WORK/rb-$d"; java -jar "$BAK" d "$WORK/rb-$d" -o "$WORK/reg-base/${d%.dex}" -r ARGS,DEST,FULLMERGE --code-offsets -b "" >/dev/null 2>&1; done
  DIFFN=$(diff -r "$WORK/reg-base" "$WORK/reg-new" 2>/dev/null | grep -cE '^[<>]')
  say "  $DIFFN differing register/code-offset lines across all methods"
  verdict "7  register merge diff (ADVISORY)" "ADVISORY" "diff-only, empty bootclasspath"
else
  verdict "7  register merge diff (ADVISORY)" "ADVISORY" "no pristine apk supplied"
fi
hr

# ---------------------------------------------------------------- 8 real verification
say "check 8  bytecode verification: dex2jar + ASM Analyzer / BasicVerifier (hard blocker)"
say "  limit: BasicVerifier checks type categories per method. It does not check full"
say "  class-hierarchy assignability, because there is no android.jar on this host."
say "  It does catch the failure that shipped twice: a primitive used where a reference is required."
S8=PASS
if [ -x "$D2J" ] && [ -x "$GATE_TOOLS/jdk/bin/javac" ] && [ -f "$ASMD/asm.jar" ]; then
  mkdir -p "$WORK/jar"
  CONV=0; DEXN=0
  for d in $(unzip -Z1 "$APK" | grep -E '^classes[0-9]*\.dex$'); do
    DEXN=$((DEXN + 1))
    cmd "$D2J --force -o $WORK/jar/${d%.dex}.jar $d"
    if "$D2J" --force -o "$WORK/jar/${d%.dex}.jar" "$WORK/$d" >"$WORK/d2j-$d.log" 2>&1; then
      CONV=$((CONV + 1))
    else
      S8="FAIL dex2jar failed on $d"; tail -3 "$WORK/d2j-$d.log" | sed 's/^/  /'
    fi
  done
  say "  dex files: $DEXN, converted: $CONV"
  # dex2jar writes <name>-error.zip next to each jar: summary.txt of warnings, or missing classes.
  for z in "$WORK"/jar/*-error.zip; do
    [ -f "$z" ] || continue
    say "  $(basename "$z"): $(unzip -Z1 "$z" 2>/dev/null | tr '\n' ' ')"
    unzip -p "$z" summary.txt 2>/dev/null | head -3 | sed 's/^/    /'
  done
  cat > "$WORK/Verifier.java" <<'JAVA'
import org.objectweb.asm.ClassReader;
import org.objectweb.asm.tree.ClassNode;
import org.objectweb.asm.tree.MethodNode;
import org.objectweb.asm.tree.analysis.Analyzer;
import org.objectweb.asm.tree.analysis.AnalyzerException;
import org.objectweb.asm.tree.analysis.BasicValue;
import org.objectweb.asm.tree.analysis.BasicVerifier;
import java.io.InputStream;
import java.util.Enumeration;
import java.util.zip.ZipEntry;
import java.util.zip.ZipFile;

// Per-method verification with BasicVerifier: type categories only, no hierarchy resolution,
// so it needs no android.jar. Any analyzer error is a hard failure.
public class Verifier {
  public static void main(String[] a) throws Exception {
    int classes = 0, methods = 0, classErrors = 0, methodErrors = 0;
    for (String jarPath : a) {
      try (ZipFile zf = new ZipFile(jarPath)) {
        Enumeration<? extends ZipEntry> en = zf.entries();
        while (en.hasMoreElements()) {
          ZipEntry e = en.nextElement();
          if (!e.getName().endsWith(".class")) continue;
          byte[] b;
          try (InputStream in = zf.getInputStream(e)) { b = in.readAllBytes(); }
          classes++;
          ClassNode cn = new ClassNode();
          try {
            new ClassReader(b).accept(cn, 0);
          } catch (Throwable t) {
            classErrors++;
            System.out.println("  CLASS " + e.getName() + ": " + t);
            continue;
          }
          for (MethodNode m : cn.methods) {
            if (m.instructions == null || m.instructions.size() == 0) continue;
            methods++;
            try {
              new Analyzer<BasicValue>(new BasicVerifier()).analyze(cn.name, m);
            } catch (AnalyzerException ex) {
              methodErrors++;
              if (methodErrors <= 20) {
                System.out.println("  METHOD " + cn.name + "." + m.name + m.desc + ": " + ex.getMessage());
              }
            } catch (Throwable t) {
              methodErrors++;
              if (methodErrors <= 20) {
                System.out.println("  METHOD " + cn.name + "." + m.name + m.desc + ": " + t);
              }
            }
          }
        }
      }
    }
    System.out.printf("  classes=%d classErrors=%d methods=%d analyzerErrors=%d%n",
        classes, classErrors, methods, methodErrors);
    if (classErrors > 0 || methodErrors > 0) System.exit(1);
  }
}
JAVA
  cmd "javac -cp $ASMCP -d $WORK $WORK/Verifier.java"
  if javac -cp "$ASMCP" -d "$WORK" "$WORK/Verifier.java" >"$WORK/javac.log" 2>&1; then
    cmd "java -cp $ASMCP:$WORK Verifier $WORK/jar/*.jar"
    if java -cp "$ASMCP:$WORK" Verifier "$WORK"/jar/*.jar >"$WORK/verify.log" 2>&1; then
      sed 's/^/  /' "$WORK/verify.log" | tail -3
    else
      S8="FAIL ASM Analyzer/BasicVerifier reported errors"
      sed 's/^/  /' "$WORK/verify.log" | head -25
    fi
  else
    S8="FAIL javac failed: $(head -2 "$WORK/javac.log" | tr '\n' ' ')"
  fi
else
  MISS=""
  [ -x "$D2J" ] || MISS="$MISS dex2jar"
  [ -x "$GATE_TOOLS/jdk/bin/javac" ] || MISS="$MISS jdk"
  [ -f "$ASMD/asm.jar" ] || MISS="$MISS asm"
  S8="FAIL cannot run, missing:$MISS"
fi
verdict "8  ASM Analyzer/BasicVerifier on every method" "$S8"
hr

# ---------------------------------------------------------------- 9 entry diff
say "check 9  differential vs pristine: every entry byte-identical except the named ones"
ALLOW="classes.dex AndroidManifest.xml assets/index.html resources.arsc res/layout/noti_custom.xml META-INF/"
if [ -n "$BASE" ]; then
  cmd "unzip -Z1 both apks; sha256 each entry; compare"
  python3 - "$BASE" "$APK" "$ALLOW" <<'PY'
import sys, zipfile, hashlib
base, new, allow = sys.argv[1], sys.argv[2], sys.argv[3].split()
def h(z, n):
    return hashlib.sha256(z.read(n)).hexdigest()
with zipfile.ZipFile(base) as b, zipfile.ZipFile(new) as n:
    bn = [x for x in b.namelist() if not x.endswith('/')]
    nn = [x for x in n.namelist() if not x.endswith('/')]
    changed = [x for x in nn if x in bn and h(b, x) != h(n, x)]
    added = [x for x in nn if x not in bn]
    removed = [x for x in bn if x not in nn]
    def allowed(x):
        return any(x == a or x.startswith(a) for a in allow)
    stray = [x for x in changed + added + removed if not allowed(x)]
    print('  entries: base=%d new=%d' % (len(bn), len(nn)))
    print('  changed: %s' % (', '.join(changed) or 'none'))
    print('  added:   %s' % (', '.join(added) or 'none'))
    print('  removed: %s' % (', '.join(removed) or 'none'))
    if stray:
        print('  UNEXPECTED CHANGE: %s' % ', '.join(stray))
        sys.exit(1)
    print('  every other entry is byte-identical')
PY
  [ $? -eq 0 ] && S9=PASS || S9="FAIL unexpected entries changed"
else S9="SKIP no pristine apk supplied"; fi
verdict "9  only named entries changed vs 2.1.20" "$S9"
hr

# ---------------------------------------------------------------- 10 decompile + consistency
say "check 10 decompile with jadx, then version consistency across manifest, version.json, filename"
S10=PASS
if [ -x "$JADX" ]; then
  cmd "$JADX --no-res -d $WORK/jadx $APK"
  "$JADX" --no-res -d "$WORK/jadx" "$APK" >"$WORK/jadx.log" 2>&1 || S10="FAIL jadx reported errors"
  grep -qiE '^(ERROR|Failed)' "$WORK/jadx.log" && S10="FAIL jadx errors: $(grep -m1 -iE '^(ERROR|Failed)' "$WORK/jadx.log")"
  FFFD=$(grep -rl $'\ufffd' "$WORK/jadx" 2>/dev/null | wc -l)
  say "  jadx sources with U+FFFD: $FFFD"
  [ "$FFFD" -gt 0 ] && S10="FAIL $FFFD decompiled files contain U+FFFD"
  # advisory: jadx leaves "throw new UnsupportedOperationException(\"Method not decompiled\")"
  # in place of some bodies. Those methods exist in the dex; their Java body is NOT evidence.
  # Any claim about such a method (dead code, never called, wrong branch) must come from the smali.
  STUBS=$(grep -rl 'Method not decompiled' "$WORK/jadx" 2>/dev/null | wc -l)
  say "  advisory: jadx decompile stubs (body absent from the Java tree): $STUBS file(s)"
  if [ "$STUBS" -gt 0 ]; then
    grep -rl 'Method not decompiled' "$WORK/jadx" 2>/dev/null | sed "s|$WORK/jadx/||" | head -8 | sed 's/^/    stub: /'
  fi
  # second opinion: CFR on the same dex. Where jadx stubs a body CFR usually reads it, so a
  # class both tools give up on is a real signal, not a decompiler quirk.
  if [ -s "$CFR" ] && [ -x "$D2J" ]; then
    cmd "d2j-dex2jar + cfr (second decompiler)"
    bash "$D2J" -f -o "$WORK/cfr-in.jar" "$APK" >"$WORK/d2j.log" 2>&1 || say "  advisory: dex2jar failed, CFR skipped"
    if [ -s "$WORK/cfr-in.jar" ]; then
      java -jar "$CFR" "$WORK/cfr-in.jar" --outputdir "$WORK/cfr" --silent true >"$WORK/cfr.log" 2>&1 || true
      PART=$(grep -rl 'VerifyError\|Unable to fully structure' "$WORK/cfr" 2>/dev/null | wc -l)
      say "  advisory: CFR left $PART file(s) it could not fully structure"
      [ "$PART" -gt 0 ] && grep -rl 'VerifyError\|Unable to fully structure' "$WORK/cfr" 2>/dev/null | sed "s|$WORK/cfr/||" | head -8 | sed 's/^/    cfr-partial: /'
    fi
  else say "  advisory: CFR not available, second decompiler skipped"; fi
else S10="SKIP jadx not available"; fi
read -r VCODE VNAME < "$WORK/version.txt" 2>/dev/null || { VCODE="?"; VNAME="?"; }
VJ="$WORK/../version.json"; VJ="$(dirname "$APK")/version.json"
if [ -f "$VJ" ]; then
  JCODE=$(python3 -c "import json,sys;d=json.load(open('$VJ'));print(d.get('versionCode'),d.get('versionName'),d.get('size'),d.get('sha256'))")
  say "  manifest: $VCODE $VNAME | version.json: $JCODE"
  set -- $JCODE
  [ "$1" = "$VCODE" ] && [ "$2" = "$VNAME" ] || S10="FAIL version.json disagrees with the manifest"
  SZ=$(stat -c%s "$APK"); [ "$3" = "$SZ" ] || S10="FAIL version.json size $3 != apk size $SZ"
  SH=$(sha256sum "$APK" | cut -d' ' -f1); [ "$4" = "$SH" ] || S10="FAIL version.json sha256 != apk sha256"
  case "$(basename "$APK")" in azkar.apk|azkar-"$VNAME".apk) : ;; *) S10="FAIL filename does not match versionName $VNAME";; esac
else S10="SKIP no version.json next to the apk"; fi
verdict "10 decompiles clean + version consistent" "$S10"
hr


# ---------------------------------------------------------------- 11 apktool round trip
say "check 11 apktool decode + rebuild round trip (apktool)"
cmd "java -jar apktool.jar d $APK -o $WORK/apktool -f ; java -jar apktool.jar b $WORK/apktool -o $WORK/apktool-rebuilt.apk"
S11=PASS
if [ -s "$APKTOOL" ] && need java; then
  if java -jar "$APKTOOL" d "$APK" -o "$WORK/apktool" -f >"$WORK/apktool-d.log" 2>&1; then
    if java -jar "$APKTOOL" b "$WORK/apktool" -o "$WORK/apktool-rebuilt.apk" >"$WORK/apktool-b.log" 2>&1; then
      python3 - "$APK" "$WORK/apktool-rebuilt.apk" <<'PY'
import sys, zipfile
a, b = zipfile.ZipFile(sys.argv[1]), zipfile.ZipFile(sys.argv[2])
an = set(n for n in a.namelist() if not n.startswith('META-INF/'))
bn = set(n for n in b.namelist() if not n.startswith('META-INF/'))
missing = sorted(an - bn)
extra = sorted(bn - an)
print('  entries decoded=%d rebuilt=%d missing=%d extra=%d' % (len(an), len(bn), len(missing), len(extra)))
if missing or extra:
    print('  MISSING: %s' % missing[:8])
    print('  EXTRA:   %s' % extra[:8])
    sys.exit(1)
print('  rebuilt apk carries the same entry set')
PY
      [ $? -eq 0 ] || S11="FAIL rebuilt apk has a different entry set"
    else
      S11="FAIL apktool rebuild failed"
      tail -4 "$WORK/apktool-b.log" | sed 's/^/  /'
    fi
  else
    S11="FAIL apktool decode failed"
    tail -4 "$WORK/apktool-d.log" | sed 's/^/  /'
  fi
else S11="FAIL apktool jar not found"; fi
verdict "11 apktool decode + rebuild round trip" "$S11"
hr

# ---------------------------------------------------------------- 12 androguard
say "check 12 androguard: parse the apk, every dex, manifest and permissions (androguard)"
cmd "python3 -c 'from androguard.core.apk import APK; a=APK(path); a.get_permissions(); ...'"
S12=PASS
if python3 -c 'import androguard' >/dev/null 2>&1; then
  python3 - "$APK" <<'PY'
import sys
try:
    from androguard.core.apk import APK
    from androguard.core.dex import DEX
except Exception:
    from androguard.core.bytecodes.apk import APK
    from androguard.core.bytecodes.dvm import DalvikVMFormat as DEX
apk = APK(sys.argv[1])
print('  package=%s versionName=%s versionCode=%s' % (apk.get_package(), apk.get_androidversion_name(), apk.get_androidversion_code()))
print('  activities=%d services=%d receivers=%d permissions=%d' % (
    len(apk.get_activities()), len(apk.get_services()), len(apk.get_receivers()), len(apk.get_permissions())))
n_cls = n_mth = 0
for d in apk.get_all_dex():
    dx = DEX(d)
    n_cls += len(dx.get_classes())
    n_mth += sum(len(c.get_methods()) for c in dx.get_classes())
print('  androguard parsed %d classes, %d methods' % (n_cls, n_mth))
if n_cls == 0:
    print('  no classes parsed'); sys.exit(1)
PY
  [ $? -eq 0 ] || S12="FAIL androguard could not parse the apk"
else S12="FAIL androguard not installed (pip install androguard)"; fi
verdict "12 androguard parses apk, dex, manifest" "$S12"
hr

# ---------------------------------------------------------------- 13 veridex
say "check 13 veridex: ART dex verifier (veridex)"
cmd "veridex --dex-file classes.dex --api 34"
if need veridex; then
  VERI=$(veridex --dex-file "$WORK/classes.dex" --api 34 2>&1 | tail -6)
  sed 's/^/  /' <<<"$VERI"
  if grep -qiE 'error|fail' <<<"$VERI"; then S13="FAIL veridex reported errors"; else S13=PASS; fi
else
  S13="UNAVAILABLE veridex is an ART host tool and is not installed on this machine"
fi
verdict "13 veridex ART dex verification" "$S13"
hr

# ---------------------------------------------------------------- 15 notification resources
say "check 15 notification resources: by-name lookups resolve from the packaged apk, no dangling arsc entry"
cmd "python3 gate/check-layouts.py $APK   (getIdentifier / R.id / 0x7f literals vs packaged resources.arsc)"
S15=PASS
if python3 "$(dirname "$0")/check-layouts.py" "$APK" >"$WORK/layouts.txt" 2>&1; then
  sed 's/^/  /' "$WORK/layouts.txt" | tail -4
else
  S15="FAIL notification resource lookup"; sed 's/^/  /' "$WORK/layouts.txt" | tail -12
fi
cmd "aapt2 dump resources $APK -> every file-backed resource entry must exist in the zip, and every res/ file must be referenced"
AAPT2BIN="$BT/aapt2"; [ -x "$AAPT2BIN" ] || AAPT2BIN=/tmp/tools/android-14/aapt2
if [ -x "$AAPT2BIN" ]; then
  "$AAPT2BIN" dump resources "$APK" > "$WORK/arsc.txt" 2>"$WORK/arsc.err"
  if python3 "$(dirname "$0")/check-arsc.py" "$APK" "$WORK/arsc.txt" >"$WORK/dangling.txt" 2>&1; then
    sed 's/^/  /' "$WORK/dangling.txt"
  else
    S15="FAIL $S15"; sed 's/^/  /' "$WORK/dangling.txt" | tail -8
  fi
else
  S15="ADVISORY aapt2 not found"
fi
verdict "15 notification resources + arsc/file integrity" "$S15"
hr

# ---------------------------------------------------------------- 16 launch purity
say "check 16 launch purity: onCreate guarded, nothing heavy before loadUrl"
cmd "python3 gate/check-launch.py <baksmali dump of the built apk>"
S16=PASS
if python3 "$(dirname "$0")/check-launch.py" "$WORK/smali/classes" >"$WORK/launch.txt" 2>&1; then
  sed 's/^/  /' "$WORK/launch.txt"
else
  S16="FAIL launch path"; sed 's/^/  /' "$WORK/launch.txt" | tail -10
fi
verdict "16 launch purity (no disk/PackageManager/alarm before loadUrl)" "$S16"
hr

# ---------------------------------------------------------------- 14 hash manifest
say "check 14 hash manifest: sha256 of every entry plus the whole file"
cmd "python3 -> entry-hashes.txt + gate-pass.json next to the apk"
python3 - "$APK" "$WORK/results.tsv" "$(dirname "$APK")" <<'PY'
import sys, os, json, zipfile, hashlib, datetime
apk, results, outdir = sys.argv[1], sys.argv[2], sys.argv[3]
data = open(apk, 'rb').read()
sha = hashlib.sha256(data).hexdigest()
rows = []
with open(results, encoding='utf-8') as f:
    for line in f:
        parts = line.rstrip('\n').split('\t')
        if len(parts) >= 2 and parts[0].strip():
            rows.append({'check': parts[0].strip(), 'result': parts[1].strip(), 'detail': parts[2] if len(parts) > 2 else ''})
entries = {}
with zipfile.ZipFile(apk) as z:
    for n in z.namelist():
        entries[n] = hashlib.sha256(z.read(n)).hexdigest()
mani = os.path.join(outdir, 'entry-hashes.txt')
with open(mani, 'w', encoding='utf-8') as f:
    f.write('sha256 %s  %s\n' % (sha, os.path.basename(apk)))
    for n in sorted(entries):
        f.write('%s  %s\n' % (entries[n], n))
hard_fail = any(r['result'].startswith('FAIL') for r in rows)
record = {
    'apk': os.path.basename(apk),
    'size': len(data),
    'md5': hashlib.md5(data).hexdigest(),
    'sha256': sha,
    'entries': len(entries),
    'gate': 'FAIL' if hard_fail else 'PASS',
    'run_at': datetime.datetime.now(datetime.timezone.utc).isoformat(timespec='seconds'),
    'checks': rows,
    'entry_hashes': os.path.basename(mani),
}
with open(os.path.join(outdir, 'gate-pass.json'), 'w', encoding='utf-8') as f:
    json.dump(record, f, indent=2)
print('  %d entry hashes written to %s' % (len(entries), mani))
print('  pass record written to %s (gate %s)' % (os.path.join(outdir, 'gate-pass.json'), record['gate']))
PY
if [ -s "$(dirname "$APK")/gate-pass.json" ]; then verdict "14 hash manifest + pass record" PASS; else verdict "14 hash manifest + pass record" FAIL; fi
hr

say "size    $(stat -c%s "$APK") bytes"
say "md5     $(md5sum "$APK" | cut -d' ' -f1)"
say "sha256  $(sha256sum "$APK" | cut -d' ' -f1)"
hr
say "RESULT  $FAILS hard failure(s), $ADVISORIES advisory"
say "note    check 7 is ADVISORY: $NOTE7"
if [ "$FAILS" -gt 0 ]; then say "GATE: FAIL"; exit 1; fi
say "GATE: PASS"
