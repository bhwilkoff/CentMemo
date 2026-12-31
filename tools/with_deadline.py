#!/usr/bin/env python3
"""with_deadline.py SECONDS COMMAND...: run the command, and leave nothing it started.

A GitHub step that is cancelled or times out signals only its own shell, so xcodebuild and
xctest live on. The command gets its own process group, which is stopped at the deadline,
on a signal, and when the command ends. Make it the step's process with `exec`.
"""
import os
import signal
import subprocess
import sys
import time

GRACE = 3        # a cancelled step has about ten seconds in all


# macOS says "not permitted" of a group whose last processes have ended and are not yet reaped.
GONE = (ProcessLookupError, PermissionError)


def stop(child):
    for sig in (signal.SIGTERM, signal.SIGKILL):
        child.poll()                                 # a dead leader is reaped, not counted
        try:
            os.killpg(child.pid, sig)
        except GONE:
            return
        end = time.monotonic() + GRACE
        while time.monotonic() < end:
            child.poll()
            try:
                os.killpg(child.pid, 0)
            except GONE:
                return
            time.sleep(0.1)


def main(argv):
    seconds, command = float(argv[0]), argv[1:]
    asked = []
    for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(sig, lambda number, _: asked.append(number))
    child = subprocess.Popen(command, start_new_session=True)
    end = time.monotonic() + seconds
    while child.poll() is None and not asked and time.monotonic() < end:
        time.sleep(0.2)
    code = child.returncode
    if code is None and asked:
        code = 128 + asked[0]
    elif code is None:
        code = 124
        print(f"::error::still running after {seconds:g} seconds; stopped it and everything it started", flush=True)
    stop(child)
    return code


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
