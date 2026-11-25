"""`parse_time` for one string (`time_parse`) and `julian_centuries` of one string (`time_julian`).

The expected string is `OK <scale> <isot with 6 digits>`, `FALLBACK` (real sunpy took the astropy fallback, which the
model does not mirror: `time_common` patches `convert_time.dispatch` to see this), or `UNMODELLED` (seconds 60 or 61
away from a real leap second, and the `24:00:00` carry in UTC before 1972; erfa behaviour, see Model.lean).
Python costs about 60 microseconds per case (astropy `Time` construction).
"""
from time_common import fbits, fields, gen_string, py_parse, sstr, FORMATS, fstr, reset, STATE, render
from harness import run


def py_julian(s):
    from sunpy.time import julian_centuries

    r = py_parse(s)
    if r == "FALLBACK" or r.startswith("ERR") or r == "UNMODELLED":
        return r
    if r.startswith("OK tai"):
        return "UNMODELLED"
    reset()
    return fstr(julian_centuries(s))


def gen(rng):
    if rng.random() < 0.8:
        s = gen_string(rng)
        want = py_parse(s)
        cls = want.split(" ")[0] + (" tai" if want.startswith("OK tai") else "")
        return f"time_parse {sstr(s)}", want, cls
    # julian_centuries: ISO strings from 1972 on, many on leap days
    fmt = rng.choice([FORMATS[0], FORMATS[3], FORMATS[15], FORMATS[16], FORMATS[21]])
    f = list(fields(rng))
    if f[0] < 1972:
        f[0] = 1972 + f[0] % 60
        if (f[0], f[1], min(f[2], 28)) is None:
            pass
    if f[3] == 24:
        f[3] = 12
    s = render(rng, fmt, tuple(f))
    want = py_julian(s)
    cls = want.split(" ")[0] if not want.startswith("OK") else "OK"
    return f"time_julian {sstr(s)}", want, "julian " + (cls if len(want) != 16 else "value")


if __name__ == "__main__":
    run(gen, exe="spdiff_time")
