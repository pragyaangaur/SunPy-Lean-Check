# How an area is modelled

This file is the instruction sheet for anyone, human or agent, who adds an area to this repository. The method is the one used for NumPy Lean Check and EinsteinPy Lean Check: mirror the Python code in Lean, race the model against the real library, prove or refute the claims the code makes, and write a bug record for every refuted claim that real sunpy also shows.

The sister project `../EinsteinPy Lean Check/` is the worked example. Read it, never edit it. Its `lean/EinsteinpyLean/Tensor/` area shows the symbolic style, and its `Metric/` and `Coordinates/` areas show the numerical float style that most of sunpy needs. Its `bugs/` directory shows what good bug records and reproducers look like.

## The pinned versions

Everything is about sunpy at commit `7d5fea75e0b67ea8579781653115b41ee2ad7852` (upstream main on 12 November 2026, version 8.1.dev124), with astropy 8.0.3, NumPy 2.5.5 and SciPy 1.18.1 on Python 3.14. The source sits in `vendor/sunpy/` and `.venv/` has exactly that commit installed in editable mode. Always run Python as `.venv/bin/python`. Every model cites the source as `path:line` relative to `vendor/sunpy/sunpy/`. If you need astropy or erfa internals, read them in `.venv/lib/python3.14/site-packages/`.

The Lean side is Lean 4.36.0 with Physlib at `cbd02238fd1414edd9fa34871acc2a0fcdc20c21` (and the Mathlib it pins). The prebuilt files are already in `lean/.lake/packages`, so importing Physlib or Mathlib takes seconds. Never build Physlib or Mathlib from source.

## Floats are exact here

`difftest/smoke_diff.py` showed that on this Mac Lean's `Float` and its `sin`, `cos`, `atan`, `atan2`, `exp` and `sqrt` agree bit for bit with Python's `math` and with NumPy on 200,000 of 200,000 cases. So numerical sunpy code is tested bit for bit, not with tolerances. Floats cross the protocol as their 16 hex digit IEEE bits (`fbits` and `fstr` in `difftest/harness.py`, `parseFloat` and `fshow` in `lean/SunpyLean/Common/Handler.lean`).

To get bit-for-bit agreement the model must do the same float operations in the same order as the Python. That includes what astropy does on the way. A conversion from degrees to radians is a multiplication by the scale factor astropy computes, `(1*u.deg).to_value(u.rad)`, and `Quantity` arithmetic may convert units before adding. Read the astropy code path when a case does not match. When an operation genuinely cannot be mirrored (a long erfa routine, a SciPy spline, an FFT), pass its result into the case as an input computed in Python, test the code around it exactly, and say so in a comment in the difftest. A tolerance is the last resort, and the test file must state it and say why.

Check other libm functions (`tan`, `asin`, `acos`, `log`, `pow`, `fmod`) with a few thousand cases before relying on them. Python's `%` on floats is not `fmod`, and `round` is banker's rounding. NumPy `np.round` and Python `round` also differ.

## Two layers

- The executable model (`Model.lean`, `Diff.lean`, and `Props.lean`) uses only core Lean, with `Float`, `Int`, `Rat` and `String`. It is linked into the area executable `spdiff_<area>`, which therefore never links Mathlib. Shared code is in `lean/SunpyLean/Common/`.
- The specification (`Spec.lean`) imports Mathlib and Physlib and states the mathematics or physics over the reals. It restates the formula the code computes and proves or refutes what the code, its docstring or the astronomy literature claims. Useful Physlib pieces: `Physlib/Mathematics/Groups/SO3/` and `Physlib/Mathematics/ForMathlib/OrthogonalMatrix.lean` for coordinate rotations, `Physlib/ClassicalMechanics/OrbitalMechanics/` for ephemeris geometry, `Physlib/Units/` for dimensional claims, `Physlib/Optics/Wavelength.lean`, and `Physlib/SpaceAndTime/`. Mathlib has `Real.sin`, `Real.arctan`, `Matrix.orthogonalGroup`, `Finset` and Boolean algebra, which is enough for most of sunpy. Use Physlib where it genuinely fits and do not force it.

