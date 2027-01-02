# What changed in 2.7.4 / 646 (base: 2.7.3 / 642, tree smali-work16)

Every change is in smali. Java sources for the four helper classes are in java-src/.

## New classes (compiled with ecj -encoding UTF-8, dexed with d8, baksmali'd, spliced in)
- `CallTick` (rewritten): same 3 constructors + `stop()`, plus `setOnCall(Runnable)` and field `onCall`.
  On a call (Settings.callMute && AudioManager.getMode() != 0): stopped=true, cancel vibration,
  tts.stop(), mp.setVolume(0,0), mp.stop(), mp.release(), then onCall.run() once; no reschedule.
  Otherwise: apply vol (or AdhanService.muted -> 0) and reschedule in 1000 ms.
- `CallStop` (new): Runnable -> AdhanService.finishPlay().
- `RemStop` (new): Runnable -> RemService.access$000(svc)  (= done()).  Hand-written smali.
- `SalStop` (new): Runnable -> SalSvc.inst.done(ctx).

## AdhanService.smali
- setupMp(FZ): `move v4, p1` at entry (registers 7 -> 8); CallTick built with `(p0, mp, v4)`;
  `setOnCall(new CallStop(p0))`; `callTick.run()` immediately instead of `postDelayed(1000)`.
- speak(String,F): CallTick(tts) gets `setOnCall(new CallStop(p0))` (registers 5 -> 6).
- lambda$speak$2 (TTS onInit): null guard at the top, `if-nez` on tts -> return (registers 6 -> 7).
- releaseMp(): stop and release each in its own try, `mp = null` always.

## RemService.smali
- start(MediaPlayer,F): `.registers 5`; `iput mp` right after setWakeMode; CallTick built with the float
  register; RemStop created AFTER the CallTick (v1) and wired with setOnCall; `run()` after `start()`;
  failure path unchanged (Sal.rcvErr + return false).
- speak(F): `.registers 5`, RemStop wired with setOnCall before run().
- stopAll(): stop and release each in its own try, `mp = null` always, tts block unchanged.
  IMPORTANT: the exception handler must NOT reuse the register that holds the player.
- RemService$3.smali onInit(I): null guard on the tts getter, `if-nez` -> return.

## SalSvc.smali
- startTick(Context, MediaPlayer): inverted condition fixed (was `if (mp == null)` wrapping everything);
  stops the old tick, returns when mp == null, builds CallTick + SalStop onCall, run().
- onStartCommand: startTick removed from the `!live` block, called right after play() (label :goto_7c).
- releaseMp(): stops and clears the tick first; stop/release each in its own try.

No lambdas anywhere. DIAG untouched. Nothing uploaded to the site or a store.
