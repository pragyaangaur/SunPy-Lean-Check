<h1 align="center">SunPy Lean Check</h1>

<p align="center">Parts of sunpy, the Python library for solar physics, copied line by line into the Lean proof assistant, raced against the real library 3.15 million times with floats compared bit for bit, and checked against Mathlib and Physlib. It found 19 bugs, and none of them had been reported before.</p>

<p align="center">
  <img src="https://img.shields.io/badge/bugs_found-19-e34948?style=for-the-badge" alt="19 bugs found">
  <img src="https://img.shields.io/badge/new_upstream-19-2a78d6?style=for-the-badge" alt="19 new upstream">
  <img src="https://img.shields.io/badge/sunpy-7d5fea7-6d4aff?style=for-the-badge" alt="sunpy at commit 7d5fea7">
  <img src="https://img.shields.io/badge/Lean-4.36.0-0b0b0b?style=for-the-badge" alt="Lean 4.36.0">
  <img src="https://img.shields.io/badge/Physlib-cbd0223-1baf7a?style=for-the-badge" alt="Physlib at commit cbd0223">
</p>

## How it works, for people who have never used Lean

[Lean](https://lean-lang.org) is a programming language that is also a proof checker. You can write a function in it, run it like any other program, and then state a claim about every possible input. Lean only accepts the claim if you give it a proof that it checks step by step. If the claim is false, you prove that instead by giving one input where it fails.

[Mathlib](https://github.com/leanprover-community/mathlib4) is the Lean library of mathematics, and [Physlib](https://github.com/leanprover-community/physlib) is a community library of physics built on it. This project uses them to state what the sunpy code is supposed to compute over the real numbers, such as "every point of a great arc lies on the sphere" or "binning an image keeps the reference coordinate in place".

The method has five steps.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/pipeline-dark.svg">
    <img src="docs/images/pipeline-light.svg" alt="Read the Python, mirror it in Lean, race the two on 50,000 inputs per seed, prove or refute the claims with Mathlib and Physlib, then file the bug with a reproducer and a search of sunpy's tracker" width="980">
  </picture>
</p>

1. **Read the Python.** Every model starts from the sunpy source at one pinned commit and cites the file and line it copies. What astropy and NumPy do on the way counts as part of the code. For example, the model of `NorthOffsetFrame` wraps a longitude twice, because astropy first wraps it into 0 to 360 degrees and then the frame wraps it at 180.
2. **Mirror it in Lean.** The Lean version keeps the same branches in the same order, with Python's rules for `None`, truthiness, slices and floor division. On this Mac, Lean's `Float` and its `sin`, `cos`, `atan2`, `exp` and `sqrt` agree bit for bit with Python and NumPy, so numerical code is mirrored operation by operation and compared exactly. When a step is a long astropy or SciPy routine, its result is passed in as an input and only the sunpy code around it is mirrored.
3. **Race them.** A Python script makes 50,000 random inputs, biased toward awkward cases such as leap seconds, the poles, pixel offsets beyond the image, missing header keys and touching time ranges. It runs each input through the Lean model and through the real sunpy and compares the answers as text. Every test has to agree on every input for three random seeds. When they disagree the model is wrong and gets fixed, and the expected side is never edited.
4. **Prove or refute.** Each area has claims about the model in `Props.lean` and the mathematics over the real numbers in `Spec.lean`. A proof there covers every input, where a test only covers the inputs that were tried.
5. **File the bug.** A claim that turns out false, and that the real sunpy also gets wrong, becomes a bug record with a script that reproduces it.

## What it found

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/findings-dark.svg">
    <img src="docs/images/findings-light.svg" alt="19 bug records by area. Sun 4, Frames 2, Image 3, IO 3, TimeSeries 3, Map 2, Time 2. All 19 are new." width="980">
  </picture>
</p>

There are 19 bug records, 7 of medium severity and 12 of low severity. Every one has a reproducer that prints `REPRODUCED` on sunpy at commit `7d5fea7`. A search of sunpy's open and closed issues and pull requests on 3 and 4 December 2026 found none of them. The full table is in [bugs/FINDINGS.md](bugs/FINDINGS.md).

### Medium severity

| Record | What goes wrong |
| --- | --- |
| [time-get-dates-leap-second](bugs/time-get-dates-leap-second.yaml) | `TimeRange.get_dates` steps by 86400 SI seconds, so after a leap second the dates are `23:59:60` and then `23:59:59` of each later day instead of midnights |
| [time-parse-2400-leap-second](bugs/time-parse-2400-leap-second.yaml) | `parse_time("2016-12-31 24:00:00")` gives `2016-12-31 23:59:60` instead of `2017-01-01 00:00:00` |
| [map-scale-partial-cdelt](bugs/map-scale-partial-cdelt.yaml) | With a CD matrix and only `CDELT1`, `Map.scale` and `Map.rotation_matrix` use a scale of 1 on the second axis while `Map.wcs` uses the CD matrix |
| [map-superpixel-diagonal-pc-keyerror](bugs/map-superpixel-diagonal-pc-keyerror.yaml) | `superpixel` and `resample` raise `KeyError` on a valid header that has `PC1_1` and `PC2_2` but no off-diagonal PC keys |
| [image-int-affine-clip-crash](bugs/image-int-affine-clip-crash.yaml) | `affine_transform` crashes on integer images with a finite `missing` value and turns the default NaN fill into 0 |
| [timeseries-remove-column-meta](bugs/timeseries-remove-column-meta.yaml) | `TimeSeries.remove_column` leaves the removed column in the metadata |
| [io-header-inf-crash](bugs/io-header-inf-crash.yaml) | `header_to_fits` drops a NaN float but raises on infinities and on NumPy `float32` NaN, so `Map.save` fails on such metadata |

### Low severity

The low-severity records are a precision problem in `eclipse_amount` near first contact, a `frame_time` argument of `differential_rotation` that is never validated, a wrapped "change in longitude", a documented Carrington round-trip bound that is exceeded for early rotations, NaN coordinates for a great arc from a point to itself, an `UnboundLocalError` when a frame with a string observer is turned into a WCS, a resample that divides by zero for a target size of 1, an error message that says the opposite of the check, metadata ranges that `truncate` leaves unclipped at the boundary, a warning that names the wrong missing argument, `HV_COMMENT` keys that are always dropped, and `WAVEUNIT = 0` read as no unit.

### What the proofs check

`Props.lean` and `Spec.lean` hold 44 claims, 26 proven and 18 refuted, with no unfinished proofs. Some of the proven ones are general statements about sunpy's formulas.

- `Frames.Spec.great_arc_on_sphere` proves that every point `GreatArc` computes lies on the sphere through the start point, using Physlib's cross-product matrix. `great_arc_same_point` proves that the direction vector is zero exactly in the case that gives NaN.
- `Frames.Spec.north_origin_quarter_turn` proves that both branches of `NorthOffsetFrame` put the frame origin exactly a quarter turn from the requested north.
- `Map.Spec.superpixel_reference` proves that the new `CRPIX` of `superpixel` and `resample` keeps the reference coordinate in place for every block size and offset. `pc_det` proves that the PC matrix built from `CROTA2` always has determinant 1, and `pc_not_orthogonal` proves that it is a rotation only for square pixels.
- `TimeSeries.Spec.truncate_agrees` proves that the code's `_truncate` agrees with clipping by `max` and `min` everywhere except the boundary cases in the bug record.
- `IO.long_key_dropped` proves that `header_to_fits` drops every key longer than eight characters, which is why `HV_COMMENT` never reaches the file.
- `Time.Spec.next_midnight_iff` proves that adding 86400 SI seconds to a midnight reaches the next midnight exactly when the day has 86400 seconds.

## What was modelled

Only the parts of sunpy where a mismatch between the code and its claims is plausible were modelled. Each `Model.lean` says in its top comment what it covers and what it leaves out.

| Area | sunpy code | Difftests |
| --- | --- | --- |
| Time | `parse_time` string parsing, `TimeRange` arithmetic, `get_dates` | 5 |
| Sun | `differential_rotation`, obliquity, solar right ascension and declination, Carrington rotations, `eclipse_amount`, constants | 5 |
| Frames | ctype to frame mapping, the observer dispatch of `solar_frame_to_wcs_mapping`, `NorthOffsetFrame`, `GreatArc` | 1 |
| Map | `scale`, `rotation_matrix`, `reference_pixel`, metadata of `superpixel`, `resample` and `submap`, pixel paths | 3 |
| Image | resample coordinates, `reshape_image_to_4d_superpixel`, the `affine_transform` shift and order check | 1 |
| Net | attribute algebra, client walkers, scraper patterns | 4 |
| TimeSeries | `TimeSeriesMetaData` append, find, truncate, time range and column removal | 1 |
| IO | `header_to_fits` key handling, `extract_waveunit`, SRS location parsing | 1 |

Plotting, anything that needs the network, the SPICE and JPEG2000 readers, and the long astropy and erfa transformation chains were left out.

## Run it yourself

You need [elan](https://github.com/leanprover/elan), which installs the pinned Lean version by itself, and Python 3.14.

```bash
scripts/fetch_sunpy.sh
```

```bash
scripts/fetch_cache.sh
```

```bash
cd lean && lake build && cd ..
```

```bash
.venv/bin/python difftest/frames_diff.py --cases 50000 --seed 0
```

```bash
.venv/bin/python scripts/check_props.py
```

```bash
.venv/bin/python scripts/check_bugs.py
```

The first command clones sunpy at the pinned commit into `vendor/sunpy` and installs it into `.venv`. The second downloads the prebuilt Mathlib and Physlib files, so that nothing large has to be compiled. The third builds the models, checks every proof and builds one test executable per area plus `spdiff`, which holds all of them. The fourth races the Frames model against sunpy. `check_props.py` counts the claims by area and fails if any proof is unfinished, and `check_bugs.py` runs every reproducer and fails if one stops reproducing, which is also how you notice when sunpy fixes something.

## Repository layout

| Path | Contents |
| --- | --- |
| `lean/SunpyLean/<Area>/Model.lean` | The mirrored sunpy code in core Lean, with a source line cited for each function |
| `lean/SunpyLean/<Area>/Props.lean` | Claims about the model, each proved or refuted, with a status line that `check_props.py` counts |
| `lean/SunpyLean/<Area>/Spec.lean` | The mathematics over the real numbers, with Mathlib and Physlib |
| `lean/SunpyLean/<Area>/Diff.lean` | The handlers that let the test scripts call the model |
| `lean/SunpyLean/Common/` | The shared test protocol, with floats sent as their IEEE bits |
| `difftest/` | The differential tests and the shared harness |
| `bugs/` | One YAML record per bug, `FINDINGS.md`, and a reproducer for each in `bugs/repro/` |
| `scripts/` | Fetching sunpy and the caches, counting claims, rerunning reproducers and drawing the figures |
| `docs/MODELLING.md` | The rules for modelling an area, for anyone who wants to add one |

## Prior work

The method follows [python-formalization](https://github.com/Broyojo/python-formalization), which models CPython in Lean and tests the model against the real interpreter, and [julia-in-lean](https://github.com/MilesCranmer/julia-in-lean), which does the same for Julia. It was then applied to [NumPy Lean Check](https://github.com/pragyaangaur/NumPy-Lean-Check) and [EinsteinPy Lean Check](https://github.com/pragyaangaur/EinsteinPy-Lean-Check).

None of these bugs has been reported to sunpy from this project. Anyone who wants to report one should read sunpy's contributing guidelines first and write the report in their own words.

## Licence

The code, models, tests and bug records in this repository are under the MIT licence in [LICENSE](LICENSE). sunpy is a separate project under its own BSD 2-Clause licence, and `scripts/fetch_sunpy.sh` downloads it rather than copying it here. Physlib and Mathlib are under the Apache 2.0 licence and are fetched by Lake. The Python excerpts quoted in this README and in the model comments come from sunpy.
