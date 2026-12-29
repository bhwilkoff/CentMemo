"""The app's tap tests in a simulator on GitHub's Macs, beside the stand-in server
(tools/local_stack/native.mjs), with synthetic people only.

This never stands in for a real device (Ben, 2026-11-26: "WE TEST ON REAL DEVICES"):
Apple Wallet, Sign in with Apple, the camera, Files, iCloud, and how it feels in the hand
are only seen on one. It runs in cloud CI only (docs/AGENT-RULES.md).

    . build/local-native/env && python3 tools/sim_uitest.py --device "iPhone 17 Pro Max" [--only Class ...] [--look dark|big]
"""
import argparse
import datetime
import json
import os
import re
import subprocess
import sys
import threading
import time
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO / "tools"))
from ios_uitest import collect_tests, export_shots  # noqa: E402

DERIVED = REPO / "build" / "sim-dd"


def sh(*cmd, check=True, **kw):
    r = subprocess.run(cmd, capture_output=True, text=True, **kw)
    if check and r.returncode:
        raise SystemExit(f"{' '.join(map(str, cmd))}\n{r.stdout[-1500:]}{r.stderr[-1500:]}")
    return r.stdout


def build(log):
    with open(log, "w") as fh:
        rc = subprocess.run(["xcodebuild", "build-for-testing", "-project", "CentMemo.xcodeproj", "-scheme", "CentMemoUITests",
                             "-destination", "generic/platform=iOS Simulator", "-derivedDataPath", str(DERIVED), "ONLY_ACTIVE_ARCH=NO", "ARCHS=arm64",
                             "CODE_SIGN_IDENTITY=-", "CODE_SIGN_STYLE=Manual", "DEVELOPMENT_TEAM="], stdout=fh, stderr=subprocess.STDOUT, cwd=REPO).returncode
    if rc:
        print("\n".join([ln for ln in open(log) if "error:" in ln][:20]) or open(log).read()[-3000:])
        raise SystemExit("FAIL the app or its tests did not build")
    # The stand-in answers plain http on this computer. The exception goes in this test copy
    # alone, so the app that ships never has one.
    products = DERIVED / "Build/Products/Debug-iphonesimulator"
    for app in products.glob("*.app"):
        plist = app / "Info.plist"
        sh("plutil", "-replace", "NSAppTransportSecurity", "-json", '{"NSAllowsLocalNetworking":true,"NSAllowsArbitraryLoads":true}', str(plist))
        ent = sh("codesign", "-d", "--entitlements", ":-", str(app), check=False)
        f = DERIVED / (app.stem + ".ent"); f.write_text(ent)
        sh("codesign", "--force", "--sign", "-", *(["--entitlements", str(f)] if ent.strip() else []), str(app))


def boiled(sample):
    """A sample is a tree a thousand levels deep, cut off long before its names. This is its main
    thread as one list: each function, and the most samples any one call of it held."""
    held = {}
    for ln in sample.split("Call graph:")[-1].split("Total number in stack")[0].splitlines()[1:]:
        m = re.match(r"[\s+!:|]*(\d+) (.+?)  \(in ([^)]+)\)", ln)
        if m:
            name = f"{m[2]} ({m[3]})"
            held[name] = max(held.get(name, 0), int(m[1]))
        elif "Thread_" in ln and held:
            break
    ours = [n for n in held if "CentMemo" in n or re.search(r"Lazy|Stack|Layout|Flow|Fits|Geometry|List|Scroll|Dynamic|Text", n)]
    top = sorted(ours, key=held.get, reverse=True)[:60]
    return [f"{held[n]} {n[:200]}" for n in top]


