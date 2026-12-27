#!/usr/bin/env python3
"""pack.py: pack a file for unpack.asm.
SELVEDGE codekit, https://mikeynma.github.io/selvedge/
Copyright (c) 2026 mikeynma. MIT licence (see LICENSE).

    python3 pack.py picture.scr picture.lz

It unpacks what it made to be sure, and says how far past the end of the unpacked data the
stream must finish if you mean to unpack it over itself."""
import sys

MOST = 66           # the longest copy
TRIES = 2048        # places to look for one


def longest(src, i, seen):
    """The best earlier copy of what's at i: (length, how far back)."""
    limit = min(MOST, len(src) - i)
    best, back = 0, 0
    if limit < 3:
        return best, back
    for j in reversed(seen.get(src[i:i + 3], [])[-TRIES:]):
        if i - j > 65536:
            break
        n = 3
        while n < limit and src[j + n] == src[i + n]:
            n += 1
        far = i - j > 256               # a far copy takes a byte more
        if far and n < 4:
            continue
        if n > best + (1 if far and 0 < back <= 256 else 0):
            best, back = n, i - j
            if n == limit:
                break
    return best, back


def pack(src):
    out, plain, seen, i = bytearray(), bytearray(), {}, 0

    def flush():
        for k in range(0, len(plain), 128):
            part = plain[k:k + 128]
            out.append(len(part) - 1)
            out.extend(part)
        plain.clear()

    def note(k):
        if k + 3 <= len(src):
            seen.setdefault(src[k:k + 3], []).append(k)

    while i < len(src):
        n, back = longest(src, i, seen)
        note(i)
        if n >= 3 and i + 1 < len(src) and longest(src, i + 1, seen)[0] > n + 1:
            n = 0                       # there's a longer one a byte later: wait for it
        if n < 3:
            plain.append(src[i])
            i += 1
            continue
        flush()
        d = back - 1
        out.extend([0x80 | n - 3, d] if back <= 256 else [0xC0 | n - 3, d & 255, d >> 8])
        for k in range(i + 1, i + n):
            note(k)
        i += n
    flush()
    out.extend([0xC0, 0, 0])
    return bytes(out)


def unpack(p):
    """What unpack.asm does. Also how far ahead of the reading the writing ever gets."""
    out, i, gap = bytearray(), 0, 0
    while True:
        t = p[i]
        i += 1
        if t < 0x80:
            for _ in range(t + 1):
                gap = max(gap, len(out) + 1 - i)
                out.append(p[i])
                i += 1
            continue
        d = p[i]
        i += 1
        if t >= 0xC0:
            d |= p[i] << 8
            i += 1
            if d == 0:
                return bytes(out), gap
        for _ in range((t & 63) + 3):
            out.append(out[-d - 1])
        gap = max(gap, len(out) - i)


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    with open(sys.argv[1], 'rb') as f:
        data = f.read()
    packed = pack(data)
    back, gap = unpack(packed)
    if back != data:
        sys.exit('pack.py: it does not unpack to what it was')
    with open(sys.argv[2], 'wb') as f:
        f.write(packed)
    print(f'{len(data)} bytes to {len(packed)}; over itself, end it {max(0, gap + len(packed) - len(data))} past the end')
