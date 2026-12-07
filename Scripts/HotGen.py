#!/usr/bin/env python3
"""Runs sdgen with its watch option, which generates the TypeScript again whenever the windows change."""

import subprocess
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent

try:
    sys.exit(subprocess.run(["sdgen", "Sources/DuetPaint", "-e", "ts", "-r", ".", "-w"], cwd=root).returncode)
except KeyboardInterrupt:
    pass