def watch(stop, out, began):
    """A page that keeps the app's main thread busy makes a tap test time out and says nothing
    of why (2026-12-29: Settings, and Share on an iPad). Busy twice running, 20 seconds apart,
    is written down with what it was doing.
    A test 4 minutes in is written down too, busy or not: a page can also hang while it waits."""
    before, shown, told = None, 0, None
    while not stop.wait(20):
        pid = subprocess.run(["pgrep", "-x", "CentMemo"], capture_output=True, text=True).stdout.split()[-1:]
        cpu = float(subprocess.run(["ps", "-o", "%cpu=", "-p", pid[0]], capture_output=True, text=True).stdout.strip() or 0) if pid else 0
        busy = bool(pid) and cpu > 70
        stuck = bool(pid) and began[0] != told and time.monotonic() - began[0] > 240
        if (stuck or busy and before == pid) and shown < 8:
            told = began[0] if stuck else told
            shown += 1
            f = out / f"busy-{shown}.txt"
            subprocess.run(["sample", pid[0], "2", "-file", str(f)], capture_output=True)
            text = f.read_text(errors="replace") if f.exists() else ""
            print(f"BUSY {datetime.datetime.now():%H:%M:%S} {cpu:.0f}% " + "\n".join("BUSY   " + ln for ln in boiled(text)), flush=True)
        before = pid if busy else None


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--device", required=True)
    ap.add_argument("--only", action="append", default=[])
    ap.add_argument("--skip", action="append", default=[])
    ap.add_argument("--part", help="2/3 = the second of three shares of the test classes, the largest dealt out first")
    ap.add_argument("--again", help="run only the tests this file names (an earlier run's failed.txt)")
    ap.add_argument("--look", choices=["light", "dark", "big"], default="light")
    ap.add_argument("--times", default="1", help="run each test this often, for one that hangs now and then")
    ap.add_argument("--no-build", action="store_true")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    if a.again:
        a.only = Path(a.again).read_text().split()
        print("[sim] once more, on their own with fresh data: " + ", ".join(a.only))
    if a.part:
        k, n = map(int, a.part.split("/"))
        shares = [[0, []] for _ in range(n)]
        for size, name in sorted(((f.read_text().count("func test"), f.stem) for f in (REPO / "apple/UITests").glob("*UITests.swift")), key=lambda x: (-x[0], x[1])):
            least = min(shares, key=lambda x: x[0]); least[0] += size; least[1].append(name)
        a.only = shares[k - 1][1]
        print(f"[sim] part {a.part}: {shares[k - 1][0]} tests in " + ", ".join(a.only))
    if not os.environ.get("GITHUB_ACTIONS"):
        raise SystemExit("REFUSED: simulators run in cloud CI only (docs/AGENT-RULES.md)")
    out = Path(a.out).resolve()
    out.mkdir(parents=True, exist_ok=True)
    if not a.no_build:
        build(out / "build.log")
    runtimes = json.loads(sh("xcrun", "simctl", "list", "runtimes", "-j"))["runtimes"]
    found = sorted((r for r in runtimes if r["isAvailable"] and r["platform"] == "iOS"), key=lambda r: [int(x) for x in r["version"].split(".")])
    # The newest that has the device: GitHub's iOS 27.2 has the iPhone Duo alone.
    ios, kind = next(((r, d["identifier"]) for r in reversed(found) for d in r["supportedDeviceTypes"] if d["name"] == a.device), (None, None))
    if not kind:
        raise SystemExit(f"no {a.device} here; " + "; ".join(f"{r['name']}: " + ", ".join(d["name"] for d in r["supportedDeviceTypes"]) for r in found))
    udid = sh("xcrun", "simctl", "create", f"centmemo {a.device} {a.look}", kind, ios["identifier"]).strip()
    print(f"[sim] {a.device}, {ios['name']}, {a.look}")
    sh("defaults", "write", "com.apple.iphonesimulator", "ConnectHardwareKeyboard", "-bool", "false")
    sh("xcrun", "simctl", "bootstatus", udid, "-b")
    sh("xcrun", "simctl", "status_bar", udid, "override", "--time", "9:41", "--batteryState", "charged", "--batteryLevel", "100", "--cellularBars", "4", "--wifiBars", "3", check=False)
    sh("xcrun", "simctl", "ui", udid, "appearance", "dark" if a.look == "dark" else "light")
    if a.look == "big":
        sh("xcrun", "simctl", "ui", udid, "content_size", "accessibility-extra-large")
    users = json.loads(Path(os.environ["CENTMEMO_USERS"]).read_text())
    env = dict(os.environ)
    given = {"APP_TEST_EMAIL": users["owner"]["email"], "APP_TEST_PASSWORD": users["owner"]["password"],
             "APP_TEST_STRANGER_EMAIL": users["stranger"]["email"], "APP_TEST_STRANGER_PASSWORD": users["stranger"]["password"],
             "APP_TEST_LEAVER_EMAIL": users["leaver"]["email"], "APP_TEST_LEAVER_PASSWORD": users["leaver"]["password"],
             "APP_SERVER": os.environ["CENTMEMO_SERVER"], "APP_SERVER_KEY": os.environ["CENTMEMO_KEY"]}
    env.update({"TEST_RUNNER_" + k: v for k, v in given.items()})
    bundle = out / "result.xcresult"
    run = next((DERIVED / "Build/Products").glob("*.xctestrun"))
    cmd = ["xcodebuild", "test-without-building", "-xctestrun", str(run), "-destination", f"id={udid}", "-resultBundlePath", str(bundle), "-parallel-testing-enabled", "NO",
           "-test-timeouts-enabled", "YES", "-default-test-execution-time-allowance", "600", "-maximum-test-execution-time-allowance", "900"]
    cmd += ["-test-iterations", a.times] if a.times != "1" else []
    cmd += [f"-only-testing:CentMemoUITests/{t}" for t in a.only] + [f"-skip-testing:CentMemoUITests/{t}" for t in a.skip]
    # Each result as it comes: a run that is stopped has still said how far it got.
    stop, began = threading.Event(), [time.monotonic()]
    threading.Thread(target=watch, args=(stop, out, began), daemon=True).start()
    with (out / "test.log").open("w") as fh, subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace", env=env, cwd=REPO) as p:
        for ln in p.stdout:
            fh.write(ln)
            if ln.startswith("Test Case ") and "started" in ln:
                began[0] = time.monotonic()
            if ln.startswith("Test Case ") and "started" not in ln:
                print(f"{datetime.datetime.now():%H:%M:%S} {ln.strip()}", flush=True)
    stop.set()
    log = (out / "test.log").read_text(errors="replace")
    tests = []
    r = sh("xcrun", "xcresulttool", "get", "test-results", "tests", "--path", str(bundle), check=False)
    for node in json.loads(r or "{}").get("testNodes", []):
        collect_tests(node, tests)
    export_shots(bundle, out / "shots")
    for name, result in tests:
        print(f"{result.upper():8} {name}")
    for ln in log.splitlines():
        if ln.startswith(("A11Y ", "PICKER ")) or ": error: -[" in ln:
            print(ln[-1600:])
    # What was on the screen when an element could not be found, in its own words.
    for f in sorted((out / "shots").glob("Debug description*")):
        words = list(dict.fromkeys(re.findall(r"label: '([^']{1,80})'", f.read_text(errors="replace"))))
        print(f"SEEN {f.name}: " + " / ".join(words)[:1800])
    bad = [n for n, res in tests if res == "Failed"]
    (out / "failed.txt").write_text("\n".join(dict.fromkeys("/".join(m) for m in re.findall(r"^Test Case '-\[CentMemoUITests\.(\w+) (\w+)\]' (?:failed|exceeded)", log, re.M))))
    subprocess.run(["xcrun", "simctl", "delete", udid], capture_output=True)
    print(f"[sim] {len(tests)} tests, {len(bad)} failed, {sum(res == 'Skipped' for _, res in tests)} skipped")
    if not tests:
        print(log[-3000:])
    raise SystemExit(1 if bad or not tests else 0)


if __name__ == "__main__":
    main()
