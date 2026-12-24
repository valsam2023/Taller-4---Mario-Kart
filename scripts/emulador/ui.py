import subprocess, sys, re, xml.etree.ElementTree as ET, time, os
import os
ADB = os.environ.get("ADB", "adb")  # por defecto, el adb del PATH
def adb(*a, **k): return subprocess.run([ADB, *a], capture_output=True, **k)
def dump():
    adb("shell", "uiautomator", "dump", "/sdcard/ui.xml")
    xml = adb("exec-out", "cat", "/sdcard/ui.xml").stdout.decode("utf-8", "replace")
    return ET.fromstring(xml[xml.index("<"):])
def nodes(root):
    for n in root.iter("node"):
        t = (n.get("text") or "") + " | " + (n.get("content-desc") or "")
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.get("bounds") or "")
        if m: yield t.strip(" |"), tuple(map(int, m.groups())), n
def find(text, root=None, exact=False):
    root = root or dump()
    for t, (x1, y1, x2, y2), n in nodes(root):
        if (text == t.split(" | ")[0] or text == t) if exact else (text.lower() in t.lower()):
            if x2 > x1 and y2 > y1: return ((x1 + x2) // 2, (y1 + y2) // 2)
    return None
def tap(text, exact=False, tries=3):
    for _ in range(tries):
        p = find(text, exact=exact)
        if p:
            adb("shell", "input", "tap", str(p[0]), str(p[1])); time.sleep(1.2); return p
        time.sleep(1)
    print("NO ENCONTRADO:", text); sys.exit(2)
def texts():
    return [t for t, _, _ in nodes(dump()) if t]
def scroll_down(): adb("shell", "input", "swipe", "540", "1800", "540", "700", "350"); time.sleep(1)
def scroll_up(): adb("shell", "input", "swipe", "540", "700", "540", "1800", "350"); time.sleep(1)
def shot(path):
    data = adb("exec-out", "screencap", "-p").stdout
    open(path, "wb").write(data); print("captura:", path, len(data), "bytes")
if __name__ == "__main__":
    cmd, *args = sys.argv[1:]
    if cmd == "tap": print("tap en", tap(args[0], exact=len(args) > 1 and args[1] == "exact"))
    elif cmd == "texts":
        for t in texts(): print(" -", t)
    elif cmd == "shot": shot(args[0])
    elif cmd == "down": scroll_down()
    elif cmd == "up": scroll_up()
    elif cmd == "has": print("SI" if find(args[0]) else "NO")