The two layers meet in the difftest. The model is checked against sunpy case by case, and the spec states the same formula in general. When the link is not obvious, prove a concrete instance in `Props.lean` that evaluates the model on the same numbers as a spec counterexample.

## Files for an area called `Foo`

- `lean/SunpyLean/Foo/Model.lean`, `Props.lean`, `Diff.lean` (core Lean only) and `Spec.lean` (Mathlib and Physlib). Split into more files (`ModelX.lean`, `SpecX.lean`) when a file passes about 1,500 lines.
- `lean/exe/Foo.lean`, the root of the executable `spdiff_foo`, which `lean/lakefile.toml` already declares. Copy `lean/exe/Smoke.lean` and change the names. `Diff.lean` exports `SunpyLean.Foo.handlers : List (String × Handler)`, and every operation name starts with the area name in lower case (`time_split`, `map_scale`) so that areas never collide.
- `difftest/foo_<topic>_diff.py`, one per handler group, built on `difftest/harness.py` and calling `run(gen, exe="spdiff_foo")`. Shared Python helpers for an area go in `difftest/foo_common.py`.
- `bugs/foo-<slug>.yaml` and `bugs/repro/foo-<slug>.py`, one pair per bug record.

Do not edit `lean/Main.lean`, `lean/SunpyLean.lean`, `lean/lakefile.toml`, anything in `lean/SunpyLean/Common/`, `difftest/harness.py`, the scripts or another area's files. The maintainer wires finished areas into `spdiff` and the library root. If you need a shared helper, put a copy in your own area directory.

## Building

```sh
cd lean
lake build SunpyLean.Foo.Model SunpyLean.Foo.Props SunpyLean.Foo.Spec spdiff_foo
```

Build only your own targets. Other areas are being written at the same time and may not compile yet.

## The areas

| Area | sunpy code (under `sunpy/`) |
| --- | --- |
| Time | `time/time.py`, `time/timeformats.py`, `time/timerange.py` |
| Sun | `coordinates/sun.py`, `sun/constants.py`, `sun/_constants.py`, `sun/models.py`, `physics/differential_rotation.py` |
| Frames | `coordinates/_transformations.py`, `frames.py`, `metaframes.py`, `offset_frame.py`, `frameattributes.py`, `ephemeris.py`, `screens.py`, `wcs_utils.py`, `utils.py` |
| Map | `map/mixins/mapmeta.py`, `map/header_helper.py`, `map/maputils.py`, `map/mapbase.py` (the index and metadata logic of submap, superpixel, rotate, resample, reproject helpers), `map/sources/*.py`, `map/mapsequence.py`, `map/compositemap.py` |
| Image | `image/resample.py`, `image/transform.py` |
| Net | `net/attr.py`, `net/_attrs.py`, `net/attrs.py`, `net/scraper.py`, `net/scraper_utils.py`, the attrs, walkers and pure helpers of `net/hek/`, `net/jsoc/`, `net/vso/`, `net/helio/`, `net/soar/`, `net/cdaweb/`, `net/dataretriever/` |
| TimeSeries | `timeseries/metadata.py`, `timeseries/timeseriesbase.py`, `timeseries/timeseries_factory.py`, the parsing in `timeseries/sources/*.py` |
| IO | `io/special/srs.py`, `io/special/genx.py`, `io/_header.py`, `io/_fits.py`, `io/_file_tools.py`, `util/util.py`, `util/decorators.py`, `util/functools.py`, `util/metadata.py`, `util/xml.py`, `util/datatype_factory_base.py` |

Out of scope: `visualization/`, plotting code, anything that needs the network, `coordinates/spice.py`, `extern/`, `io/_jp2.py`, `io/_cdf.py` and `io/ana.py`. Never touch the network in a difftest or a reproducer. Do not load sunpy sample data, which downloads files. Build any test map, header or time series in memory.

An area does not have to model every line of its files. Choose the logic where a mismatch between the code and its claim is plausible: index arithmetic, edge cases, unit handling, metadata parsing, angle wrapping, time arithmetic, boolean algebra, error paths. Say in the top comment of `Model.lean` what was modelled and what was left out and why.

## Step 1: mirror the source

Follow the Python code line by line, with the same order of checks and the same error cases. Model what the code does, not what the documentation says. Anything astropy or NumPy does on the way is part of the code.

