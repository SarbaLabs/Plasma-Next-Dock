# SPDX-License-Identifier: GPL-2.0-or-later
"""Sample a fresh offscreen demo on Linux. Run under the isolated test bus."""

import os
from pathlib import Path
import statistics
import subprocess
import sys
import tempfile
import time


def sample(binary, root):
    # Never use the desktop's configuration or count the build/test process.
    env = dict(os.environ, XDG_CONFIG_HOME=str(root / "config"),
               XDG_DATA_HOME=str(root / "data"), XDG_CACHE_HOME=str(root / "cache"),
               QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software")
    with subprocess.Popen([binary, "--demo"], env=env) as dock:
        try:
            time.sleep(2)
            if dock.poll() is not None:
                raise RuntimeError("The demo exited before sampling")
            lines = Path(f"/proc/{dock.pid}/smaps_rollup").read_text().splitlines()
            return {line.split(":")[0]: int(line.split()[1]) for line in lines
                    if line.startswith(("Rss:", "Pss:", "Private_Dirty:"))}
        finally:
            dock.terminate()
            try:
                dock.wait(timeout=5)
            except subprocess.TimeoutExpired:
                dock.kill()


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Usage: python3 memory.py PATH-TO-DOCK")
    with tempfile.TemporaryDirectory() as temp:
        samples = [sample(sys.argv[1], Path(temp)) for _ in range(6)]
        # Discard the cold run, including the first XDG cache population.
        for key in samples[0]:
            values = [s[key] for s in samples[1:]]
            print(key, values, "median KiB", statistics.median(values))
