"""Shared driver for every differential test.

A test module defines ``gen(rng) -> (line, expected, outcome_class)`` and calls
``run(gen)``. The driver feeds every line to the Lean executable ``spdiff`` in one
process, compares the answers with the expected strings computed from real
sunpy, and prints outcome counts so a reader can see that each branch was hit.
"""

import argparse
import collections
import pathlib
import random
import subprocess
import sys
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
BIN = ROOT / "lean" / ".lake" / "build" / "bin"


def rat_str(x):
    """An exact rational as ``p`` or ``p/q`` (``parseRat`` in Lean)."""
    from fractions import Fraction

    x = Fraction(x)
    return str(x.numerator) if x.denominator == 1 else f"{x.numerator}/{x.denominator}"


def fbits(x):
    """Encode a float64 exactly as 16 lowercase hex digits of its IEEE 754 bits (``Float.ofBits`` in Lean)."""
    import struct

    return struct.pack(">d", float(x)).hex()


def fstr(x):
    """Same rendering as ``fshow`` in Lean: the bits of a float64, so equal strings mean bit-for-bit equal floats.
    Every NaN is rendered as ``nan`` because NumPy and Lean may choose different NaN payloads."""
    import math

    x = float(x)
    return "nan" if math.isnan(x) else fbits(x)


def sstr(s):
    """Encode an arbitrary string as one space-free token (``parseStr`` in Lean): UTF-8 hex, ``-`` for empty."""
    return s.encode().hex() if s else "-"


def run(gen, default_cases=50000, exe="spdiff"):
    """Run the test. ``exe`` is ``spdiff`` or an area executable such as ``spdiff_map``."""
    ap = argparse.ArgumentParser()
    ap.add_argument("--cases", type=int, default=default_cases)
    ap.add_argument("--seed", type=int, default=0)
    ap.add_argument("--show", type=int, default=5, help="mismatches to print")
    args = ap.parse_args()

    rng = random.Random(args.seed)
    t0 = time.time()
    cases = []
    for _ in range(args.cases):
        cases.append(gen(rng))
    t1 = time.time()

    proc = subprocess.run(
        [str(BIN / exe)],
        input="\n".join(c[0] for c in cases) + "\n",
        capture_output=True,
        text=True,
        check=True,
    )
    got = proc.stdout.splitlines()
    if len(got) != len(cases):
        print(f"spdiff returned {len(got)} lines for {len(cases)} cases")
        sys.exit(2)

    outcomes = collections.Counter()
    bad = 0
    for (line, want, cls), have in zip(cases, got):
        outcomes[cls] += 1
        if have != want:
            bad += 1
            if bad <= args.show:
                print(f"MISMATCH\n  in:   {line}\n  lean: {have}\n  py:   {want}")
    t2 = time.time()
    print(f"seed {args.seed}: {len(cases) - bad}/{len(cases)} agree "
          f"(python {t1 - t0:.1f}s, lean {t2 - t1:.1f}s)")
    for k, v in sorted(outcomes.items()):
        print(f"  {k}: {v}")
    sys.exit(1 if bad else 0)
