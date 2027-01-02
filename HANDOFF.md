# Azkar build handoff (state as of 2.7.4 / 646)

## Artifacts
- Base tree (2.7.3 / 642): `smali-work16`
- Current tree (2.7.4 / 646): `smali-work20`  (work20 = work16 + the whole call-stop fix)
- dex of 646: `classes-new23.dex`
- APK 646: `/workspace/build/azkar-2.7.4-final.apk`
  sha256 d71730ff89e2dd92eb928e4bcd648c4396c19a847f510aa57329e9e86192b0a7, 62,796,782 bytes
  https://raw.githubusercontent.com/tazkir-alsalah/azkar/apk-274final-646/azkar-2.7.4-final.apk
- Assets base APK (2.5.4): /workspace/apk/azkar-2.5.4.apk (repack2.py reads it)

## Build steps
1. Java -> dex -> smali (only for the four helper classes):
   java -jar /workspace/tools/ecj.jar -source 1.8 -target 1.8 -nowarn -encoding UTF-8 \
     -bootclasspath /workspace/tools/p34j/android.jar -cp /workspace/build/appjar.jar -d cls \
     java-src/com/mohamed/azkar2/CallTick.java ...   # -encoding UTF-8 is MANDATORY
   /workspace/tools/android-14/d8 --min-api 23 --lib /workspace/tools/p34j/android.jar \
     --classpath /workspace/build/appjar.jar --output dexout cls/com/mohamed/azkar2/*.class
   java -jar /workspace/tools/baksmali.jar d dexout/classes.dex -o smaliOut
2. Splice: copy the generated .smali over a fresh copy of the base tree, then
   java -jar /workspace/tools/smali.jar a smali-work20 -o classes-new23.dex
3. Repack + sign:
   python3 repack2.py classes-new23.dex 646 2.7.4 out-raw.apk page.html
   export PATH=/workspace/tools/android-14:$PATH
   zipalign -p -f 4 out-raw.apk out.apk
   apksigner sign --ks /downloads/keystore-azkar.jks --ks-key-alias k \
     --ks-pass file:/tmp/ks.pass --key-pass file:/tmp/key.pass --v1/2/3-enabled true out.apk
   (passwords: awk '/^Store/{print $NF}' /downloads/KEYSTORE-INFO.txt and /^Key/)
   page.html = assets/index.html extracted from the previous APK (azkar-2.7.3.apk).
4. Publish: tools vault write-file --name "GitHub Azkar repo publish token" --key password
   --return-channel app_chat --json ; then git push to
   https://x-access-token:$T@github.com/tazkir-alsalah/azkar.git HEAD:refs/heads/<branch>
   Verify by re-downloading and cmp-ing. Delete the token file afterwards.

## Verification that must pass before any APK goes out
1. `java -cp "/workspace/tools/asm/*:/tmp/vcls" Verifier /tmp/<dex>.jar` -> 0 classErrors, 0 analyzerErrors
   (dex2jar first: sh /workspace/tools/dex-tools/d2j-dex2jar.sh -f <dex> -o <jar>).
2. Old-JVM dataflow verifier on every class (catches register-type bugs):
   java -cp "/workspace/tools/asm/*:/tmp/asmfix" Fix2 <jar> /tmp/v49.jar   # forces class version 49
   java -cp "/tmp/asmfix:/tmp/v49.jar:/workspace/tools/p34j/android.jar" LoadAll /tmp/v49.jar
   -> must print loaded=87 failed=0
3. Register audit (v-register < locals for every touched method) - see CHANGES + the audit snippet in
   this bundle's README section.
4. Harnesses (all must be green):
   - CallTick logic:  java -cp handoff/sim12/out com.mohamed.azkar2.Test        (24 cases)
   - real AdhanService bytecode (TTS guards): java -cp "handoff/sim13/out:<dex jar>:/workspace/tools/p34j/android.jar" com.mohamed.azkar2.Runner
   - real RemService.start bytecode (volume): java -cp "handoff/sim14/out:/tmp/v49.jar:/workspace/tools/p34j/android.jar" com.mohamed.azkar2.RemStartTest
5. dexdump proof from the FINAL apk (not the tree), quote the instructions:
   - AdhanService.lambda$speak$2: iget-object v2,..tts ; if-nez v2 ; return-void
   - RemService$3.onInit: if-nez v0 ; return-void
   - RemService.start (registers 5): setVolume {v3,v4,v4} and CallTick.<init> {v0,v2,v3,v4} with the SAME v4
   - AdhanService.setupMp (registers 8): move v4,v6 ; setVolume {v7,v6,v6} ; CallTick.<init> {v2,v5,v3,v4}
6. apksigner verify -v (v1+v2+v3), zipalign -c -p 4, aapt2 badging (versionCode/versionName),
   gate/check-arsc.py + gate/check-layouts.py, entry list identical to 2.5.4, manifest diff only at
   the versionCode/versionName offsets (838, 3800, 3801).

## Branches in tazkir-alsalah/azkar
- main, apk-265sched-622, apk-272sched-640, apk-273sched-642
- apk-274sched-643, apk-274call-644, apk-275call-645  = abandoned/broken, do not ship
- apk-274final-646 = the good build (2.7.4 / 646)
- state-646 = this handoff bundle

## Known open items
- SalSvc.done() does not stop the tick (doc does not cover it): after the salat sound finishes the tick
  keeps firing once a second on a released player until the next salat starts. One-line fix if wanted.
- 20 muezzin-name misspellings to correct whenever he asks for a build.
- Old 2.7.4/643 had Played.clearLast on failure; the 646 base (2.7.3) does not, and 646 does not add it.
