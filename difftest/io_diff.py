"""IO difftest against real sunpy: header_to_fits key decisions, extract_waveunit, SRS location parsing
(io/_fits.py, io/special/srs.py). A header value is drawn from a few kinds; the expected answer is the list of
keywords in the FITS header astropy builds, or the ValueError it raises."""
import warnings

warnings.simplefilter("ignore")
import numpy as np  # noqa: E402
from sunpy.io._fits import extract_waveunit, header_to_fits  # noqa: E402
from sunpy.io._header import FileHeader  # noqa: E402
from sunpy.io.special.srs import parse_latitude, parse_longitude  # noqa: E402
from harness import run, sstr  # noqa: E402

KEYS = ["COMMENT", "HISTORY", "HV_COMMENT", "comment", "EXPTIME", "exptime", "WAVELNTH", "DATE-OBS", "LONGKEYNAME",
        "A", "OBS_MODE", "hv_comment"]


def value(rng, kind):
    if kind.startswith("str"):
        n = int(kind[3:])
        return "\n".join(f"line{i}" for i in range(n)) if n else ""
    return {"int": 3, "float": 1.5, "nan": float("nan"), "inf": float("inf") * rng.choice([1, -1]),
            "f32nan": np.float32("nan"), "list": [1, 2], "nonascii": "é"}[kind]


def gen(rng):
    op = rng.choice(["header", "header", "wave", "srs"])
    if op == "header":
        keys = rng.sample(KEYS, rng.randrange(1, 4))
        kinds = [rng.choice(["str0", "str1", "str2", "str3", "int", "float", "nan", "inf", "f32nan", "list",
                             "nonascii"]) for _ in keys]
        h = FileHeader({k: value(rng, v) for k, v in zip(keys, kinds)})
        try:
            fh = header_to_fits(h)
            exp = "OK " + ",".join(c.keyword for c in fh.cards)
            cls = "header-ok"
        except ValueError:
            exp, cls = "ERR ValueError", "header-err"
        return "io_header " + " ".join(f"{sstr(k)} {v}" for k, v in zip(keys, kinds)), exp, cls
    if op == "wave":
        kind = rng.choice(["none", "int", "str"])
        com = rng.choice([None, "in meters", "nm", "In meters"])
        h = {"KEYCOMMENTS": {} if com is None else {"WAVEUNIT": com}}
        if kind == "int":
            n = rng.choice([0, -1, -2, -3, -6, -9, -10, -12, -24, 1, 3, -4])
            h["WAVEUNIT"] = n
            line = f"io_waveunit int {n}"
        elif kind == "str":
            s = rng.choice(["Angstrom", "NM", "m", "keV"])
            h["WAVEUNIT"] = s
            line = f"io_waveunit str {sstr(s)}"
        else:
            line = "io_waveunit none"
        got = extract_waveunit(FileHeader(h))
        return f"{line} {'-' if com is None else sstr(com)}", str(got), f"wave-{kind}"
    lat = rng.choice(["N", "S", "X", ""]) + f"{rng.randrange(0, 91):02d}"
    lon = rng.choice(["W", "E", "", "Q"]) + f"{rng.randrange(0, 181):0{rng.choice([2, 3])}d}"
    s = lat + lon if rng.random() < 0.9 else rng.choice(["", "N", "W12", "N10W"])
    out = []
    for f in (parse_latitude, parse_longitude):
        try:
            v = f(s)
            out.append("None" if v is None else str(int(v)))
        except (KeyError, ValueError, IndexError) as e:
            out.append("ERR " + type(e).__name__)
    return f"io_srs {sstr(s)}", " ".join(out), "srs"


if __name__ == "__main__":
    run(gen, exe="spdiff_io")
