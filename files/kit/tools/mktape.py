#!/usr/bin/env python3
"""mktape.py: a .tzx that loads your loader with BASIC, and the rest with turbo.asm.
SELVEDGE codekit, https://mikeynma.github.io/selvedge/
Copyright (c) 2026 mikeynma. MIT licence (see LICENSE).

    python3 mktape.py game.tzx NAME loader.bin 32768 screen.bin code.bin ...

loader.bin is your program with turbo.asm in it; BASIC loads it at the address given (over
24,000) and calls its first byte. The files after it are the blocks in tb_blocks, in the same
order. Play the tape in real time: no instant loading."""
import struct
import sys


def tap(flag, data):
    body = bytes([flag]) + data
    x = 0
    for b in body:
        x ^= b
    return body + bytes([x])


def rom(flag, data, pause):                     # as the ROM saves it: TZX block $10
    b = tap(flag, data)
    return b'\x10' + struct.pack('<HH', pause, len(b)) + b


def turbo(data, pulses, pause):                 # TZX block $11, with turbo.asm's timings
    b = tap(0xFF, data)
    return b'\x11' + struct.pack('<HHHHHHBH', 1200, 400, 440, 320, 640, pulses, 8, pause) + struct.pack('<I', len(b))[:3] + b


def header(kind, name, length, a, b):
    return rom(0, bytes([kind]) + name.encode('ascii')[:10].ljust(10) + struct.pack('<HHH', length, a, b), 500)


def number(n):
    return str(n).encode() + bytes([14, 0, 0, n & 255, n >> 8, 0])


def basic(at):      # 10 BORDER 0: PAPER 0: INK 0: CLEAR at-1: LOAD ""CODE: RANDOMIZE USR at
    line = (b'\xe7' + number(0) + b':\xda' + number(0) + b':\xd9' + number(0) + b':\xfd' + number(at - 1)
            + b':\xef""\xaf:\xf9\xc0' + number(at) + b'\r')
    return b'\x00\x0a' + struct.pack('<H', len(line)) + line


def main(args):
    if len(args) < 5:
        sys.exit(__doc__)
    out, name, loader, at, files = args[0], args[1], args[2], int(args[3], 0), args[4:]
    prog = basic(at)
    with open(loader, 'rb') as f:
        code = f.read()
    t = b'ZXTape!\x1a\x01\x14'
    t += header(0, name, len(prog), 10, len(prog)) + rom(0xFF, prog, 500)
    t += header(3, name, len(code), at, 32768) + rom(0xFF, code, 800)
    for i, file in enumerate(files):
        with open(file, 'rb') as f:
            t += turbo(f.read(), 200 if i else 1000, 500 if i == len(files) - 1 else 0)
    with open(out, 'wb') as f:
        f.write(t)
    print(f'{out}: {len(files)} turbo blocks after {len(prog) + len(code)} bytes from BASIC')


main(sys.argv[1:])
