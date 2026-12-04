"""header_to_fits has a branch for HV_COMMENT, but the 8 character key limit drops HV_COMMENT before it."""
import warnings

from sunpy.io._fits import header_to_fits
from sunpy.io._header import FileHeader

with warnings.catch_warnings(record=True) as w:
    warnings.simplefilter("always")
    fh = header_to_fits(FileHeader({"HV_COMMENT": "JP2 file created by Helioviewer"}))
print("cards:", list(fh.keys()), " warnings:", [str(x.message)[:60] for x in w])
if len(fh) == 0 and any("too long" in str(x.message) for x in w):
    print("REPRODUCED")
