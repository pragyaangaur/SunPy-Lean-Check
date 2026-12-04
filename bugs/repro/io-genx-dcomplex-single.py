"""read_genx stores IDL DCOMPLEX (type 9, double precision) arrays as numpy complex64, which drops them to single precision."""
import os
import struct
import tempfile
import warnings

warnings.simplefilter("ignore")
import numpy as np
from sunpy.io.special import read_genx


def xstr(s):
    # IDL writes a non-empty string length twice
    b = s.encode()
    n = struct.pack(">L", len(b))
    return (n + n if b else n) + b + b"\0" * ((-len(b)) % 4)


z = [1 / 3 + 2j / 3, np.pi + 1j * np.e]
buf = struct.pack(">ll", 1, 1) + xstr("today") + xstr("")  # version 1, xdr, creation, text
buf += struct.pack(">l", 1) + struct.pack(">lll", 1, 8, 1)  # main structure: 1 dimension of size 1, type 8, one element
buf += struct.pack(">L", 1) + xstr("Z")  # one tag called Z
buf += struct.pack(">L", 1) + struct.pack(">lll", 2, 9, 2)  # Z: 1 dimension of size 2, type 9, 2 elements
for v in z:
    buf += struct.pack(">dd", v.real, v.imag)
with tempfile.TemporaryDirectory() as d:
    path = os.path.join(d, "z.genx")
    with open(path, "wb") as f:
        f.write(buf)
    out = read_genx(path)["Z"]
print(out.dtype, out, "error", np.abs(out - np.array(z)).max())
if out.dtype == np.complex64 and np.abs(out - np.array(z)).max() > 1e-9:
    print("REPRODUCED")
