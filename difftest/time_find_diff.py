"""`find_time` (`time_find`) and `is_time_in_given_format` (`time_in_format`) against real sunpy.

For `time_find` the text is noise around one or two rendered times, searched with a format (the same, or a random one).
`find_time` yields `datetime` objects, printed as `Y-mm-ddTHH:MM:SS.ffffff` (no padding of the year, as in the model),
joined with commas, or `none`. `time_in_format` returns `true` or `false`. Python costs about 15 microseconds per case.
"""
from time_common import FORMATS, gen_string, sstr, NOISE
from harness import run
from sunpy.time import find_time, is_time_in_given_format


def show(d):
    return f"{d.year}-{d.month:02d}-{d.day:02d}T{d.hour:02d}:{d.minute:02d}:{d.second:02d}.{d.microsecond:06d}"


def gen(rng):
    fmt = rng.choice(FORMATS)
    if rng.random() < 0.5:
        s = gen_string(rng, fmt)
        want = "true" if is_time_in_given_format(s, fmt) else "false"
        return f"time_in_format {sstr(fmt)} {sstr(s)}", want, "in_format " + want
    pre = "".join(rng.choice(NOISE) for _ in range(rng.randint(0, 6)))
    post = "".join(rng.choice(NOISE) for _ in range(rng.randint(0, 6)))
    mid = gen_string(rng, fmt if rng.random() < 0.8 else None)
    if rng.random() < 0.3:
        mid += rng.choice([" ", "  ", "\n", " and ", ";"]) + gen_string(rng, fmt)
    s = pre + mid + post
    hits = [show(d) for d in find_time(s, fmt)]
    want = ",".join(hits) if hits else "none"
    return f"time_find {sstr(fmt)} {sstr(s)}", want, f"find {min(len(hits), 3)}"


if __name__ == "__main__":
    run(gen, exe="spdiff_time")