- Python truthiness, `None`, negative indices, slices, `round`, `//` and `%` on negatives all matter.
- One constructor of an error type per raise site, with the message in a doc comment and a `tag` that matches the Python exception class. Render errors as `ERR <Class>` (and the message if the test compares it).
- Strings with spaces or arbitrary characters cross the protocol with `sstr`/`parseStr`.

## Step 2: differential test

Write `gen(rng)` returning `(spdiff input line, expected string from sunpy, outcome class)`. Bias the generator toward edges: empty inputs, zero, negative values, angles at ±180 and ±90, leap years and leap seconds, `None`, NaN and infinities, singular matrices. Check the printed outcome counts and rebalance until every class appears often.

The bar is 50,000 agreeing cases on each of seeds 0, 1 and 2:

```sh
.venv/bin/python difftest/foo_topic_diff.py --cases 50000 --seed 0
```

If sunpy is too slow for that (astropy coordinate transforms take milliseconds each), vectorise the Python side where the code allows it, or lower the bar for that test and say so in its docstring with the time per case. A mismatch means the model is wrong. Never change the expected side to make a test pass. If the mismatch shows sunpy doing something surprising, that is a lead for step 3. Run the three seeds in parallel.

## Step 3: prove or refute

Each property has a doc comment whose first line is exactly

```
PROP <area>.<function>.<name> : PROVEN
```

with `PROVEN`, `REFUTED` or `OPEN`, and whose second line gives the source of the claim (docstring, comment, a paper such as Meeus or Thompson 2006, a FITS standard, a Physlib definition). `REFUTED` means the theorem states the negation and proves it with a concrete counterexample. Never weaken a false statement until it becomes true. `sorry` and new axioms are not allowed. `native_decide` is allowed for concrete evaluations of the model and the file must say why. Concrete examples that are not properties carry no `PROP` line.

After a property is refuted, rerun the counterexample in real sunpy. A theorem about a model that does not match the library is worth nothing.

## Step 4: bug records

A refuted property is a bug candidate when real sunpy shows the same behaviour and the behaviour is wrong by its documentation, by physics or by plain consistency. Write `bugs/foo-<slug>.yaml` with the fields `id`, `title`, `area`, `kind` (crash, wrong-result, wrong-error, docs-mismatch, inconsistent), `severity` (high, medium, low), `sunpy_commit`, `source`, `property`, `summary` and `upstream`, and `bugs/repro/foo-<slug>.py`, which prints `REPRODUCED` as its last line when the bug is present.

Before filling `upstream`, search open and closed issues and pull requests with `gh api -X GET search/issues -f q='repo:sunpy/sunpy ...'` and compare the cited code with current main. Use NEW, RELATED, KNOWN-OPEN, KNOWN-CLOSED or FIXED-ON-MAIN. The author has open sunpy work of their own (open PRs #8891 on TimeSeries.sort_index, #8890 on differential_rotate, #8817 on SOAR SOOPs, #8782 on maputils.on_disk_mask, #8749 on TimeSeries.extract, merged #8741, #8720 and #8706, and issue #8750 on sunspot number errors), so say so when a finding touches one of them. YAML reads ` #123` in an unquoted value as a comment and silently drops the rest, so write `upstream` and `summary` as folded blocks (`upstream: >`).

## Checks

```sh
cd lean && lake build SunpyLean.Foo.Model SunpyLean.Foo.Props SunpyLean.Foo.Spec spdiff_foo && cd ..
.venv/bin/python scripts/check_props.py
.venv/bin/python scripts/check_bugs.py
```

## Rules

- Commit one file per commit with `scripts/commit_file.sh <path> "<message>"`. Commit work in progress too, and fix mistakes with new commits, never by rewriting history. Commit messages are plain English with a scope such as `time:`, and never mention AI tools. Never commit `AGENTS.md` or `HANDOFF.md`.
- Keep the laptop safe: 16 GB of RAM shared with other agents. Never build all of Physlib or Mathlib from source, import only the Mathlib and Physlib modules a Spec file needs, and keep Python memory small.
- Nothing goes to sunpy, Physlib or GitHub issues from this repository. Do not post, comment or open pull requests anywhere.
