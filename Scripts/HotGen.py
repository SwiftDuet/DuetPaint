#!/usr/bin/env python3
"""Runs sd-cli generate with its watch option, which generates the TypeScript again whenever the windows change."""

import subprocess
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent

generate = ["swift", "run", "sd-cli", "generate", "Sources/DuetPaint", "-e", "ts", "-r", ".", "-w"]
try:
    sys.exit(subprocess.run(generate, cwd=root).returncode)
except KeyboardInterrupt:
    pass
