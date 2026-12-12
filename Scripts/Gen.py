#!/usr/bin/env python3
"""Runs sd-cli generate once, which generates the TypeScript of the windows from their Swift declarations."""

import subprocess
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent

sys.exit(subprocess.run(["sd-cli", "generate", "Sources/DuetPaint", "-e", "ts", "-r", "."], cwd=root).returncode)
