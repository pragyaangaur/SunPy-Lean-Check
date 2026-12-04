"""MetaDict.popitem has no default for last, so the dict method popitem() with no argument raises TypeError."""
from sunpy.util.metadata import MetaDict

m = MetaDict({"a": 1, "b": 2})
try:
    m.popitem()
    print("ok")
except TypeError as e:
    print("TypeError:", e)
    print("REPRODUCED")
