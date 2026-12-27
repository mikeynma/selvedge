; unpack.asm: a small unpacker, for what tools/pack.py packs.
; SELVEDGE codekit, https://mikeynma.github.io/selvedge/
; Copyright (c) 2026 mikeynma. MIT licence (see LICENSE): use it, change it, share it, keep
; this notice.
;
; From: games/demo128/src/unpack.asm
;
; The stream, a piece at a time:
;   0xxxxxxx               x + 1 bytes follow, as they are (1 to 128)
;   10xxxxxx d             copy x + 3 bytes (3 to 66) from d + 1 back (1 to 256)
;   11xxxxxx lo hi         the same, from hi * 256 + lo + 1 back
;   11xxxxxx 00 00         the end
;
; The thing to know: a stream can be unpacked over itself if it's at the end of where it
; will unpack to and a little past it. pack.py prints how far past.

; HL = the stream, DE = where to. Leaves DE after the last byte. Clobbers AF, BC, HL.
unpack:
    ld a, (hl)
    inc hl
    cp $80
    jr nc, .copy
    ld c, a                     ; bytes as they are
    ld b, 0
    inc bc
    ldir
    jr unpack
.copy:
    cp $C0                      ; carry: the short kind
    ld c, (hl)                  ; (neither this nor INC HL touches the flags)
    inc hl
    ld b, 0
    jr c, .go
    ld b, (hl)
    inc hl
    push af
    ld a, b
    or c
    jr z, .end
    pop af
.go:
    and $3F
    add a, 3
    push hl
    ld h, d
    ld l, e
    scf
    sbc hl, bc                  ; from here - (d + 1)
    ld c, a
    ld b, 0
    ldir                        ; upwards, a byte at a time: a run copies itself
    pop hl
    jr unpack
.end:
    pop af
    ret
