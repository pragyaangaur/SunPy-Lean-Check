<h1 align="center">SunPy Lean Check</h1>

<p align="center">Parts of sunpy, the Python library for solar physics, copied line by line into the Lean proof assistant, raced against the real library 3.15 million times with floats compared bit for bit, and checked against Mathlib and Physlib. It found 30 bugs. Twenty-nine of them had not been reported before, and one is related to a closed pull request.</p>

<p align="center">
  <img src="docs/badges/bugs.svg" alt="30 bugs found">
  <img src="docs/badges/new.svg" alt="29 new upstream">
  <img src="docs/badges/sunpy.svg" alt="sunpy at commit 7d5fea7">
  <img src="docs/badges/lean.svg" alt="Lean 4.36.0">
  <img src="docs/badges/physlib.svg" alt="Physlib at commit cbd0223">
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

### One bug from start to finish

Here is the first bug the project found, at each step. `TimeRange.get_dates` in `sunpy/time/timerange.py` returns one time for every calendar day the range touches.

```python
delta = self.end.to_datetime().date() - self.start.to_datetime().date()
dates = [
    parse_time(self.start.strftime('%Y-%m-%d')) + TimeDelta(i*u.day)
    for i in range(delta.days + 1)
]
```

A `TimeDelta` of one day is 86400 SI seconds, and astropy adds it to a UTC time in the TAI scale. Most UTC days are 86400 seconds long, so the sum lands on the next midnight. A day that ends with a leap second is 86401 seconds long, so the sum lands on `23:59:60` of the same day, and every later date is one second short of midnight.

The Lean model in `lean/SunpyLean/Time/ModelDates.lean` copies the loop with the leap-second table, and `difftest/time_dates_diff.py` checks it against sunpy on 150,000 ranges, most of them near a leap second. The property in `Props.lean` evaluates the model on one range, and the specification in `Spec.lean` proves the general rule.

```lean
/-- PROP time.get_dates.all_midnight : REFUTED -/
theorem get_dates_all_midnight :
    ¬ ∀ a b : DT, ∀ ds, getDates a b = some ds → ds.all isMidnight = true

/-- PROP time.one_si_day_is_next_midnight : PROVEN iff the day has 86400 seconds. -/
theorem next_midnight_iff (len day : ℕ) (h : 86400 ≤ len) :
    addSI len day 0 86400 = (day + 1, 0) ↔ len = 86400
```

For the range from 2016-12-30 to 2017-01-03, sunpy returns `2016-12-31 23:59:60`, `2017-01-01 23:59:59` and `2017-01-02 23:59:59` after the first two dates. The same step is behind `parse_time("2016-12-31 24:00:00")`, which gives `23:59:60` of the same day. The bug records are [bugs/time-get-dates-leap-second.yaml](bugs/time-get-dates-leap-second.yaml) and [bugs/time-parse-2400-leap-second.yaml](bugs/time-parse-2400-leap-second.yaml).

## What it found

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/findings-dark.svg">
    <img src="docs/images/findings-light.svg" alt="30 bug records by area. Map 7, IO 5, Sun 4, TimeSeries 4, Frames 3, Time 3, Image 3, Net 1. 29 are new and 1 is related." width="980">
  </picture>
</p>

There are 30 bug records. Eleven are medium severity, which here means a crash or a wrong result on input that real data can contain. Nineteen are low. Every record has a reproducer that prints `REPRODUCED`, and all 30 do on sunpy at commit `7d5fea7`.

On 3 and 4 December 2026 each record was searched for in the open and closed issues and pull requests of sunpy. The **Upstream** column gives the result.

- **New** means no issue or pull request describes the bug.
- **Related** means an existing report shares the cause or the code but does not describe this bug.
- **Known** means an open or closed issue or pull request already covers it.

### Medium severity

