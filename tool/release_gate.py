"""Shim. CI runs tools/release_gate.py; that is the gate.

This path existed as a second copy of the gate and went stale, so a run
against it reported rules the real gate did not have. It now hands over.
"""
import os
import runpy
import sys

_here = os.path.dirname(os.path.abspath(__file__))
_real = os.path.join(_here, os.pardir, "tools", "release_gate.py")
sys.argv[0] = _real
runpy.run_path(_real, run_name="__main__")
