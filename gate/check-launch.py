#!/usr/bin/env python3
"""Launch purity: the app's first screen must not wait on disk, package manager, alarms
or notifications.

    check-launch.py <baksmali-dir>        e.g. /tmp/gate-run.xxx/smali/classes

Checks, on MainActivity:
  1. onCreate exists, is a thin shell: it calls onCreateSafe inside try/catch and calls
     ensureWv in the catch path, so a failure still leaves a WebView loading the page.
  2. onCreateSafe reaches loadUrl before it touches anything heavy: no Dl.* (download
     cleanup), no Sched.all (alarms), no prefetch, no PackageManager, no AlarmManager, no
     NotificationManager before the loadUrl call.
"""
import sys, os

root = sys.argv[1]
p = os.path.join(root, 'com/mohamed/azkar2/MainActivity.smali')
if not os.path.isfile(p):
    print('MainActivity.smali not found under %s' % root)
    sys.exit(1)
s = open(p, encoding='utf-8').read()

def method(name):
    key = '.method protected %s(' % name
    i = s.find(key)
    if i < 0:
        return None
    j = s.index('.end method', i)
    return s[i:j]

onCreate = method('onCreate')
safe = method('onCreateSafe')
fail = []

if onCreate is None:
    fail.append('MainActivity.onCreate not found')
else:
    if 'onCreateSafe(' not in onCreate:
        fail.append('onCreate does not call onCreateSafe')
    if 'ensureWv(' not in onCreate:
        fail.append('onCreate has no ensureWv fallback')
    if 'catchall' not in onCreate:
        fail.append('onCreate body is not wrapped in try/catch')

if safe is None:
    fail.append('MainActivity.onCreateSafe not found')
else:
    k = safe.find('loadUrl(')
    if k < 0:
        fail.append('onCreateSafe never calls loadUrl')
    else:
        before = safe[:k]
        forbidden = {
            'Dl;->': 'download cleanup',
            'Sched;->': 'alarm scheduling',
            'prefetch': 'prefetch',
            'getPackageManager': 'PackageManager',
            'AlarmManager': 'AlarmManager',
            'NotificationManager': 'NotificationManager',
            'Notification;->': 'notification build',
            'getFilesDir': 'disk',
        }
        for token, what in forbidden.items():
            if token in before:
                fail.append('onCreateSafe touches %s before loadUrl' % what)
        print('onCreateSafe: %d instructions before loadUrl, forbidden calls checked: %d'
              % (before.count('\n'), len(forbidden)))

if fail:
    for f in fail:
        print('FAIL %s' % f)
    sys.exit(1)
print('launch path is guarded and carries no disk, PackageManager, alarm or notification work before loadUrl')
