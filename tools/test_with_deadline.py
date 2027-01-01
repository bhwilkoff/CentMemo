#!/usr/bin/env python3
"""tools/with_deadline.py leaves no child behind, at its deadline or when cancelled."""
import os
import signal
import subprocess
import sys
import time
import unittest
from pathlib import Path

TOOL = str(Path(__file__).with_name("with_deadline.py"))
# A shell with a child of its own, which is what xcodebuild with its xctest is.
TREE = ["bash", "-c", "sleep 60 & echo $!; wait"]


def gone(pid):
    for _ in range(50):
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            return True
        time.sleep(0.1)
    os.kill(pid, signal.SIGKILL)
    return False


class Deadline(unittest.TestCase):
    def start(self, seconds):
        run = subprocess.Popen([sys.executable, TOOL, seconds, *TREE], stdout=subprocess.PIPE, text=True)
        self.addCleanup(run.stdout.close)
        return run, int(run.stdout.readline())

    # MEASURES (function): a hung test run ends at its deadline and takes its children with it
    # IF RED (1): fix stop() before the workflow runs on a Mac
    # SEEN RED: tools/with_deadline.py: `os.killpg(child.pid, sig)` -> `os.kill(child.pid, sig)`
    def test_the_deadline_stops_the_grandchild(self):
        run, pid = self.start("1")
        self.assertEqual(run.wait(30), 124)
        self.assertTrue(gone(pid))

    # MEASURES (function): a cancelled job leaves no orphan on the Mac
    # IF RED (1): fix the signal handling before the workflow runs on a Mac
    # SEEN RED: tools/with_deadline.py: `for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):` -> `for sig in ():`
    def test_a_cancel_stops_the_grandchild(self):
        run, pid = self.start("60")
        run.send_signal(signal.SIGINT)
        run.wait(30)
        self.assertTrue(gone(pid))


if __name__ == "__main__":
    unittest.main()
