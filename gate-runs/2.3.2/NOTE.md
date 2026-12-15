# gate run 2.3.2 (343)

apk: azkar-2.3.2.apk
size: 70,042,811 bytes
sha256: 1eea7d3ab2ab677510b35fc0bcf2108626d084b302d13a295c686a9a7467642a
md5: 93adaeb6d81b602ae795b35fc4cef0cc
entries: 74
baseline for the differential: azkar-2.2.8.apk (the published 2.2.8 build)
run at: 2026-12-15T18:18:14+00:00

## Result

Every hard check passes. The gate exits FAIL for one reason only: check 10 compares the
apk against the version.json that is live on the site, and that file still describes
2.2.8. It can only pass after 2.3.2 is published. This is the same shape as the 2.2.8 run.

## Check 9, the differential, against 2.2.8

changed: classes.dex, AndroidManifest.xml, assets/index.html, META-INF/K.SF, META-INF/K.RSA, META-INF/MANIFEST.MF
added: none
removed: none
every other entry is byte-identical

No audio entry changed in this build. The approved audio edits (the afasy2 tail trim, the
غزالي and سمرقندي intros, and the two Jeddah files hosted on the site) went into 2.2.8
already, so they are part of the baseline here and do not appear as changes.

What changed and why:
- classes.dex: the resume health check. The page now signals the app when it is alive;
  the app never pings or judges a page that has not signalled; a 20 second ceiling and a
  10 second rebuild cooldown replace the old fixed 400 ms budget. The renderer-death
  rebuild is unchanged.
- assets/index.html: the single volume slider (design A) on both screens, the second
  slider, its handler and the two stored values deleted, the wizard step restored once
  per load instead of on every step, and the wizard body made scrollable.
- AndroidManifest.xml: versionCode 343 / versionName 2.3.2.

## Files

- gate-record.json: the machine record of every check with its verdict
- gate-run.log: the full run, with the exact command line behind each verdict
- entry-hashes.txt: sha256 of every entry in the apk
