#!/usr/bin/env python3
"""Runs sd-cli generate with its watch option, which generates the TypeScript again whenever the windows change."""

import subprocess
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent

try:
    sys.exit(subprocess.run(["sd-cli", "generate", "Sources/DuetPaint", "-e", "ts", "-r", ".", "-w"], cwd=root).returncode)
except KeyboardInterrupt:
    pass
