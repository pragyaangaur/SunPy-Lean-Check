"""`_regex_parse_time` of every one of the 37 sunpy formats against `spdiff_time` (`time_regex_parse`).

Strings are rendered from the format with random fields (hour 24, leap seconds, long and zero-padded microseconds,
unpadded numbers) and mutated about a quarter of the time. Expected values come from calling the real
`sunpy.time.time._regex_parse_time`. Python's own cost is about 10 microseconds per case.
"""
import sys

from time_common import FORMATS, gen_string, py_regex, sstr
from harness import run


def gen(rng):
    i = rng.randrange(len(FORMATS))
    s = gen_string(rng, FORMATS[i])
    want = py_regex(i, s)
    return f"time_regex_parse {i} {sstr(s)}", want, want.split(" ")[0] + (" add" if want.endswith(" 1") else "")


if __name__ == "__main__":
    run(gen, exe="spdiff_time")
