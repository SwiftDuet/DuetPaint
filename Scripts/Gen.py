#!/usr/bin/env python3
"""Runs sd-cli generate once, which generates the TypeScript of the windows from their Swift declarations."""

import subprocess
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent

generate = ["swift", "run", "sd-cli", "generate", "Sources/DuetPaint", "-e", "ts", "-r", "."]
sys.exit(subprocess.run(generate, cwd=root).returncode)
