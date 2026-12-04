#!/bin/sh
# Clone sunpy at the pinned commit into vendor/sunpy and install it with its extras into .venv (Python 3.14).
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
COMMIT=7d5fea75e0b67ea8579781653115b41ee2ad7852
cd "$ROOT"
if [ ! -d vendor/sunpy ]; then
  git clone https://github.com/sunpy/sunpy vendor/sunpy
fi
git -C vendor/sunpy checkout -q "$COMMIT"
[ -d .venv ] || python3.14 -m venv .venv
.venv/bin/pip install -q -e "vendor/sunpy[map,timeseries,image,net,coordinates]" pyyaml