| What goes wrong | Area | Upstream | Record |
| --- | --- | --- | --- |
| `TimeRange.get_dates` steps by 86400 SI seconds, so after a leap second the dates are `23:59:60` and then `23:59:59` of each later day | Time | **New** | [record](bugs/time-get-dates-leap-second.yaml) |
| `parse_time("2016-12-31 24:00:00")` gives `23:59:60` of that day instead of the next midnight | Time | **New** | [record](bugs/time-parse-2400-leap-second.yaml) |
| With a CD matrix and only `CDELT1`, `Map.scale` and `Map.rotation_matrix` use a scale of 1 on the second axis while `Map.wcs` uses the CD matrix | Map | **New** | [record](bugs/map-scale-partial-cdelt.yaml) |
| `superpixel` and `resample` raise `KeyError` on a valid header with `PC1_1` and `PC2_2` but no off-diagonal PC keys | Map | **New** | [record](bugs/map-superpixel-diagonal-pc-keyerror.yaml) |
| `affine_transform` crashes on integer images with a finite `missing` value and turns the default NaN fill into 0 | Image | **New** | [record](bugs/image-int-affine-clip-crash.yaml) |
| `TimeSeries.remove_column` leaves the removed column in the metadata | TimeSeries | **New** | [record](bugs/timeseries-remove-column-meta.yaml) |
| `header_to_fits` drops a NaN float but raises on infinities and on NumPy `float32` NaN, so `Map.save` fails on such metadata | IO | **New** | [record](bugs/io-header-inf-crash.yaml) |
| `MetaDict.copy` shares the keycomments dict, so `Map.rotate` deletes the `CROTA2` comment from the map it was called on | Map | **New** | [record](bugs/map-meta-copy-shares-keycomments.yaml) |
| `Range ^ other` grows the range when `other` lies wholly below it, so `a.Time` and `a.Wavelength` XOR can reach far outside the left range | Net | **New** | [record](bugs/net-range-xor-below.yaml) |
| `Map.wcs` rounds the WCS to 13 digits for frames with an observer, so full-sphere Carrington maps from `make_heliographic_header` get NaN corners for 31 of 98 sizes | Map | **Related** ([#8875](https://github.com/sunpy/sunpy/pull/8875)) | [record](bugs/map-wcs-header-roundtrip-precision.yaml) |
| `read_srs` adds 10000 to every region number after 15 June 2002, so regions numbered before the rollover become 199xx, on sunpy's own test file | IO | **New** | [record](bugs/io-srs-number-rollover.yaml) |

<details>
<summary><b>Low severity (19 records)</b></summary>

| What goes wrong | Area | Upstream | Record |
| --- | --- | --- | --- |
| `differential_rotation` accepts any `frame_time` and treats every value except `'synodic'` as sidereal | Sun | **New** | [record](bugs/sun-diffrot-frame-time-unchecked.yaml) |
| `differential_rotation` returns a wrapped `Longitude`, so one day backwards gives 345.7 degrees instead of -14.3 | Sun | **New** | [record](bugs/sun-diffrot-negative-wraps.yaml) |
| `eclipse_amount` is rounding noise of about 0.001 percent near first contact and does not shrink steadily toward it | Sun | **New** | [record](bugs/sun-eclipse-noise-at-first-contact.yaml) |
| The documented round trip error of `carrington_rotation_time`, below 0.11 seconds, reaches 0.119 seconds for early rotations | Sun | **New** | [record](bugs/sun-carrington-roundtrip-bound.yaml) |
| `GreatArc` from a point to itself returns NaN coordinates while its angles and distances are 0 | Frames | **New** | [record](bugs/frames-great-arc-same-point-nan.yaml) |
| `celestial_frame_to_wcs` raises `UnboundLocalError` for a frame whose observer is still a string | Frames | **New** | [record](bugs/frames-wcs-string-observer-unbound.yaml) |
| `get_rectangle_coordinates` silently ignores a `width` or `height` passed together with `top_right` | Frames | **New** | [record](bugs/frames-rectangle-extra-width-ignored.yaml) |
| The error for a disallowed interpolation order says it "is one of the allowed orders" | Image | **New** | [record](bugs/image-order-error-message.yaml) |
| `resample` with `minusone=True` and a target size of 1 divides by zero and returns NaN or 0 | Image | **New** | [record](bugs/image-resample-minusone-size-one.yaml) |
| `truncate` leaves a metadata range whole when it starts exactly at the end of the new range, or when the new range has one sample | TimeSeries | **New** | [record](bugs/timeseries-truncate-boundary-meta.yaml) |
| `TimeSeriesMetaData` warns that no time range was given when the column names are what is missing | TimeSeries | **New** | [record](bugs/timeseries-meta-warning-text.yaml) |
| `NoRHTimeSeries` fails for any cadence other than 1 second | TimeSeries | **New** | [record](bugs/timeseries-norh-cadence-length.yaml) |
| `HV_COMMENT` is longer than eight characters, so `header_to_fits` always drops it and its own branch for it never runs | IO | **New** | [record](bugs/io-hv-comment-dropped.yaml) |
| `extract_waveunit` gives no unit for `WAVEUNIT = 0` unless the comment says "in meters" | IO | **New** | [record](bugs/io-waveunit-zero.yaml) |
| `read_genx` stores IDL DCOMPLEX values as `complex64` and loses half their precision | IO | **New** | [record](bugs/io-genx-dcomplex-single.yaml) |
| `TimeRange.split` builds each boundary by repeated addition, so the last piece ends a few nanoseconds away from the end of the range | Time | **New** | [record](bugs/time-range-split-end.yaml) |
| `MetaDict.popitem()` with no argument raises `TypeError` because `last` has no default | Map | **New** | [record](bugs/util-metadict-popitem-last.yaml) |
| `pixelate_coord_path` returns no pixels when both ends of the path are the same point | Map | **New** | [record](bugs/map-pixelate-single-point-empty.yaml) |
| `CompositeMap` keeps its layer settings on the map objects, so a second composite of the same maps resets the first, and `add_map` fails on an empty composite | Map | **New** | [record](bugs/map-composite-shared-settings.yaml) |

</details>

The full list, kept in step with the YAML files by a script, is in [bugs/FINDINGS.md](bugs/FINDINGS.md).

### What Mathlib and Physlib check

Each area's `Spec.lean` states sunpy's formulas over the real numbers and proves what they should satisfy. Some of these confirm that sunpy is right, and that is useful too, because the confirmed parts can be trusted.

- Every point that `GreatArc` computes lies on the sphere through the start point, with the cross product taken as Physlib's cross-product matrix. The direction vector is zero exactly when the arc starts and ends at the same point, which is the NaN bug.
- Both branches of `NorthOffsetFrame` put the frame origin at a valid latitude exactly a quarter turn from the requested north.
- The new `CRPIX` of `superpixel` and `resample` keeps the reference coordinate in place for every block size and offset. The PC matrix built from `CROTA2` always has determinant 1 and is a rotation only for square pixels.
- The differential rotation rate is even in latitude and largest at the equator for all four models, and the synodic rate is always below the sidereal one.
- Adding 86400 SI seconds to a midnight reaches the next midnight exactly when the day has 86400 seconds.
- The code's metadata truncation agrees with clipping by `max` and `min` everywhere except the boundary cases in the bug record.
- `affine_transform` maps its rotation centre onto the image centre for every matrix, and `resample` maps edges onto edges.
- `header_to_fits` drops every key longer than eight characters whatever its value.
- With its lower bound clamped to the start of the left range, `Range` XOR always returns pieces inside the left range and agrees with the current code whenever the right range does not end below the left one.
- The `bresenham=True` path of `pixelate_coord_path` joins its two ends through 8-neighbours with exactly `max(dx, dy) + 1` pixels for every pair of pixels in a 13 by 13 grid.
- `grid_perimeter`, which `extent_in_other_wcs` uses, visits every boundary corner of the pixel grid exactly once in a closed loop of unit steps, for every grid up to 16 by 16.

## What was modelled

Only the parts of sunpy where a mismatch between the code and its claims is plausible were modelled. Plotting, anything that needs the network, the SPICE and JPEG2000 readers, and the long astropy and erfa transformation chains were left out. Each `Model.lean` says in its top comment what it covers and why.

| Area | What it covers | Tests | Proved | Refuted | Bugs |
| --- | --- | --- | --- | --- | --- |
| Time | `parse_time` string parsing, `TimeRange` arithmetic, `get_dates`, `split` | 5 | 3 | 2 | 3 |
| Sun | `differential_rotation`, obliquity, solar right ascension and declination, Carrington rotations, `eclipse_amount`, constants | 5 | 3 | 2 | 4 |
| Frames | ctype to frame mapping, the observer dispatch of `solar_frame_to_wcs_mapping`, `NorthOffsetFrame`, `GreatArc`, `get_rectangle_coordinates` | 1 | 5 | 2 | 3 |
| Map | `scale`, `rotation_matrix`, `reference_pixel`, metadata of `superpixel`, `resample` and `submap`, pixel paths, `MetaDict`, `Map.wcs`, `grid_perimeter`, `CompositeMap` | 3 | 6 | 5 | 7 |
| Image | resample coordinates, `reshape_image_to_4d_superpixel`, the `affine_transform` shift and order check | 1 | 5 | 3 | 3 |
| Net | attribute algebra, `Range` XOR, client walkers, scraper patterns | 4 | 2 | 1 | 1 |
| TimeSeries | `TimeSeriesMetaData` append, find, truncate, time range and column removal, the NoRH reader | 1 | 5 | 1 | 4 |
| IO | `header_to_fits` key handling, `extract_waveunit`, SRS location parsing and region numbers, the genx type table | 1 | 1 | 3 | 5 |
| **Total** | | **21** | **30** | **19** | **30** |

Each test runs 50,000 cases on each of three seeds, so the 21 tests make 3.15 million cases, and every one agrees with sunpy.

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
