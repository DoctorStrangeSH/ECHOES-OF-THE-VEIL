#!/usr/bin/env python3
"""Verify the installed release score rather than the historical demo charts."""
import subprocess
import sys
from pathlib import Path

if __name__ == "__main__":
    sys.exit(subprocess.call([sys.executable, str(Path(__file__).with_name("install_score.py")), "--check"]))
