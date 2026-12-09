# FINDINGS — shared ledger for the 2.1.51 build

One entry per finding. This file is append-only in spirit: an entry that later turns out
not to be a defect stays here, marked as such with the reason, rather than being deleted.

Fields: **id** — **where** (class and method, or the page) — **what is wrong** — **how found**
— **status** (fixed / open / deferred / not-a-defect) — **round** it was fixed in —
**build** (sha256 of the apk where the fix was verified) — **verified by**.

Builds so far:

| round | item | sha256 | gate |
|---|---|---|---|
| 1 | coloured-card RemoteViews guard | `4d2f479b70a379e82be368673692f27ea71f02376c25b21a8923bb416e15b0e6` | PASS, 15 checks |
| 2 | launch hardening + breadcrumbs | `b69ee1b5b91521bed783e945327b2f0f6c194d7ec2a5885723f9bbb3b4c1c509` | PASS, 16 checks |
| 3 | one notification id per family | `9e3ae5972e2a875272455b2c89d004ded38a4c1e23808a6730b9def440bb38c6` | PASS, 16 checks |
| 4 | AZ-015 pre-prayer reminder lost when Sched.all runs late | `25147ff3bfd4fea4ca44f9ce32f43e45f63bba1a871360c8315cf99acc1aa83c` | PASS, 16 checks |
| 5 | AZ-015 dedupe: one reminder per window | `844cda0138bdac5c338fd68c330616a2685b672393c9cf60af1f5cb738b3218c` | PASS, 16 checks |

## Findings

| id | where | what is wrong | how found | status | round | build | by |
|---|---|---|---|---|---|---|---|
| F-01 | `Sal.startReminderSound` | Ringer gate inverted: sound only played when the ringer was NOT normal, so a normal ringer gave a silent reminder | dex read of 2.1.49 vs 2.1.41 | fixed | 1 | `4d2f479b…` | me |
| F-02 | `Noti.channels` | Channels were created with a sound (`defSound` → `setSound`), which double-sounds when the app also plays its own reminder audio | dex read | fixed (sound null on every channel) | 1 | `4d2f479b…` | me |
| F-03 | `Sal.ensure` | Dead code: never called, so nothing re-arms the reminder path from that route | dex call-graph read | open | — | — | me |
| F-04 | build pipeline / `resources.arsc` | 2.1.49 shipped the card code but not the layout: the repack took `resources.arsc` from the 2.1.20 base, so `res/layout/noti_custom.xml` was never in the packaged resources | `aapt2 dump resources` on the shipped apk | fixed (arsc rebuilt from the tree; layout packaged) | 1 | `4d2f479b…` | me |
| F-05 | `Noti.custom` | Cached-layout test was `if-nez v7, :cond_ids`, so with `ncLay == 0` it fell into `new RemoteViews(pkg, 0)` instead of resolving the ids | dex read | fixed | 1 | `4d2f479b…` | me |
| F-06 | `Noti.custom` | `nc_title`, `nc_body`, `nc_icon` were cached without checking the lookup returned non-zero | dex read | fixed (each bails to null when 0) | 1 | `4d2f479b…` | me |
| F-07 | `Noti.custom` | Text colour pick inverted: a bright background got white text | dex read | fixed | 1 | `4d2f479b…` | me |
| F-08 | `Noti.build`, `Sal.remind`, `AdhanService`, `Fg`, `DlwService`, `Br.updNotify` | كتم/إيقاف actions existed only on the adhan path; every other notification had none | dex read | fixed (card + actions at all six build sites) | 1 | `4d2f479b…` | me |
| F-09 | `Noti.nid`, `Fg.ID`, `AdhanService.startForeground` | Notification id 77 is shared by the foreground service notification, the service's own `startForeground`, and every adhan/pre/salat content notification, so one replaces another | dex read | fixed — adhan 77, pre 78, salat 79, other 80, ak* 600+i; Fg's own foreground notification moved to 90; AdhanService now calls `Noti.nid(kind, index)` so its `startForeground` id is the same as the content notification it shows | 3 | `9e3ae597…` | audit agent + me |
| F-10 | `Noti.channels` | Old-channel cleanup can delete a channel that currently has a live notification, which drops that notification | dex read | deferred — needs a "no live notification" condition, and I cannot exercise the race without his device | — | — | audit agent |
| F-11 | `assets/index.html` | Load-time migrations reset `preSound`, `salatSound` and the non-Fajr muezzin on every launch, so his chosen reminder sound never survived a launch | page read | open (queued) | — | — | audit agent |
| F-12 | `Alm.kind` | Code 300 is labelled `akpost` and 400 is labelled `salat`; 300 is the salat reminder and 400 is the daily refresh alarm | dex read | open (queued) | — | — | audit agent |
| F-13 | `Sched.set` / `Sched.all` | The arm record and the real alarm can diverge: a second failure is swallowed with no record, so the guard keeps an alarm that is not scheduled | dex read | deferred — behaviour change I cannot verify without a device | — | — | audit agent |
| F-14 | `DlwService.prog` | `if (i <= 100) i = 100`, so the download notification always shows 100% | dex read | open (queued) | — | — | audit agent |
| F-15 | `Dlw.spawn` | Liveness test inverted (`if-eqz` on `live()`), so it spawns only when a writer is already live: duplicate writer on resume | dex read | open (queued) | — | — | audit agent |
| F-16 | `AdhanService.fallbackNotify` | Uses the API-26 `Notification.Builder(ctx, channel)` unguarded: `NoSuchMethodError` on API below 26 | dex read | open (queued) | — | — | audit agent |
| F-17 | `assets/index.html` (`perms()`) | Reports notifications as fine when they are actually blocked, on Android 7 to 12 | page read | deferred — page behaviour I cannot exercise without a device | — | — | audit agent |
| F-18 | `resources.arsc` in 2.1.50 | The published 2.1.50 has zero `res/raw` entries in `resources.arsc` while the ten files are still in the zip; 2.1.41, 2.1.49 and 2.1.51 all carry the ten entries `0x7f050000`–`0x7f050009` | new gate check 15 | fixed (arsc rebuilt with all ten; check 15 now guards it) | 1 | `4d2f479b…` | me |
| F-19 | `res/raw/*` | None of the ten `res/raw` files is referenced by the dex: no `R.raw` class, no `"raw"` name lookup, no `android.resource` URI, no `0x7f05…` id constant. `subhan_allah.mp3` is therefore an orphan, as are the other nine | dex grep + `aapt2` dump | open (removal of `subhan_allah.mp3` queued; the other nine left in place pending instruction) | — | — | me |
| F-20 | `App.install` (2.1.46) | Deleted the downloaded apk at startup (`Dl.fileFor` + `delete`) — the cause of the 2.1.46 launch hang; removed in 2.1.47 | dex diff 2.1.46 vs 2.1.47 | fixed (historical, in 2.1.47) | — | 2.1.47 | me |
| F-21 | `publish.sh` | The `--set-rollback` path was unreachable: the apk argument check ran before it, so `publish.sh --set-rollback 2.1.41` failed with "no such apk: --set-rollback" | running it | fixed (block moved above the argument check) | — | — | me |
| F-22 | `MainActivity.onCreate` | The launch path did disk cleanup (`Dl.clean`) and alarm scheduling (`Sched.all`) before the page loaded, with no guard around the body: any failure left the splash up | dex read | fixed (guarded shell, work moved to `bgWork` after `onPageFinished`) | 2 | `b69ee1b5…` | me |
| F-23 | `MainActivity` | No breadcrumb and no non-crash evidence: a hang left nothing behind to read | design gap | fixed (`onCreate start` / `page finished` appended to `crash.txt`, the file the errors card shows) | 2 | `b69ee1b5…` | me |

