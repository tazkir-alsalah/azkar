# Gate run for 2.2.8 (versionCode 339)

APK: azkar-2.2.8.apk
sha256: dbc44b64554add960e47499583b3e8dee66e325a017b2f3323776f080c3442df
size: 70,042,811 bytes
Baseline for check 9: azkar-2.2.7.apk

Result: 14 PASS, 1 FAIL, 1 ADVISORY, 1 UNAVAILABLE.

The single FAIL is check 9, "only named entries changed vs pristine": the changed-entry
allowlist has no entry for an audio asset, and this release deliberately changes exactly
one, assets/audio/afasy2.mp3 (its trailing dead air removed, at the user's request and
after he heard it). No other entry strays from the baseline. The record is kept as the
gate produced it, unedited, rather than rewritten to pass.

This build was published before this run completed because the user asked for it to be
live first. It is the same file the gate checked, byte for byte.
