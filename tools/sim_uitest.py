"""The app's tap tests in a simulator on GitHub's Macs, beside the stand-in server
(tools/local_stack/native.mjs), with synthetic people only.

This never stands in for a real device (Ben, 2026-11-26: "WE TEST ON REAL DEVICES"):
Apple Wallet, Sign in with Apple, the camera, Files, iCloud, and how it feels in the hand
are only seen on one. It runs in cloud CI only (docs/AGENT-RULES.md).

    . build/local-native/env && python3 tools/sim_uitest.py --device "iPhone 17 Pro Max" [--only Class ...] [--look dark|big]
"""
import argparse
import json
import os
import subprocess
import sys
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


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--device", required=True)
    ap.add_argument("--only", action="append", default=[])
    ap.add_argument("--skip", action="append", default=[])
    ap.add_argument("--look", choices=["light", "dark", "big"], default="light")
    ap.add_argument("--no-build", action="store_true")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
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
             "APP_SERVER": os.environ["CENTMEMO_SERVER"], "APP_SERVER_KEY": os.environ["CENTMEMO_KEY"]}
    env.update({"TEST_RUNNER_" + k: v for k, v in given.items()})
    bundle = out / "result.xcresult"
    run = next((DERIVED / "Build/Products").glob("*.xctestrun"))
    cmd = ["xcodebuild", "test-without-building", "-xctestrun", str(run), "-destination", f"id={udid}", "-resultBundlePath", str(bundle), "-parallel-testing-enabled", "NO"]
    cmd += [f"-only-testing:CentMemoUITests/{t}" for t in a.only] + [f"-skip-testing:CentMemoUITests/{t}" for t in a.skip]
    with (out / "test.log").open("w") as fh:
        subprocess.run(cmd, stdout=fh, stderr=subprocess.STDOUT, env=env, cwd=REPO)
    log = (out / "test.log").read_text(errors="replace")
    tests = []
    r = sh("xcrun", "xcresulttool", "get", "test-results", "tests", "--path", str(bundle), check=False)
    for node in json.loads(r or "{}").get("testNodes", []):
        collect_tests(node, tests)
    export_shots(bundle, out / "shots")
    for name, result in tests:
        print(f"{result.upper():8} {name}")
    for ln in log.splitlines():
        if ln.startswith("A11Y ") or ": error: -[" in ln:
            print(ln[-420:])
    bad = [n for n, res in tests if res == "Failed"]
    subprocess.run(["xcrun", "simctl", "delete", udid], capture_output=True)
    print(f"[sim] {len(tests)} tests, {len(bad)} failed, {sum(res == 'Skipped' for _, res in tests)} skipped")
    if not tests:
        print(log[-3000:])
    raise SystemExit(1 if bad or not tests else 0)


if __name__ == "__main__":
    main()
