"""extract_waveunit reads every integer WAVEUNIT as a power of ten of a metre except 0, which gives None."""
import warnings

warnings.simplefilter("ignore")
from sunpy.io._fits import extract_waveunit
from sunpy.io._header import FileHeader

got = {n: extract_waveunit(FileHeader({"WAVEUNIT": n, "KEYCOMMENTS": {}})) for n in (-10, -9, -3, 0)}
print(got)
if got[0] is None and got[-9] == "nm":
    print("REPRODUCED")
