"""TimeSeries difftest: TimeSeriesMetaData list operations against real sunpy (timeseries/metadata.py).

Times are whole seconds after 2020-01-01 00:00 UTC (no leap seconds nearby), so astropy compares them exactly.
Each entry's dictionary is MetaDict({'tag': n}). Ranges are drawn on a coarse grid so that equal starts, equal
ends and ranges touching a truncation boundary are frequent.
"""
import copy
import warnings

warnings.simplefilter("ignore")
from astropy.time import Time, TimeDelta  # noqa: E402
from sunpy.time import TimeRange  # noqa: E402
from sunpy.timeseries import TimeSeriesMetaData  # noqa: E402
from sunpy.util import MetaDict  # noqa: E402
from harness import run, sstr  # noqa: E402

T0 = Time("2020-01-01 00:00:00")
COLS = ["a", "b", "c", "flux", "flux_err"]


def tm(k):
    return T0 + TimeDelta(k, format="sec")


def sec(t):
    return int(round((t - T0).to_value("sec")))


def rand_entry(rng, tag):
    s, e = rng.randrange(0, 12) * 10, rng.randrange(0, 12) * 10
    cols = rng.sample(COLS, rng.randrange(0, 3))
    return (TimeRange(tm(s), tm(e)), cols, MetaDict({"tag": tag}))


def enc(entry):
    tr, cols, meta = entry
    return f"{sec(tr.start)} {sec(tr.end)} {meta['tag']} {len(cols)} " + " ".join(sstr(c) for c in cols)


def enc_meta(m):
    return f"{len(m)} " + " ".join(enc(x) for x in m)


def show(m):
    return " ; ".join(f"{sec(tr.start)} {sec(tr.end)} {meta['tag']} " + ",".join(cols) for tr, cols, meta in m)


def gen(rng):
    n = rng.randrange(0, 5)
    entries = [rand_entry(rng, i) for i in range(n)]
    if rng.random() < 0.5:  # build in order through append, as TimeSeries does
        md = TimeSeriesMetaData([])
        for x in entries:
            md.append(*x)
        entries = list(md.metadata)
    op = rng.choice(["append", "find", "truncate", "truncate", "range", "remove"])
    md = TimeSeriesMetaData(copy.deepcopy(entries))
    pre = enc_meta(entries)
    if op == "append":
        x = rand_entry(rng, 9) if rng.random() < 0.6 or not entries else copy.deepcopy(rng.choice(entries))
        md.append(*x)
        return f"ts_append {pre} {enc(x)}", show(md.metadata), "append"
    if op == "find":
        t = None if rng.random() < 0.3 else rng.randrange(0, 12) * 10 + rng.choice([0, 0, 5])
        c = None if rng.random() < 0.3 else rng.choice(COLS)
        got = md.find_indices(time=None if t is None else tm(t), colname=c)
        return (f"ts_find {pre} {'-' if t is None else t} {'-' if c is None else sstr(c)}",
                " ".join(map(str, got)), "find")
    if op == "truncate":
        a, b = rng.randrange(0, 12) * 10, rng.randrange(0, 12) * 10
        md._truncate(TimeRange(tm(a), tm(b)))
        return f"ts_truncate {pre} {a} {b}", show(md.metadata), "truncate"
    if op == "range":
        try:
            r = md.time_range
            return f"ts_range {pre}", f"{sec(r.start)} {sec(r.end)}", "range"
        except IndexError:
            return f"ts_range {pre}", "ERR IndexError", "range-empty"
    cs = rng.sample(COLS, rng.randrange(1, 3))
    md._remove_columns(cs)
    return f"ts_remove {pre} {len(cs)} " + " ".join(sstr(c) for c in cs), show(md.metadata) + " | " + ",".join(md.columns), "remove"


def gen_clean(rng):
    line, exp, cls = gen(rng)
    return " ".join(line.split()), exp, cls


if __name__ == "__main__":
    run(gen_clean, exe="spdiff_timeseries")
