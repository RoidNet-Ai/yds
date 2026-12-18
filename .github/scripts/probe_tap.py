import re, subprocess, sys, time
def dump():
    subprocess.run("adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1", shell=True)
    try:
        return open('/tmp/ui.xml', encoding='utf-8', errors='replace').read()
    except Exception:
        return ''
def texts(x):
    return [t for t in re.findall(r'(?:text|content-desc)="([^"]+)"', x) if t.strip()]
def tap_text(*names):
    x = dump()
    for n in names:
        m = re.search(r'(?:text|content-desc)="[^"]*' + re.escape(n) + r'[^"]*"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', x)
        if m:
            cx = (int(m.group(1)) + int(m.group(3))) // 2
            cy = (int(m.group(2)) + int(m.group(4))) // 2
            print(f"TAP {n} at {cx},{cy}", flush=True)
            subprocess.run(f"adb shell input tap {cx} {cy}", shell=True)
            time.sleep(3)
            return True
    print("NOT FOUND", names, "visible:", texts(x)[:25], flush=True)
    return False
if sys.argv[1] == 'tap':
    tap_text(*sys.argv[2:])
elif sys.argv[1] == 'show':
    print(sys.argv[2], "TEXTS:", texts(dump())[:40], flush=True)