| AZ-015 | `Sched.all` (per-prayer loop, `.line 33`) | The pre-prayer reminder is only armed when its time is still more than 1s in the future, so any `Sched.all` run after the pre window opens (app open, alarm firing, boot) drops that prayer's reminder entirely - it never exists, with a `preMin`-wide hole per prayer | audit agent, confirmed by reading the smali | fixed - the reminder is now armed from the window start: if its time is ahead it arms at that time, and if the window has already opened it arms at now+1s so it fires at once instead of being lost. During an open window each `Sched.all` run re-armed, so opening the app twice inside the window could remind twice - closed in round 5 by `Alm.armedInWindow`, which reads the existing `arm<code>` record and skips the arm when that record already falls inside the current window | 4 | `25147ff3…` | audit agent + me |

## Deferred and open, with reasons

- **F-10** channel deletion while showing: the fix is to delete old channels only when nothing is posted, or only once at first run. Both are behaviour changes I cannot exercise without his device, so it gets its own round rather than being bundled.
- **F-13** `Sched.set` failure record: touches the alarm bookkeeping that guards the adhan horizon. Wrong is worse than absent here, so it gets its own round with its own gate run.
- **F-17** `perms()` on Android 7–12: page logic that needs a device on an older API level to confirm; deferred rather than guessed.
- **F-03** `Sal.ensure` dead code: harmless today. Fixing it changes when the reminder re-arms, which is the same area as F-01, so it waits for a round where that path can be checked as a whole.
- **F-11**, **F-12**, **F-14**, **F-15**, **F-16**, **F-19**: queued, each as its own round with a full gate run.
- **AZ-014** (audit, P1-possible): `Sched.all` arms the daily refresh alarm with id 400 and `Alm.kind(400)` returns `salat`, so housekeeping is classified as a prayer event. Queued next, together with F-12 (the 300/400 mapping), because both are the same classification table.
- **AZ-012** (audit, P2): `Sched.set` swallows both `setExactAndAllowWhileIdle` and its fallback in an empty catch while callers call `Alm.note` unconditionally, so diagnostics report an alarm as armed when nothing was scheduled. Queued; it is F-13 restated with the audit id.
- **AZ-013** (audit, P2 latent): the akPost loop in `Sched.all` may have no exit once all three candidate times are past, which would be an ANR in the receiver. Queued, and the smali is to be read before acting because jadx can mis-render `while`/`break`.
- **AZ-015 dedupe** (closed in round 5, `844cda01…`): `Alm.armedInWindow(ctx, code)` returns true when `arm<code>` holds a time inside the current window (`>= now - preMin*60000`), and the immediate pre arm is skipped when it does. A second `Sched.all` inside the same window therefore arms nothing; a record from an earlier day does not match, so the next day still arms. The record says armed, not fired, so an armed-but-never-fired window is treated as done - which is what the owner asked for.

## Not defects, kept for the record

- **N-01** "cardX / applyCustomK / applyCustomApp have inverted guards" — reported by me in round 1, withdrawn. The guards are correct (`if-eqz` on settings, `if-nez` after a lookup that returned 0). I misread `if-nez` as "jump when non-null". The only polarity bug was the cached-layout branch, now F-05.
- **N-02** "one `enableVibration` call left in `Noti.smali`" — checked all four call sites (`Noti`, `Sal`, `DlwService`, `MainActivity$Br`): every one passes `false`. No live vibration call exists in the tree.
- **N-03** "the card guard is the launch hang" — withdrawn as an attribution. The build on his phone is 2.1.47, which contains no card code at all. The launch hang is treated as unexplained; the structural hardening (F-22, F-23) is the fix, not the guard.
