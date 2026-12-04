"""Join two 80-track single-sided disc images into one interleaved .dsd.

  python3 tools/make_dsd.py side0.ssd side1.ssd out.dsd
"""
import sys
a = open(sys.argv[1], 'rb').read()
b = open(sys.argv[2], 'rb').read()
T = 10 * 256
a = a.ljust(80 * T, b'\0')
b = b.ljust(80 * T, b'\0')
out = bytearray()
for t in range(80):
    out += a[t * T:(t + 1) * T] + b[t * T:(t + 1) * T]
open(sys.argv[3], 'wb').write(out)
