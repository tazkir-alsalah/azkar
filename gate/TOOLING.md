# Gate tooling

`gate.sh` fetches every external tool once into `$GATE_TOOLS` (default `/tmp/gate-tools`) and
reuses it. Nothing here is committed: the directory holds only downloaded tools.

| tool | version | source | why |
|---|---|---|---|
| build-tools (aapt2, apksigner, zipalign) | Android 14 | local SDK | package metadata, signature, alignment |
| baksmali / smali | 2.5.2 | bitbucket.org/JesusFreke/smali | dex disassembly and the reassembly round trip |
| jadx | 1.5.0 | github.com/skylot/jadx | Java view, U+FFFD scan |
| dex-tools (dex2jar) | 2.4 | github.com/pxb1988/dex2jar | feeds the second decompiler |
| CFR | 0.152 | repo1.maven.org/maven2/org/benf/cfr | second decompiler: reads bodies jadx leaves as "Method not decompiled" |
| androguard | system package | — | independent apk/dex/manifest parse |
| asm | 9.x | local | Analyzer/BasicVerifier over every method |

Two decompilers on purpose. jadx stubs some method bodies, so a method missing from the Java
tree is not evidence that it is absent or unused; check 10 prints every jadx stub as an
advisory and runs CFR over the same dex for a second opinion. The dex and the smali remain
the evidence of record.
